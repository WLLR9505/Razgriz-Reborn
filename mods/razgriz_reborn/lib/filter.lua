local panelOpacity=108
local F={}
local names={[0]="NONE","QAAM","SAAM","XLAA","XMAA","BDSP","FAEB","GPB","LAGM","LASM","NPB","RCL","SFFS","SOD","UGB","UGBL","XAGM","ECMP","TLS"}
local r,w,reg=ac5.read8,ac5.read32,ac5.reg
local function valid(p) return p>=0x100000 and p<0x1ff0000 and p%4==0 end
local function text(p,n)
    if not valid(p-p%4) or p>=0x480000 then return end
    return ac5.read_bytes(p,n):match("^([A-Z0-9 ./%-]+)%z")
end
local function find(list,name)
    for i,v in ipairs(list) do if v==name then return i end end
end
local function refresh(s)
    local id=s.rows[s.index] and s.rows[s.index].id
    s.rows,s.index={},1
    for _,item in ipairs(s.all) do
        if find(item.list,names[s[1]]) and (s[2]==0 or find(item.list,names[s[2]])) then
            s.rows[#s.rows+1]=item
            if id==item.id then s.index=#s.rows end
        end
    end
end
local function open(c,root,grid,provider)
    local s={1,0,all={},rows={},index=1,grid=grid,root=root,dual=provider~=nil,hold={}}
    local current=r(grid+0x315)
    for cell=0,59 do
        local id=r(0x40f948+cell)
        assert(id<=59,"quick grid")
        if id<59 and r(root+0x1f11+84*id)>0 and ac5.call_guest(c,0x2cc2a8,grid,id)==1 then
            local data=0x40efe8+36*id
            local label=text(w(data+4),12)
            local list
            if provider then
                local item=provider(id)
                if item then list=item.names end
            else
                local original=r(data+27)
                if original<=18 then list={text(w(0x40fa40+8*original),6)} end
            end
            if label and #label<=9 and list and find(names,list[1]) then
                s.all[#s.all+1]={id=id,label=label,list=list,cell=cell}
                if id==current then s[1]=find(names,list[1]) end
            end
        end
    end
    table.sort(s.all,function(a,b) return a.label<b.label end)
    if #s.all==0 then return end
    s.rows[1]={id=current}
    refresh(s)
    if #s.rows==0 then s[1]=find(names,s.all[1].list[1]) refresh(s) end
    return s
end
local function repeatKey(s,k,d)
    local h=s.hold[k]
    if not h or h.d~=d then h={d=d,time=0} s.hold[k]=h end
    h.time=h.time+1
    if h.time==1 or h.time>=21 and (h.time-21)%6==0 then return d end
    return 0
end
local function move(s,pad)
    for i=1,s.dual and 2 or 1 do
        local y=(i==1 and pad.ly or pad.ry) or 127
        local limit=s.hold[i] and s.hold[i].d~=0 and 16 or 28
        local d=repeatKey(s,i,y<127-limit and -1 or y>127+limit and 1 or 0)
        if d~=0 then
            local low=i==1 and 1 or 0
            repeat s[i]=(s[i]-low+d)%(#names+1-low)+low until s[i]~=s[3-i]
            refresh(s)
        end
    end
    local B,b=ac5.BTN,pad.buttons
    local dx=b&B.left~=0 and -1 or b&B.right~=0 and 1 or 0
    local dy=b&B.up~=0 and -4 or b&B.down~=0 and 4 or 0
    local d=repeatKey(s,3,dy~=0 and dy or dx)
    local n=#s.rows
    if n>0 and d~=0 then
        if math.abs(d)==1 then s.index=(s.index-1+d)%n+1
        else
            local col=(s.index-1)%4+1
            local count=(n-col)//4+1
            s.index=col+4*(((s.index-1)//4+d//4)%count)
        end
    end
end
local put=ac5.write32
local drawing,borrowed
local function restore()
    if borrowed then put(borrowed.addr,borrowed.value) borrowed=nil end
end
local function draw(c,s,sp,windows,font)
    local tail=reg(c,5)
    local function emit(fn,obj,...)
        local nextp=ac5.call_guest(c,fn,obj,tail,...)
        assert(nextp>=tail and nextp<0x2000000 and nextp%16==0,"packet")
        tail=nextp
    end
    local function rect(x,y,width,height,red,green,blue,z,alpha)
        emit(0x2c7040,windows,1)
        put(sp,green) put(sp+8,blue) put(sp+16,alpha or 128)
        emit(0x2c6dc0,windows,x,y,width,height,z,red)
    end
    local function edge(x,y,width,height)
        rect(x,y,width,height,76,145,111,0xfffffb0)
    end
    local function highlight(x,y,width,height)
        rect(x,y,width,height,61,145,108,0xfffffa0)
        edge(x,y,width,1)
        edge(x,y+height-1,width,1)
    end
    local function label(x,y,str)
        assert(#str<=48 and x+9*#str<=618,"label")
        local p=sp+32
        ac5.write_bytes(p,ac5.read_bytes(0x3f2a98,52))
        put(p,x) put(p+4,y) put(p+16,sp+96)
        ac5.write_bytes(sp+96,str.."\0")
        emit(0x2bca00,font,64,p,0)
    end
    rect(37,34,566,380,5,21,26,0xfffff80,panelOpacity)
    edge(37,34,566,1) edge(37,413,566,1)
    edge(37,34,1,380) edge(602,34,1,380)
    label(49,47,"L1 QUICK SELECT")
    highlight(232,42,176,20)
    label(248,47,"R1 WEAPON FILTER")
    label(490,47,s.dual and "DUAL SP" or "SINGLE SP")
    edge(48,67,544,1)
    local left=s.dual and 144 or 186
    label(left,80,"[ MATCHING AIRCRAFT ]")
    label(left+273,80,("%02d FOUND"):format(#s.rows))
    local page=(s.index-1)//48
    for i=0,4 do edge(left+88*i,101,1,229) end
    for i=0,12 do edge(left,101+19*i,353,1) end
    for i=0,47 do
        local index=page*48+i+1
        local item=s.rows[index]
        if item then
            local x,y=left+88*(i%4),101+19*(i//4)
            if index==s.index then highlight(x+1,y+1,87,18) end
            label(x+5,y+5,item.label)
        end
    end
    if #s.rows>48 then label(left+192,80,("PAGE %d/%d"):format(page+1,(#s.rows+47)//48)) end
    local selected=s.rows[s.index]
    if selected then
        label(left+4,356,selected.label)
        for i,v in ipairs(selected.list) do
            local x=left+87+(i-1)*66
            if v==names[s[1]] or v==names[s[2]] then highlight(x,350,58,22) end
            label(x+11,356,v)
        end
    else label(left+4,356,"NO MATCH") end
    edge(134,74,1,302)
    if s.dual then edge(506,74,1,302) end
    for col=1,s.dual and 2 or 1 do
        local x=col==1 and 88 or 552
        local function centered(y,value)
            label(x-9*#value//2,y,value)
        end
        centered(79,col==1 and "LS SP1" or "RS SP2")
        for i=col==1 and 1 or 0,#names do
            local y=96+i*13+(i>=1 and 14 or 0)+(i>=5 and 14 or 0)+(i>=17 and 14 or 0)
            if i==s[col] then highlight(x-38,y-2,76,14) end
            centered(y,names[i])
        end
        for _,v in ipairs({{108,"AIR"},{174,"GND/SEA"},{344,"SPECIAL"}}) do
            rect(x-38,v[1]-1,76,13,12,44,34,0xfffffa0)
            centered(v[1],v[2])
        end
    end
    edge(48,386,544,1)
    label(48,392,"D-PAD AIRCRAFT")
    label(216,392,s.dual and "LS SP1  RS SP2" or "LS WEAPON")
    for j=0,6 do
        rect(394+j,393+j,1,2,85,164,255,0xfffffe0)
        if j~=3 then rect(400-j,393+j,1,2,85,164,255,0xfffffe0) end
    end
    for j=0,3 do
        rect(510-j,393+j*2,1,2,92,255,120,0xfffffe0)
        if j>0 then rect(510+j,393+j*2,1,2,92,255,120,0xfffffe0) end
    end
    rect(507,401,7,1,92,255,120,0xfffffe0)
    label(405,392,"CONFIRM")
    label(518,392,"CANCEL")
    ac5.set_reg(c,5,tail)
end
function F.install(provider)
    for a,v in pairs({
        [0x2947e8]=0x27bdffc0,[0x295f08]=0x27bdffd0,[0x294a30]=0x0c0a57c2,
        [0x294a44]=0x8c6201fc,[0x294a48]=0x1040001b,[0x294a98]=0x0c0b21fa,
        [0x2c8d3c]=0x0c0b368a,[0x294aac]=0x8c4301fc,
        [0x292dc8]=0x27bdffb0,[0x292e20]=0x0c0b2da8,[0x2cb6a0]=0x27bdffc0,
        [0x2cb6d8]=0x92250324,[0x2cb6e0]=0x92260325,[0x2cb834]=0xa2340315,
        [0x2cda48]=0x9042f948,[0x2cb8c4]=0x24461f10,[0x2cb8e0]=0x90430001,
        [0x2cda58]=0x3c020041,[0x2cda88]=0xa0860325,[0x2cda90]=0xa0870324,
        [0x2cc2a8]=0x27bdffe0,[0x2bac38]=0x27bdffe0,[0x2958f8]=0x0c0b1d28,
        [0x2c74a0]=0x27bdffc0,[0x2c77a0]=0x27bdff70,[0x2bca00]=0x27bdff70,
        [0x2c6dc0]=0x27bdff50,[0x2c7040]=0x00a0482d
    }) do assert(w(a)==v,("signature %x"):format(a)) end
    local B=ac5.BTN
    local previous,armed,hangar,quick,enabled=0,0,false,false,false
    local state,confirm,waitCross,pending
    local hidden
    local function restoreQuick()
        if hidden then
            if w(hidden)==0 then put(hidden,1) end
            hidden=nil
        end
    end
    assert(ac5.hook_after(0x2947e8,restoreQuick))
    assert(ac5.hook_after(0x295f08,function(c)
        if not state or hidden or reg(c,31)~=0x294a38 then return end
        local gp=reg(c,28)
        if not valid(gp) or w(gp-0x4fc4)~=state.root then return end
        local ui=w(state.root+0x4c60)
        if valid(ui) and w(ui+0x1fc)==1 then
            hidden=ui+0x1fc
            put(hidden,0)
        end
    end))
    local function close(reason)
        restoreQuick()
        state,confirm,quick,pending=nil,nil,false,nil
        if reason then ac5.log("[RR-FILTER] fallback "..tostring(reason)) end
    end
    ac5.on_scene(function(_,machine,major,minor)
        if machine~=1 then return end
        close()
        quick=enabled and major==24 and minor==8 and hangar and armed>0
        hangar=major==24 and minor==7
        armed=0
    end)
    ac5.on_input(function(pads)
        local pad=pads[1]
        if not pad then return end
        local edge=pad.buttons & ~previous
        previous=pad.buttons
        if waitCross then
            waitCross=pad.buttons&B.cross~=0
            pad.buttons=pad.buttons & ~B.cross
        end
        if hangar then
            armed=math.max(0,armed-1)
            if edge&B.r1~=0 then armed=12 end
            if pad.buttons&B.l1~=0 then armed=0 end
        end
        if not state then return end
        move(state,pad)
        local allowed=B.triangle|B.l1|B.r1
        if edge&B.cross~=0 and pad.buttons&allowed==0 and state.rows[state.index] then
            waitCross=true
            confirm={item=state.rows[state.index],equip=state.dual}
            allowed=allowed|B.cross
        elseif edge&B.r1~=0 and pad.buttons&(B.triangle|B.l1)==0 then
            confirm={item=state.rows[state.index]}
        end
        pad.buttons=pad.buttons&allowed
        pad.lx,pad.ly,pad.rx,pad.ry=127,127,127,127
        pad.l2,pad.r2=0,0
    end)
    local function update(c)
        local gp,grid=reg(c,28),reg(c,4)
        assert(valid(gp) and valid(grid),"grid")
        local root=w(gp-0x4fc4)
        assert(valid(root) and w(root+0x4c98)==grid,"root")
        local ui,h=w(root+0x4c60),w(gp-0x260c)
        assert(valid(ui) and valid(h),"ui")
        local index,mode=r(ui+0x208),r(h+0x22a)
        assert(index<=3 and reg(c,5)==index and mode~=255,"pilot")
        if state and state.indexPilot~=index then
            state,confirm=nil,nil
        end
        if not state then
            local player=mode<2 and index==0 or mode>=2 and ac5.call_guest(c,0x2bac38,ui,mode,index)==0
            state=assert(open(c,root,grid,player and provider and provider.available or nil),"no available aircraft")
            state.indexPilot=index
            ac5.log(("[RR-FILTER] open %s %d"):format(state.dual and "dual" or "single",#state.all))
        end
        assert(state.grid==grid and state.root==root and state.indexPilot==index,"context")
        if confirm then
            local item,equip=confirm.item,confirm.equip
            confirm=nil
            if not item then return end
            assert(r(0x40f948+item.cell)==item.id and r(root+0x1f11+84*item.id)>0,"availability")
            ac5.call_guest(c,0x2cda58,grid,item.id)
            assert(r(grid+0x324)==item.cell%6 and r(grid+0x325)==item.cell//6,"cursor")
            if equip then
                local first=assert(find(item.list,names[state[1]]))
                local second
                if state[2]~=0 then second=assert(find(item.list,names[state[2]])) end
                pending={id=item.id,slots={first,second}}
            end
            ac5.log("[RR-FILTER] cursor "..item.label)
        end
    end
    assert(ac5.hook_before(0x2cb6a0,function(c)
        if not quick then return end
        pending=nil
        local ok,err=pcall(update,c)
        if not ok then close(err) end
    end))
    if provider then
        assert(w(0x293010)==0x0c0a52c0 and w(0x294b00)==0x27bdffc0 and w(0x29300c)==0x24050002)
        assert(ac5.hook_before(0x294b00,function(c)
            if not pending or not state or reg(c,31)~=0x293018 or reg(c,5)~=2 then return end
            local choice=pending
            pending=nil
            if r(state.grid+0x315)~=choice.id or r(state.root+0x68b+state.indexPilot)~=choice.id then return end
            provider.saved[choice.id]=choice.slots
            ac5.log("[RR-FILTER] equipped aircraft "..choice.id)
        end))
    end
    assert(ac5.hook_after(0x2c77a0,restore))
    assert(ac5.hook_before(0x2c77a0,function(c)
        if not drawing then return end
        local sp=reg(c,29)
        if valid(sp) and sp%16==0 then
            borrowed={addr=sp+32,value=w(sp+32)}
            put(sp+32,0xfffffc0)
        end
    end))
    assert(ac5.hook_before(0x2c74a0,function(c)
        restoreQuick()
        if not state then return end
        local sp,windows=reg(c,29),reg(c,4)
        local ui=w(state.root+0x4c60)
        if sp<0x110000 or sp>=0x2000000 or sp%16~=0 or not valid(ui)
            or not valid(windows) or w(ui+0x44)~=windows or not valid(w(ui+0x48))
            or not valid(reg(c,5)) then return close("draw context") end
        drawing=true
        ac5.set_reg(c,29,sp-192)
        local ok,err=pcall(draw,c,state,sp-192,windows,w(ui+0x48))
        drawing=false
        restore()
        ac5.set_reg(c,29,sp)
        if not ok then close(err) end
    end))
    enabled=true
    ac5.log("[RR-FILTER] ready "..(provider and "pack" or "standalone"))
end
return F
