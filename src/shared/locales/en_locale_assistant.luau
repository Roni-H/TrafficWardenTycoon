--!strict
-- English texts of Sgt. Max, the HQ assistant who teaches new players (AssistantController,
-- Assistant/DialoguePanel). RichText: <b> only. Merged into en_locale by Shared/Locale.

return {
    ["assistant.name"] = "Sgt. Max",
    ["assistant.role"] = "HQ ASSISTANT",
    ["assistant.next"] = "Next ▶",
    ["assistant.done"] = "Got it!",
    ["assistant.skip"] = "Skip ⏭",
    ["prompt.assistant_talk"] = "Talk",

    -- the welcome scene
    ["assistant.welcome.1"] = "Welcome, <b>{name}</b>! I'm Sergeant Max – your uncle's old partner.",
    ["assistant.welcome.2"] = "Your uncle chose <b>you</b> to build this place up. Right now it's... well, a bit of a dump.",
    ["assistant.welcome.3"] = "Here's the job: cars park where they shouldn't, and we write the tickets. Every ticket brings in <b>cash</b> and <b>XP</b>!",
    ["assistant.welcome.4"] = "See that car? It's parked illegally! Run over and check it out – I'll wait for you by the door.",
    ["assistant.welcome.4_nocar"] = "Bad parkers are all over town. Follow the <b>yellow arrow</b> to your first one – I'll wait for you by the door.",
    ["assistant.back"] = "Welcome back, <b>{name}</b>! Let's pick up where we left off.",

    -- the guide steps
    ["assistant.Inspect.1"] = "Follow the <b>yellow arrow</b> to the car. Walk up to it and hold <b>E</b> (or tap the button) to inspect it.",
    ["assistant.Inspect.near"] = "That's the one! Hold <b>E</b> (or tap the button) to take a closer look.",
    ["assistant.Decide.tip"] = "Find the clue in <b>red</b> – that's what's wrong. Then pick the answer with the <b>same icon</b>!",
    ["assistant.Repair.1"] = "Ka-ching! Your <b>first ticket</b>! Cash and XP – that's how this job works.",
    ["assistant.Repair.2"] = "Now let's fix that sad old sign. Hold <b>E</b> at the <b>toolbox</b> by the door – it's only <b>{cost}</b>.",
    ["assistant.Desk.1"] = "Now <b>that's</b> a sign! We're open for business.",
    ["assistant.Desk.2"] = "Come inside and walk onto the <b>green circle</b>. Your first desk is on me – <b>free</b>!",
    ["assistant.Hire.1"] = "A desk needs someone to sit at it. Hold <b>E</b> on the <b>blue circle</b> to hire your first warden – also free!",
    ["assistant.Hire.2"] = "Your wardens earn money for you, even while you're away. More staff, more cash!",
    ["assistant.Property.1"] = "Let's make this place yours! Press the <b>🏠 button</b> (T) and build something. Furniture boosts your income.",
    ["assistant.Upgrade.1"] = "Faster shoes, a better pen... Press the green <b>⬆️ button</b> (B) and buy your first upgrade.",
    ["assistant.Level5.1"] = "Looking good, rookie! Now hit the streets and write tickets. At <b>level 5</b> you can get your own patrol car.",
    ["assistant.PatrolCar.1"] = "Level 5 – nice! Press the <b>🏎️ button</b> (G) and buy a patrol car. Then call it with <b>🚓</b> and drive!",
    ["assistant.Level10.1"] = "Drive around and ticket every bad parker you see. <b>Level 10</b> opens Downtown – and a bigger office!",
    ["assistant.Done.1"] = "Look at you – a real traffic warden! Your uncle would be proud.",
    ["assistant.Done.2"] = "The city is yours now. Grow the HQ, hire more staff, open new areas. Come and talk to me any time!",

    -- tips when you talk to Max after the guide
    ["assistant.tip.1"] = "Rare cars pay a lot more. Keep an eye out for the shiny ones!",
    ["assistant.tip.2"] = "Read the red clue first. Right calls in a row build up your combo.",
    ["assistant.tip.3"] = "Office wardens earn even while you're away. Build more desks and hire more staff!",
    ["assistant.tip.4"] = "Upgrades pay for themselves fast. Check the ⬆️ menu whenever you have cash to spare.",
    ["assistant.tip.5"] = "New areas mean more cars and bigger fines. Check the map to see what opens next.",
    ["assistant.tip.6"] = "This office grows as you level up. Wait till you see the roof terrace!",
}
