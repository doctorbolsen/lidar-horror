extends Job
## Goals made up for the tests of the menus, which must not depend on what the real ones are.
## Nothing of them gets into the run itself: it is only written down in `got`.

const OFFERS := [{id = "fake_scan", room = "LAB"}, {id = "fake_panels"}, {id = "fake_long"}]
const SAID := {
	fake_scan = "Scan 60% of the cloning room", fake_panels = "Hack all panels",
	fake_long = "Leave a blood sample in the machine, and be out of the building before it has finished with it",
	fake_loot = "Bring out any 3 valuables", fake_rule = "Stay out of the maintenance tunnels"}

var offers := OFFERS
var got := {}

func draw(_rules: Dictionary, asked: Dictionary, _people: int) -> Dictionary:
	return {valuables = {id = "fake_loot"} if asked.valuables else {}, challenge = {id = "fake_rule"} if asked.challenge else {}, offers = offers.duplicate(true) if asked.contract else []}

func words(_kind: String, goal: Dictionary) -> String:
	return SAID.get(goal.get("id", ""), "?")

func begin(asked: Dictionary) -> void:
	got = asked
	super.begin({valuables = {}, contract = {}, challenge = {}})

## Put into a game before it is added to the tree.
static func into(g: Game) -> Job:
	var j := new()
	g.job.free()
	g.job = j
	g.loot.free()
	g.loot = NoLoot.new()
	return j

class NoLoot extends Loot:
	func begin(_goals: Dictionary, map_seed: int) -> void:
		super.begin({valuables = {}, contract = {}, challenge = {}}, map_seed)
