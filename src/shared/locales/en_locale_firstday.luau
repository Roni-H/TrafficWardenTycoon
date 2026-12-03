--!strict
-- English texts of the first work day: the guide's street step (Patrol), the office repairs
-- at the toolbox (Fixup, RepairController) and their goal (GoalService). Merged into
-- en_locale by Shared/Locale.

return {
    -- guide card (TutorialController)
    ["tutorial.Patrol.title"] = "Your first patrol",
    ["tutorial.Patrol.body"] = "Write {max} tickets on the street ({count}/{max}). Watch out – some drivers come running back!",
    ["tutorial.Fixup.title"] = "Clean up the office",
    ["tutorial.Fixup.body"] = "Save {cost} and hold E at the toolbox by the door: {name}.",

    -- Sgt. Max on the radio (AssistantController)
    ["assistant.Patrol.1"] = "Now <b>that's</b> a sign! We're open for business.",
    ["assistant.Patrol.2"] = "But an office needs money. Hit the street and write <b>{n} tickets</b> – the arrow shows you the next car.",
    ["assistant.Desk.after_patrol"] = "Nice patrol, rookie! You've got the hang of it.",
    ["assistant.Fixup.1"] = "Your first warden! Now tickets get written for you all day long.",
    ["assistant.Fixup.2"] = "This place is still a dump, though. Save <b>{fixcost}</b> and use the <b>toolbox</b> by the door: {name}!",

    -- the office repairs (Config.Intro.Fixups)
    ["fixup.Junk"] = "Clear the junk",
    ["fixup.Wreck"] = "Fix the boarded windows",
    ["fixup.Wear"] = "Patch the cracks and stains",
    ["fixup.Grime"] = "Scrub the walls and windows",
    ["fixup.done"] = "{name}: done!",
    ["fixup.done_sub"] = "Uncle's office is looking better already.",
    ["prompt.fixup"] = "{name}",
    ["goal.fixup"] = "Office: {name}",
}
