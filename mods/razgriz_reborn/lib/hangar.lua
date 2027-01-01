local M=require("lib.loadout")
local stats=require("lib.stats")
local hudCounts=require("lib.hud_counts")
local fields={"DAMAGE","RANGE","TURN RATE","TRACKING","RELOAD"}
local step=50
local previewX,previewY,previewWidth,previewHeight=211,149,90,52
local reg,set,r,w=ac5.reg,ac5.set_reg,ac5.read8,ac5.read32
local put,bytes=ac5.write32,ac5.read_bytes
local function valid(p) return p>=0x100000 and p<0x1ff0000 and p%4==0 end
for a,v in pairs({
    [0x294f80]=0x0c0aeb0e,[0x2bac38]=0x27bdffe0,[0x2bac70]=0x9042d318,
    [0x292a34]=0x0c0a55c8,[0x2958f8]=0x0c0b1d28,[0x294974]=0x0c0af278,
    [0x2948ec]=0x0c0b150e,[0x2c58f8]=0x0c0b13aa,[0x2c4fdc]=0x0c0b1de8,
    [0x2c49dc]=0x0c0b1b70,[0x2bca00]=0x27bdff70,
    [0x2c77a0]=0x27bdff70,[0x2c792c]=0x8fa500b0,[0x2c793c]=0x00052902,
    [0x2c6dc0]=0x27bdff50
}) do
    if w(a)~=v then ac5.log("[RR] incompatible hangar") return end
end
if w(0x2bc2f0)~=0xa04532da then return end

local scene,plane,menu,failed,preview,positioned,side
local sound
local stick=require("lib.stick")()
local saved,flight=M.saved,nil
function M.departure(original)
    if failed or not flight then return end
    local combat=({[0]=1,[1]=2,[18]=20})[flight.original] or flight.original
    if combat==original then return M.flight(flight) end
end
local blaze=false
local B=ac5.BTN
local sp1,sp2=B.l2,B.r2
local previous,release=0,false
local function describe(s)
    local function line(i)
        return s[i] and ("%s %02d"):format(s.names[s[i]],M.count(s,i)) or "---- --"
    end
    return line(1).." / "..line(2)
end
ac5.on_scene(function(c,machine,major,minor)
    if machine~=1 then return end
    if major==24 and minor==13 then
        flight=nil
        local gp=reg(c,28)
        local root=valid(gp) and w(gp-0x4fc4)
        if root and valid(root) then
            local id=r(root+0x32da)
            local data=0x40efe8+36*id
            if id<=58 and r(data+27)<=18 then
                flight=M.open(id,r(data+27),saved[id])
                if flight then ac5.log("[RR] departure "..id.." "..describe(flight)) end
            end
        end
    elseif major==16 or major==32 or major==24 and minor==0 then flight=nil end
    sound=nil
    scene=major==24 and minor==7
    blaze=false
    plane,menu,side,release=nil,nil,nil,false
end)

local function descriptor(fn,match,edit)
    local borrowed
    assert(ac5.hook_after(fn,function(c)
        if borrowed and reg(c,29)==borrowed then
            set(c,29,borrowed+64)
            borrowed=nil
        end
    end))
    assert(ac5.hook_before(fn,function(c)
        local src=reg(c,6)
        if not scene or not side or borrowed or not match(src) then return end
        local sp=reg(c,29)
        if sp<0x110000 or sp>=0x2000000 or sp%16~=0 then return end
        local p=sp-64
        ac5.write_bytes(p,bytes(src,52))
        edit(p)
        borrowed=p
        set(c,29,p)
        set(c,6,p)
    end))
end
descriptor(0x2bc9e0,function(p)
    return p==0x3f3328+16*52 or p==0x3f3328+17*52
end,function(p)
    put(p+48,0)
end)
descriptor(0x2c5438,function(p) return p==0x3f31d8 end,function(p)
    put(p+4,286) put(p+8,116+53*65536)
end)

