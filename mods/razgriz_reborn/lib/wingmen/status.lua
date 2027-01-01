local w,r,h,reg=ac5.read32,ac5.read8,ac5.read16,ac5.reg
local order,damage=0x174f60,0x168a88
for a,v in pairs({
    [0x126ec0]=0x27bdffd0,[0x12701c]=0x0c04cf16,[0x127040]=0x0c05164a,
    [0x174f60]=0x27bdf9f0,[0x14477c]=0x8c6c0000,[0x144810]=0x24700020,
    [0x173a68]=0x90420029,[0x173b54]=0x90750011,
    [0x168a88]=0x27bdff60,[0x168abc]=0x0120a82d,[0x168c38]=0xa682031c,
    [0x168cc4]=0xa28201ce,[0x168cd0]=0xa28301cf,[0x169090]=0xaea30318,
    [0x169098]=0xa0a20035,[0x1690a4]=0xa0620036
}) do assert(w(a)==v,("squad status %x"):format(a)) end
local weapons={"UGB","UGBL","GPB","SFFS","FAEB","BDSP","NPB","RCL","SOD",
    "LASM","LAGM","XAGM","XLAA","XMAA","SAAM","QAAM","ECMP",[20]="TLS"}
local modes={[0]="ATK","CVR","DSP"}

local tags={EDGE="EDG",CHOPPER="CHP",ARCHER="ARC",SWORDSMAN="SWD",
    ["HEARTBREAK 1"]="HB1",HEARTBREAK="HB1",["HEARTBREAK-1"]="HB1"}
local function ptr(p,n,min)
    return p>=(min or 0x480000) and p%4==0 and p+n<=0x2000000
end
local function nameAt(p)
    local name=ac5.read_bytes(p,32):match("^([A-Za-z0-9 %-]+)%z")
    if name then
        name=name:upper():gsub(" +$","")
        if #name>0 and #name<=12 and name~="UNKNOWN" then return name end
    end
end
local function callsign(u)
    local data=w(u+0x160)
    if not ptr(data,4,0x100000) then return end
    local desc=w(data)
    if not ptr(desc,64,0x100000) then return end
    return nameAt(desc) or nameAt(desc+0x20)
end
local function special(u)
    local obj=w(u+0x174)
    if not ptr(obj,0x2a) then return end
    local slot=w(obj+0x1c)
    if not ptr(slot,4,0x100000) then return end
    local cfg=w(slot)
    if not ptr(cfg,18,0x100000) then return end
    local ammo=r(obj+0x29)
    local label=weapons[r(cfg+0x11)]
    if label and ammo<255 then return label,ammo end
end
local active,g,score,hits,dirty,tick,budget
local M={}
local function log(s)
    if budget>0 then budget=budget-1 ac5.log("[RR-SQUAD] "..s) end
end
function M.reset(on)
    active,g,score,hits,dirty,tick,budget=on,nil,{},{},true,0,60
end
function M.current() return g end

local function counter(s)
    return #s==2 and ("\xA5"..s) or s
end
local function refresh()
    local rows={}
    for i=1,g.count-1 do
        local u=g.base+i*0x410
        if h(u+0x1ca)==i*256 and w(u+0x198)&2~=0 then
            local name=callsign(u)
            if name then
                local label,ammo=special(u)
                local kills=score[name] or 0
                local row={i=i,tag=tags[name] or name:gsub("[^A-Z0-9]",""):sub(1,3),weapon=label or "--",ammo=ammo and ("%02d"):format(ammo) or "--",
                    kills=counter(("%02d"):format(kills))}
                row.ammoField=ammo and counter(row.ammo) or row.ammo
                rows[#rows+1]=row
                local key=name..row.weapon..row.ammo
                if g[i]~=key then
                    g[i]=key
                    log(("unit=%d %s %s %s"):format(i,name,row.weapon,row.ammo))
                end
            end
        end
    end
    g.rows=rows
    dirty=false
end
local function bind(c)
    if not active then return end
    local root=reg(c,4)
    if not ptr(root,0x140) or r(root+0x117)~=60 then g=nil return end
    local base,n,cmd=w(root+0xe4),w(root+0xe8),w(root+0x104)
    if n<2 or n>4 or not ptr(base,n*0x410) or not ptr(cmd,0x41)
        or w(cmd)~=root or h(base+0x1ca)~=0 then g=nil return end
    if not g or g.base~=base or g.root~=root or g.count~=n or g.cmd~=cmd then
        g={base=base,root=root,count=n,cmd=cmd,rows={}}
        dirty=true
    end
    tick=tick+1
    g.tick=tick
    g.mode=modes[r(cmd+0x3c)]
    if dirty or tick%6==0 then refresh() end
end
local function alive(hp) return hp>0 and hp<0x8000 end
local function before(c)
    if not active or not g then return end
    local target,src=reg(c,4),reg(c,9)
    if not ptr(target,0x410) then return end
    hits[target]=nil
    local offset=src-g.base
    local i=offset//0x410
    if i<1 or i>=g.count or offset%0x410~=0 or h(src+0x1ca)~=i*256 then return end
    local k,j=r(target+0x1ca),r(target+0x1cb)
    local group=g.root+k*0x140
    if k==0 or k>=r(g.cmd+0x20) or not ptr(group,0x140)
        or r(group+0x114)==r(g.root+0x114) or j>=w(group+0xe8)
        or w(group+0xe4)+j*0x410~=target or not alive(h(target+0x31c)) then return end
    hits[target]=src
end
local function after(c)
    if not active or not g then return end
    local target=ac5.entry_arg(c,0)
    local src=hits[target]
    hits[target]=nil
    if not src or ac5.entry_arg(c,5)~=src or alive(h(target+0x31c)) then return end
    local id=h(src+0x1ca)
    if h(target+0x1ce)~=id or src~=g.base+(id>>8)*0x410 then return end
    local name=callsign(src)
    if not name then return end
    score[name]=(score[name] or 0)+1
    dirty=true
    log(("kill %s unit=%d victim=%04x kills=%d"):format(name,id>>8,h(target+0x1ca),score[name]))
end
function M.install()
    M.reset(false)


    assert(ac5.hook_before(0x126ec0,function(c)
        if active and ptr(reg(c,4),0x1b30) then
            M.reset(true)
            log("reset flight")
        end
    end))
    assert(ac5.hook_after(damage,after))
    assert(ac5.hook_before(damage,before))
    assert(ac5.hook_before(order,bind,5))
end
return M
