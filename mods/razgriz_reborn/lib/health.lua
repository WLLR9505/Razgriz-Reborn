local r,h,w,reg=ac5.read8,ac5.read16,ac5.read32,ac5.reg
local markers,marker,uv,rect=0x137c10,0x137de8,0x1d61f8,0x31ff00
for p,v in pairs({
    [0x133c04]=0xa1a0016c,[0x133c08]=0xa1a3016d,[0x133c0c]=0xa1a0016e,
    [0x31ffb0]=0x27bdffa0,[0x16f600]=0x27bdfd70,[0x16f268]=0x27bdffe0,
    [0x1704c8]=0xa2280094,[0x1704dc]=0x0c05bc9a,[0x129a58]=0x0c05bd80,
    [0x16f4a0]=0x27bdfff0,[0x16f540]=0x27bdffe0,
    [markers]=0x27bdff80,[marker]=0x27bdfd30,[uv]=0x00063100,[rect]=0x27bdffa0,
    [0x14660c]=0xae820450,[0x133be0]=0xa1a4017c,[0x1d60a8]=0x3c020fff,
    [0x1383ec]=0x0c07582a,[0x1383dc]=0x00118900,[0x1383a0]=0x00139900,
    [0x137d60]=0x0c04df7a,[0x1386e0]=0x0c0c7ee2,[0x138738]=0x0c0c7ee2,
    [0x168c24]=0x8682031c,[0x168c38]=0xa682031c,[0x164598]=0xa622031c,
    [0x19fe88]=0x9127003b,[0x127b2c]=0x8e6b1ac4,[0x1293d4]=0x8e4b1ac4
}) do assert(w(p)==v,"incompatible HUD") end

local function ptr(p,n,low)
    return p>=(low or 0x480000) and p%4==0 and p+n<=0x2000000
end

local power={[0]=1,1.5,2,3,1,1,1,0.5,0.5,2,[12]=2,[13]=2,[14]=2,[15]=2,[16]=2,[20]=1}
local function predict(player,u,gp)
    local active=r(player+0x1b26)
    if active>1 then return end
    local id=active==0 and 0 or r(player+0xa89)
    local base=w(player+0x1ac4)
    if not ptr(base,0x40,0x100000) then return nil,id,"weapon" end
    local factor=power[id]
    if (id==10 or id==11) and ptr(gp,4,0x110000) then
        factor=ac5.read_float(gp-(id==10 and 0x5284 or 0x52b4))
    end
    if not factor or not (factor>0 and factor<=32) then return nil,id,"factor" end
    if w(u+0x198)&0x8000~=0 then return nil,id,"protected" end
    local raw=math.floor(r(base+0x3b)*factor)&255
    local data=w(u+0x160)
    if not ptr(data,12,0x100000) then return nil,id,"target" end
    local slot=w(data+8)
    local pct=100
    if slot~=0 then
        if not ptr(slot,4,0x100000) then return nil,id,"slot" end
        local defense=w(slot)
        if defense<0x100000 or defense+9>0x2000000 then return nil,id,"defense" end
        pct=r(defense+(id==0 and 1 or id==20 and 4 or 3))
    end
    return (raw*pct)//100,id
end

local frame,item,failed
local selected,queued,requested
local settings={health=true,persistent=false}
local flying,enabled,held=false,false,false
ac5.on_scene(function(_,machine,major,minor)
    if machine~=1 then return end
    flying=major==1 and minor==18
    enabled,queued,requested=false,nil,nil
end)
ac5.on_input(function(pads)
    local pad=pads[1]
    if not pad then return end
    local down=pad.buttons&ac5.BTN.l3~=0
    if flying and not failed and down then
        pad.buttons=pad.buttons & ~ac5.BTN.l3
        if not held then
            enabled,queued,requested=not enabled,nil,nil
            ac5.log("[RR-BS] enabled="..tostring(enabled))
        end
    end
    held=down
end)

local rx,ry=494,768
local ring={}
for i=0,32 do
    local a=i*math.pi/16
    ring[i]={0x8000+math.floor(rx*math.cos(a)+0.5),0x8000+math.floor(ry*math.sin(a)+0.5)}
