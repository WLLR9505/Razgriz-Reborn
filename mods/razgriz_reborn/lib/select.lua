return function(threshold, full)
    local fields=0
    return function(down, special, slot, otherAmmo)
        if down then
            fields=math.min(fields+1,threshold+1)
            if full then
                if fields==1 then
                    if special and slot==1 and otherAmmo>0 then return "swap" end
                    return "tap"
                end
            elseif fields==threshold then
                return "swap"
            end
        else
            local tap=not full and fields>0 and fields<threshold
            fields=0
            if tap then return "tap" end
        end
    end
end
