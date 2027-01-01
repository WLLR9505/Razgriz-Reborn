local M={}
local w,r,reg,call=ac5.read32,ac5.read8,ac5.reg,ac5.call_guest
local sources={
    [1]={254,17264,12908,26705},[2]={273,17264,39081,53165},
    [3]={256,55632,22096,39883},[4]={259,25088,37276,5065},
    [5]={276,24784,61469,64259},[7]={251,18176,40879,4730},
    [8]={287,4352,65486,54680},[9]={270,22016,2401,17080},
    [10]={265,11648,9421,14114},[11]={252,15664,56168,59678},
    [12]={263,12192,31556,50914},[13]={257,13744,8682,31567},
    [14]={253,14992,64836,12695},[15]={255,13504,54432,45601},
    [16]={271,27344,3264,12007}
}
local function valid(p,n)
    return p>=0x480000 and p%4==0 and p+n<=0x2000000
end
local function readModel(id)
    local source=assert(sources[id])
    local path=("BIN/DATA.PAC/%04d/#10"):format(source[1])
    assert(ac5.file_size(path)==source[2],"model size")
    local data=assert(ac5.file_read(path,0,source[2]))
    assert(#data==source[2] and string.unpack("<I4",data)==4 and string.unpack("<I4",data,21)==#data,"model header")
    local a,b=1,0
    for i=1,#data do
        a=(a+data:byte(i))%65521
        b=(b+a)%65521
    end
    assert(a==source[3] and b==source[4],"model checksum")
    return data
end
local function build(c,root,id,allocated)
    local data=readModel(id)
    local function alloc(n)
        local p=call(c,0x100870,root,n,16)
        assert(valid(p,n) and p%16==0,"model allocation")
        allocated[#allocated+1]=p
        return p
    end
    local raw=alloc(#data)
    ac5.write_bytes(raw,data)
    local size=call(c,0x126b70,0,raw)
    assert(size>=48 and size<=0x20000 and size%4==0,"model workspace")
    local base=alloc(size+32)
    local model=base+16
    ac5.write32(model+size,0x524d)
    call(c,0x126ba8,base,raw,model)
    assert(w(base)==model and w(model)==raw and w(model+32)==0x4213f8 and w(model+size)==0x524d,"model layout")
    return model
end
function M.attach(c,root,manager,id,verified)
    if not sources[id] or not verified(manager,id) then return end
    local def=w(manager+0x16b48+4*id)
    if w(def+76)~=0 then return end
    local heap=w(root+0x4c6c)
    assert(valid(heap,28) and r(heap+24)~=0,"inactive allocator")
    local allocated={}
    local ok,err=pcall(function()
        local model=build(c,root,id,allocated)
        assert(w(def+76)==0 and w(manager+0x16b48+4*id)==def,"changed controller")
        call(c,0x1a3038,manager,model,id)
        assert(w(def+76)==model,"model registration")
    end)
    if not ok then
        if w(def+76)==0 then
            for i=#allocated,1,-1 do call(c,0x100888,root,allocated[i],0) end
        end
        error(err)
    end
    ac5.log("[RR-MODEL] registered id="..id.." member="..sources[id][1])
end
function M.install(getSlots,verified)
    for a,v in pairs({
        [0x1552dc]=0x0c068c0e,[0x1552d8]=0x8e450a80,[0x1552e0]=0x90460011,
        [0x1a3038]=0x30c600ff,[0x1a304c]=0x8c426b48,[0x1a3054]=0xac45004c,
        [0x100870]=0x27bdfff0,[0x100880]=0x080c72d6,[0x100890]=0x0c0c735c,
        [0x126b70]=0x27bdffc0,[0x126ba8]=0x27bdffe0,[0x126bd4]=0xae020020,
        [0x126bdc]=0xae240000,[0x126bec]=0x0c07a0de,[0x2fb130]=0x16600007,
        [0x2fb140]=0x0c0bec9c
    }) do assert(w(a)==v,("signature %x"):format(a)) end
    local seen={}
    assert(ac5.hook_before(0x2fb0f8,function(c)
        local controller,model=reg(c,4),reg(c,6)
        if not valid(controller,0x68) or seen[controller]==model then return end
        seen[controller]=model
        ac5.log(("[RR-MODEL] draw controller=%08x vtable=%08x model=%08x %s"):format(
            controller,w(controller+0x64),model,model==0 and "rectangle" or "mesh"))
    end))
    local busy=false
    assert(ac5.hook_after(0x1a3038,function(c)
        if busy or reg(c,31)~=0x1552e4 then return end
        local p,manager,gp=reg(c,18),reg(c,4),reg(c,28)
        if not valid(p,0x1b44) or not valid(manager,0x16bc9) or gp<0x110000 or gp>=0x2000000 then return end
        local root,cfg=w(gp-0x4fc4),w(p+0xa90)
        if not valid(root,0x4c70) or not valid(cfg,0xd0) or w(p+0xa80)~=reg(c,5) then return end
        local slots=getSlots(r(cfg+17))
        if not slots then ac5.log("[RR-MODEL] no matching departure") return end
        seen={}
        ac5.log("[RR-MODEL] preparing "..#slots.." slots")
        busy=true
        for _,slot in ipairs(slots) do
            local ok,err=pcall(M.attach,c,root,manager,slot.id,verified)
            if not ok then ac5.log("[RR-MODEL] skipped "..tostring(err)) end
        end
        busy=false
    end))
end
return M
