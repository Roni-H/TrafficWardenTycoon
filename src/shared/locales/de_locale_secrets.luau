--!strict
-- German texts of uncle's secrets (see en_locale_secrets).

return {
    ["secret.Safe.name"] = "Onkels alter Tresor",
    ["secret.Dig.name"] = "Onkels Kreuz",
    ["secret.Vault.name"] = "Onkels Tresorraum",

    ["secret.label.locked"] = "\u{1F512} LEVEL {level}",
    ["secret.label.needs_key"] = "\u{1F511} BRAUCHT EINEN SCHLÜSSEL",
    ["secret.label.ready"] = "\u{1F513} ÖFFNE MICH!",
    ["secret.label.dig"] = "\u{26CF}\u{FE0F} HIER GRABEN!",
    ["secret.Dig.progress"] = "Graben... {n}/{max}",

    ["secret.prompt.inspect"] = "Genauer ansehen",
    ["secret.prompt.open"] = "Öffnen",
    ["secret.prompt.dig"] = "Graben",

    ["secret.Safe.locked"] = "Fest verschlossen. Auf einem Zettel steht: \"Nur für Politessen ab Level {level}.\" (Du: Level {now})",
    ["secret.Dig.locked"] = "Hier ist etwas vergraben... Der Boden ist bis Level {level} zu hart. (Du: Level {now})",
    ["secret.Vault.locked"] = "Der Schlüssel passt! Aber das Schloss dreht sich erst ab Level {level}. (Du: Level {now})",
    ["secret.Vault.needs_key"] = "Ein goldenes Schlüsselloch. Onkel hat den Schlüssel irgendwo draußen versteckt...",

    ["secret.Safe.ready"] = "Level {level}! Onkels alter Tresor lässt sich jetzt öffnen. Geh zur Bürotür!",
    ["secret.Dig.ready"] = "Auf deinem Vorgarten ist gerade ein rotes Kreuz aufgetaucht! Onkel hat dort etwas vergraben. Grab es aus!",
    ["secret.Vault.ready"] = "Onkels Tresorraum oben öffnet sich jetzt für dich!",

    ["secret.Safe.open_title"] = "Der Tresor ist offen!",
    ["secret.Safe.found"] = "Darin: {money}, ein 2x-Geldboost (10 Min.) und eine alte Karte...",
    ["secret.Safe.next"] = "Auf Onkels Karte ist ein Kreuz in deinem Vorgarten an der Straße. Es taucht ab Level {level} auf!",
    ["secret.Dig.open_title"] = "Vergrabener Schatz!",
    ["secret.Dig.found"] = "Darin: {money}, das Namensschild TREASURE HUNTER und ein goldener Schlüssel!",
    ["secret.Dig.next"] = "Am Schlüssel hängt ein Zettel: \"Der Tresorraum oben.\" Bau deinem Büro einen 2. Stock!",
    ["secret.Vault.open_title"] = "Onkels Tresorraum!",
    ["secret.Vault.found"] = "Darin: {money}, ein 2x-Geldboost (20 Min.) und die Aura Onkels Gold!",
    ["secret.Vault.next"] = "Onkels letzter Zettel: \"Diese Stadt verbirgt mehr als Strafzettel...\"",

    ["secret.locked"] = "Noch nicht: das öffnet sich ab Level {level}.",
    ["secret.needs_key"] = "Du brauchst zuerst Onkels goldenen Schlüssel.",
    ["hq.reason.secret"] = "Hier ist etwas vergraben (Onkels Kreuz)",
    ["secret.too_far"] = "Geh näher heran.",

    ["gear.exclusive_secret"] = "Versteckt in Onkels Geheimnissen an deinem Büro",
    ["gear.TagTreasure"] = "Schatzsucher",
    ["gear.AuraGold"] = "Onkels Gold",
    ["shop.get_secret"] = "\u{1F5DD}\u{FE0F} Onkels Geheimnis",
    -- extras (GameSettings Secret*)
    ["secret.label.progress"] = "{name} · Du: {now}/{level}",
    ["assistant.secret.1"] = "Siehst du den rostigen Tresor an der Tür? Dein Onkel hat nie jemandem verraten, was drin ist.",
    ["assistant.secret.2"] = "Er sagte immer, nur ein echter Profi bekommt ihn auf. Schau dir das Schloss an – und schreib weiter Strafzettel!",
    ["goal.secret.Safe"] = "Öffne Onkels Tresor an der Tür!",
    ["goal.secret.Dig"] = "Grab Onkels Kreuz im Vorgarten aus!",
    ["goal.secret.Vault"] = "Öffne Onkels Tresorraum oben!",
    ["secret.announce.Safe"] = "🔓 {name} hat Onkels alten Tresor geöffnet!",
    ["secret.announce.Dig"] = "💰 {name} hat Onkels vergrabenen Schatz ausgegraben!",
    ["secret.announce.Vault"] = "🏦 {name} hat Onkels geheimen Tresorraum geöffnet!",
}
