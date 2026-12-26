"""Everything that is said on the radio. The force, its call signs and every job are invented.

British police read numbers out one at a time, say "received" for "understood", and do not say "over"."""

# Who speaks: a mixture of Kokoro's voices, how fast, how high (1 is as it comes), whether the accent is broad, and the
# name on the screen. Of the men's voices, only Fable's takes the Bristol r well, so there is some of it in all of them.
PEOPLE = {
    "control": {"voice": {"bf_emma": 0.7, "bf_isabella": 0.3}, "speed": 1.12, "pitch": 0.98, "broad": False, "name": "Control"},
    "four_seven": {"voice": {"bm_fable": 0.7, "bm_george": 0.3}, "speed": 1.18, "pitch": 1, "broad": False, "name": "HB47"},
    "one_two": {"voice": {"bm_fable": 0.6, "bm_lewis": 0.4}, "speed": 1.06, "pitch": 0.9, "broad": True, "name": "HB12"},
    "three_one": {"voice": {"bf_alice": 0.5, "bf_emma": 0.5}, "speed": 1.12, "pitch": 1.05, "broad": False, "name": "HB31"},
    "two_two": {"voice": {"bm_fable": 0.6, "bm_daniel": 0.4}, "speed": 1.1, "pitch": 1.07, "broad": True, "name": "HB22"},
    # The crew of the helicopter, heard over its rotor.
    "nine_nine": {"voice": {"bf_alice": 0.7, "bf_isabella": 0.3}, "speed": 1.12, "pitch": 0.94, "broad": False, "name": "HB99", "rotor": True},
}

# While nothing much is happening: one conversation at a time, as (who, what).
CHATTER = [
    [("control", "Hotel Bravo three one from control."),
     ("three_one", "Three one, go ahead."),
     ("control", "Can you make Park Street, please? Report of a shopping trolley rolling down the hill."),
     ("three_one", "Show me going. Which way's it heading?"),
     ("control", "Down.")],
    [("one_two", "Control from Hotel Bravo one two."),
     ("control", "One two, go ahead."),
     ("one_two", "That obstruction on Hotwell Road. It's a swan."),
     ("control", "Received. Is it moving?"),
     ("one_two", "It's making off on foot, towards the harbour.")],
    [("control", "Any unit near Cumberland Basin? ANPR has a blue van, no insurance, heading for the Portway."),
     ("two_two", "Two two, I'm on Hotwell Road. Show me looking for it."),
     ("control", "Two two, thank you.")],
    [("control", "All units, be aware, the swing bridge at Cumberland Basin is open for a boat. Expect delays."),
     ("two_two", "Two two, received. I'm sat in it.")],
    [("control", "Hotel Bravo two two, can you make Christmas Street, please?"),
     ("two_two", "Christmas Street? Where's that to?"),
     ("control", "Bottom of Christmas Steps, by Lewins Mead."),
     ("two_two", "Received, on my way.")],
    [("control", "Hotel Bravo three one, noise complaint for you, There And Back Again Lane."),
     ("three_one", "Is that a real street?"),
     ("control", "It is. Up by the Triangle."),
     ("three_one", "Show me going there, then."),
     ("control", "And back again?"),
     ("three_one", "Very good, control.")],
    [("one_two", "Control, one two. Vehicle check, please."),
     ("control", "Go ahead."),
     ("one_two", "Whiskey X-ray one nine, Quebec India Oscar."),
     ("control", "That's a silver estate, taxed and insured. MOT runs out tomorrow."),
     ("one_two", "Received. I'll let them know.")],
    [("control", "Hotel Bravo one two, broken down car on the Suspension Bridge, blocking one lane."),
     ("one_two", "One two, received. Is the driver all right?"),
     ("control", "He's fine. Says he's enjoying the view.")],
    [("two_two", "Control from two two. Any chance of a meal break?"),
     ("control", "Two two, there's four jobs waiting."),
     ("two_two", "I'll take that as a no, then."),
     ("control", "Sorry, my luvver.")],
    [("control", "Three one, report of loud drum and bass on College Green."),
     ("three_one", "Received. Is it any good?"),
     ("control", "The caller didn't say.")],
    [("three_one", "Control, three one. That balloon has come down on the Downs."),
     ("control", "Received. Anyone hurt?"),
     ("three_one", "No, all safe. They'd like to know where they are.")],
    [("control", "One two, somebody's swimming in the harbour, off Welsh Back."),
     ("one_two", "In this weather?"),
     ("control", "Says it's for charity."),
     ("one_two", "Gert lush. I'll bring a towel.")],
    [("control", "All units, the traffic lights are out at Saint James Barton. Take care on approach."),
     ("three_one", "Three one, received. I'll go and point at people.")],
    [("two_two", "Control, two two. One in custody for theft, Broadmead. Can I have a van, please?"),
     ("control", "Two two, received. Van's coming from the Haymarket, about five minutes.")],
    [("control", "Hotel Bravo four seven from control, status check, please."),
     ("four_seven", "Four seven, all in order. Still out on patrol."),
     ("control", "Received, four seven. Mind how you go, the roads are wet.")],
    [("control", "Hotel Bravo two two, bicycle stolen from Queen Square. It's bright orange, with a basket."),
     ("two_two", "Two two, received. I think he's just gone past me.")],
    [("one_two", "Control, one two. That suspicious person on Narrow Quay is a statue."),
     ("control", "Received. Thank you for checking."),
     ("one_two", "He was no trouble.")],
    [("control", "All units, surface water on the Portway, and mist by the river. Slow down, please."),
     ("one_two", "One two, received.")],
]

