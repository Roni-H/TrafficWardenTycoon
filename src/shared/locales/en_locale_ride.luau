--!strict
-- English texts of the skateboard / e-scooter (RideController, RideService), the movable
-- computer desk (BuildController, HQService) and "get out of the car first" (ViolationService).
-- Shared/Locale merges this pack into en_locale. {words} in braces are filled in by the game.

return {
    ["reason.in_vehicle"] = "Get out of the car first",
    ["ride.Skateboard"] = "Skateboard",
    ["ride.Scooter"] = "E-scooter",
    ["ride.locked"] = "{name} \u{b7} Lv {level}",
    ["ride.get_off"] = "Get off",
    ["ride.lv"] = "Lv {level}",
    ["ride.reason.seated"] = "You can't ride while sitting",
    ["ride.reason.parkour"] = "Sky Runner is climbed on foot",
    ["ride.reason.moving"] = "Stop first to switch rides",
    ["hq.item.ComputerDesk"] = "Computer desk",
    ["hq.desc.ComputerDesk"] = "Your company computer. Drag it to move it, R turns it.",
    ["hq.reason.computer_ground"] = "The computer stays on the ground floor",
    ["build.computer_fixed"] = "The computer can't be sold, only moved",
}
