--!nonstrict
-- Settings: company name and logo, permissions and notifications.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local K = Locale.token

local Section = { Id = "Settings", Name = K("section.Settings"), Icon = "\u{2699}\u{FE0F}" }

local PERMISSIONS = {
    { Key = "SupervisorComplaints", Title = K("company.supervisor"), Description = K("company.supervisor_desc") },
    { Key = "EmployeesUseVehicles", Title = K("company.use_vehicles"), Description = K("company.use_vehicles_desc") },
}
local NOTIFICATIONS = {
    { Key = "NotifyComplaints", Title = K("company.n_complaints"), Description = K("company.n_complaints_desc") },
    { Key = "NotifyVehicles", Title = K("company.n_vehicles"), Description = K("company.n_vehicles_desc") },
    { Key = "NotifyDailyReport", Title = K("company.n_report"), Description = K("company.n_report_desc") },
}

function Section.build(page, ctx)
    local Ui, Config = ctx.Ui, ctx.Config
    local C = Config.Company
    local T = Ui.Theme
    local scroll = Ui.scroll(page)
    Ui.padding(scroll, 22, 26)
    Ui.header(scroll, K("section.Settings"), K("company.subtitle"), 1)

    -- Name + logo
    local identity = Ui.card(scroll, { LayoutOrder = 2 })
    Ui.sectionTitle(identity, K("company.identity"), 0)
    local nameRow = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 38), LayoutOrder = 1, Parent = identity })
    local preview = Ui.new("Frame", { Size = UDim2.fromOffset(38, 38), BorderSizePixel = 0, Parent = nameRow })
    Ui.corner(preview, 10)
    local previewIcon = Ui.text(preview, "", 20, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
    local nameBox = Ui.new("TextBox", {
        Position = UDim2.fromOffset(48, 0),
        Size = UDim2.new(1, -170, 1, 0),
        BackgroundColor3 = T.Tile,
        BorderSizePixel = 0,
        ClearTextOnFocus = false,
        Font = Enum.Font.GothamBold,
        PlaceholderText = C.DefaultName,
        PlaceholderColor3 = T.Muted,
        Text = "",
        TextSize = 15,
        TextColor3 = T.Text,
        Parent = nameRow,
    })
    Ui.corner(nameBox, 10)
    Ui.stroke(nameBox)
    Ui.button(nameRow, K("company.save_name"), function()
        ctx.action("rename", { name = nameBox.Text })
    end, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0, 110, 1, 0),
        TextSize = 13,
        BackgroundColor3 = T.BlueBg,
        TextColor3 = T.Blue,
    })

    local current = { icon = 1, color = 1 }
    local iconRow = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 2, Parent = identity })
    Ui.list(iconRow, 8, Enum.FillDirection.Horizontal)
    local iconButtons = {}
    for index, icon in C.LogoIcons do
        local button = Ui.button(iconRow, icon, function()
            ctx.action("setLogo", { icon = index, color = current.color })
        end, { Size = UDim2.fromOffset(40, 40), TextSize = 20, LayoutOrder = index })
        iconButtons[index] = button
    end
    local colorRow = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 32), LayoutOrder = 3, Parent = identity })
    Ui.list(colorRow, 8, Enum.FillDirection.Horizontal)
    local colorButtons = {}
    for index, color in C.LogoColors do
        local button = Ui.new("TextButton", {
            Size = UDim2.fromOffset(32, 32),
            BackgroundColor3 = color,
            BorderSizePixel = 0,
            Text = "",
            LayoutOrder = index,
            Parent = colorRow,
        })
        Ui.corner(button, 16)
        colorButtons[index] = Ui.stroke(button, Color3.new(1, 1, 1), 0)
        button.Activated:Connect(function()
            ctx.action("setLogo", { icon = current.icon, color = index })
        end)
    end

    -- Permissions
    Ui.sectionTitle(scroll, K("company.permissions"), 3)
    local ownerRow = Ui.card(scroll, { LayoutOrder = 4 })
    Ui.row(ownerRow, K("company.owner"), Locale.format("{name} \u{b7} {text}", { name = ctx.Player.DisplayName, text = K("company.full_rights") }))
    local toggles = {}
    local order = 5
    for _, option in PERMISSIONS do
        toggles[option.Key] = Ui.toggle(scroll, option.Title, option.Description, function(value)
            ctx.action("setSetting", { key = option.Key, value = value })
        end, order)
        order += 1
    end

    -- Notifications
    Ui.sectionTitle(scroll, K("company.notifications"), order)
    order += 1
    for _, option in NOTIFICATIONS do
        toggles[option.Key] = Ui.toggle(scroll, option.Title, option.Description, function(value)
            ctx.action("setSetting", { key = option.Key, value = value })
        end, order)
        order += 1
    end

    return {
        render = function(s)
            current.icon, current.color = s.LogoIcon, s.LogoColor
            preview.BackgroundColor3 = C.LogoColors[s.LogoColor] or C.LogoColors[1]
            previewIcon.Text = C.LogoIcons[s.LogoIcon] or C.LogoIcons[1]
            if not nameBox:IsFocused() then
                nameBox.Text = s.Name
            end
            for index, button in iconButtons do
                button.BackgroundColor3 = if index == s.LogoIcon then T.BlueBg else T.Tile
            end
            for index, stroke in colorButtons do
                stroke.Thickness = if index == s.LogoColor then 3 else 0
            end
            for key, set in toggles do
                set(s.Settings[key] == true)
            end
        end,
    }
end

return Section
