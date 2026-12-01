--!strict
-- Finnish texts of the offline earnings (CompanyService pays them, OfflineController shows the
-- "while you were away" card). Merged into fi_locale by Shared/Locale.

return {
    ["offline.title"] = "Sillä aikaa kun olit poissa",
    ["offline.body"] = "Valvojasi ({n}) kirjoittivat sakkoja {time}.",
    ["offline.body_capped"] = "Valvojasi ({n}) kirjoittivat sakkoja {time} (enintään {hours} h).",
    ["offline.rate"] = "Offline-palkka: {percent} % normaalista",
    ["offline.rate_hint"] = "Offline-palkka {percent} % · Night Shift Crew -passi: 100 % 8 h ajan",
    ["offline.collect"] = "Kerää",
    ["offline.hours"] = "{h} h {m} min",
    ["offline.minutes"] = "{m} min",
    ["tx.offline"] = "Offline-työ ({n} valvojaa)",
}
