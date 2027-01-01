local reg,set,w,r=ac5.reg,ac5.set_reg,ac5.read32,ac5.read8
local put,write=ac5.write32,ac5.write_bytes
local B=ac5.BTN
local function valid(p,n) return p>=0x100000 and p+n<=0x2000000 end
local function install(settings)
    for a,v in pairs({
        [0x14af50]=0x27bdff90,[0x14a8a4]=0x0c052bd4,[0x3c8758]=0x00445fc0,
        [0x1db910]=0x27bdfee0,[0x14b090]=0x0c076e44,[0x14ae70]=0x0c075212,
        [0x1d4848]=0x27bdfeb0,[0x109718]=0x27bdffe0,[0x14aaf0]=0x0c0425c6
    }) do assert(w(a)==v,("menu %x"):format(a)) end
    local row,previous,ttl=0,0,0
    local busy,disabled,announced=false,false,false
    local function clear()
        row,ttl=0,0
    end
    local function value(i)
        if i==1 then return settings.persistent and "PERSISTENT" or "STANDARD" end
        return settings.health and (settings.blue and "ON BLUE" or "ON GREEN") or "OFF"
    end
    local function toggle(delta)
        local key=row==1 and "persistent" or "health"
        if row==2 then
            local mode=not settings.health and 0 or settings.blue and 2 or 1
            mode=(mode+delta)%3
            if ac5.store(key,tostring(mode)) then
                settings.health,settings.blue=mode~=0,mode==2
                ac5.log("[RR-OPTIONS] health "..value(row))
            else ac5.log("[RR-OPTIONS] store failed health") end
            return
        end
        local nextValue=not settings[key]
        if ac5.store(key,nextValue and "1" or "0") then
            settings[key]=nextValue
            ac5.log("[RR-OPTIONS] "..key.." "..value(row))
        else ac5.log("[RR-OPTIONS] store failed "..key) end
    end
    local mask=B.up|B.down|B.left|B.right|B.cross|B.triangle
    local blocked,sound=0,nil
    local stick=require("lib.stick")()
    local function input(pads)
        local pad=pads[1]
        if not pad then return end
        local axis=stick(pad)
        local buttons=pad.buttons | axis
        local edge=buttons & ~previous
        previous=buttons
        blocked=blocked & buttons
        pad.buttons=pad.buttons & ~blocked
        if ttl>0 and axis & blocked~=0 then pad.lx,pad.ly=127,127 end
        if ttl==0 then clear() return end
        ttl=ttl-1
        local old=row
        if row==0 then
            if edge&B.down==0 then return end
            row=1
        elseif edge&B.triangle~=0 or (edge&B.up~=0 and row==1) then
            row=0
        elseif edge&B.down~=0 then row=2
        elseif edge&B.up~=0 then row=1
        elseif edge&(B.cross|B.left|B.right)~=0 then toggle(edge&B.left~=0 and -1 or 1) sound=2 end
        if old~=row then sound=1 end
        pad.lx,pad.ly=127,127
        blocked=buttons & mask
        pad.buttons=buttons & ~mask
    end

    local function draw(c,render)
        if busy or disabled then return end
        local sp,tail=reg(c,29),reg(c,5)
        if not valid(sp-1024,1024) or not valid(tail,16384) then return end
        busy=true
        local p=sp-192
        set(c,29,p)
        local ok,result=pcall(render,c,p,tail)
        set(c,29,sp)
        busy=false
        if ok and result>tail and result-tail<16384 then
            set(c,5,result)
            ttl=3
            if not announced then
                announced=true
                ac5.log("[RR-OPTIONS] drawn pause")
            end
        else
            disabled=true
            clear()
            ac5.log("[RR-OPTIONS] stopped pause "..tostring(result))
        end
    end
    local titles={"BORESIGHT MODE","HEALTH BAR"}
    local function pause(c,p,tail)
        local function label(x,y,text)
            put(p,p+16) put(p+8,0)
            write(p+32,text.."\0")
            local n=ac5.call_guest(c,0x1db910,reg(c,4),tail,255,p+32,x,y,6,3)
            assert(n>tail and n-tail<4096,"pause label")
            tail=n
        end
        for i=1,2 do
            local y=161+15*i
            label(226,y,titles[i])
            label(386,y,value(i))
        end
        return tail
    end
    assert(ac5.hook_before(0x1db910,function(c)
        if busy or reg(c,7)~=0x443840 or reg(c,8)~=226 or reg(c,9)~=161 then return end
        local obj=reg(c,4)-0xa4
        if not valid(obj,0xec) or r(obj+0xd6)~=3 then clear() return end
        if sound then
            local audio=w(obj+0xcc)
            if valid(audio,0x758) and audio%4==0 then ac5.call_guest(c,0x109718,audio,0,sound) end
            sound=nil
        end
        draw(c,pause)
        if r(obj+0xdb)~=2 then clear() end
    end))
    assert(ac5.hook_before(0x1d4848,function(c)
        if row>0 and reg(c,31)==0x14ae78 and reg(c,8)==161 then
            set(c,8,161+15*row)
        end
    end))
    ac5.on_scene(clear)
    ac5.on_input(input)
    settings.persistent=ac5.stored("persistent")=="1"
    settings.blue=ac5.stored("health")=="2"
    settings.health=ac5.stored("health")~="0"
    ac5.log("[RR-OPTIONS] ready "..value(1).." "..value(2))
end
return install
