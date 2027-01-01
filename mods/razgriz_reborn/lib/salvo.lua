local M={}
local read,half,word,reg=ac5.read8,ac5.read16,ac5.read32,ac5.reg
local active=false
local stations=require("lib.hud_counts")

local function data(p,n)
    return p>=0x100000 and p%4==0 and p+n<=0x2000000
end
local function capacity(model)
    local bound,last=half(model+0x48),half(model+0x4c)
    if bound<0x44 or last<0x44 or last>0x50 then return end
    local counts,indices=word(model+0x58),word(model+0x5c)
    local bytes=4*(last-0x40)
    if not data(counts,bytes) or not data(indices,bytes) then return end
    local n=0
    for i=0,3 do
        local off=(i+3)*4
        if off>=bytes then break end
        local count=word(counts+off)
        if count~=0 then
            if count~=1 or n~=i then return end
            local index=word(indices+off)
            if index<0x100000 or index%2~=0 or index>0x1fffffe then return end
            n=n+1
        end
    end
    if (n==1 or n==2 or n==4) and bound>=0x43+n then return n,bound end
end

local queries={[0x129090]=true,[0x1290a0]=true,[0x1290b4]=true,
    [0x1290c8]=true,[0x12920c]=true,[0x129580]=true}
local current
function M.install(player)
    for addr,expected in pairs({
        [0x1ead78]=0x94820048,[0x1ead7c]=0x00a2102b,
        [0x1ead80]=0x10400021,[0x1ead84]=0,
        [0x1eae08]=0x03e00008,[0x1eae0c]=0x0000102d,
        [0x1eadd0]=0x8c830058,
        [0x1eb148]=0x27bdffc0,[0x1eb170]=0x0c07abaa,
        [0x1eaf18]=0x8ce20058,[0x129080]=0x26560110,
        [0x129174]=0x021e102a,[0x129178]=0x0062f00b,
        [0x129268]=0x0c07ac52,[0x12955c]=0x2c620003
    }) do
        if word(addr)~=expected then return false end
    end
    for ra in pairs(queries) do
        if word(ra-8)~=0x0c07ab5e then return false end
    end
    local function matches(c,model)
        return current and model==current.model and reg(c,18)==current.p
            and player()==current.state and read(current.p+0x1b26)==1
            and read(current.p+0xa89)==current.id
    end
    local function remap(c,arg)
        local logical=reg(c,arg)-0x43
        if logical<0 or logical>=current.limit or logical<current.n then return end
        ac5.set_reg(c,arg,0x43+logical%current.n)
    end
    local function query(c)
        if not active then return end
        local ra=reg(c,31)
        if not queries[ra] then return end
        local model=reg(c,4)
        if ra==0x129090 then
            current=nil
            local s=player()
            if not s or model~=s.p+0x110 or reg(c,18)~=s.p or reg(c,5)~=0x43 then return end
            local id=s.slots[s.slot].id
            local limit=stations[id]
            if not limit or read(s.p+0x1b26)~=1 or read(s.p+0xa89)~=id
                or read(s.p+0xa8a)~=limit or read(s.p+0x1b2b)>3 then return end
            local n,bound=capacity(model)
            if not n or n==limit then return end
            current={state=s,p=s.p,id=id,model=model,n=n,limit=limit,bound=bound,
                ammo=read(s.p+0x1b28),positions=0}
        end
        if not matches(c,model) then return end
        local logical=reg(c,5)-0x43
        if logical>=current.limit and logical<current.n then
            ac5.set_reg(c,5,current.bound)
        else
            remap(c,5)
        end
    end
    local function position(c)
        if not active or reg(c,31)~=0x129270 or reg(c,7)~=0 or not matches(c,reg(c,5)) then return end
        remap(c,6)
        current.positions=current.positions+1
    end
    if not ac5.hook_before(0x1eb148,position) or not ac5.hook_before(0x1ead78,query) then return false end
    active=true
    return true
end

function M.finish(s)
    local shot=current
    current=nil
    if shot and shot.state==s and shot.positions>0 then
        ac5.log(("[RR-SALVO] id=%d points=%d logical=%d positions=%d ammo=%d->%d"):format(
            shot.id,shot.n,shot.limit,shot.positions,shot.ammo,read(shot.p+0x1b28)))
    end
end
return M
