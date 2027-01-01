local r,h,w,f=ac5.read8,ac5.read16,ac5.read32,ac5.read_float
local call,put=ac5.call_guest,ac5.write8
local launch,ready=0x30bd38,0x19d840
for address,word in pairs({
    [0x30bf20]=0x27bdffc0,[0x30c058]=0x8c820040,[0x30bfa8]=0x8e220040,
    [0x128f40]=0x0c0c3016,[0x12bc00]=0x0c0c3016,[0x128c60]=0x0c0c2fc8,
    [0x12bc48]=0x0c0c2fc8,[0x1282a0]=0x0c0c2fc8,
    [0x173a78]=0x26690200,[0x173b28]=0x0c06751c,[0x173b64]=0x8e74014c,
    [0x173edc]=0xa2c20006,[0x173f20]=0xa0c30029,[ready]=0x94830004,
    [0x1a2e58]=0xac386b98,[0x422604]=launch,[launch]=0x27bdffd0,
    [0x30be44]=0xa1270abc,[0x30be4c]=0xa12d0abd,[0x30be6c]=0x0c0c2b6e,
    [0x30ab20]=0xa20900bc,[0x30ab2c]=0xa20c00bd,[0x30aba8]=0xae420040,
    [0x30ad78]=0x261000a0,[0x30aef8]=0x00a3b021
}) do assert(w(address)==word,("TLS signature %08x"):format(address)) end
local function valid(p,n,min)
    return p>=(min or 0x480000) and p%4==0 and p+n<=0x2000000
end
local function finiteVector(p)
    for k=0,12,4 do
        if not (math.abs(f(p+k))<math.huge) then return false end
    end
    return true
end


local owned,activeManager={},nil
local saved
local function playerMask(laser)
    if laser~=activeManager or w(laser+0x64)~=0x4225d8 then return end
    local mask=w(laser+0x40)
    if mask>0xffff then return end
    local visible=mask
    for k,i in pairs(owned) do
        local bit=1<<k
        if mask&bit~=0 and h(laser+0xbc+k*0xa0)==i*256 then
            visible=visible&~bit
        else owned[k]=nil end
    end
    return mask,visible
end
local function restore()
    local s=saved
    saved=nil
    if s and w(s.laser+0x64)==0x4225d8 and w(s.laser+0x40)==s.visible then
        ac5.write32(s.laser+0x40,s.mask)
    end
end
ac5.on_scene(function(_,machine)
    if machine==1 then restore() owned,activeManager={},nil end
end)
assert(ac5.hook_after(0x30c058,function(c)
    if not activeManager or ac5.return_value(c)~=1 then return end
    local ra=ac5.reg(c,31)
    if ra~=0x128f48 and ra~=0x12bc08 then return end
    local mask,visible=playerMask(ac5.entry_arg(c,0))
    if mask and mask~=0 and visible==0 then ac5.set_return(c,0) end
end))
assert(ac5.hook_after(0x30bf20,restore))
assert(ac5.hook_before(0x30bf20,function(c)
    if not activeManager or saved then return end
    local ra=ac5.reg(c,31)
    if ra~=0x1282a8 and ra~=0x128c68 and ra~=0x12bc50 then return end
    local laser=ac5.reg(c,4)
    local mask,visible=playerMask(laser)
    if mask and mask~=visible then
        saved={laser=laser,mask=mask,visible=visible}
        ac5.write32(laser+0x40,visible)
    end
end))


local disabled=false
local function stop(reason)
    disabled=true
    ac5.log("[RR-TLS] disabled until restart: "..reason)
end
local function attempt(c,g,p,orders)
    local i,u,obj=p.i,p.unit,p.obj
    if disabled or not orders then return end
    if ac5.entry_arg(c,0)~=g.ctrl or ac5.entry_arg(c,1)~=u or ac5.entry_arg(c,2)~=p.target
        or w(g.ctrl+0x104)~=g.cmd or w(g.ctrl+0xe4)~=g.base or w(g.ctrl+0xe8)~=g.count
        or r(g.cmd+0x3d)&13~=1 or r(g.cmd+0x3c)~=g.mode or w(u+0x150)~=g.cmd
        or w(u+0x174)~=obj or w(obj+0x1c)~=p.slot or w(p.slot)~=p.cfg or r(p.cfg+17)~=20
        or r(obj+0x29)~=p.ammo or p.ammo<1 or p.ammo==255
        or not orders.verified(g.ctrl,u,i,p.target) then return end

    local state=u+0xf0
    if h(state+4)~=0 or r(state+6)&1~=0 or not valid(w(state),0x40,0x100000) then return end
    local world=w(u+0x14c)
    if not valid(world,0x1790+0x16b9c) then return end
    local manager=world+0x1790
    local laser=manager+0x15fd0
    local owner=w(laser+4)
    if w(manager+0x16b98)~=laser or w(laser+0x64)~=0x4225d8
        or not valid(owner,4) or w(owner)~=g.ctrl then
        if not g.mismatch then ac5.log("[RR-TLS] manager mismatch") g.mismatch=true end
        return
    end
    local mask=w(laser+0x40)
    if mask>=0xffff then return end
    for k=0,15 do
        if mask&(1<<k)~=0 and h(laser+0xbc+k*0xa0)==i*256 then return end
    end
    if not finiteVector(u+0x1f0) or not finiteVector(u+0x200) then return end
    local sp=ac5.reg(c,29)
    if not valid(sp,16,0x100000) or sp%16~=0 then return end
    if call(c,ready,state)~=1 then return end

    local k=call(c,launch,laser,u+0x1f0,u+0x200,0,i,0,0)
    if k<0 or k>15 or mask&(1<<k)~=0 or w(laser+0x40)~=(mask|(1<<k))
        or h(laser+0xbc+k*0xa0)~=i*256 then return stop("unconfirmed slot") end
    if w(u+0x174)~=obj or r(obj+0x29)~=p.ammo then return stop("stock changed") end
    if activeManager~=laser then owned,activeManager={},laser end
    owned[k]=i
    put(state+6,r(state+6)|1)
    put(obj+0x29,p.ammo-1)
    ac5.log(("[RR-TLS] source=00/%d target=%04x slot=%d mask=%04x ammo=%d->%d"):format(
        i,h(u+0x1cc),k,mask,p.ammo,p.ammo-1))
end
return function(c,g,p,orders)
    if disabled then return end
    local ok,err=pcall(attempt,c,g,p,orders)
    if not ok then stop(tostring(err)) end
end