# What happens in the game, and what may be said about it. One is picked each time. The ones with the helicopter's
# crew in them are left out until it has arrived.
EVENTS = {
    "start": [
        [("four_seven", "Control from Hotel Bravo four seven, vehicle failing to stop! Red hatchback."),
         ("control", "Four seven, received. All other units, stay off the air. Go ahead with your commentary.")],
        [("four_seven", "Four seven, active message! Red hatchback, making off from me."),
         ("control", "Received, four seven. All units, stand by. You have priority.")],
        [("four_seven", "Control, four seven, I'm behind a red hatchback and it's not stopping for me."),
         ("control", "Four seven, received, pursuit is authorised. Helicopter's on its way from Filton.")],
    ],
    "air_over": [
        [("nine_nine", "Hotel Bravo nine nine, we're overhead. Light's on the vehicle.")],
        [("nine_nine", "Control, nine nine, we're over the top of it."), ("control", "Nine nine, received.")],
        [("nine_nine", "Four seven from nine nine, we're above you. We can see it.")],
    ],
    "left": [[("four_seven", "Left, left, left!")], [("four_seven", "It's gone left.")]],
    "right": [[("four_seven", "Right, right, right!")], [("four_seven", "It's gone right.")]],
    "speed_30": [[("four_seven", "Speed is three zero.")]],
    "speed_40": [[("four_seven", "Speed is four zero.")], [("four_seven", "Four zero miles an hour.")]],
    "speed_50": [[("four_seven", "Speed's five zero, five zero!")]],
    "filler": [
        [("control", "Four seven, how's the traffic?"), ("four_seven", "Traffic is light. Road surface is wet.")],
        [("one_two", "Control, one two, I'm making towards that."), ("control", "One two, received.")],
        [("control", "Nine nine, can you still see it?"), ("nine_nine", "Yes, yes. Clear as day with the light on.")],
        [("nine_nine", "Nine nine, still above it. Just the driver in the car.")],
        [("three_one", "Three one, show me making for four seven."), ("control", "Received, three one.")],
        [("control", "Four seven, are you happy to continue?"), ("four_seven", "Yes, yes. Still a safe distance.")],
        [("two_two", "Two two, I'm at Cumberland Basin if it comes this way."), ("control", "Two two, thank you.")],
    ],
    "rammed": [
        [("four_seven", "Contact, contact! Still going.")],
        [("four_seven", "I've made contact with the vehicle.")],
        [("four_seven", "That's contact. There's bits coming off it.")],
    ],
    "slowing": [
        [("four_seven", "It's badly damaged, it's slowing down.")],
        [("four_seven", "There's smoke coming from the front. It won't get far.")],
    ],
    "lost": [
        [("four_seven", "Control, I've lost sight of it."), ("control", "Received. All units, keep looking.")],
        [("four_seven", "Loss, loss! I can't see it."), ("control", "Received, four seven. Any unit with a sighting?")],
    ],
    "lost_air_over": [
        [("four_seven", "Control, I've lost sight of it."), ("nine_nine", "Nine nine still has it. Head for the light.")],
        [("four_seven", "Loss, loss! I can't see it."), ("nine_nine", "We've got it, four seven. Follow our light.")],
    ],
    "found": [
        [("four_seven", "Got it, got it! Back behind it.")],
        [("four_seven", "I've got eyes on it again.")],
        [("four_seven", "There it is. Four seven's back with it.")],
    ],
    "caught": [
        [("four_seven", "It's stopped, it's stopped! One detained."),
         ("control", "Received, one detained. Lovely job, four seven.")],
        [("four_seven", "Control, four seven, that's one in custody."),
         ("control", "Received. Van's on its way to you. Well done.")],
        [("four_seven", "Vehicle's stopped, driver's detained. No injuries."),
         ("control", "All received. Gert lush, that."),
         ("one_two", "Nice one, four seven.")],
        [("four_seven", "It's stopped, it's stopped! One detained."),
         ("nine_nine", "Nice work, four seven. We'll keep the light on for you.")],
    ],
    "escaped": [
        [("four_seven", "Control, that's a total loss. It's gone."),
         ("control", "Received, four seven. All units, look out for a red hatchback.")],
        [("four_seven", "Four seven, I've lost it. Pursuit is over."),
         ("control", "Received. Never mind, we'll have it next time.")],
        [("nine_nine", "Nine nine, it's gone under cover. We've lost it as well."),
         ("control", "Received. All units, look out for a red hatchback.")],
    ],
    "crash": [
        [("four_seven", "Control, four seven. Some damage to the police vehicle."), ("control", "Received. Again?")],
        [("control", "Four seven, was that you?"), ("four_seven", "That was the kerb, control.")],
        [("four_seven", "Four seven, I've had a bump. No injuries."), ("control", "Received. I'll start the form.")],
    ],
}

# How a street's name is given out. The officer sees the car turn into it. When the
# officer has lost it, the helicopter's crew say where it is.
SPOTTED = {
    "four_seven": ["Now on {0}.", "{0}, {0}.", "Onto {0}.", "That's {0}."],
    "nine_nine": ["Four seven, it's on {0}.", "It's on {0}, four seven, {0}.", "{0} now. Follow the light."],
}
SHORTEST = {"four_seven": 90, "nine_nine": 150}  # metres; a car is through a shorter street before it can be named
