--!strict
--[[
    Secrets - uncle's secrets: three milestones at the own office that keep a mystery going
    (rules and rewards: Config.Secrets, server: SecretService, client: SecretController).

        Safe    an old safe beside the front door, there from the start with a padlock and
                "Level 10" on it. Inside: cash, a money boost and uncle's map.
        Dig     the map's X on the front yard (HQCatalog.SecretZone), shows once the safe is
                open and the level is reached. Dig it up with
                a few holds of E: a chest with cash, a nametag and the golden key.
        Vault   a vault on the 2nd storey's front gallery (shows with the 2nd storey). Opens
                with the golden key at its level: cash, a boost and a gold aura.

    Secrets.status(id, level, opened, floors)  "Hidden" | "Locked" | "NeedsKey" | "Ready" | "Open"
    Secrets.point(id, level)   where it stands: an offset from HQCatalog.Origin (x along the
                               street, y up, -z towards the street), like Onboarding.kitPoint
    Secrets.claims(level)      the ground spots HQExterior keeps free (x, z from the back wall)
]]

local Config = require(script.Parent.Config)
local HQCatalog = require(script.Parent.HQCatalog)
local HQLayout = require(script.Parent.HQLayout)

local Secrets = {}

Secrets.ORDER = {} :: { string }
Secrets.BY_ID = {} :: { [string]: any }
for index, definition in Config.Secrets.List do
    Secrets.ORDER[index] = definition.Id
    Secrets.BY_ID[definition.Id] = definition
end

-- Footprints (studs) of the pieces, so HQExterior can keep them free.
Secrets.SAFE_SIZE = Vector3.new(4, 5, 3.4) * (Config.Secrets.SafeScale or 1)
Secrets.DIG_SIZE = Vector3.new(7, 3, 7)
-- The vault stands in the 2nd storey's front corner right of the atrium's hole, its door
-- towards the stairs, in the part HQLayout keeps free (HQCatalog.VaultKeep). The middle of
-- that zone; z from the stage's front wall (the box is 4.4 long along z once turned).
local VAULT_X = (HQCatalog.VaultKeep.X + HQCatalog.VaultKeep.W / 2) * HQCatalog.CellSize
local VAULT_FROM_FRONT = 4.2 -- clear of the front wall (the last usable cell ends 2 studs before it)
-- The X on the front yard's grass, in its corner on the -x side by the street: the middle of
-- HQCatalog.SecretZone, which HQLayout keeps free of the player's yard items.
local zone = HQCatalog.SecretZone
local DIG_X = (zone.X + zone.W / 2) * HQCatalog.CellSize
local DIG_Z = (zone.Z + zone.D / 2) * HQCatalog.CellSize

local function depthFor(level: number): number
    return HQCatalog.Stages[HQLayout.stageFor(level)].Depth
end

-- Ground spots as { X, Z, Size } in HQExterior's coordinates (z from the back wall).
local function safeSpot(level: number)
    return 12, depthFor(level) + 3.2 -- clear of the porch post by the door
end

function Secrets.point(id: string, level: number): Vector3?
    if id == "Safe" then
        local x, z = safeSpot(level)
        return Vector3.new(x, 0, -z)
    elseif id == "Dig" then
        return Vector3.new(DIG_X, 0, -DIG_Z)
    elseif id == "Vault" then
        if HQLayout.floorsFor(level) < 2 then
            return nil
        end
        return Vector3.new(VAULT_X, HQCatalog.floorY(2), -(depthFor(level) - VAULT_FROM_FRONT))
    end
    return nil
end

function Secrets.claims(level: number)
    local x, z = safeSpot(level)
    return {
        { X = x, Z = z, Size = Secrets.SAFE_SIZE },
        { X = DIG_X, Z = DIG_Z, Size = Secrets.DIG_SIZE },
    }
end

function Secrets.previous(id: string): string?
    local definition = Secrets.BY_ID[id]
    if not definition then
        return nil
    end
    local index = table.find(Secrets.ORDER, id) :: number
    return Secrets.ORDER[index - 1]
end

-- Hidden: not there yet. Locked: there, the level is too low. NeedsKey: the vault before
-- the chest is dug up. Ready: can be opened now. Open: done.
function Secrets.status(id: string, level: number, opened: { [string]: boolean }?): string
    opened = opened or {}
    local definition = Secrets.BY_ID[id]
    if not definition then
        return "Hidden"
    end
    if (opened :: any)[id] then
        return "Open"
    end
    if Secrets.point(id, level) == nil then
        return "Hidden"
    end
    local before = Secrets.previous(id)
    if id == "Dig" and ((before and not (opened :: any)[before]) or level < definition.Level) then
        -- the X is on uncle's map (in the safe), and it only shows up at its level: then it
        -- appears all at once, ready to dig, with a notification (SecretController)
        return "Hidden"
    end
    if id == "Vault" and before and not (opened :: any)[before] then
        return "NeedsKey"
    end
    if level < definition.Level then
        return "Locked"
    end
    return "Ready"
end

-- The next secret not opened yet (nil when all are open).
function Secrets.nextId(opened: { [string]: boolean }?): string?
    for _, id in Secrets.ORDER do
        if not (opened and opened[id]) then
            return id
        end
    end
    return nil
end

return Secrets
