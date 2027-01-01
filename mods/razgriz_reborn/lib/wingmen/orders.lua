local r,h,w,f=ac5.read8,ac5.read16,ac5.read32,ac5.read_float
local put,put16=ac5.write8,ac5.write16
local order,stride,none=0x174f60,0x410,0xffff
for addr,code in pairs({
    [0x175178]=0x2c420002,[0x17517c]=0x504000e2,[0x1768c4]=0x504000b2,
    [0x1751ec]=0x14400009,[0x176154]=0x14400008,[0x176934]=0x14400008,
    [order]=0x27bdf9f0,[0x17505c]=0x9122003d,[0x17510c]=0xa06601cd,
    [0x17555c]=0x90c301cc,[0x17556c]=0x90c301cd,[0x175804]=0xa22201dd,
    [0x176580]=0xa12201dd,[0x176e58]=0xa10201dd,[0x175f18]=0xa22201cd,
    [0x176714]=0xa12201cd,[0x176f88]=0xa10301cd
}) do assert(w(addr)==code,"incompatible orders") end

local active,g,previous,up,inside,budget
local interval={}
for i=1,3 do
    local skill=tonumber(ac5.config("wingman_skill_"..i) or "0")
    assert(skill and skill>=0 and skill<=100)
    local aggression=65+math.min(skill,75)*0.4+math.max(skill-75,0)*0.2
    interval[i]=math.ceil(120-3*(aggression-65))
end
local function log(fmt,...)
    if budget<=0 then return end
    budget=budget-1
    ac5.log("[RR-AI] orders "..fmt:format(...))
end
local function valid(p,n,min)
    return p>=(min or 0x480000) and p%4==0 and p+n<=0x2000000
end
local function distance(a,b)
    local x=f(a+0x1f0)-f(b+0x1f0)
    local y=f(a+0x1f4)-f(b+0x1f4)
    local z=f(a+0x1f8)-f(b+0x1f8)
    return x*x+y*y+z*z
end

local function reject(id,reason)
    if budget<=10 then return end
    local key=id..reason
    if budget>10 and not g.rejected[key] then
        g.rejected[key]=true
        log("mode=%d rejected=%04x reason=%s",g.mode,id,reason)
    end
    return nil
end
local function enemy(k)
    if k<1 or k>=g.groups then return reject(k,"group-index") end
    local p=g.root+k*0x140
    local kind=r(p+0x115)
    if r(p+0x114)==g.team then return reject(k,"same-team") end

    if g.mode~=1 and kind~=4 and kind~=5 then return reject(k,"group-type-"..kind) end
    local base,count=w(p+0xe4),w(p+0xe8)
    if count>0 and count<=255 and valid(base,count*stride) then return base,count end
    return reject(k,"unit-list")
end
local function candidate(p,id)
    if h(p+0x1ca)~=id then return reject(id,"identity") end
    local flags=w(p+0x198)
    if flags&2==0 then return reject(id,"inactive") end
    local slot=w(p+0x160)
    if not valid(slot,4,0x100000) then return reject(id,"slot") end
    local desc=w(slot)
    if not valid(desc,0x68,0x100000) then return reject(id,"descriptor") end
    if r(desc+0x67)&4~=0 then return reject(id,"excluded") end

    local kind=h(desc+0x60)
    if kind~=1500 and kind~=1501 then
        if flags&0x10000~=0 then return reject(id,"state") end
        if r(desc+0x65)==3 then return reject(id,"class") end
    end
    if g.mode==1 and h(p+0x1cc)~=0 then return reject(id,"not-targeting-Blaze") end
    local radius=g.mode==0 and 30720 or 15360
    if distance(g.base,p)<radius*radius then return p end
    return reject(id,"distance")
end
local function resolve(id)
    if id==none then return end
    local base,n=enemy(id&255)
    local i=id>>8
    if not base then return end
    if i>=n then return reject(id,"unit-index") end
    return candidate(base+i*stride,id)
end
local function wing(i)
    local u=g.base+i*stride
    if h(u+0x1ca)~=i*256 or w(u+0x198)&0x4002~=2 or r(u+0x1de)~=60
        or not valid(w(u+0x2a4),0x457) or not valid(w(u+0x174),0x2a) then return end
    return u
end
local function assign(u,i,id)
    local old=h(u+0x1cc)
    if old==id then return end
    local obj=w(u+0x174)
    if id==none or not resolve(id) then return end
    put16(u+0x1cc,id)
    put(u+0x1dd,0)
    put16(obj+0x24,0)
    put(obj+0x28,r(obj+0x28)|1)
    log("tick=%d mode=%d unit=%d %04x->%04x",g.tick,g.mode,i,old,id)
