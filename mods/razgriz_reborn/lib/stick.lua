return function()
    local last=0
    local b=ac5.BTN
    return function(pad)
        local x,y=(pad.lx or 127)-127,(pad.ly or 127)-127
        local ax,ay=math.abs(x),math.abs(y)
        if math.max(ax,ay)<40 then last=0
        elseif math.max(ax,ay)>=76 then
            if ax>ay then last=x<0 and b.left or b.right
            else last=y<0 and b.up or b.down end
        end
        return last or 0
    end
end
