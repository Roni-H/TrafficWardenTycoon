--!strict
-- English texts of uncle's secrets: the safe, the buried chest and the vault upstairs
-- (Client SecretController, SecretService, Shared/Secrets). Merged into en_locale by
-- Shared/Locale.

return {
    ["secret.Safe.name"] = "Uncle's old safe",
    ["secret.Dig.name"] = "Uncle's X",
    ["secret.Vault.name"] = "Uncle's vault",

    -- the label over it
    ["secret.label.locked"] = "\u{1F512} LEVEL {level}",
    ["secret.label.needs_key"] = "\u{1F511} NEEDS A KEY",
    ["secret.label.ready"] = "\u{1F513} OPEN ME!",
    ["secret.label.dig"] = "\u{26CF}\u{FE0F} DIG HERE!",
    ["secret.Dig.progress"] = "Digging... {n}/{max}",

    -- E prompt
    ["secret.prompt.inspect"] = "Look closer",
    ["secret.prompt.open"] = "Open",
    ["secret.prompt.dig"] = "Dig",

    -- looking at a locked one
    ["secret.Safe.locked"] = "Locked tight. A note on it says: \"Only for a level {level} warden.\" (You: level {now})",
    ["secret.Dig.locked"] = "Something is buried here... The ground is too hard until level {level}. (You: level {now})",
    ["secret.Vault.locked"] = "The key fits! But the lock only turns for a level {level} warden. (You: level {now})",
    ["secret.Vault.needs_key"] = "A golden keyhole. Uncle hid the key somewhere outside...",

    -- it can be opened now (notification)
    ["secret.Safe.ready"] = "Level {level}! Uncle's old safe will open now. Go to your office door!",
    ["secret.Dig.ready"] = "A red X just appeared on your front yard! Uncle buried something there. Go dig!",
    ["secret.Vault.ready"] = "Uncle's vault upstairs will open for you now!",

    -- opening it (banner)
    ["secret.Safe.open_title"] = "The safe is open!",
    ["secret.Safe.found"] = "Inside: {money}, a 2x money boost (10 min) and an old map...",
    ["secret.Safe.next"] = "Uncle's map has an X on your front yard, by the street. It shows up at level {level}!",
    ["secret.Dig.open_title"] = "Buried treasure!",
    ["secret.Dig.found"] = "Inside: {money}, the TREASURE HUNTER nametag and a golden key!",
    ["secret.Dig.next"] = "A tag on the key says: \"The vault upstairs.\" Grow your office a 2nd floor!",
    ["secret.Vault.open_title"] = "Uncle's vault!",
    ["secret.Vault.found"] = "Inside: {money}, a 2x money boost (20 min) and the Uncle's Gold aura!",
    ["secret.Vault.next"] = "Uncle's last note: \"This city hides more than parking tickets...\"",

    -- refused by the server
    ["secret.locked"] = "Not yet: this opens at level {level}.",
    ["secret.needs_key"] = "You need uncle's golden key first.",
    ["hq.reason.secret"] = "Something is buried here (uncle's X)",
    ["secret.too_far"] = "Get closer.",

    -- the items inside (Shared/Gear, Exclusive "Secret")
    ["gear.exclusive_secret"] = "Hidden in uncle's secrets at your office",
    ["gear.TagTreasure"] = "Treasure Hunter",
    ["gear.AuraGold"] = "Uncle's Gold",
    ["shop.get_secret"] = "\u{1F5DD}\u{FE0F} Uncle's secret",
    -- extras (GameSettings Secret*)
    ["secret.label.progress"] = "{name} · You: {now}/{level}",
    ["assistant.secret.1"] = "See that rusty safe by the door? Your uncle never told anyone what's inside it.",
    ["assistant.secret.2"] = "He always said only a real pro could open it. Check the lock – and keep writing those tickets!",
    ["goal.secret.Safe"] = "Open uncle's safe by the door!",
    ["goal.secret.Dig"] = "Dig up uncle's X on the front yard!",
    ["goal.secret.Vault"] = "Open uncle's vault upstairs!",
    ["secret.announce.Safe"] = "🔓 {name} opened uncle's old safe!",
    ["secret.announce.Dig"] = "💰 {name} dug up uncle's buried treasure!",
    ["secret.announce.Vault"] = "🏦 {name} opened uncle's secret vault!",
}
