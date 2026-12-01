--!strict
-- Russian texts of the offline earnings (CompanyService pays them, OfflineController shows the
-- "while you were away" card). Merged into ru_locale by Shared/Locale.

return {
    ["offline.title"] = "Пока тебя не было",
    ["offline.body"] = "Твои инспекторы ({n}) выписывали штрафы {time}.",
    ["offline.body_capped"] = "Твои инспекторы ({n}) выписывали штрафы {time} (макс. {hours} ч).",
    ["offline.rate"] = "Офлайн-доход: {percent}% от обычного",
    ["offline.rate_hint"] = "Офлайн-доход {percent}% · Пропуск Night Shift Crew: 100% на 8 ч",
    ["offline.collect"] = "Забрать",
    ["offline.hours"] = "{h} ч {m} мин",
    ["offline.minutes"] = "{m} мин",
    ["tx.offline"] = "Работа офлайн (инспекторов: {n})",
}
