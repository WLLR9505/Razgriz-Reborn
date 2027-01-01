local M={saved={}}
local models={
    F05E="F-5E Tiger II",
    F20A="F-20A Tigershark",
    X29A="X-29A",
    M21B="MiG-21bis Fishbed",
    M21M="MiG-21-93",
    F04E="F-4E Phantom II",
    F04S="F-4X Phantom II",
    F16C="F-16C Fighting Falcon",
    F16U="F-16C Block 60",
    MR2K="Mirage 2000",
    M29A="MiG-29A Fulcrum",
    F14A="F-14A Tomcat",
    F14D="F-14D Super Tomcat",
    TNDF="Tornado F.3",
    M31B="MiG-31 Foxhound",
    M31M="MiG-31M Foxhound",
    F15C="F-15C Eagle",
    F15S="F-15S/MTD",
    SU27="Su-27 Flanker",
    SU35="Su-35 Super Flanker",
    SU37="Su-37 Terminator",
    EF2K="Typhoon",
    YF23="YF-23A Black Widow II",
    FA22="F/A-22A Raptor",
    SU47="Su-47 Berkut",
    SU48="S-32",
    HAWK="Hawk",
    ZOEF="ADF-01 FALKEN",
    F04G="F-4G Wild Weasel V",
    A06E="A-6E Intruder",
    F16X="F-16XL",
    F02A="F-2A",
    MR2D="Mirage 2000D",
    A10A="A-10A Thunderbolt II",
    A10B="YA-10B Thunderbolt II",
    F14B="F-14B Bombcat",
    TND1="Tornado GR.1",
    TND4="Tornado GR.4",
    F15E="F-15E Strike Eagle",
    SU32="Su-32 Strike Flanker",
    F17A="F-117A Nighthawk",
    FB22="FB-22 Strike Raptor",
    F18C="F/A-18C Hornet",
    F18E="F/A-18E Super Hornet",
    J39C="JAS-39C Gripen",
    RM01="Rafale M",
    RB01="Rafale B",
    F35C="F-35C Lightning II",
    M144="MiG-1.44 Flatpack",
    X02A="X-02 Wyvern",
    E06B="EA-6B Prowler",
    E18G="EA-18G Growler",
    TNDE="Tornado ECR",
}
local weapons={
    UGB={0,1}, UGBL={1,2}, GPB={3,3}, SFFS={4,4}, FAEB={5,5},
    BDSP={6,6}, NPB={7,7}, RCL={8,8}, SOD={9,9}, LASM={10,10},
    LAGM={11,11}, XAGM={12,12}, XLAA={13,13}, XMAA={14,14},
    SAAM={15,15}, QAAM={16,16}, ECMP={17,17}, TLS={18,20}
}
local function parse(line)
    assert(type(line)=="string","missing loadout")
    local words={}
    for word in line:gmatch("%S+") do words[#words+1]=word end
    assert(#words==8,"expected four weapon and ammo pairs")
    local t={names={},ids={},ammo={},combat={}}
    local seen={}
    for i=1,4 do
        local name=words[i*2-1]:upper()
        local weapon=weapons[name]
        assert(weapon and not seen[name],"invalid or duplicate weapon: "..name)
        seen[name]=true
        local n=tonumber(words[i*2]:match("^%d+$") or "")
        assert(n and n>=1 and n<=99,"invalid ammo count: "..name)
        t.names[i],t.ids[i],t.combat[i],t.ammo[i]=name,weapon[1],weapon[2],n
    end
    return t
end

local ok,config=pcall(require,"config.weapons")
local catalog={}
if ok and type(config)=="table" then
    for code,name in pairs(models) do
        local valid,result=pcall(parse,config[name])
        if valid then catalog[code]=result
        else ac5.log("[RR] "..name.." - "..tostring(result)) end
    end
else ac5.log("[RR] config.weapons - "..tostring(config)) end

function M.available(plane)
    if plane<0 or plane>58 then return end
    local p=ac5.read32(0x40efe8+plane*36)
    if p>=0x100000 and p<0x480000 then return catalog[ac5.read_bytes(p,4)] end
end

function M.open(plane,original,saved)
    local t=M.available(plane)
    if not t then return end
    local s={plane=plane,original=original,ammo=t.ammo,ids=t.ids,
        names=t.names,combat=t.combat,row=1}
    if saved then s[1],s[2]=saved[1],saved[2] else s[1]=1 end
    return s
end

function M.step(s,delta)
    local i=s[s.row] or (delta==1 and 0 or 1)
    local n=#s.ids
    repeat i=(i-1+delta)%n+1 until i~=s[3-s.row]
    s[s.row]=i
end

function M.count(s,row)
    local n=s.ammo[s[row]] or 0
    return s[1] and s[2] and (n+1)//2 or n
end

function M.flight(s)
    local list={}
    for row=1,2 do
        local i=s[row]
        if i then list[#list+1]={id=s.combat[i],name=s.names[i],ammo=M.count(s,row)} end
    end
    return list
end
return M
