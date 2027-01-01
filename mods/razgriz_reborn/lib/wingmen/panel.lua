local reg,w=ac5.reg,ac5.read32
local hud,text,box=0x13e300,0x1d4a08,0x1d63b8
for a,v in pairs({
    [0x1d63b8]=0x27bdff00,[0x13e494]=0x0c0758ee,[0x13e484]=0x27a90010,
    [0x13438c]=0x0c04f6f6,[0x13dbd8]=0x27bdff60,[0x13dc1c]=0x240201b3,
    [0x13ddd4]=0x24070173,[0x13439c]=0x0c04f78e,[0x13de38]=0x27bdfe90,
    [0x13de94]=0x9284011e,[0x13dec0]=0x9286011f,[0x13df88]=0x24080176,
    [0x13e300]=0x27bdff80,[0x134120]=0x0c04f8c0,[0x13e394]=0x0c075282,
    [0x13e398]=0xafa30000,[0x13e384]=0x24080126,[0x13e4e4]=0x8ea60454,
    [0x13e360]=0x26120186,[0x13e380]=0x26070192,[0x13e480]=0x0240282d,
    [0x13e500]=0x24050003,[0x13e548]=0x0c075822,[0x1d6098]=0x24420150,
    [0x443638]=0xa5a5a5a5,[0x13e66c]=0x24060004,[0x13e670]=0x0c075282,[0x1d3fc0]=0x32020004,
    [0x1d4a08]=0x27bdff20,[0x13e6f0]=0x03e00008
}) do assert(w(a)==v,("squad panel %x"):format(a)) end
local status=require("lib.wingmen.status")
local active,open,held,consumed,failed=false,false,0,false,false
local field,last,seen=0,-10,nil
local painted
local frame,busy,reported=nil,false,false
local down=ac5.BTN.down
local function scene(_,machine,major,minor)
    if machine~=1 then return end
    active,open,held,consumed=major==1 and minor==18,false,0,false
    last,seen,frame,reported=-10,nil,nil,false
    painted=nil
    status.reset(active)
end
local function input(pads)
    if not active or not pads[1] then return end
    field=field+1
    local pad=pads[1]
    local pressed=pad.buttons&down~=0
    local g=status.current()
    if g and seen~=g.tick then seen,last=g.tick,field end
    if consumed then
        pad.buttons=pad.buttons&~down
        if not pressed then consumed=false held=0 end
        return
    end
    if failed or not g or not g.mode or #g.rows==0 or field-last>3 then
        held=0
        if not g or #g.rows==0 then open=false end
        return
    end
    if pressed then
        pad.buttons=pad.buttons&~down
        held=held+1
        if open or held>=30 then
            open=not open
            consumed=true
            ac5.log("[RR-SQUAD] panel="..tostring(open))
        end
    elseif held>0 then

        pad.buttons=pad.buttons|down
        held=0
    end
end
local function begin(c)
    frame,painted=nil,nil
    if not open or failed or field-last>3 then return end
    local g=status.current()
    local p,tail=reg(c,4),reg(c,5)
    if not g or not g.mode or #g.rows==0 or p<0x480000 or p+0x900>0x2000000
        or p%4~=0 or w(p+0x454)~=g.base or w(p-0x1230+0x1adc)~=g.cmd
        or tail<0x100000 or tail%16~=0 or tail+0x8000>0x2000000 then return end
    frame={hud=p,tail=tail,group=g}
end
local function paint(c,sp,font,x)
    local g=frame.group
    local tail=frame.tail
    local function append(nextTail)
        assert(nextTail>tail and nextTail%16==0 and nextTail-tail<=0x1000
            and nextTail-frame.tail<=0x5000,"invalid squad packet")
        tail=nextTail
    end
    local function label(dx,y,s,numeric)
        ac5.write_bytes(sp+32,s.."\0")
        local nextTail=ac5.call_guest(c,text,numeric and font+12 or font,tail,numeric and 4 or 0,x+dx,y)
        if nextTail==tail and s==">" then

            for k=-2,2 do label(dx-math.abs(k)*2,y+4+2*k,"\xA5",true) end
            return
        end
        append(nextTail)
    end
    ac5.write32(sp,sp+32)
    for j,row in ipairs(g.rows) do

        local y=296+41*(j-1)

        append(ac5.call_guest(c,box,tail,x-12,y-3,x+16,y+12,sp+16))
        label(-9,y,row.tag)
        label(20,y,row.weapon)

        label(52,y-1,row.ammoField,true)
        label(-9,y+16,g.mode)
        label(20,y+16,"KILL")
        label(52,y+15,row.kills,true)
    end
    return tail
