--!strict
--[[
    Display formatting helpers (shared by client UI and server messages).
]]

local SUFFIXES = { "", "K", "M", "B", "T" }

local Format = {}

-- 950 -> "$950", 12500 -> "$12.5K", 3400000 -> "$3.4M"
function Format.money(amount: number): string
    local sign = if amount < 0 then "-" else ""
    local value = math.abs(amount)
    local index = 1
    while value >= 1000 and index < #SUFFIXES do
        value /= 1000
        index += 1
    end
    if index == 1 then
        return string.format("%s$%d", sign, math.floor(value))
    end
    return string.format("%s$%.1f%s", sign, value, SUFFIXES[index])
end

return Format
