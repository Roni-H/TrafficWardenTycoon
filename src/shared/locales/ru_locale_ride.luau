--!strict
-- Russian texts of the skateboard / e-scooter (RideController, RideService), the movable
-- computer desk (BuildController, HQService) and "get out of the car first" (ViolationService).
-- Shared/Locale merges this pack into ru_locale. {words} in braces are filled in by the game.

return {
    ["reason.in_vehicle"] = "Сначала выйди из машины",
    ["ride.Skateboard"] = "Скейтборд",
    ["ride.Scooter"] = "Электросамокат",
    ["ride.locked"] = "{name} \u{b7} Ур. {level}",
    ["ride.get_off"] = "Слезть",
    ["ride.lv"] = "Ур. {level}",
    ["ride.reason.seated"] = "Нельзя ехать сидя",
    ["ride.reason.parkour"] = "На Sky Runner забираются пешком",
    ["ride.reason.moving"] = "Сначала остановись, чтобы сменить транспорт",
    ["hq.item.ComputerDesk"] = "Стол с компьютером",
    ["hq.desc.ComputerDesk"] = "Компьютер твоей компании. Перетащи, чтобы переставить, R поворачивает.",
    ["hq.reason.computer_ground"] = "Компьютер стоит только на первом этаже",
    ["build.computer_fixed"] = "Компьютер нельзя продать, только переставить",
}
