--!strict
-- Portuguese texts of the offline earnings (CompanyService pays them, OfflineController shows the
-- "while you were away" card). Merged into br_locale by Shared/Locale.

return {
    ["offline.title"] = "Enquanto você estava fora",
    ["offline.body"] = "Seus fiscais ({n}) continuaram multando por {time}.",
    ["offline.body_capped"] = "Seus fiscais ({n}) continuaram multando por {time} (máx. {hours} h).",
    ["offline.rate"] = "Ganho offline: {percent}% do normal",
    ["offline.rate_hint"] = "Ganho offline {percent}% · Passe Night Shift Crew: 100% por 8 h",
    ["offline.collect"] = "Coletar",
    ["offline.hours"] = "{h} h {m} min",
    ["offline.minutes"] = "{m} min",
    ["tx.offline"] = "Trabalho offline ({n} fiscais)",
}