end
local function consider(q)
    local dx,dy=math.abs(q.x-0x8000),math.abs(q.y-q.h/2-0x8000)
    local x,y=math.max(0,dx-q.w/2),math.max(0,dy-q.h/2)
    if (x/rx)^2+(y/ry)^2>1 then return end
    local score=(dx/rx)^2+(dy/ry)^2
    if frame.score and (score>frame.score or score==frame.score and q.u~=selected) then return end
    frame.score,frame.best=score,q
end
local function circle(c,tail)
    local color=frame.hud+0x16c
    local red,green,blue=r(color),r(color+1),r(color+2)
    for i=1,32 do
        local a,b=ring[i-1],ring[i]
        local n=ac5.call_guest(c,0x31ffb0,tail,a[1],a[2],b[1],b[2],red,green,blue)
        assert(n>tail and n-tail<=256,"invalid line packet")
        tail=n
    end
    return tail
end
local function overlay(c)
    queued=nil
    if not frame or not enabled or failed then return end
    local sp,tail=reg(c,29),ac5.return_value(c)
    if not ptr(sp,4) or not ptr(tail,8192) then return end
    local saved=r(sp)
    ac5.write8(sp,128)
    local ok,result=pcall(circle,c,tail)
    ac5.write8(sp,saved)
    if not ok then
        enabled=false
        ac5.log("[RR-BS] stopped "..tostring(result))
        return
    end
    ac5.set_return(c,result)
    if frame.best and frame.best.u~=selected then queued=frame end
end

local function acquire(c)
    local f=queued
    if not f or not enabled or failed or reg(c,4)~=f.player+0x1990 then return end
    queued=nil
    local lock,q,cmd=reg(c,4),f.best,f.cmd
    if w(f.player+0x1adc)~=cmd or w(lock+0x84)~=cmd or w(cmd)~=f.root
        or r(cmd+0x20)~=f.count or r(f.root+0x114)~=f.team then return end
    local u,k,i=q.u,q.k,q.index
    local group=f.root+k*0x140
    if r(group+0x114)==f.team or i>=w(group+0xe8) or w(group+0xe4)+i*0x410~=u
        or r(u+0x1ca)~=k or r(u+0x1cb)~=i or h(u+0x31c)==0 or h(u+0x31c)>=0x8000
        or r(lock+0x7c)>4 or r(lock+0x96)&3~=0
        or (r(lock+0x94)==k and r(lock+0x95)==i) then return end
    local data=w(u+0x160)
    if not ptr(data,4,0x100000) or not ptr(w(data),0x66,0x100000) then return end
    if ac5.call_guest(c,0x16f4a0,lock,group)~=1 or ac5.call_guest(c,0x16f540,lock,u)~=1 then return end
    ac5.call_guest(c,0x16f268,lock)
    for _,off in ipairs({0x94,0x7f}) do
        ac5.write8(lock+off,k)
        ac5.write8(lock+off+1,i)
    end
    requested=u
end
assert(ac5.hook_before(0x16f600,acquire))
local function start(c)
    frame,item=nil,nil
    if failed then return end
    local hud,cmd=reg(c,4),reg(c,7)
    local player=hud-0x1230
    if not ptr(player,0x1b44) or not ptr(cmd,0x41) or w(player+0x1adc)~=cmd then return end
    local root,count=w(cmd),r(cmd+0x20)
    if count<2 or not ptr(root,0x140*count) then return end
    selected=w(hud+0x450)
    if requested then
        local confirmed=selected==requested
        if confirmed and not settings.persistent then enabled,queued=false,nil end
        requested=nil
    end
    if (selected==0 or not settings.health) and not enabled then return end
    frame={cmd=cmd,hud=hud,player=player,root=root,count=count,team=r(root+0x114),drawn=0}
