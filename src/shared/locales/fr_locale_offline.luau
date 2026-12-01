--!strict
-- French texts of the offline earnings (CompanyService pays them, OfflineController shows the
-- "while you were away" card). Merged into fr_locale by Shared/Locale.

return {
    ["offline.title"] = "Pendant ton absence",
    ["offline.body"] = "Tes agents ({n}) ont continué à verbaliser pendant {time}.",
    ["offline.body_capped"] = "Tes agents ({n}) ont continué à verbaliser pendant {time} (max {hours} h).",
    ["offline.rate"] = "Gain hors ligne : {percent} % du normal",
    ["offline.rate_hint"] = "Gain hors ligne {percent} % · Pass Night Shift Crew : 100 % pendant 8 h",
    ["offline.collect"] = "Récupérer",
    ["offline.hours"] = "{h} h {m} min",
    ["offline.minutes"] = "{m} min",
    ["tx.offline"] = "Travail hors ligne ({n} agents)",
}
