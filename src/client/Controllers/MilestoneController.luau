--!nonstrict
--[[
    MilestoneController - the banner for a lifetime-ticket milestone (MilestoneService on
    the server pays it): "75 tickets!", the bonus, and the next one to aim for. It waits a
    moment so the inspect result card has its turn first.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Locale = require(Shared:WaitForChild("Locale"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Util = script.Parent.Parent:WaitForChild("Util")
local Banner = require(Util:WaitForChild("Banner"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))

local K = Locale.token

local MilestoneController = {}

function MilestoneController.start()
    Remotes.get("Milestone").OnClientEvent:Connect(function(info)
        if type(info) ~= "table" or type(info.Tickets) ~= "number" then
            return
        end
        task.delay(1.3, function()
            Sfx.play("LevelUp")
            Banner.show(K("milestone.title", { n = info.Tickets }), K("milestone.sub", { amount = Format.money(info.Money or 0) }), {
                Hint = if type(info.Next) == "number" then K("milestone.next", { n = info.Next }) else nil,
                Seconds = 3.4,
            })
            if UiBus.has("Notify") then
                UiBus.call("Notify", K("milestone.title", { n = info.Tickets }), { Icon = "\u{1F3C6}", Quiet = true, Tone = "good" })
            end
        end)
    end)
end

return MilestoneController
