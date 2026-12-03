--!nonstrict
--[[
    All RemoteEvents / RemoteFunctions live here. The server creates them the first time
    this module is required; the client waits for them.

    To add a remote: append its name to REMOTE_NAMES, then use
        Remotes.get("Name"):FireClient(...)      -- server -> client
        Remotes.get("Name").OnServerEvent        -- client -> server (ALWAYS validate arguments!)

    To add a request/response call: append its name to FUNCTION_NAMES, then use
        Remotes.getFunction("Name").OnServerInvoke = fn   -- server (ALWAYS validate arguments!)
        Remotes.getFunction("Name"):InvokeServer(...)     -- client
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"

local REMOTE_NAMES = {
    "Notify", -- server -> client: (message: Locale token)
    "LevelUp", -- server -> client: (level: number)
    "PhoneOpenCase", -- server -> client: (plate: string) warden pressed "Inspect" at a car
    "StateUpdate", -- server -> client: (patch: { [key]: value }), see StateService
    "CompanyOpen", -- server -> client: () player used the office computer
    "InspectOpen", -- server -> client: (plate: string) player pressed Inspect at a car
    "PartyInvite", -- server -> client: ({ UserId, Name, CompanyName, Role, Seconds, CrossServer? }) someone invites you (CrossServer: from another server, accepting teleports you)
    "DailyRewardOpen", -- server -> client: (state) show the daily reward window
    "StarterPackOpen", -- server -> client: () show the starter pack offer
    "Parkour", -- server -> client: (kind: "start" | "checkpoint" | "finish" | "leave", info) see ParkourService
    "AdminCodesOpen", -- server -> client: () an admin typed /codes (see AdminService)
    "VehicleExit", -- client -> server: () get out of the car you sit in (see VehicleService)
    "RideTrick", -- client -> server: (kind: string) a skateboard trick to show everyone (see RideService)
    "Milestone", -- server -> client: ({ Tickets, Money, Next? }) a lifetime-ticket milestone was reached (see MilestoneService)
}

-- Work phone (see ViolationService). Every call returns plain tables; a `reason` is always
-- a Locale token, never a ready text.
local FUNCTION_NAMES = {
    "PhoneScan", -- () -> record? : nearest car within the ScanDistance stat (ANPR)
    "PhoneLookup", -- (plate: string) -> record?
    "PhonePhoto", -- (plate: string) -> { ok, photos? , reason? }
    "PhoneClear", -- (plate: string) -> { ok, reason?, penalty? } : mark a car as legally parked
    "PhoneTicket", -- (plate: string, violationId: string) -> { ok, ...ticket | reason }
    "StateGet", -- () -> full state? (nil until the player's data has loaded)
    -- Company computer (see CompanyService).
    "CompanyGet", -- () -> snapshot?
    "CompanyAction", -- (action: string, args: table) -> { ok, reason?, snapshot? }
    "HQAction", -- (action: string, args: table) -> { ok, reason?, id? }, see HQService
    -- Player settings (see SettingsService / Config.PlayerSettings).
    "SettingsGet", -- () -> settings table? (nil until the player's data has loaded)
    "SettingsSet", -- (key: string, value: any) -> boolean
    -- Patrol car (see GearService).
    "GearCall", -- (action: "callCar" | "dismissCar") -> { ok, reason? }
    "TutorialSkip", -- () -> boolean, ends the new-player guide (see TutorialService)
    "AssistantGraduate", -- () -> boolean, Sgt. Max said goodbye after the guide (see TutorialService)
    "StayOffer", -- (action: "get" | "claim") -> { Available, Worth, Minutes, Multiplier } | { ok } (see MonetizationService)
    "OfflineEarnings", -- () -> { Seconds, Amount, Staff, Capped }? once per report (see MonetizationService)
    "OpenSecret", -- (id: string) -> { ok, reason?, digs?, opened? } uncle's secrets (see SecretService)
    "RepairSign", -- () -> { ok, reason? } guide step Repair: buy the new company sign (see TutorialService)
    "QuestSkip", -- (questId: string) -> { ok, reason? } (see GoalService)
    "TaskAction", -- (action: "pin", taskId: string) -> { ok, reason? } (see TaskService)
    "StoreBuy", -- (itemId: string) -> { ok, reason?, prompted? } Robux store (see MonetizationService)
    "InspectCar", -- (plate: string) -> view? : the simple inspection panel (see ViolationService)
    "QuickDecide", -- (plate: string, choice: violationId | "Legal") -> { ok, ... }
    "DriverResponse", -- (plate: string, choice: "Stand" | "LetGo") -> { ok, Outcome?, Amount?, Xp? } see DriverService
    "RideToggle", -- (kind: "Skateboard" | "Scooter" | nil) -> { ok, reason?, riding? } see RideService
    "PartyAction", -- (action, args) -> { ok, reason? } see PartyService
    "DailyClaim", -- () -> { ok, reason?, day?, reward? } see DailyService
    "StarterPackBuy", -- () -> { ok, reason? } see StarterPackService
    "RedeemCode", -- (code: string) -> { ok, reason? } see CodeService
    "AdminCodes", -- (action: string, args: table) -> { ok, reason?, codes? } admins only (CodeService)
    "ParkourAction", -- (action: "checkpoint" | "leave") -> { ok, reason? } see ParkourService
    "Rebirth", -- () -> { ok, reason?, rank? } promotion, see RebirthService
}

local Remotes = {}

local folder
if RunService:IsServer() then
    folder = Instance.new("Folder")
    folder.Name = FOLDER_NAME
    for _, name in REMOTE_NAMES do
        local remote = Instance.new("RemoteEvent")
        remote.Name = name
        remote.Parent = folder
    end
    for _, name in FUNCTION_NAMES do
        local remote = Instance.new("RemoteFunction")
        remote.Name = name
        remote.Parent = folder
    end
    folder.Parent = ReplicatedStorage
else
    folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
end

function Remotes.get(name: string): RemoteEvent
    return folder:WaitForChild(name)
end

function Remotes.getFunction(name: string): RemoteFunction
    return folder:WaitForChild(name)
end

return Remotes