end
local function enter(c)
    item=nil
    if not frame or failed or reg(c,4)~=frame.hud or (not enabled and frame.drawn~=0) then return end
    local u=reg(c,7)
    if (not enabled and u~=selected) or not ptr(u,0x410) or w(u+0x198)&2==0 then return end
    local k,index=r(u+0x1ca),r(u+0x1cb)
    if k==0 or k>=frame.count then return end
    local group=frame.root+k*0x140
    if r(group+0x114)==frame.team or index>=w(group+0xe8)
        or w(group+0xe4)+index*0x410~=u then return end
    local hp,max=h(u+0x31c),r(u+0x31e)
    if hp==0 or hp>=0x8000 then return end
    if max<hp then
        local slot=w(u+0x160)
        if not ptr(slot,4,0x100000) then return end
        local desc=w(slot)
        if not ptr(desc,0x63,0x100000) then return end
        max=r(desc+0x62)
        if max<hp then return end
    end
    item={k=k,index=index,u=u,hp=hp,max=max,sp=reg(c,29)-0x2d0,head=reg(c,5)}
end
local function projected(c)
    local q=item
    if not q or reg(c,29)~=q.sp or reg(c,22)~=q.u or reg(c,4)~=q.sp+0x1d4 then return end
    local x,y=(reg(c,16)&~15)+8,(reg(c,18)&~15)+8
    local width,height=reg(c,17),reg(c,19)
    if width<1 or height<1 or width>2048 or height>2048 then return end
    q.w,q.h=width,height
    q.x,q.y=x+width//2,y+height
    q.width=math.max(24,math.min(48,width//16))
end
local function capture(c)
    local q=item
    if not q or q.x or reg(c,29)~=q.sp or reg(c,22)~=q.u then return end
    local v=reg(c,4)
    if v~=q.sp+0x1b0 or reg(c,5)~=v+36 or not ptr(v,72) then return end
    local x,y,x2,y2=w(v+20),w(v+24),w(v+56),w(v+60)
    if x2<=x or y2<=y or x2-x>2048 or y2-y>2048 then return end
    q.w,q.h=x2-x,y2-y
    q.x,q.y=(x+x2)//2,y2
    q.width=math.max(24,math.min(48,(x2-x)//16))
end
local function paint(c,q,tail,damage)
    local width=q.width*16
    local x,y=(q.x-width//2)&~15,(q.y+24)&~15
    if x<0x7010 or x+width>0x8ff0 or y<0x7210 or y>0x8da0 then return end
    local function block(dx,dy,bw,bh,red,green,blue)
        local nextTail=ac5.call_guest(c,rect,tail,x+dx,y+dy,bw,bh,red,green,blue)
        assert(nextTail>tail and nextTail-tail<=512 and ptr(nextTail,512),"invalid HUD packet")
        tail=nextTail
    end
    local fill=frame.hud+(settings.blue and 0x17c or 0x16c)
    block(-16,-16,width+32,64,9,14,38)
    block(0,0,math.max(16,math.floor(q.width*q.hp/q.max+0.5)*16),32,r(fill),r(fill+1),r(fill+2))
    if damage and damage>0 then
        local left=math.max(0,q.hp-damage)
        local dx=math.min(width-16,math.floor(q.width*left/q.max+0.5)*16)
        block(dx,-16,24,64,255,48,56)
    end
    return tail
end
local function finish(c)
    local q=item
    item=nil
    if not q or not q.x or not frame or failed then return end
    local tail,sp=ac5.return_value(c),reg(c,29)
    if not ptr(tail,2048) or tail<q.head or sp~=q.sp+0x2d0 or not ptr(sp,4) then return end
    if enabled then consider(q) end
    if not settings.health or q.u~=selected or frame.drawn~=0 then return end
    local damage=predict(frame.player,q.u,reg(c,28))
    local saved=r(sp)
    ac5.write8(sp,128)
    local ok,result=pcall(paint,c,q,tail,damage)
    ac5.write8(sp,saved)
    if not ok then
        failed=true
        ac5.log("[RR-HP] stopped "..tostring(result))
    elseif result then
        ac5.set_return(c,result)
        frame.drawn=frame.drawn+1
    end
end
assert(ac5.hook_after(markers,function(c)
    overlay(c)
    frame,item=nil,nil
end))
assert(ac5.hook_after(marker,finish))
assert(ac5.hook_before(0x1d60a8,projected))
assert(ac5.hook_before(uv,capture))
assert(ac5.hook_before(marker,enter))
assert(ac5.hook_before(markers,start))
ac5.log("[RR-HP] ready")
return {predict=predict,settings=settings}
