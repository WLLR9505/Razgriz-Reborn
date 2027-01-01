local r,w,put=ac5.read8,ac5.read32,ac5.write8
local h,put16=ac5.read16,ac5.write16
local check,gun=0x19d840,0x19da98
local pairsEnabled=ac5.config("wingman_pairs")=="1"
local order,attack,launch=0x174f60,0x18d238,0x19f588
for a,v in pairs({
    [order]=0x27bdf9f0,[attack]=0x27bdfe60,[launch]=0x27bdfed0,
    [0x178180]=0xa122003f,[0x18d070]=0x0c06348e,[0x18d480]=0x9043003f,
    [0x18d510]=0x0c067d62,[0x18d5bc]=0x9202041e,[0x18d5c0]=0xa062003f
}) do assert(w(a)==v,"incompatible MSSL code") end
local function valid(p,n)
    return p>=0x480000 and p%4==0 and p+n<=0x2000000
end
local active,g,current
local gap,window,reload=21,60,240
if pairsEnabled then
    for a,v in pairs({
        [check]=0x94830004,[gun]=0x27bdfe20,[0x18d488]=0x0c067610,
        [0x18d358]=0x26110290,[0x19d504]=0xa6430004,[0x18d554]=0xae0203d8,
        [0x18d68c]=0x90430040,[0x18d714]=0x0c0676a6,[0x165a90]=0xafc20198,
        [0x175f98]=0x01063024,[0x176794]=0x01063024,[0x176ff4]=0x01463024
    }) do assert(w(a)==v,"incompatible salvo code") end
end
local function sameTarget(u,s)
    return h(u+0x1cc)==s.target and w(u+0x174)==s.obj and w(u+0x198)&0x4002==2
end
local function maintain()
    for i,s in pairs(g.shots) do
        local u=g.base+i*0x410
        if not sameTarget(u,s) or r(g.cmd+0x3c)~=s.mode or r(g.cmd+0x3d)&12~=0 then
            s.pair,s.keep=false,false
        end


        if s.keep and g.tick==s.tick+1 and h(u+0x1ca)==i*256 and w(u+0x150)==g.cmd then
            local flag=r(u+0x19a)
            if flag&0x80~=0 then
                put(u+0x19a,flag&0x7f)
                ac5.log(("[RR-AI] keep unit=%d target=%04x"):format(i,s.target))
            end
        end
        s.keep=false
    end
end
local function bind(c)
    if not active then return end
    local ctrl=ac5.reg(c,4)
    if not valid(ctrl,0x118) or r(ctrl+0x117)~=60 then g=nil return end
    local base,count,cmd=w(ctrl+0xe4),w(ctrl+0xe8),w(ctrl+0x104)
    if count<2 or count>4 or not valid(base,count*0x410) or not valid(cmd,0x41)
        or r(cmd+0x3c)>2 then g=nil return end
    if not g or g.ctrl~=ctrl or g.base~=base or g.cmd~=cmd or g.count~=count then
        g={ctrl=ctrl,cmd=cmd,base=base,count=count,tick=0,ready={},shots={},guns={}}
    end
    g.tick=g.tick+1
    if pairsEnabled then maintain() end
end
local function prepare(p,a,u,obj)
    local cursor=r(p.cmd+0x40)
    if p.scale~=60 or cursor<1 or cursor>=g.count or w(u+0x198)&0x4002~=2
        or w(a+0x3d8)&0x4002~=2 or r(p.cmd+0x3d)&12~=0 then return end
    local id=h(a+0x40c)
    if id~=h(u+0x1cc) or id&255==0 or id&255>=r(p.cmd+0x20) or id>>8==255 then return end
    p.a,p.target,p.obj,p.cursor=a,id,obj,cursor
    local s=g.shots[p.i]
    if s and s.obj==obj then
        local elapsed=p.tick-s.tick
        if s.pair and s.target==id and s.mode==r(p.cmd+0x3c) and elapsed>=gap and elapsed<=window then
            p.second=true
        elseif elapsed<reload then
            p.block=true
        end
        p.shot=s
    end

    if cursor~=p.i then put(p.cmd+0x40,p.i) end
end
local function restoreTimer(p)
    if p.saved then
        put16(p.a+0x294,p.saved)
        p.saved=nil
    end
