class_name Achievements
## What there is to achieve, in the order of the list. To add one: a line here, a picture
## of the same id in FeatIcons, and the place in Feats where it is earned.

## id, its name, what to do for it, and what the game has to say about that.
const ALL: Array[Array] = [
	["certified", "Lidar Certified!", "Complete both tutorials", "You may now point it at things."],
	["zero", "Zero", "Get out of the OUTPOST", "An outpost nobody was ever posted to."],
	["mawson", "Mawson Station", "Get out of the STATION", "The home of the blizzard. Mind the step."],
	["progress", "Scan. Crank. Progress.", "Get out of the FACILITY", "In that order, until it stops you."],
	["alone", "Well Enough Alone", "Get out of the COMPLEX", "You could not leave it."],
	["overstimulated", "Overstimulated", "Use the bypass board 5 times in one game", "You, or it?"],
	["smell", "Smell You Later!", "Use the bypass board within 2 metres of the entity", "Close enough to tell what it had for lunch."],
	["address", "Private Address System", "Make the entity destroy every speaker in a game", "There will be no further announcements."],
	["cooling", "Global Cooling", "Get out before the entity bursts the coolant bay", "The bay is intact. For once, so are you."],
	["ratman", "Ratman", "Spend more than 10 minutes in the tunnels in one game", "The rent is reasonable."],
	["love", "I Love the Facility and Everything in it", "Get out before it breaks a speaker, panel, door or bay", "Left as you found it, less one lidar."],
	["plan", "Floor Plan", "Scan 90% or more of the map, in FACILITY or higher", "You could draw it from memory. Please do not."],
	["blueprints", "Original Blueprints", "Get out of FACILITY or higher with under 10% scanned", "You had a feeling about that wall."],
	["back", "I always come back", "Step out of the cloning tank alive", "Some assembly was required."],
	["cecil", "Cecil!", "Press the tracker while 4 or more speakers are playing", "Somebody gave it a collar. Somebody gave it a name."],
	["keep", "You Can Keep It!", "Get out with the lidar left in its room. STATION or higher", "One careful owner."],
	["radaro", "My Heart's a Radar-o", "Pick up every battery, in STATION or higher", "All of them, and nothing to put in the torch."],
	["tundra", "The Tundra Grows Restless", "Keep the way out open for more than 5 minutes", "You are letting the cold in."],
	["undetected", "Undetected", "Get out without using the lidar", "You never saw it. The feeling is mutual."],
	["echolocation", "Echolocation", "Get out without using the radar", "You have ears. So does it."],
	["ethical", "Ethical Concerns", "Get out without the bypass board or any speakers", "The welfare board thanks you."],
	["o2", "O2 deprivation", "Hold your breath for more than 3 minutes in one game", "Breathing is a habit like any other."],
	["hired", "Hired Help", "Get out with 1 star or more. STATION or higher", "You start on a trial basis."],
	["contractor", "Private Contractor", "Get out with 2 stars or more. FACILITY or higher", "No uniform, no questions, no pension."],
	["spyware", "Spyware", "Get out of the COMPLEX with 3 stars", "Now you are part of the building."],
	["collector", "The Collector", "Find every item", "None of it was yours."],
	["unaided", "??", "Get out in PRACTICE without any cheats", "You had nine keys, and used your legs."],
	["itsme", "Hey, it's me!", "Name yourself \"drbolsen\"", "No, it's me."],
	["nobody", "Is Anybody Home?", "Stay 16 metres or more from the entity for 5 minutes", "It was wondering the same."],
	["forbidden", "The Forbidden Path", "Get out with a frozen tool. STATION or higher", "Your fingers will thank you later."],
]

static func known(id: String) -> bool:
	return ALL.any(func(a: Array) -> bool: return a[0] == id)

static func title(id: String) -> String:
	for a in ALL:
		if a[0] == id:
			return a[1]
	return ""
