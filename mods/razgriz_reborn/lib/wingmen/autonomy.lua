local r,h,w=ac5.read8,ac5.read16,ac5.read32
local put,put16=ac5.write8,ac5.write16
local order,special=0x174f60,0x173a18
for addr,expected in pairs({
    [order]=0x27bdf9f0,[special]=0x27bdfdc0,[0x178118]=0x0c05ce86,
    [0x173b38]=0x9062003e,[0x173b3c]=0x148204f8,[0x173b54]=0x90750011,
    [0x173bc4]=0x2e220013,[0x173bc8]=0x104004c3,[0x1740a8]=0x30420002,
    [0x174f00]=0xa062003e,[0x174f10]=0xa043003d,[0x174f18]=0xa4800036
}) do
    assert(w(addr)==expected,"incompatible wingman code")
end
local delay={}
for i=1,3 do

    local skill=tonumber(ac5.config("wingman_skill_"..i) or "0")
    assert(skill and skill>=0 and skill<=100,"invalid wingman skill")
    local aggression=65+math.min(skill,75)*0.4+math.max(skill-75,0)*0.2
    delay[i]=math.ceil(60*(5.5-4.5*(aggression-65)/35))
end
local function valid(p,size,min)
    return p>=(min or 0x480000) and p%4==0 and p+size<=0x2000000
end
local active,group,inside,pending
local orders,tls,trial
local stride=0x410
local function beginOrder(c)
    inside=false
    if not active then return end
    local ctrl=ac5.reg(c,4)
    if not valid(ctrl,0x118) or r(ctrl+0x117)~=60 then group=nil return end
    local base,count,cmd=w(ctrl+0xe4),w(ctrl+0xe8),w(ctrl+0x104)
    if count<2 or count>4 or not valid(base,count*stride) or not valid(cmd,0x41)
        or r(cmd+0x3c)>2 or r(cmd+0x3d)&1==0 or r(cmd+0x3e)<1
        or r(cmd+0x3e)>=count then group=nil return end
    if not group or group.ctrl~=ctrl or group.base~=base or group.cmd~=cmd
        or group.count~=count or group.mode~=r(cmd+0x3c) then
        group={ctrl=ctrl,base=base,count=count,cmd=cmd,mode=r(cmd+0x3c),tick=0}
    end
    group.tick=group.tick+1
    inside=true
end

local function restore()
    local p=pending
    if not p then return end
    local cmd=p.cmd
    put(cmd+0x3e,p.cursor)
    put16(cmd+0x36,p.timer)
    put(cmd+0x3d,(r(cmd+0x3d)&0xfd)|p.bit)
    pending=nil
end
local function enter(c)
    local g=group
    if not inside or pending or ac5.reg(c,4)~=g.ctrl then return end
    local unit=ac5.reg(c,5)
    local offset=unit-g.base
    local i=offset//stride
    if i<1 or i>=g.count or offset%stride~=0 or h(unit+0x1ca)~=i*256 then return end
    local obj=w(unit+0x174)
    if not valid(obj,0x2a) or r(obj+0x29)==0 then return end
    local slot=w(obj+0x1c)
    if not valid(slot,4,0x100000) then return end
    local cfg=w(slot)
    if not valid(cfg,0x12,0x100000) then return end
    local id=r(cfg+0x11)
    if id==20 and tls and orders then
        local x=g[i]
        if not x or x.obj~=obj or x.id~=id then
            x={obj=obj,id=id,ready=g.tick+delay[i]}
            g[i]=x
            ac5.log(("[RR-TLS] armed unit=%d"):format(i))
        end
        if g.tick>=x.ready then
            x.ready=g.tick+3
            trial={unit=unit,i=i,obj=obj,cfg=cfg,slot=slot,ammo=r(obj+0x29),target=ac5.reg(c,6)}
        end
        return
    end
    if id<1 or id>18 then return end
    local cmd=g.cmd
    local flags,cursor,timer=r(cmd+0x3d),r(cmd+0x3e),h(cmd+0x36)
    if flags&1==0 or cursor<1 or cursor>=g.count or timer>600 then return end
    local u=g[i]
    if not u or u.obj~=obj or u.id~=id then
        u={obj=obj,id=id,bit=0,timer=0,ready=g.tick+delay[i]}
        g[i]=u
        ac5.log(("[RR-AI] independent unit=%d weapon=%d delay=%d"):format(i,id,delay[i]))
    end


    local eligible=g.tick>=u.ready and (not orders or orders.allowed(g.ctrl,unit,ac5.reg(c,6)))
    if eligible and not u.logged then
        u.logged=true
        ac5.log(("[RR-AI] eligible unit=%d weapon=%d tick=%d"):format(i,id,g.tick))
    end
    if not eligible and cursor~=i then return end
    pending={cmd=cmd,cursor=cursor,timer=timer,bit=flags&2,u=u,i=i,
             ammo=r(obj+0x29),eligible=eligible}
    put(cmd+0x3e,eligible and i or 0)
    if eligible then
        put16(cmd+0x36,u.timer)
        put(cmd+0x3d,(flags&0xfd)|u.bit)
    end
end
local function leave(c)
    if trial then
        local p=trial
        trial=nil
        if inside then tls(c,group,p,orders) end
        return
    end
    local p=pending
    if not p then return end
    local timer,bit=h(p.cmd+0x36),r(p.cmd+0x3d)&2
    restore()
    if not p.eligible then return end
    local u=p.u
    u.timer,u.bit=timer,bit
    local ammo=r(u.obj+0x29)
    if ammo<p.ammo then
        u.ready=group.tick+delay[p.i]
        ac5.log(("[RR-AI] fired unit=%d weapon=%d ammo=%d->%d tick=%d"):format(
            p.i,u.id,p.ammo,ammo,group.tick))
    end
end
ac5.on_scene(function(_,machine,major,minor)
    if machine~=1 then return end
    trial=nil
    restore()
    active,inside,group=major==1 and minor==18,false,nil
end)

assert(ac5.hook_after(special,leave,20))
assert(ac5.hook_after(order,function() trial=nil restore() inside=false end,20))
assert(ac5.hook_before(order,beginOrder,20))
assert(ac5.hook_before(special,enter,-10))
ac5.log("[RR-AI] autonomy ready")
if ac5.config("wingman_orders")=="1" then
    local ok,module=pcall(require,"lib.wingmen.orders")
    assert(ok,module) orders=module
end

if orders and ac5.config("wingman_tls")=="1" then
    tls=require("lib.wingmen.tls")
end
