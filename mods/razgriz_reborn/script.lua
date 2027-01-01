ac5.log("[Razgriz Reborn] Experimental 013 | 1.0.3-r.c | WLLR9505 a.k.a. Blaze_ZER09")
local r,h,w = ac5.read8, ac5.read16, ac5.read32
local call, put = ac5.call_guest, ac5.write8
local SAAM = 15
local controlAddress,renderAddress=0x1281b8,0x12beb0
local controlSymbol,renderSymbol=ac5.symbol("Mpl::_Control"),ac5.symbol("player_Render")
if (controlSymbol and controlSymbol~=controlAddress) or (renderSymbol and renderSymbol~=renderAddress)
    or w(renderAddress)~=0x27bdf5b0
    or w(controlAddress) ~= 0x27bdfb30 or w(0x1269c8) ~= 0xa0850009
    or w(0x145928) ~= 0x27bdffa0 or w(0x1293e8) ~= 0x0c068c48
    or w(0x426680+4*SAAM) ~= 0x146020 or ac5.read_bytes(0x443770,5) ~= "SAAM\0" then
    ac5.log("[RR] incompatible guest image")
    return
end
local titleOK,titleError=pcall(require,"lib.title")
if not titleOK then ac5.log("[RR-TITLE] unavailable "..tostring(titleError)) end
local flight
if ac5.config("target_health")=="1" then
    local ok,err=pcall(require,"lib.health")
    if not ok then ac5.log("[RR-HP] unavailable "..tostring(err))
    else
        local installed,reason=pcall(function() require("lib.options")(err.settings) end)
        if not installed then ac5.log("[RR-OPTIONS] unavailable "..tostring(reason)) end
    end
end
if ac5.config("hangar")=="1" then flight=require("lib.hangar") end
if ac5.config("weapon_filter")=="1" then
    local ok,err=pcall(function()
        local provider
        if type(flight)=="function" and ac5.config("saam")=="1" then
            provider=require("lib.loadout")
        end
        require("lib.filter").install(provider)
    end)
    if not ok then ac5.log("[RR-FILTER] unavailable "..tostring(err)) end
end
if ac5.config("saam") ~= "1" then return end

local function option(key,low,high)
    local n=tonumber(ac5.config(key))
    return n and n%1==0 and n>=low and n<=high and n
end
local amount,hold=option("saam_ammo",1,99),option("hold_fields",6,120)
if not amount or not hold then ac5.log("[RR] invalid configuration") return end
local function ptr(p,len)
    return p>=0x480000 and p%4==0 and p+len<=0x2000000
end
local gesture=require("lib.select")
local full=ac5.config("extra_hud")=="1" and w(0x13e42c)==0x0c075432 and w(0x13e670)==0x0c075282
local s,rendered,changing,inControl
local fields=0
local function reset()
    s,rendered,inControl=nil,nil,nil
end

local function save(p,slot)
    slot.ammo=r(p+0x1b28)
    slot.next=r(p+0x1b2b)
    for i=0,3 do slot[i]=h(p+0x1a64+i*16) end
end
local launchers={
    [1]={0x422cb8,0x2fde78},[2]={0x422c68,0x2fe428},
    [3]={0x422c18,0x2fe578},[4]={0x422bc8,0x2ff530},
    [5]={0x422b78,0x3001b0},[6]={0x422b28,0x300ee0},
    [7]={0x422ad8,0x301ee0},[8]={0x422a88,0x302ee0},
    [9]={0x422a38,0x3040f8},[10]={0x4229e8,0x305788},
    [11]={0x422998,0x304cf8},[12]={0x422948,0x306390},
    [17]={0x4227b8,0x308338},[20]={0x4225d8,0x30bd38},
    [13]={0x4228a8,0x307198},[14]={0x4228f8,0x306b80},
    [15]={0x422858,0x307250},[16]={0x422808,0x307c80}
}
local function verified(manager,id)
    local v=launchers[id]
    local def=w(manager+0x16b48+id*4)
    return v and ptr(def,0x68) and w(def+100)==v[1]
        and w(v[1]+40)==0 and w(v[1]+44)==v[2]
