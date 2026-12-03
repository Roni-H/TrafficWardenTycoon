--!strict
-- Finnish texts of uncle's secrets (see en_locale_secrets).

return {
    ["secret.Safe.name"] = "Sedän vanha kassakaappi",
    ["secret.Dig.name"] = "Sedän rasti",
    ["secret.Vault.name"] = "Sedän holvi",

    ["secret.label.locked"] = "\u{1F512} TASO {level}",
    ["secret.label.needs_key"] = "\u{1F511} TARVITSEE AVAIMEN",
    ["secret.label.ready"] = "\u{1F513} AVAA MINUT!",
    ["secret.label.dig"] = "\u{26CF}\u{FE0F} KAIVA TÄSTÄ!",
    ["secret.Dig.progress"] = "Kaivetaan... {n}/{max}",

    ["secret.prompt.inspect"] = "Katso tarkemmin",
    ["secret.prompt.open"] = "Avaa",
    ["secret.prompt.dig"] = "Kaiva",

    ["secret.Safe.locked"] = "Tiukasti lukossa. Lapussa lukee: \"Vain tason {level} pysäköinninvalvojalle.\" (Sinä: taso {now})",
    ["secret.Dig.locked"] = "Tänne on haudattu jotain... Maa on liian kova tasoon {level} asti. (Sinä: taso {now})",
    ["secret.Vault.locked"] = "Avain sopii! Mutta lukko kääntyy vain tason {level} valvojalle. (Sinä: taso {now})",
    ["secret.Vault.needs_key"] = "Kultainen avaimenreikä. Setä piilotti avaimen jonnekin ulos...",

    ["secret.Safe.ready"] = "Taso {level}! Sedän vanha kassakaappi aukeaa nyt. Mene toimiston ovelle!",
    ["secret.Dig.ready"] = "Etupihallesi ilmestyi juuri punainen rasti! Setä hautasi sinne jotain. Mene kaivamaan!",
    ["secret.Vault.ready"] = "Sedän holvi yläkerrassa aukeaa nyt sinulle!",

    ["secret.Safe.open_title"] = "Kassakaappi on auki!",
    ["secret.Safe.found"] = "Sisällä: {money}, 2x rahaboosti (10 min) ja vanha kartta...",
    ["secret.Safe.next"] = "Sedän kartassa on rasti etupihallasi kadun vieressä. Se tulee esiin tasolla {level}!",
    ["secret.Dig.open_title"] = "Haudattu aarre!",
    ["secret.Dig.found"] = "Sisällä: {money}, TREASURE HUNTER -nimikyltti ja kultainen avain!",
    ["secret.Dig.next"] = "Avaimen lapussa lukee: \"Holvi yläkerrassa.\" Kasvata toimistoosi 2. kerros!",
    ["secret.Vault.open_title"] = "Sedän holvi!",
    ["secret.Vault.found"] = "Sisällä: {money}, 2x rahaboosti (20 min) ja Sedän kulta -aura!",
    ["secret.Vault.next"] = "Sedän viimeinen lappu: \"Tämä kaupunki kätkee muutakin kuin parkkisakkoja...\"",

    ["secret.locked"] = "Ei vielä: tämä aukeaa tasolla {level}.",
    ["secret.needs_key"] = "Tarvitset ensin sedän kultaisen avaimen.",
    ["hq.reason.secret"] = "Tänne on haudattu jotain (sedän rasti)",
    ["secret.too_far"] = "Mene lähemmäs.",

    ["gear.exclusive_secret"] = "Piilossa sedän salaisuuksissa toimistollasi",
    ["gear.TagTreasure"] = "Aarteenmetsästäjä",
    ["gear.AuraGold"] = "Sedän kulta",
    ["shop.get_secret"] = "\u{1F5DD}\u{FE0F} Sedän salaisuus",
    -- extras (GameSettings Secret*)
    ["secret.label.progress"] = "{name} · Sinä: {now}/{level}",
    ["assistant.secret.1"] = "Näetkö tuon ruosteisen kassakaapin oven vieressä? Setäsi ei koskaan kertonut kenellekään, mitä sen sisällä on.",
    ["assistant.secret.2"] = "Hän sanoi aina, että vain oikea ammattilainen saa sen auki. Katso lukkoa – ja jatka sakkojen kirjoittamista!",
    ["goal.secret.Safe"] = "Avaa sedän kassakaappi oven vieressä!",
    ["goal.secret.Dig"] = "Kaiva sedän rasti esiin etupihalta!",
    ["goal.secret.Vault"] = "Avaa sedän holvi yläkerrassa!",
    ["secret.announce.Safe"] = "🔓 {name} avasi sedän vanhan kassakaapin!",
    ["secret.announce.Dig"] = "💰 {name} kaivoi esiin sedän haudatun aarteen!",
    ["secret.announce.Vault"] = "🏦 {name} avasi sedän salaisen holvin!",
}
