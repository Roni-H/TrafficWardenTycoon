--!strict
-- French texts of the skateboard / e-scooter (RideController, RideService), the movable
-- computer desk (BuildController, HQService) and "get out of the car first" (ViolationService).
-- Shared/Locale merges this pack into fr_locale. {words} in braces are filled in by the game.

return {
    ["reason.in_vehicle"] = "Sors d'abord de la voiture",
    ["ride.Skateboard"] = "Skateboard",
    ["ride.Scooter"] = "Trottinette",
    ["ride.locked"] = "{name} \u{b7} Niv {level}",
    ["ride.get_off"] = "Descendre",
    ["ride.lv"] = "Niv. {level}",
    ["ride.reason.seated"] = "Impossible de rouler assis",
    ["ride.reason.parkour"] = "Le Sky Runner se grimpe à pied",
    ["ride.reason.moving"] = "Arrête-toi d'abord pour changer de véhicule",
    ["hq.item.ComputerDesk"] = "Bureau de l'ordinateur",
    ["hq.desc.ComputerDesk"] = "L'ordinateur de ton entreprise. Fais-le glisser pour le déplacer, R le tourne.",
    ["hq.reason.computer_ground"] = "L'ordinateur reste au rez-de-chaussée",
    ["build.computer_fixed"] = "L'ordinateur ne se vend pas, il se déplace",
}