local function icon(s,i)
    local entry=0x40fa40+s.ids[i]*8
    local name=w(entry)
    assert(valid(name) and bytes(name,#s.names[i]+1)==s.names[i].."\0" and r(entry+4)<=17,"icon")
    return r(entry+4)
end
assert(ac5.hook_before(0x2c4ea8,function(c)
    if scene and side and not preview then
        local i=side[1] or side[2]
        if i then set(c,6,icon(side,i)) end
    end
end))
local panel,highlight,content,mark=0xfffff80,0xfffffb0,0xfffffc0,0xfffffe0
local overlay,borrowedZ
local function restoreZ()
    if borrowedZ then
        put(borrowedZ.addr,borrowedZ.original)
        borrowedZ=nil
    end
end
assert(ac5.hook_after(0x2c77a0,restoreZ))
assert(ac5.hook_before(0x2c77a0,function(c)
    if not scene or not side then return end
    local sp=reg(c,29)
    if sp<0x110000 or sp>0x1ffff80 or sp%16~=0 then return end
    if overlay then
        borrowedZ={addr=sp+32,original=w(sp+32)}
        put(sp+32,content)
    end
    if w(sp)~=44 or w(sp+8)~=159
        or w(sp+16)~=272 or w(sp+24)~=338 then return end
    if preview and sp==preview-0xa0 then
        put(sp,previewX) put(sp+8,previewX+previewWidth-1)
        put(sp+16,previewY) put(sp+24,previewY+previewHeight-1)
        positioned=true
    elseif not preview then
        put(sp+16,286)
        if not side[1] and not side[2] then put(sp+64,0) end
    end
end))

local unitsVerified=w(0x135f14)==0x8f83b03c and w(0x135f24)==0x90620000
    and w(0x135f28)==0x30420002 and w(0x135f2c)==0x14400003
    and w(0x135f34)==0xc78083fc and w(0x44066c)==0x4051f8a0
local feetPerMeter=unitsVerified and ac5.read_float(0x44066c)
if not unitsVerified then ac5.log("[RR] unit check failed, range hidden") end
local function rangeText(root,meters)
    if not unitsVerified then return "--" end
    if r(root)&2~=0 then return meters.."m" end
    return math.floor(meters*feetPerMeter).."ft"
end

local function draw(c,windows,font,sp,menu,side,root)
    local tail=reg(c,5)
    local function emit(fn,obj,...)
        local nextp=ac5.call_guest(c,fn,obj,tail,...)
        assert(nextp>=tail and nextp<0x2000000 and nextp%16==0,"packet")
        tail=nextp
    end
    local function rect(x,y,width,height,red,green,blue,alpha,z)
        emit(0x2c7040,windows,1)
        put(sp,green) put(sp+8,blue) put(sp+16,alpha)
        emit(0x2c6dc0,windows,x,y,width,height,z,red)
    end
    local function edge(x,y,width,height)
        rect(x,y,width,height,108,185,157,128,mark)
    end
    local function frame(x,y,width,height)
        edge(x,y,width,1)
        edge(x,y+height-1,width,1)
        edge(x,y+1,1,height-2)
        edge(x+width-1,y+1,1,height-2)
    end
    local function label(x,y,str)
        local p=sp+32
        ac5.write_bytes(p,bytes(0x3f2a98,52))
        put(p,x) put(p+4,y) put(p+16,sp+96)
        ac5.write_bytes(sp+96,str.."\0")
        emit(0x2bca00,font,64,p,0)
    end
    for row=1,2 do
        local y=254+(row-1)*14
        label(44,y,side[row] and side.names[side[row]] or "----")
        label(138,y,side[row] and ("%02d"):format(M.count(side,row)) or "--")
    end
    if not menu then
        label(191,277,"L2 SP1")
        label(370,277,"R2 SP2")
        set(c,5,tail)
        return
    end
    overlay=true
    rect(184,117,254,156,5,21,26,117,panel)
    frame(184,117,254,156)
    local row=menu.row
    local focus=menu[row]
    label(194,126,"[SP"..row.."]")
    label(362,126,focus and menu.names[focus] or "NONE")
    label(412,126,("%02d"):format(M.count(menu,row)))
    if focus then
        positioned=false
        preview=sp
        emit(0x2c4ea8,windows,icon(menu,focus))
        preview=nil
        assert(positioned,"preview")
    else label(previewX+23,172,"EMPTY") end
    frame(previewX,previewY,previewWidth,previewHeight)
    if focus then
        local count=hudCounts[menu.combat[focus]] or 0
        local center=previewX+previewWidth//2
        for i=1,count do
            local x=center+(2*i-count-1)*6
            edge(x,204,1,2)
            edge(x-1,206,3,8)
            edge(x-2,209,5,1)
            edge(x-2,213,5,2)
        end
    end
    local values=focus and stats[menu.names[focus]]
    for i,key in ipairs(fields) do
        local y=144+(i-1)*14
        local value=values and tostring(values[i]) or "--"
        if values and i==2 then value=rangeText(root,values[i]) end
        label(310,y,key)
        label(429-9*#value,y,value)
    end
    local n=#menu.ids
    label(previewX-14,225,"<")
    label(previewX+n*step+7,225,">")
    for i=1,n do
        local x=295+(2*i-n-1)*step//2
        if focus==i then
            rect(previewX+(i-1)*step+1,221,step-1,18,28,100,88,128,highlight)
        end
        label(x,225,menu.names[i])
        if menu[3-row]==i then rect(x-2,230,37,2,121,167,143,128,mark) end
    end
    local left=previewX
    frame(left,220,n*step+1,20)
    for i=1,n-1 do edge(left+i*step,221,1,18) end
    if focus then
        local x=left+(focus-1)*step
        rect(x,220,step+1,1,146,255,210,128,mark)
        rect(x,239,step+1,1,146,255,210,128,mark)
        rect(x,221,1,18,146,255,210,128,mark)
        rect(x+step,221,1,18,146,255,210,128,mark)
    end
    local function stroke(x,y,dx,dy,a,b,d)
        rect(x,y,dx,dy,a,b,d,128,mark)
    end
    for j=0,6 do
        stroke(194+j,251+j,1,2,85,164,255)
        if j~=3 then stroke(200-j,251+j,1,2,85,164,255) end
    end
    for _,x in ipairs({278,284}) do stroke(x,251,1,8,255,102,185) end
    for _,y in ipairs({251,258}) do stroke(279,y,5,1,255,102,185) end
    for j=0,3 do
        stroke(362-j,251+j*2,1,2,92,255,120)
        if j>0 then stroke(362+j,251+j*2,1,2,92,255,120) end
    end
    stroke(359,259,7,1,92,255,120)
    label(205,250,"CONFIRM")
    label(289,250,"REMOVE")
    label(370,250,"CANCEL")
    set(c,5,tail)
end

local reported
local function reset()
    menu,plane,side=nil,nil,nil
end
local function playerTurn(c)
    local gp=reg(c,28)
    if not valid(gp) then return false end
    local root,hangar=w(gp-0x4fc4),w(gp-0x260c)
    if not valid(root) or not valid(hangar) then return false end
    local ui=w(root+0x4c60)
    if not valid(ui) then return false end
    local mode,index=r(hangar+0x22a),r(ui+0x208)
    if index>3 or mode==0xff then return false end
    if mode<2 then return index==0 end
    return ac5.call_guest(c,0x2bac38,ui,mode,index)==0
end
local function refreshPilot(c)
    if failed or not scene then return end
    local active=playerTurn(c)
    if active~=blaze then
        reset()
        release=false
        blaze=active
        ac5.log(active and "[RR] hangar Blaze" or "[RR] hangar other pilot")
    end
end
assert(ac5.hook_before(0x292980,refreshPilot))
assert(ac5.hook_after(0x294b00,refreshPilot))
assert(ac5.hook_before(0x2c74a0,function(c)
    if failed or not scene or not blaze then return end
    local gp,sp,windows=reg(c,28),reg(c,29),reg(c,4)
    if not valid(gp) or not valid(windows) or sp<0x110000 or sp>=0x2000000
        or sp%16~=0 or not valid(reg(c,5)) then return reset() end
    local root=w(gp-0x4fc4)
    if not valid(root) then return reset() end
    local ui=w(root+0x4c60)
    if not valid(ui) or w(ui+0x44)~=windows or not valid(w(ui+0x48))
        or w(ui+0x200)==0 or r(ui+0x208)>3 then return reset() end
    if sound then
        if w(sound)==0x8f84b03c then ac5.call_guest(c,sound) end
        sound=nil
    end
    local id=r(root+0x68b+r(ui+0x208))
    if id>58 or not M.available(id) then return reset() end
    if plane~=id then
        menu=nil
        plane=id
        local data=0x40efe8+36*id
        if r(data+27)>18 then return reset() end
        side=M.open(id,r(data+27),saved[id])
        ac5.log("[RR] hangar aircraft "..id)
    end
    set(c,29,sp-160)
    local ok,err=pcall(draw,c,windows,w(ui+0x48),sp-160,menu,side,root)
    overlay=false
    restoreZ()
    set(c,29,sp)
    preview=nil
    if not ok then
        failed=true
        reset()
        menu=nil
        release=true
        ac5.log("[RR] hangar disabled "..tostring(err))
    elseif not reported then
        ac5.log("[RR] hangar drawn")
        reported=true
    end
end))

ac5.on_input(function(pads)
    local pad=pads[1]
    if not pad then return end
    local b=pad.buttons | stick(pad)
    local edge=b & ~previous
    previous=b
    if not blaze then return end
    if release then
        release=pad.buttons~=0
    elseif failed or not scene or not side then return
    elseif not menu then
        pad.l2,pad.r2=0,0
        pad.buttons=pad.buttons & ~(sp1|sp2)
        if edge&(sp1|sp2)==0 then return end
        local data=0x40efe8+36*plane
        menu=M.open(plane,r(data+27),side)
        menu.row=edge&sp1~=0 and 1 or 2
        if not menu[menu.row] then M.step(menu,1) end
        sound=0x2b96b8
        ac5.log("[RR] edit SP"..menu.row)
    elseif edge & (menu.row==1 and sp1 or sp2)~=0 then
        menu=nil
        release=true
        sound=0x2b96e0
    elseif edge&(B.triangle|B.cross|B.square)~=0 then
        sound=edge&B.triangle==0 and 0x2b96b8 or 0x2b96e0
        if edge&B.triangle==0 then
            if edge&B.square~=0 then menu[menu.row]=nil end
            side=menu
            saved[plane]={side[1],side[2]}
            ac5.log("[RR] equipped "..describe(side))
        end
        menu=nil
        release=true
    elseif edge&B.left~=0 then M.step(menu,-1) sound=0x2b9730
    elseif edge&B.right~=0 then M.step(menu,1) sound=0x2b9730
    end
    pad.buttons,pad.r2,pad.l2=0,0,0
    pad.lx,pad.ly,pad.rx,pad.ry=127,127,127,127
end)
ac5.log("[RR] hangar ready")
return function(id,label)
    if failed or not flight then return end
    local original=flight.original
    local name=bytes(w(0x40fa40+original*8),8):match("^([A-Z0-9]+)%z")
    if name~=label and original~=id then
        ac5.log("[RR] aircraft mismatch "..name.." / "..label)
        flight=nil
        return
    end
    return M.flight(flight)
end
