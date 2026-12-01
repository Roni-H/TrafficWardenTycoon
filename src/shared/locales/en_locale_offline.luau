--!strict
-- English texts of the offline earnings (CompanyService pays them, OfflineController shows the
-- "while you were away" card). Merged into en_locale by Shared/Locale.

return {
    ["offline.title"] = "While you were away",
    ["offline.body"] = "Your wardens ({n}) kept writing tickets for {time}.",
    ["offline.body_capped"] = "Your wardens ({n}) kept writing tickets for {time} (max {hours} h).",
    ["offline.rate"] = "Offline pay: {percent}% of normal",
    ["offline.rate_hint"] = "Offline pay {percent}% · Night Shift Crew pass: 100% for 8 h",
    ["offline.collect"] = "Collect",
    ["offline.hours"] = "{h} h {m} min",
    ["offline.minutes"] = "{m} min",
    ["tx.offline"] = "Offline work ({n} wardens)",
}
