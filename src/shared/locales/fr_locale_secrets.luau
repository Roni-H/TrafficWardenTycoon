--!strict
-- French texts of uncle's secrets (see en_locale_secrets).

return {
    ["secret.Safe.name"] = "Le vieux coffre de tonton",
    ["secret.Dig.name"] = "La croix de tonton",
    ["secret.Vault.name"] = "La chambre forte de tonton",

    ["secret.label.locked"] = "\u{1F512} NIVEAU {level}",
    ["secret.label.needs_key"] = "\u{1F511} IL FAUT UNE CLÉ",
    ["secret.label.ready"] = "\u{1F513} OUVRE-MOI !",
    ["secret.label.dig"] = "\u{26CF}\u{FE0F} CREUSE ICI !",
    ["secret.Dig.progress"] = "On creuse... {n}/{max}",

    ["secret.prompt.inspect"] = "Regarder de près",
    ["secret.prompt.open"] = "Ouvrir",
    ["secret.prompt.dig"] = "Creuser",

    ["secret.Safe.locked"] = "Bien fermé. Un mot dit : « Seulement pour un agent de niveau {level}. » (Toi : niveau {now})",
    ["secret.Dig.locked"] = "Quelque chose est enterré ici... Le sol est trop dur avant le niveau {level}. (Toi : niveau {now})",
    ["secret.Vault.locked"] = "La clé rentre ! Mais la serrure ne tourne qu'au niveau {level}. (Toi : niveau {now})",
    ["secret.Vault.needs_key"] = "Une serrure dorée. Tonton a caché la clé quelque part dehors...",

    ["secret.Safe.ready"] = "Niveau {level} ! Le vieux coffre de tonton s'ouvre maintenant. Va à la porte du bureau !",
    ["secret.Dig.ready"] = "Une croix rouge vient d'apparaître dans ta cour avant ! Tonton y a enterré quelque chose. Va creuser !",
    ["secret.Vault.ready"] = "La chambre forte de tonton à l'étage s'ouvre pour toi !",

    ["secret.Safe.open_title"] = "Le coffre est ouvert !",
    ["secret.Safe.found"] = "Dedans : {money}, un boost d'argent x2 (10 min) et une vieille carte...",
    ["secret.Safe.next"] = "La carte de tonton montre une croix dans ta cour avant, près de la rue. Elle apparaît au niveau {level} !",
    ["secret.Dig.open_title"] = "Un trésor enterré !",
    ["secret.Dig.found"] = "Dedans : {money}, le badge TREASURE HUNTER et une clé dorée !",
    ["secret.Dig.next"] = "Une étiquette sur la clé : « La chambre forte à l'étage. » Ajoute un 2e étage au bureau !",
    ["secret.Vault.open_title"] = "La chambre forte de tonton !",
    ["secret.Vault.found"] = "Dedans : {money}, un boost d'argent x2 (20 min) et l'aura L'or de tonton !",
    ["secret.Vault.next"] = "Le dernier mot de tonton : « Cette ville cache plus que des PV... »",

    ["secret.locked"] = "Pas encore : ça s'ouvre au niveau {level}.",
    ["secret.needs_key"] = "Il te faut d'abord la clé dorée de tonton.",
    ["hq.reason.secret"] = "Quelque chose est enterré ici (croix de tonton)",
    ["secret.too_far"] = "Approche-toi.",

    ["gear.exclusive_secret"] = "Caché dans les secrets de tonton à ton bureau",
    ["gear.TagTreasure"] = "Chasseur de trésor",
    ["gear.AuraGold"] = "L'or de tonton",
    ["shop.get_secret"] = "\u{1F5DD}\u{FE0F} Secret de tonton",
    -- extras (GameSettings Secret*)
    ["secret.label.progress"] = "{name} · Toi : {now}/{level}",
    ["assistant.secret.1"] = "Tu vois ce coffre rouillé près de la porte ? Ton oncle n'a jamais dit à personne ce qu'il y a dedans.",
    ["assistant.secret.2"] = "Il disait toujours que seul un vrai pro pourrait l'ouvrir. Regarde le cadenas – et continue à mettre des PV !",
    ["goal.secret.Safe"] = "Ouvre le coffre de tonton près de la porte !",
    ["goal.secret.Dig"] = "Déterre la croix de tonton dans la cour avant !",
    ["goal.secret.Vault"] = "Ouvre la chambre forte de tonton à l'étage !",
    ["secret.announce.Safe"] = "🔓 {name} a ouvert le vieux coffre de tonton !",
    ["secret.announce.Dig"] = "💰 {name} a déterré le trésor de tonton !",
    ["secret.announce.Vault"] = "🏦 {name} a ouvert la chambre forte secrète de tonton !",
}
