--!strict
-- German texts of the offline earnings (CompanyService pays them, OfflineController shows the
-- "while you were away" card). Merged into de_locale by Shared/Locale.

return {
    ["offline.title"] = "Während du weg warst",
    ["offline.body"] = "Deine Politessen ({n}) haben {time} lang weiter Strafzettel geschrieben.",
    ["offline.body_capped"] = "Deine Politessen ({n}) haben {time} lang weiter Strafzettel geschrieben (max. {hours} h).",
    ["offline.rate"] = "Offline-Lohn: {percent} % vom Normalen",
    ["offline.rate_hint"] = "Offline-Lohn {percent} % · Night-Shift-Crew-Pass: 100 % für 8 h",
    ["offline.collect"] = "Einsammeln",
    ["offline.hours"] = "{h} Std. {m} Min.",
    ["offline.minutes"] = "{m} Min.",
    ["tx.offline"] = "Offline-Arbeit ({n} Politessen)",
}
