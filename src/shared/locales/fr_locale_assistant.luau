--!strict
-- French texts of Sgt. Max, the HQ assistant who teaches new players (AssistantController,
-- Assistant/DialoguePanel). RichText: <b> only. Merged into fr_locale by Shared/Locale.

return {
    ["assistant.name"] = "Sgt Max",
    ["assistant.role"] = "ASSISTANT DU QG",
    ["assistant.next"] = "Suivant ▶",
    ["assistant.done"] = "Compris !",
    ["assistant.skip"] = "Passer ⏭",
    ["prompt.assistant_talk"] = "Parler",

    ["assistant.welcome.1"] = "Bienvenue, <b>{name}</b> ! Je suis le sergent Max – l'ancien coéquipier de ton oncle.",
    ["assistant.welcome.2"] = "Ton oncle t'a choisi, <b>toi</b>, pour remettre cet endroit sur pied. Pour l'instant, c'est... disons, un vrai taudis.",
    ["assistant.welcome.3"] = "Le boulot, c'est simple : les voitures se garent là où c'est interdit, et nous, on met les amendes. Chaque amende rapporte de l'<b>argent</b> et de l'<b>XP</b> !",
    ["assistant.welcome.4"] = "Tu vois cette voiture ? Elle est mal garée ! Cours vérifier – je t'attends près de la porte.",
    ["assistant.welcome.4_nocar"] = "Il y a des mauvais conducteurs partout en ville. Suis la <b>flèche jaune</b> jusqu'au premier – je t'attends près de la porte.",
    ["assistant.back"] = "Content de te revoir, <b>{name}</b> ! On reprend là où on s'était arrêtés.",

    ["assistant.Inspect.1"] = "Suis la <b>flèche jaune</b> jusqu'à la voiture. Approche-toi et maintiens <b>E</b> (ou touche le bouton) pour la contrôler.",
    ["assistant.Inspect.near"] = "C'est celle-là ! Maintiens <b>E</b> (ou touche le bouton) pour regarder de plus près.",
    ["assistant.Decide.tip"] = "Trouve l'indice en <b>rouge</b> – c'est lui qui cloche. Puis choisis la réponse avec la <b>même icône</b> !",
    ["assistant.Repair.1"] = "Ka-ching ! Ta <b>première amende</b> ! De l'argent et de l'XP – voilà comment marche ce métier.",
    ["assistant.Repair.2"] = "Maintenant, réparons cette triste vieille enseigne. Maintiens <b>E</b> sur la <b>boîte à outils</b> près de la porte – ça ne coûte que <b>{cost}</b>.",
    ["assistant.Desk.1"] = "<b>Ça</b>, c'est une enseigne ! On est ouverts.",
    ["assistant.Desk.2"] = "Entre et marche sur le <b>cercle vert</b>. Ton premier bureau, c'est moi qui l'offre – <b>gratuit</b> !",
    ["assistant.Hire.1"] = "Un bureau, il faut quelqu'un derrière. Maintiens <b>E</b> sur le <b>cercle bleu</b> pour engager ton premier agent – gratuit aussi !",
    ["assistant.Hire.2"] = "Tes agents gagnent de l'argent pour toi, même quand tu es absent. Plus d'équipe, plus d'argent !",
    ["assistant.Property.1"] = "Faisons de cet endroit le tien ! Appuie sur le <b>bouton 🏠</b> (T) et construis quelque chose. Les meubles augmentent tes revenus.",
    ["assistant.Upgrade.1"] = "Des chaussures plus rapides, un meilleur stylo... Appuie sur le <b>bouton ⬆️</b> vert (B) et achète ta première amélioration.",
    ["assistant.Level5.1"] = "Pas mal, la recrue ! Maintenant, file dans les rues et distribue des amendes. Au <b>niveau 5</b>, tu peux avoir ta propre voiture de patrouille.",
    ["assistant.PatrolCar.1"] = "Niveau 5 – bravo ! Appuie sur le <b>bouton 🏎️</b> (G) et achète une voiture de patrouille. Puis appelle-la avec <b>🚓</b> et roule !",
    ["assistant.Level10.1"] = "Roule partout et verbalise chaque mauvais stationnement. Le <b>niveau 10</b> ouvre le Quartier d'affaires – et un local plus grand !",
    ["assistant.Done.1"] = "Regarde-toi – un vrai agent de stationnement ! Ton oncle serait fier.",
    ["assistant.Done.2"] = "La ville est à toi. Agrandis le QG, engage du monde, ouvre de nouvelles zones. Viens me parler quand tu veux !",

    ["assistant.tip.1"] = "Les voitures rares rapportent beaucoup plus. Garde l'œil sur celles qui brillent !",
    ["assistant.tip.2"] = "Lis d'abord l'indice rouge. Les bonnes réponses à la suite font monter ton combo.",
    ["assistant.tip.3"] = "Les agents de bureau gagnent même quand tu es absent. Construis plus de bureaux et engage plus de monde !",
    ["assistant.tip.4"] = "Les améliorations se remboursent vite. Jette un œil au menu ⬆️ dès que tu as de l'argent en trop.",
    ["assistant.tip.5"] = "Nouvelles zones = plus de voitures et de plus grosses amendes. Regarde la carte pour voir ce qui s'ouvre ensuite.",
    ["assistant.tip.6"] = "Ce local grandit avec ton niveau. Attends de voir la terrasse sur le toit !",
}
