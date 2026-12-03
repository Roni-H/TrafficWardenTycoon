--!strict
-- Filipino texts of uncle's secrets (see en_locale_secrets).

return {
    ["secret.Safe.name"] = "Lumang kaha ni Tito",
    ["secret.Dig.name"] = "Ang X ni Tito",
    ["secret.Vault.name"] = "Ang vault ni Tito",

    ["secret.label.locked"] = "\u{1F512} LEVEL {level}",
    ["secret.label.needs_key"] = "\u{1F511} KAILANGAN NG SUSI",
    ["secret.label.ready"] = "\u{1F513} BUKSAN MO AKO!",
    ["secret.label.dig"] = "\u{26CF}\u{FE0F} HUKAY DITO!",
    ["secret.Dig.progress"] = "Naghuhukay... {n}/{max}",

    ["secret.prompt.inspect"] = "Tingnan nang malapitan",
    ["secret.prompt.open"] = "Buksan",
    ["secret.prompt.dig"] = "Hukayin",

    ["secret.Safe.locked"] = "Mahigpit na nakakandado. May sulat: \"Para lang sa warden na level {level}.\" (Ikaw: level {now})",
    ["secret.Dig.locked"] = "May nakabaon dito... Masyadong matigas ang lupa hanggang level {level}. (Ikaw: level {now})",
    ["secret.Vault.locked"] = "Kasya ang susi! Pero umiikot lang ang kandado sa level {level}. (Ikaw: level {now})",
    ["secret.Vault.needs_key"] = "Gintong butas ng susi. Itinago ni Tito ang susi sa labas...",

    ["secret.Safe.ready"] = "Level {level}! Mabubuksan na ang lumang kaha ni Tito. Pumunta sa pinto ng opisina!",
    ["secret.Dig.ready"] = "May pulang X na lumitaw sa harapang bakuran mo! May ibinaon doon si Tito. Hukayin mo!",
    ["secret.Vault.ready"] = "Bukas na para sa iyo ang vault ni Tito sa itaas!",

    ["secret.Safe.open_title"] = "Bukas na ang kaha!",
    ["secret.Safe.found"] = "Laman: {money}, 2x money boost (10 min) at isang lumang mapa...",
    ["secret.Safe.next"] = "May X sa mapa ni Tito sa harapang bakuran mo, malapit sa kalye. Lalabas ito sa level {level}!",
    ["secret.Dig.open_title"] = "Nakabaong kayamanan!",
    ["secret.Dig.found"] = "Laman: {money}, ang TREASURE HUNTER nametag at gintong susi!",
    ["secret.Dig.next"] = "Sabi ng tag sa susi: \"Ang vault sa itaas.\" Bigyan ng 2nd floor ang opisina mo!",
    ["secret.Vault.open_title"] = "Ang vault ni Tito!",
    ["secret.Vault.found"] = "Laman: {money}, 2x money boost (20 min) at ang aura na Ginto ni Tito!",
    ["secret.Vault.next"] = "Huling sulat ni Tito: \"Mas marami pang itinatago ang lungsod na ito kaysa parking ticket...\"",

    ["secret.locked"] = "Hindi pa: bubukas ito sa level {level}.",
    ["secret.needs_key"] = "Kailangan mo muna ang gintong susi ni Tito.",
    ["hq.reason.secret"] = "May nakabaon dito (X ni Tito)",
    ["secret.too_far"] = "Lumapit ka pa.",

    ["gear.exclusive_secret"] = "Nakatago sa mga sikreto ni Tito sa opisina mo",
    ["gear.TagTreasure"] = "Treasure Hunter",
    ["gear.AuraGold"] = "Ginto ni Tito",
    ["shop.get_secret"] = "\u{1F5DD}\u{FE0F} Sikreto ni Tito",
    -- extras (GameSettings Secret*)
    ["secret.label.progress"] = "{name} · Ikaw: {now}/{level}",
    ["assistant.secret.1"] = "Kita mo ba 'yung kalawanging kaha sa tabi ng pinto? Hindi kailanman sinabi ng tito mo kung ano ang laman nito.",
    ["assistant.secret.2"] = "Lagi niyang sinasabi na tunay na pro lang ang makakabukas nito. Tingnan mo ang kandado – at ituloy ang pag-ticket!",
    ["goal.secret.Safe"] = "Buksan ang kaha ni Tito sa tabi ng pinto!",
    ["goal.secret.Dig"] = "Hukayin ang X ni Tito sa harapang bakuran!",
    ["goal.secret.Vault"] = "Buksan ang vault ni Tito sa itaas!",
    ["secret.announce.Safe"] = "🔓 Binuksan ni {name} ang lumang kaha ni Tito!",
    ["secret.announce.Dig"] = "💰 Nahukay ni {name} ang nakabaong kayamanan ni Tito!",
    ["secret.announce.Vault"] = "🏦 Binuksan ni {name} ang sikretong vault ni Tito!",
}
