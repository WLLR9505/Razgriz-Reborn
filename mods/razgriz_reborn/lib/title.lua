local version=ac5.config("title_version")
if not version or #version>11 or not version:gsub("%-r%.c$",""):match("^%d+%.%d+%.%d+$") then return end
local w=ac5.read32
for addr,word in pairs({
    [0x288880]=0x27bdffe0,[0x28893c]=0x0c0a22a8,[0x288948]=0x0c0b1d28,
    [0x288aa0]=0x27bdff00,[0x288dc0]=0x03e00008,
    [0x31ff00]=0x27bdffa0,[0x31ff08]=0x93ad0060,[0x31ff9c]=0x0c0c7ee2
}) do assert(w(addr)==word,("title %x"):format(addr)) end

local glyph={
    ["0"]="05850 46064 72027 81018 72027 46064 05850",
    ["1"]="173 773 073 073 073 073 788",
    ["2"]="28882 72028 00047 00380 05810 78000 88888",
    ["3"]="28882 61037 00046 05881 00037 61028 28882",
    ["4"]="00282 00882 06382 51082 88888 00082 00082",
    ["5"]="78888 82000 88751 11038 00028 61038 28882",
    ["6"]="16881 74000 82100 87882 82028 73038 18881",
    ["7"]="88888 00047 00181 00640 01800 06300 18000",
    ["8"]="28882 73037 55055 18881 74047 82028 28882",
    ["9"]="28881 73037 82028 28878 00028 00065 28861",
    ["R"]="78877400 08502850 08500670 08501760 08757610 08658200 08517700 08503840 08500781 78840287",
    ["A"]="000582000 000585000 000778000 003548300 006218600 017006810 047667840 072111870 260000582 776005787",
    ["Z"]="8777788 7000483 4001860 0006810 0038400 0077000 0582000 2850004 6810007 8877778",
    ["G"]="00477638 06710388 38200015 67000000 85000000 85003788 67000188 38200187 06710384 00477620",
    ["I"]="7887 0770 0770 0770 0770 0770 0770 0770 0770 7887",
    ["B"]="78877400 08502850 08500670 08501760 08757710 08624850 08500482 08500383 08501771 78877510",
    ["E"]="7887778 0850008 0850003 0850330 0875630 0862530 0850110 0850004 0850008 7887778",
    ["O"]="004777400 057202750 383000383 680000086 870000078 870000078 680000086 383000383 057202750 004777400",
    ["N"]="788201787 088500080 085820080 081860080 080483080 080177080 080038480 080007880 080002880 787100681",
    ["v"]="00000 00000 71017 44044 17071 06560 03830",
    ["-"]="0000 0000 0000 6886 0000 0000 0000",
    ["r"]="0000 0000 7467 2852 2700 2700 6850",
    ["c"]="00000 00000 04775 47003 74000 47002 04774",
    ["."]="0 0 0 0 0 2 8",
    [" "]="000",
}
local spans={}
local function text(str,right,top,gap)
    for k=#str,1,-1 do
        local rows=glyph[str:sub(k,k)]
        local width=#rows:match("^%d+")
        right=right-width
        local previous,y={},top
        for row in rows:gmatch("%d+") do
            local x,current=1,{}
            while x<=width do
                local coverage=row:byte(x)-48
                local start=x
                repeat x=x+1 until x>width or row:byte(x)~=coverage+48
                if coverage>0 then
                    local key=(start*16+x)*16+coverage
                    local span=previous[key]
                    if span then span[4]=span[4]+16
                    else
                        span={0x6c00+(right+start-1)*16,0x7200+y*16,(x-start)*16,16,coverage*13}
                        spans[#spans+1]=span
                    end
                    current[key]=span
                end
            end
            previous,y=current,y+1
        end
        right=right-gap
    end
    return right+gap
end
local edge=text("v"..version,616,410,1)
text("RAZGRIZ REBORN",edge-5,410,2)
table.sort(spans,function(a,b) return a[5]<b[5] end)
local shown,failed=false,false
local function draw(c,tail,sp)
    local alpha
    for _,s in ipairs(spans) do
        if s[5]~=alpha then alpha=s[5] ac5.write8(sp,alpha) end
        local result=ac5.call_guest(c,0x31ff00,tail,s[1],s[2],s[3],s[4],163,170,103)
        assert(result>tail and result<=tail+256 and result%16==0,"title packet")
        tail=result
    end
    return tail
end
assert(ac5.hook_after(0x288aa0,function(c)
    if failed or ac5.entry_arg(c,2)~=3 then return end
    local sp,tail=ac5.reg(c,29),ac5.return_value(c)
    if sp%16~=0 or sp<0x100400 or sp+4>0x2000000 or tail%16~=0
        or tail<0x480000 or tail<ac5.entry_arg(c,1) or tail+#spans*256>0x2000000 then return end
    local old=ac5.read8(sp)
    local ok,result=pcall(draw,c,tail,sp)
    ac5.write8(sp,old)
    if not ok then failed=true ac5.log("[RR-TITLE] stopped "..tostring(result)) return end
    ac5.set_return(c,result)
    if not shown then
        shown=true
        ac5.log(("[RR-TITLE] v%s bytes=%d"):format(version,result-tail))
    end
end))
ac5.log("[RR-TITLE] ready")
