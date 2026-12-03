--!strict
-- Russian texts of uncle's secrets (see en_locale_secrets).

return {
    ["secret.Safe.name"] = "Старый сейф дяди",
    ["secret.Dig.name"] = "Крестик дяди",
    ["secret.Vault.name"] = "Хранилище дяди",

    ["secret.label.locked"] = "\u{1F512} УРОВЕНЬ {level}",
    ["secret.label.needs_key"] = "\u{1F511} НУЖЕН КЛЮЧ",
    ["secret.label.ready"] = "\u{1F513} ОТКРОЙ МЕНЯ!",
    ["secret.label.dig"] = "\u{26CF}\u{FE0F} КОПАЙ ЗДЕСЬ!",
    ["secret.Dig.progress"] = "Копаем... {n}/{max}",

    ["secret.prompt.inspect"] = "Присмотреться",
    ["secret.prompt.open"] = "Открыть",
    ["secret.prompt.dig"] = "Копать",

    ["secret.Safe.locked"] = "Заперт намертво. На записке: «Только для инспектора {level} уровня». (Ты: уровень {now})",
    ["secret.Dig.locked"] = "Здесь что-то зарыто... Земля слишком твёрдая до {level} уровня. (Ты: уровень {now})",
    ["secret.Vault.locked"] = "Ключ подходит! Но замок поворачивается только с {level} уровня. (Ты: уровень {now})",
    ["secret.Vault.needs_key"] = "Золотая замочная скважина. Дядя спрятал ключ где-то снаружи...",

    ["secret.Safe.ready"] = "Уровень {level}! Старый сейф дяди теперь откроется. Иди к двери офиса!",
    ["secret.Dig.ready"] = "На твоём переднем дворе появился красный крестик! Дядя что-то там зарыл. Копай!",
    ["secret.Vault.ready"] = "Хранилище дяди наверху теперь откроется для тебя!",

    ["secret.Safe.open_title"] = "Сейф открыт!",
    ["secret.Safe.found"] = "Внутри: {money}, буст денег x2 (10 мин) и старая карта...",
    ["secret.Safe.next"] = "На карте дяди крестик на твоём переднем дворе у улицы. Он появится на {level} уровне!",
    ["secret.Dig.open_title"] = "Зарытый клад!",
    ["secret.Dig.found"] = "Внутри: {money}, табличка TREASURE HUNTER и золотой ключ!",
    ["secret.Dig.next"] = "На бирке ключа: «Хранилище наверху». Построй офису 2-й этаж!",
    ["secret.Vault.open_title"] = "Хранилище дяди!",
    ["secret.Vault.found"] = "Внутри: {money}, буст денег x2 (20 мин) и аура «Золото дяди»!",
    ["secret.Vault.next"] = "Последняя записка дяди: «Этот город скрывает больше, чем штрафы за парковку...»",

    ["secret.locked"] = "Пока нет: это откроется на {level} уровне.",
    ["secret.needs_key"] = "Сначала нужен золотой ключ дяди.",
    ["hq.reason.secret"] = "Здесь что-то зарыто (крестик дяди)",
    ["secret.too_far"] = "Подойди ближе.",

    ["gear.exclusive_secret"] = "Спрятано в секретах дяди у твоего офиса",
    ["gear.TagTreasure"] = "Охотник за кладом",
    ["gear.AuraGold"] = "Золото дяди",
    ["shop.get_secret"] = "\u{1F5DD}\u{FE0F} Секрет дяди",
    -- extras (GameSettings Secret*)
    ["secret.label.progress"] = "{name} · Ты: {now}/{level}",
    ["assistant.secret.1"] = "Видишь ржавый сейф у двери? Твой дядя никому не говорил, что внутри.",
    ["assistant.secret.2"] = "Он всегда говорил, что открыть его сможет только настоящий профи. Глянь на замок – и продолжай выписывать штрафы!",
    ["goal.secret.Safe"] = "Открой сейф дяди у двери!",
    ["goal.secret.Dig"] = "Откопай крестик дяди на переднем дворе!",
    ["goal.secret.Vault"] = "Открой хранилище дяди наверху!",
    ["secret.announce.Safe"] = "🔓 {name} открыл старый сейф дяди!",
    ["secret.announce.Dig"] = "💰 {name} откопал клад дяди!",
    ["secret.announce.Vault"] = "🏦 {name} открыл тайное хранилище дяди!",
}
