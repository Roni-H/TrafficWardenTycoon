--!strict
-- Brazilian Portuguese texts of uncle's secrets (see en_locale_secrets).

return {
    ["secret.Safe.name"] = "O cofre velho do tio",
    ["secret.Dig.name"] = "O X do tio",
    ["secret.Vault.name"] = "A caixa-forte do tio",

    ["secret.label.locked"] = "\u{1F512} NÍVEL {level}",
    ["secret.label.needs_key"] = "\u{1F511} PRECISA DE CHAVE",
    ["secret.label.ready"] = "\u{1F513} ME ABRA!",
    ["secret.label.dig"] = "\u{26CF}\u{FE0F} CAVE AQUI!",
    ["secret.Dig.progress"] = "Cavando... {n}/{max}",

    ["secret.prompt.inspect"] = "Olhar de perto",
    ["secret.prompt.open"] = "Abrir",
    ["secret.prompt.dig"] = "Cavar",

    ["secret.Safe.locked"] = "Bem trancado. Um bilhete diz: \"Só para um fiscal nível {level}.\" (Você: nível {now})",
    ["secret.Dig.locked"] = "Tem algo enterrado aqui... O chão está duro demais até o nível {level}. (Você: nível {now})",
    ["secret.Vault.locked"] = "A chave serve! Mas a fechadura só gira no nível {level}. (Você: nível {now})",
    ["secret.Vault.needs_key"] = "Uma fechadura dourada. O tio escondeu a chave em algum lugar lá fora...",

    ["secret.Safe.ready"] = "Nível {level}! O cofre velho do tio abre agora. Vá até a porta do escritório!",
    ["secret.Dig.ready"] = "Um X vermelho acabou de aparecer no seu jardim da frente! O tio enterrou algo lá. Vá cavar!",
    ["secret.Vault.ready"] = "A caixa-forte do tio lá em cima abre para você agora!",

    ["secret.Safe.open_title"] = "O cofre está aberto!",
    ["secret.Safe.found"] = "Dentro: {money}, um bônus de dinheiro 2x (10 min) e um mapa velho...",
    ["secret.Safe.next"] = "O mapa do tio tem um X no seu jardim da frente, perto da rua. Ele aparece no nível {level}!",
    ["secret.Dig.open_title"] = "Tesouro enterrado!",
    ["secret.Dig.found"] = "Dentro: {money}, o crachá TREASURE HUNTER e uma chave dourada!",
    ["secret.Dig.next"] = "Uma etiqueta na chave diz: \"A caixa-forte lá em cima.\" Dê um 2º andar ao escritório!",
    ["secret.Vault.open_title"] = "A caixa-forte do tio!",
    ["secret.Vault.found"] = "Dentro: {money}, um bônus de dinheiro 2x (20 min) e a aura Ouro do Tio!",
    ["secret.Vault.next"] = "O último bilhete do tio: \"Esta cidade esconde mais que multas...\"",

    ["secret.locked"] = "Ainda não: isto abre no nível {level}.",
    ["secret.needs_key"] = "Primeiro você precisa da chave dourada do tio.",
    ["hq.reason.secret"] = "Tem algo enterrado aqui (o X do tio)",
    ["secret.too_far"] = "Chegue mais perto.",

    ["gear.exclusive_secret"] = "Escondido nos segredos do tio no seu escritório",
    ["gear.TagTreasure"] = "Caçador de Tesouros",
    ["gear.AuraGold"] = "Ouro do Tio",
    ["shop.get_secret"] = "\u{1F5DD}\u{FE0F} Segredo do tio",
    -- extras (GameSettings Secret*)
    ["secret.label.progress"] = "{name} · Você: {now}/{level}",
    ["assistant.secret.1"] = "Tá vendo aquele cofre enferrujado perto da porta? Seu tio nunca contou a ninguém o que tem dentro.",
    ["assistant.secret.2"] = "Ele sempre dizia que só um profissional de verdade conseguiria abrir. Olhe o cadeado – e continue multando!",
    ["goal.secret.Safe"] = "Abra o cofre do tio perto da porta!",
    ["goal.secret.Dig"] = "Cave o X do tio no jardim da frente!",
    ["goal.secret.Vault"] = "Abra a caixa-forte do tio lá em cima!",
    ["secret.announce.Safe"] = "🔓 {name} abriu o cofre velho do tio!",
    ["secret.announce.Dig"] = "💰 {name} desenterrou o tesouro do tio!",
    ["secret.announce.Vault"] = "🏦 {name} abriu a caixa-forte secreta do tio!",
}