end
if type(flight)=="function" then
    local ok,err=pcall(function()
        require("lib.models").install(require("lib.loadout").departure,verified)
    end)
    ac5.log(ok and "[RR-MODEL] ready" or "[RR-MODEL] unavailable "..tostring(err))
end
local function setup(p,config,manager)
    local id=r(config+0x11)
    local label=ac5.read_bytes(p+0x1713,5):match("^([A-Z0-9]+)%z")
    if id==20 and (label~="TLS" or w(0x426680+80)~=0x146290) then return end
    if not label or id<1 or (id>18 and id~=20) or r(p+0xa89)~=id or r(config+15)==0
        or r(p+0x1b28)>r(config+15) or r(p+0x1b26)>1 or r(p+0x1b2b)>3 then return end
    local slots=type(flight)=="function" and flight(id,label)
    if not slots then
        if flight or id==SAAM then return end
        slots={{id=id,name=label,ammo=r(p+0x1b28)},{id=SAAM,name="SAAM",ammo=amount}}
    end
    if #slots==0 then slots[1]={id=id,name="----",ammo=0} end
    for _,slot in ipairs(slots) do
        if slot.id~=id and not verified(manager,slot.id) then return end
        slot.next=0
        for i=0,3 do slot[i]=0 end
    end
    local state={p=p,cfg=config,id=id,manager=manager,slot=1,slots=slots,
        press=gesture(hold,full),seen=fields,special=r(p+0x1b26)==1}
    ac5.log(("[RR] flight %s %d / %s %d"):format(slots[1].name,slots[1].ammo,
        slots[2] and slots[2].name or "----",slots[2] and slots[2].ammo or 0))
    return state
end

local transition=require("lib.transition")
local function swap(c,initial)
    local p,cfg=s.p,s.cfg
    local other=initial and 1 or 3-s.slot
    local dst=s.slots[other]
    local id=dst.id
    for i=0,3 do
        if r(p+0x1a66+i*16)&1~=0 then return end
    end
    local assets=w(p+0x1acc)
    if not ptr(assets,0x12318) or not ptr(w(p+0x168c),4) then
        ac5.log("[RR] HUD assets unavailable")
        s.pending=false
        return
    end
    if not initial then save(p,s.slots[s.slot]) end
    if initial and flight then s.stock=r(p+0x1b28) end
    changing=true
    call(c,0x1269c8,p+0xa80,id)
    call(c,0x145928,p+0x1230,id,r(cfg+0x14),r(cfg+0x13),r(p+0xa8a),r(p+0xa8b),assets)
    changing=false
    put(p+0x1b28,dst.ammo)
    put(p+0x1b2b,dst.next)
    for i=0,3 do ac5.write16(p+0x1a64+i*16,dst[i]) end
    s.slot,s.pending=other,false
    if r(p+0x1b26)==1 then
        local lock=p+0x1990
        call(c,0x1706e0,lock)
        call(c,0x1705d0,lock,math.min(dst.ammo,r(p+0xa8b)))
        transition.range(p)
        call(c,0x1705f0,lock,r(p+0xa88)&1)
        call(c,0x170630,lock,(r(p+0xa88)>>1)&1)
    end
    ac5.log(("[RR] SP%d id=%d ammo=%d active=%d"):format(other,r(p+0xa89),dst.ammo,r(p+0x1b26)))
end

