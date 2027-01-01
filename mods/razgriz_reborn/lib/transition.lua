local M={}
local r,w,f=ac5.read8,ac5.read32,ac5.read_float
local verified=w(0x128bb8)==0xe4940078 and w(0x128bc4)==0xe4540000

function M.range(p)
    local data=w(p+0x1ac4)
    if not verified or data<0x100000 or data%4~=0 or data>0x2000000-20 then return end
    local base,mult=f(data+16),f(p+0xa84)
    if not (base>0 and base<=10000 and mult>0 and mult<=4) then return end
    local distance=base*2048/400*mult
    ac5.write_float(p+0x1a08,distance)
    for i=0,3 do ac5.write_float(p+0x1998+i*0x1c,distance) end
    ac5.log(("[RR] lock id=%d range=%.0fm"):format(r(p+0xa89),f(p+0x1a08)*400/2048))
end

function M.resume(s)
    if not s.stock then return end
    local addr=s.p+0x1b28
    local current=r(addr)
    local expected=s.slots[s.slot].ammo
    if current==expected then return end
    if current==s.stock or current==r(s.cfg+15) then
        ac5.write8(addr,expected)
        ac5.log(("[RR] restored SP%d ammo=%d->%d"):format(s.slot,current,expected))
    end
    s.stock=nil
end

return M