end
local function checkReady(c)
    local p=current
    if not p or not p.a or ac5.reg(c,4)~=p.a+0x290 or not p.shot then return end
    local value=h(p.a+0x294)
    if not p.shot.measured then
        p.shot.measured=true
        ac5.log(("[RR-AI] reload unit=%d native=%d elapsed=%d"):format(p.i,value,p.tick-p.shot.tick))
    end

    local desired=p.block and 1 or 0
    if value~=desired and value<=3600 then
        p.saved=value
        put16(p.a+0x294,desired)
    end
end
local function enter(c)
    if not g or current then return end

    local a=ac5.reg(c,4)
    if not valid(a,0x422) or r(a+0x40a)~=0 then return end
    local i=r(a+0x40b)
    if i<1 or i>=g.count then return end
    local u=g.base+i*0x410
    local obj=w(a+0x3b4)
    if r(u+0x1ca)~=0 or r(u+0x1cb)~=i or w(a+0x390)~=g.cmd
        or w(u+0x150)~=g.cmd or not valid(obj,0x2a) or w(u+0x174)~=obj then return end
    local wait=r(g.cmd+0x3f)
    if not g[i] then
        g[i]=true
        ac5.log(("[RR-AI] MSSL unit=%d scale=%d shared=%d"):format(i,r(a+0x41e),wait))
    end
    current={i=i,cmd=g.cmd,wait=wait,tick=g.tick,scale=r(a+0x41e)}
    if pairsEnabled and tonumber(ac5.config("wingman_skill_"..i))==100 then
        prepare(current,a,u,obj)
    end
    if g.owner and g.tick<g.untilTick and wait>0 and wait<=60
        and current.scale==60 and (current.second or (g.owner~=i and (g.ready[i] or 0)<=g.tick))
        and tonumber(ac5.config("wingman_skill_"..i))==100 then
        current.override=true
        put(g.cmd+0x3f,0)
    end
end
local function finish()
    local p=current
    if not p then return end
    current=nil
    local wait=r(p.cmd+0x3f)
    if p.a then
        restoreTimer(p)
        if p.cursor~=p.i then put(p.cmd+0x40,p.cursor) end
    end

    if p.override and wait==0 then put(p.cmd+0x3f,p.wait) end
    if not p.result then return end
    if p.result&0x80000000==0 and p.scale==60 and wait==60 then
        g.owner,g.untilTick=p.i,p.tick+60
        g.ready[p.i]=g.untilTick
        if p.a and h(p.a+0x40c)==p.target then
            g.shots[p.i]={obj=p.obj,target=p.target,mode=r(p.cmd+0x3c),tick=p.tick,
                pair=not p.second,keep=true}
            ac5.log(("[RR-AI] salvo unit=%d target=%04x shot=%d tick=%d"):format(
                p.i,p.target,p.second and 2 or 1,p.tick))
        end
    end
    ac5.log(("[RR-AI] MSSL unit=%d tick=%d result=%08x shared=%d->%d independent=%s"):format(
        p.i,p.tick,p.result,p.wait,wait,tostring(p.override==true)))
end
ac5.on_scene(function(_,machine,major,minor)
    if machine==1 then
        finish()
        active,g=major==1 and minor==18,nil
    end
end)
if pairsEnabled then
    assert(ac5.hook_after(check,function()
        if current then restoreTimer(current) end
    end))
    assert(ac5.hook_before(check,checkReady))
    assert(ac5.hook_before(gun,function(c)
        local p=current
        if not p or not p.a or ac5.reg(c,7)~=0 or ac5.reg(c,8)~=p.i then return end
        local n=(g.guns[p.i] or 0)+1
        g.guns[p.i]=n
        if n==1 or n%30==0 then
            ac5.log(("[RR-AI] gun unit=%d requests=%d cursor=%d"):format(p.i,n,p.cursor))
        end
    end))
end
assert(ac5.hook_after(launch,function(c)
    if current and ac5.entry_arg(c,3)==0 and ac5.entry_arg(c,4)==current.i then
        current.result=ac5.return_value(c)
    end
end))
assert(ac5.hook_after(attack,finish))
assert(ac5.hook_before(order,bind))
assert(ac5.hook_before(attack,enter))
ac5.log("[RR-AI] MSSL ready")
if pairsEnabled then ac5.log("[RR-AI] pairs ready gap=21 window=60 reload=240 gun=independent") end
