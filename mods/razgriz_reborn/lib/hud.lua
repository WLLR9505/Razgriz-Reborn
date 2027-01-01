local text, centered, box = 0x1d4a08, 0x1d50c8, 0x1d63b8
local reg, set, read = ac5.reg, ac5.set_reg, ac5.read32
local function row(c, fn, y, str)
    local sp = reg(c,29)
    local ptr = read(sp)
    local scratch = sp + 0x20
    local saved = ac5.read_bytes(scratch, 5)
    ac5.write_bytes(scratch, str .. "\0")
    ac5.write32(sp, scratch)
    local ok, tail = pcall(ac5.call_guest, c, fn, reg(c,4), reg(c,5), reg(c,6),
        reg(c,7), y)
    ac5.write32(sp, ptr)
    ac5.write_bytes(scratch, saved)
    if not ok or tail <= reg(c,5) or tail >= 0x2000000 then return false end
    set(c,5,tail)
    return true
end

return function(current)
    local state, busy, reported
    local function draw(c,fn)
        if not state or busy then return end
        local sp, y = reg(c,29), reg(c,8)
        if sp < 0x100000 or sp > 0x1ffff80 or reg(c,21) ~= state.p+0x1230 then return end
        local second = state.slot == 2
        if fn == box then
            if reg(c,9) ~= sp+16 then return end
            if y==306 or y==326 or (y==346 and not second) then
                set(c,6,reg(c,6)-20)
                set(c,8,y-20)
            end
            return
        end
        if reg(c,11) ~= sp+16 then return end
        if fn==text and (y==294 or y==314 or y==293 or y==313) then
            set(c,8,y-20)
            return
        end
        local extra
        if fn==centered and y==339 and read(sp)==state.p+0x1713 then
            extra = state.slots[3-state.slot].name
        elseif fn==text and y==333 and read(sp)==sp+0x30 then
            extra = ("%4d"):format(state.slots[3-state.slot].ammo)
        else
            return
        end
        busy=true
        local ok=row(c,fn,second and y-20 or y,extra)
        busy=false
        if ok and not second then set(c,8,y-20) end
        if not reported then ac5.log("[RR] HUD extra "..tostring(ok)) end
        reported=true
    end
    for _,fn in ipairs({text,centered,box}) do
        assert(ac5.hook_before(fn,function(c) draw(c,fn) end))
    end
    assert(ac5.hook_after(0x13e300,function() state=nil end))
    assert(ac5.hook_before(0x13e300,function(c)
        local s=current()
        state=s and s.p+0x1230==reg(c,4) and s or nil
    end))
end