end
local function distribute()
    local pool,used={},{}

    if g.mode==2 then used[h(g.base+0x1cc)]=true end

    local free={}
    for i=1,g.count-1 do
        local u=wing(i)
        if u then
            local id=h(u+0x1cc)
            if id~=none and (g.mode==1 or not used[id] or not resolve(id)) then
                used[id]=true
            elseif g.tick>=g[i].next then
                free[#free+1]=i
            end
        end
    end
    if #free==0 then return end
    local inspected=0
    for k=1,g.groups-1 do
        local base,n=enemy(k)
        if base then
            inspected=inspected+n
            if inspected>256 then return end
            for j=0,n-1 do
                local id=k+j*256
                local p=candidate(base+j*stride,id)
                if p then pool[#pool+1]={id=id,p=p} end
            end
        end
    end
    if g.poolSize~=#pool and g.tick<=120 then
        log("mode=%d candidates=%d",g.mode,#pool)
        g.poolSize=#pool
    end
    for _,i in ipairs(free) do
        local u=g.base+i*stride
        local best,score
        local last=g[i].last
        for _,t in ipairs(pool) do
            if not used[t.id] and t.id==last and g.tick-g[i].seen<=120 then
                best=t.id
                break
            elseif not used[t.id] then
                local d=distance(u,t.p)
                if d>=0 and (not score or d<score) then best,score=t.id,d end
            end
        end

        if not best and g.mode==1 and #pool>0 and h(u+0x1cc)==none then
            best=pool[1].id
        end
        if best then
            assign(u,i,best)
            used[best]=true
        end
        g[i].next=g.tick+interval[i]
    end
end
local function begin(c)
    inside=false
    if not active then return end
    local ctrl=ac5.reg(c,4)
    if not valid(ctrl,0x140) or r(ctrl+0x117)~=60 then g=nil return end
    local base,n,cmd=w(ctrl+0xe4),w(ctrl+0xe8),w(ctrl+0x104)
    if n<2 or n>4 or not valid(base,n*stride) or not valid(cmd,0x41)
        or h(base+0x1ca)~=0 then g=nil return end
    local root,groups,mode,flags=w(cmd),r(cmd+0x20),r(cmd+0x3c),r(cmd+0x3d)
    if root~=ctrl or groups<2 or not valid(root,groups*0x140) or mode>2
        or flags&4~=0 or w(ctrl+0xf0)&0x10~=0 then g=nil return end
    local changed=not g or g.root~=root or g.base~=base or g.count~=n or g.cmd~=cmd or g.mode~=mode
    if changed then
        g={rejected={},root=root,base=base,count=n,cmd=cmd,mode=mode,tick=0,team=r(ctrl+0x114)}
        for i=1,n-1 do g[i]={next=interval[i]} end
        log("mode=%d groups=%d interval=%d",mode,groups,interval[1])
    end
    g.groups=groups
    g.tick=g.tick+1
    inside=true
    if mode==0 then
        if changed or (flags&8~=0 and up>0) then
            local id=h(base+0x1cc)
            g.designated=id
            g.target=resolve(id)
            log("ATTACK Blaze=%04x valid=%s",id,tostring(g.target~=nil))
            for i=1,n-1 do g[i].next=g.tick end
        end
        if g.target and resolve(g.designated)~=g.target then
            log("lost=%04x native",g.designated)
            g.target=nil
        end
        if flags&8~=0 then up=0 end
    end
    up=math.max(0,up-1)
end
local function finish(c)
    if not inside then return end
    inside=false
    if ac5.entry_arg(c,0)~=g.root or w(g.root+0xe4)~=g.base or w(g.root+0x104)~=g.cmd
        or r(g.cmd+0x3c)~=g.mode or w(g.root+0xe8)~=g.count then g=nil return end
    if g.mode==0 then
        if not g.target or resolve(g.designated)~=g.target then return end
        for i=1,g.count-1 do
            local u=wing(i)
            if u then
                local id=h(u+0x1cc)

                if g.target and id~=g.designated and
                    ((id==none and g.tick>=g[i].next) or (id~=none and resolve(id))) then
                    assign(u,i,g.designated)
                end
                if h(u+0x1cc)==g.designated then g[i].next=g.tick+1 end
            end
        end
    else
        if g.tick%15==0 then distribute() end
        for i=1,g.count-1 do
            local u=wing(i)
            if u and h(u+0x1cc)~=none then
                g[i].last,g[i].seen=h(u+0x1cc),g.tick
            end
        end
    end
end
local function allowed(ctrl,u,target)
    if not inside or ctrl~=g.root or g.mode~=0 then return true end
    local i=(u-g.base)//stride
    if i<1 or i>=g.count or wing(i)~=u then return true end
    local id=h(u+0x1cc)
    if not g.target or id==g.designated or not resolve(id) then return true end
    return target==g.target
end
ac5.on_scene(function(_,machine,major,minor)
    if machine~=1 then return end
    active,inside,g=major==1 and minor==18,false,nil
    previous,up,budget=false,0,100
end)
ac5.on_input(function(pads)
    if not active or not pads[1] then return end
    local down=pads[1].buttons&ac5.BTN.up~=0
    if down and not previous then up=4 end
    previous=down
end)
assert(ac5.hook_after(order,finish,15))
assert(ac5.hook_before(order,begin,15))
ac5.log("[RR-AI] orders ready")
local function verified(ctrl,u,i,target)
    if not inside or ctrl~=g.root or i<1 or i>=g.count or wing(i)~=u then return false end
    local id=h(u+0x1cc)
    return (g.mode~=0 or (g.target==target and g.designated==id)) and resolve(id)==target
end
return {allowed=allowed,verified=verified}
