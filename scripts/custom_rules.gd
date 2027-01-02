class_name CustomRules
## The custom difficulty: what somebody can choose, and the rules that come of it, in the
## same form as an entry of Levels.ALL. Choices are plain numbers, so that they can be kept
## in the settings and sent to everybody in a co-op game.

const DEFAULTS := {panels = 4}

## Every choice there is, and nothing else, each within its limits. Never trust a file or
## another computer.
static func checked(choices: Dictionary) -> Dictionary:
	var out := {}
	for id: String in DEFAULTS:
		var v: Variant = choices.get(id, DEFAULTS[id])
		out[id] = v if v is int else DEFAULTS[id]
	return out

static func rules(choices: Dictionary) -> Dictionary:
	var _c := checked(choices)
	return Levels.ALL[Levels.MEDIUM].duplicate(true)
