--!strict
-- English texts of the drivers who come back to their car (DriverService, DriverController):
-- the runner and the excuse. Merged into en_locale by Shared/Locale.

return {
    -- runner
    ["driver.coming"] = "🏃 The driver is running back! {seconds} s",
    ["driver.escaped"] = "Too slow – the driver got away!",
    ["driver.escaped_title"] = "Too slow!",
    ["driver.caught"] = "Caught in the act!",
    ["driver.caught_sub"] = "You beat the driver to it – bonus cash and XP!",
    ["driver.shout.1"] = "Hey! That's my car!",
    ["driver.shout.2"] = "Wait, wait, wait!",
    ["driver.shout.3"] = "Don't you dare!",
    ["driver.sulk"] = "Aww, come on!",
    ["driver.gotaway"] = "Ha! Too slow!",
    ["driver.wrong"] = "Wrong! Bye!",
    ["driver.react.Busted"] = "Worth a try...",
    ["driver.react.Fooled"] = "Hehe, thanks!",
    ["driver.react.Thanks"] = "Thank you so much!",
    ["driver.react.Complaint"] = "I'm calling your boss!",

    -- excuse (the driver's speech bubble)
    ["excuse.stand"] = "🧾 Give ticket",
    ["excuse.letgo"] = "🤝 Dismiss",
    ["excuse.lie.Sign.1"] = "There was no sign here, I swear!",
    ["excuse.lie.Sign.2"] = "That sign doesn't mean cars like mine!",
    ["excuse.lie.Payment.1"] = "I paid at the machine! It must be broken.",
    ["excuse.lie.Payment.2"] = "I paid with my phone, check again!",
    ["excuse.lie.Disc.1"] = "My parking disc is right there, look!",
    ["excuse.lie.Disc.2"] = "I've only been here two minutes!",
    ["excuse.lie.Permit.1"] = "I live right here, I have a permit!",
    ["excuse.lie.Permit.2"] = "My permit is in the glovebox, honest!",
    ["excuse.lie.Position.1"] = "I'm parked perfectly, look!",
    ["excuse.lie.Position.2"] = "I only stopped for one second!",
    ["excuse.claim.Doctor"] = "I'm a doctor – I was called to an emergency!",
    ["excuse.claim.Vet"] = "My dog swallowed a sock – we ran to the vet!",
    ["excuse.claim.Baby"] = "My sister is having a baby, I had to run!",
    ["excuse.claim.Fire"] = "The shop next door was on fire – I helped put it out!",
    ["excuse.fact.Doctor.true"] = "A hospital badge and a doctor's bag on the seat.",
    ["excuse.fact.Doctor.false"] = "Only shopping bags on the seat – no badge anywhere.",
    ["excuse.fact.Vet.true"] = "A dog crate and a vet's note on the back seat.",
    ["excuse.fact.Vet.false"] = "A brand-new game console on the back seat. No dog in sight.",
    ["excuse.fact.Baby.true"] = "A baby seat and a packed hospital bag in the back.",
    ["excuse.fact.Baby.false"] = "A bowling bag in the back – and a fresh score card.",
    ["excuse.fact.Fire.true"] = "A used fire extinguisher, and soot on their sleeves.",
    ["excuse.fact.Fire.false"] = "An ice cream melting on the dashboard. Not a speck of soot.",
    ["excuse.outcome.Busted"] = "BUSTED!",
    ["excuse.outcome.Fooled"] = "FOOLED!",
    ["excuse.outcome.Thanks"] = "GOOD CALL!",
    ["excuse.outcome.Complaint"] = "COMPLAINT!",
    ["excuse.result.Busted"] = "It was a lie – the ticket stands. Bonus +{amount}",
    ["excuse.result.Fooled"] = "It was a lie – and you cancelled the fine. -{amount}",
    ["excuse.result.Thanks"] = "A real emergency – they left you a thank-you tip. +{amount}",
    ["excuse.result.Complaint"] = "It was a real emergency – they complained. -{amount}",

    -- Sgt. Max
    ["assistant.driver.excuse"] = "Drivers love excuses! Check what you notice – does it back up their story?",
}
