--!strict
-- Filipino texts of the offline earnings (CompanyService pays them, OfflineController shows the
-- "while you were away" card). Merged into ph_locale by Shared/Locale.

return {
    ["offline.title"] = "Habang wala ka",
    ["offline.body"] = "Patuloy na nagtiket ang {n} warden mo nang {time}.",
    ["offline.body_capped"] = "Patuloy na nagtiket ang {n} warden mo nang {time} (max {hours} oras).",
    ["offline.rate"] = "Offline na kita: {percent}% ng normal",
    ["offline.rate_hint"] = "Offline na kita {percent}% · Night Shift Crew pass: 100% nang 8 oras",
    ["offline.collect"] = "Kunin",
    ["offline.hours"] = "{h} oras {m} min",
    ["offline.minutes"] = "{m} min",
    ["tx.offline"] = "Offline na trabaho ({n} warden)",
}