end
local function firstLabel(c)
    if not frame or busy or frame.result or reg(c,21)~=frame.hud or reg(c,5)~=frame.tail then return end
    local sp,x,font=reg(c,29),reg(c,7),reg(c,4)
    if sp<0x100000 or sp+128>0x2000000 or sp%16~=0 or reg(c,11)~=sp+16
        or w(sp)~=0x443620 or reg(c,8)~=294 or (x~=402 and x~=412)
        or font<0x100000 or font+16>0x2000000 or font~=w(frame.hud+0x430)+0x150
        or w(font+12)<0x100000 or w(font+12)>=0x2000000 then return end


    local old,saved=w(sp),ac5.read_bytes(sp+32,16)
    busy=true
    local ok,tail=pcall(paint,c,sp,font,x)
    ac5.write32(sp,old)
    ac5.write_bytes(sp+32,saved)
    busy=false
    if not ok then
        failed,open=true,false
        ac5.log("[RR-SQUAD] panel stopped "..tostring(tail))
        return
    end
    frame.result=tail
    ac5.set_reg(c,5,tail)
end
local function finish(c)
    local f=frame
    frame=nil
    if not f or not f.result or ac5.entry_arg(c,0)~=f.hud or ac5.entry_arg(c,1)~=f.tail then return end

    if ac5.return_value(c)>=f.result then
        painted=f.hud
        ac5.set_return(c,f.result)
        if reported~=#f.group.rows then
            reported=#f.group.rows
            ac5.log(("[RR-SQUAD] drawn rows=%d bytes=%d"):format(#f.group.rows,f.result-f.tail))
        end
    end
end
local function skipIcon(c)
    if not painted or not open or ac5.entry_arg(c,0)~=painted then return end
    local start,tail=ac5.entry_arg(c,1),ac5.return_value(c)
    if start>=0x100000 and start%16==0 and tail>=start and tail<0x2000000
        and tail-start<=0x8000 then ac5.set_return(c,start) end
end


local function installMarkers()
    for a,v in pairs({
        [0x13423c]=0x0c050434,[0x1410d0]=0x27bdfeb0,[0x1410e4]=0x24160001,
        [0x14118c]=0x904501cc,[0x141198]=0x904601cd,[0x1411e8]=0x261101f0,
        [0x141210]=0x0c0c8394,[0x141218]=0x54400083,[0x320e50]=0x27bdff60
    }) do assert(w(a)==v) end
    local pending,hook,reported=nil,nil,0
    local function selfTarget(g,i)
        local u=g.base+0x410*i
        return ac5.read16(u+0x1cc)==i*256 and ac5.read16(u+0x1ca)==i*256
            and w(u+0x198)&2~=0 and u
    end
    local function projected(c)
        if not pending or ac5.return_value(c)~=0 then return end
        local g,i=pending,reg(c,22)
        if reg(c,18)~=g.root or i<1 or i>=g.count
            or ac5.entry_arg(c,1)~=reg(c,29)+0x80 then return end
        local u=selfTarget(g,i)
        if not u or reg(c,17)~=u+0x1f0 then return end
        ac5.set_return(c,1)
        if reported&(1<<i)==0 then
            reported=reported|(1<<i)
            ac5.log("[RR-SQUAD] skipped self marker unit="..i)
        end
    end
    assert(ac5.hook_after(0x1410d0,function() pending=nil end,200))
    assert(ac5.hook_before(0x1410d0,function(c)
        pending=nil
        local g=status.current()
        if not g or reg(c,7)~=g.cmd or w(g.cmd)~=g.root or w(g.root+0xe4)~=g.base
            or w(g.root+0xe8)~=g.count then return end
        for i=1,g.count-1 do
            if selfTarget(g,i) then

                if hook==nil then
                    hook=ac5.hook_after(0x320e50,projected,200)
                    ac5.log("[RR-SQUAD] self target unit="..i.." filter="..tostring(not not hook))
                end
                if hook then pending=g end
                return
            end
        end
    end,200))
    ac5.on_scene(function(_,machine)
        if machine~=1 then return end
        pending,reported=nil,0
        if hook and ac5.unhook(hook) then hook=nil end
    end)
end
status.install()
if not pcall(installMarkers) then ac5.log("[RR-SQUAD] marker filter unavailable") end
assert(ac5.hook_after(0x13dbd8,skipIcon,200))
assert(ac5.hook_after(0x13de38,function(c) skipIcon(c) painted=nil end,200))
assert(ac5.hook_after(hud,finish,200))
assert(ac5.hook_before(text,firstLabel,200))
assert(ac5.hook_before(hud,begin,200))
ac5.on_scene(scene)
assert(ac5.on_input(input))
ac5.log("[RR-SQUAD] ready")
