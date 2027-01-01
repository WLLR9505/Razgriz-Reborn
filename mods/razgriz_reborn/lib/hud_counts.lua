local word=ac5.read32
local counts={}
local targets={[0x1269f8]=4,[0x126a00]=2,[0x126a08]=1}
local function load()
    for address,expected in pairs({
        [0x1269d0]=0x24a3ffff,[0x1269d4]=0x2c620014,
        [0x1269ec]=0x8c635f80,[0x1269f8]=0x10000004,
        [0x1269fc]=0x24020004,[0x126a00]=0x10000002,
        [0x126a04]=0x24020002,[0x126a08]=0x24020001,
        [0x126a0c]=0xa082000a,[0x146480]=0xa23604d8,
        [0x13deb0]=0x928504d8
    }) do
        if word(address)~=expected then return false end
    end
    for id=1,20 do
        local count=targets[word(0x425f80+4*(id-1))]
        if not count then return false end
        counts[id]=count
    end
    return true
end
if not load() then
    ac5.log("[RR] incompatible HUD icon table")
    return {}
end
return counts