assert(ac5.hook_before(0x145928,function(c)
    if not changing and s and ac5.reg(c,4)==s.p+0x1230 then reset() end
end))
assert(ac5.hook_before(renderAddress,function(c)
    local p=ac5.reg(c,4)
    if ptr(p,0x1b44) then rendered=p end
end))
local function control(c)
    local p=ac5.reg(c,4)
    if p~=rendered then return end
    local cfg=w(p+0xa90)
    local manager=ac5.reg(c,7)+0x1790
    if not ptr(cfg,0xd0) or not ptr(manager,0x16bc9) then return end
    if not s or p~=s.p or cfg~=s.cfg or manager~=s.manager then
        s=setup(p,cfg,manager)
        if not s then rendered=nil return end
        swap(c,true)
        if s.pending~=false or r(p+0xa89)~=s.slots[1].id then reset() return end
    end
    if r(cfg+17)~=s.id or r(p+0xa89)~=s.slots[s.slot].id then reset() return end
    transition.resume(s)
    s.seen=fields
    local idle=s.slots[3-s.slot]
    if not idle then inControl=p return end
    for i=0,3 do idle[i]=math.max(0,idle[i]-1) end
    if full and r(p+0x1b26)==0 then
        local first=s.slots[1].ammo>0 and 1 or 2
        s.pending=s.slot~=first and idle.ammo>0
    end
    if s.pending then swap(c) end
    inControl=p
end

local salvo=require("lib.salvo")
local installed,ready=pcall(salvo.install,function()
    if s and inControl==s.p then return s end
end)
ac5.log(installed and ready and "[RR-SALVO] ready" or "[RR-SALVO] unavailable")

if w(0x307c80)==0x27bdff70 and w(0x3080c8)==0x0c0be8d0 then
    ac5.hook_before(0x307c80,function(c)
        if s and inControl==s.p and s.slots[s.slot].id==16
            and ac5.reg(c,4)==w(s.manager+0x16b48+16*4) then
            ac5.log(("[RR] SP%d native QAAM launch"):format(s.slot))
        end
    end)
end

local frame
assert(ac5.hook_after(0x1a3120,function(c)
    if frame and ac5.reg(c,29)==frame.sp then
        if w(frame.sp)==frame.weapon then ac5.write32(frame.sp,frame.id) end
        frame=nil
    end
end))
assert(ac5.hook_before(0x1a3120,function(c)
    if not s or inControl~=s.p or s.slots[s.slot].id==s.id or ac5.reg(c,4)~=s.manager then return end
    local sp=ac5.reg(c,29)
    if not frame and ptr(sp,4) and w(sp)==s.id and r(s.p+0x1b26)==1 then
        frame={sp=sp,id=s.id,weapon=s.slots[s.slot].id}
        ac5.write32(sp,frame.weapon)
        if s.lastLaunch~=frame.weapon then
            s.lastLaunch=frame.weapon
            ac5.log(("[RR] SP%d launch id=%d"):format(s.slot,w(sp)))
        end
    end
end))
assert(ac5.hook_after(controlAddress,function()
    if s and inControl==s.p then
        local special=r(s.p+0x1b26)==1
        if special~=s.special then
            s.special=special
        end
        local ammo=r(s.p+0x1b28)
        local slot=s.slots[s.slot]
        if ammo~=slot.ammo then s.stock=nil end
        slot.ammo=ammo
    end
    inControl=nil
    salvo.finish(s)
end))
assert(ac5.hook_before(controlAddress,control))
if full then
    require("lib.hud")(function() return s and s.slots[2] and s end)
end
ac5.on_input(function(pads)
    fields=fields+1
    if not s or not pads[1] then return end
    if fields-s.seen>3 then
        s.press=gesture(hold,full)
        s.pending=false
        return
    end
    local pad,mask=pads[1],ac5.BTN.select
    if not s.slots[2] then
        if s.slots[1].ammo==0 and not s.special then pad.buttons=pad.buttons & ~mask end
        return
    end
    local action=s.press(pad.buttons&mask~=0,s.special,s.slot,s.slots[3-s.slot].ammo)
    if action=="swap" then s.pending=true end
    if action~="tap" then pad.buttons=pad.buttons & ~mask
    else pad.buttons=pad.buttons | mask end
end)
ac5.log("[RR] dual special weapons ready")

local wingOK,wingError=pcall(function()
    require("lib.wingmen.panel")
    require("lib.wingmen.autonomy")
    require("lib.wingmen.missiles")
end)
ac5.log(wingOK and "[RR-WING] ready" or "[RR-WING] error "..tostring(wingError))
