--!nonstrict
-- Toimisto: the office building - size, workplaces, floor plan and style, and the way into
-- build mode.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HQCatalog = require(Shared:WaitForChild("HQCatalog"))
local HQLayout = require(Shared:WaitForChild("HQLayout"))
local Progression = require(Shared:WaitForChild("Progression"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent.Parent
local BuildController = require(Client:WaitForChild("Controllers"):WaitForChild("BuildController"))
local ClientState = require(Client:WaitForChild("Util"):WaitForChild("ClientState"))

local Section = { Id = "Office", Name = "Toimisto", Icon = "\u{1F3E2}" }

function Section.build(page, ctx)
    local Ui = ctx.Ui
    local T = Ui.Theme
    local scroll = Ui.scroll(page)
    Ui.padding(scroll, 18, 20)
    Ui.header(scroll, "Toimisto", "Rakennus suurenee joka 10. tasolla. Sisustus säilyy aina paikallaan.", 1)

    local info = Ui.card(scroll, { LayoutOrder = 2 })
    local sizeValue = Ui.row(info, "Rakennus", "-", { LayoutOrder = 1 })
    local nextValue = Ui.row(info, "Seuraava laajennus", "-", { LayoutOrder = 2 })
    local deskValue = Ui.row(info, "Työpisteet", "-", { LayoutOrder = 3 })
    local garageValue = Ui.row(info, "Tallipaikat", "-", { LayoutOrder = 4 })
    local itemValue = Ui.row(info, "Esineitä", "-", { LayoutOrder = 5 })
    Ui.button(info, "\u{1F528}  Avaa rakennustila", function()
        ctx.close()
        BuildController.open()
    end, { Name = "OpenBuildMode", LayoutOrder = 6, BackgroundColor3 = T.BlueBg, TextColor3 = T.Blue })

    local function send(action, args)
        local remote = Remotes.getFunction("HQAction")
        local ok, result = pcall(remote.InvokeServer, remote, action, args)
        if not ok or type(result) ~= "table" then
            ctx.toast("Yhteysvirhe", "bad")
        elseif result.reason then
            ctx.toast(result.reason, if result.ok then "good" else "bad")
        end
    end

    local buttons = {} -- { Button, Key?, Index, Option }
    local function optionGrid(title, order, options, key, onClick)
        Ui.sectionTitle(scroll, title, order)
        local grid = Ui.grid(scroll, 4, 38, 8, { LayoutOrder = order + 1 })
        for index, option in ipairs(options) do
            local button = Ui.button(grid, option.Name, function()
                onClick(index)
            end, { TextSize = 12, LayoutOrder = index })
            if option.Color then
                local swatch = Ui.new("Frame", {
                    AnchorPoint = Vector2.new(0, 0.5),
                    Position = UDim2.new(0, 10, 0.5, 0),
                    Size = UDim2.fromOffset(18, 18),
                    BackgroundColor3 = option.Color,
                    BorderSizePixel = 0,
                    Parent = button,
                })
                Ui.corner(swatch, 5)
            end
            table.insert(buttons, { Button = button, Key = key, Index = index, Option = option })
        end
    end
    optionGrid("Pohja", 10, HQCatalog.Layouts, nil, function(index)
        send("setLayout", { layout = index })
    end)
    for order, key in HQCatalog.StyleOrder do
        optionGrid(HQCatalog.Styles[key].Name, 10 + order * 2, HQCatalog.Styles[key], key, function(index)
            send("setStyle", { key = key, value = index })
        end)
    end

    local function refresh()
        local hq, level = ClientState.get("HQ"), ClientState.get("Level")
        if not hq or not level then
            return
        end
        local stage = HQLayout.stageFor(level)
        local size, nextStage = HQCatalog.Stages[stage], HQCatalog.Stages[stage + 1]
        sizeValue.Text = string.format("%d / %d  \u{b7}  %d x %d", stage, #HQCatalog.Stages, size.Width, size.Depth)
        nextValue.Text = if nextStage
            then string.format("Taso %d  \u{b7}  %d x %d", nextStage.UnlockLevel, nextStage.Width, nextStage.Depth)
            else "Täysi koko"
        deskValue.Text = HQLayout.count(hq, "Workstation") .. " / " .. Progression.capacity("Employees", level)
        garageValue.Text = HQLayout.count(hq, "GarageBay") .. " / " .. Progression.capacity("Vehicles", level)
        itemValue.Text = #hq.Items .. " / " .. HQCatalog.MaxItems
        for _, entry in buttons do
            local current = if entry.Key then hq.Style[entry.Key] or 1 else hq.Layout
            local locked = level < entry.Option.UnlockLevel
            local active = current == entry.Index
            entry.Button.Text = if locked then "\u{1F512} Taso " .. entry.Option.UnlockLevel else entry.Option.Name
            entry.Button.BackgroundColor3 = if active then T.GreenBg else T.Tile
            entry.Button.TextColor3 = if active then T.Green elseif locked then T.Muted else T.Text
        end
    end
    for _, key in { "HQ", "Level" } do
        ClientState.observe(key, refresh)
    end

    return { render = refresh }
end

return Section
