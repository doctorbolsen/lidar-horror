class_name AdvancedTutorial
extends Tutorial
## The second lesson, for whoever knows the first: the rooms and tools that take some
## explaining. It works the same way, and the entity is only let off its lead in the
## tunnels, where it comes past, and at the end.

const MORE := [
	["pulse", "Select the radar, {tool_radar}, hold {use_tool}, and turn until the scope finds something.", "Machinery has a pulse too, and keeps still. Close by you can hear it hum. The occupant does not hum."],
	["airlock", "Go through the airlock. {interact} works its doors.", "Only one opens at a time, and it takes a while. Do not be in a hurry when you need one."],
	["silence", "Go into the acoustics room.", ""],
	["wind", "Hold {crank} to wind the lidar.", "No sound leaves this room. In here the occupant neither hears nor finds you, unless it walks into you."],
	["dock", "In the lidar test room, dock the lidar with {interact}.", "The projector shows all you have scanned. It can be heard close by."],
	["scope", "Dock the radar on the stand beside it, and wait.", "It sweeps by itself, further than in your hand, and its echoes go over the map. That slowly drains it."],
	["take", "Take both back.", "The lidar has been charged. Red was the occupant."],
	["lift", "Hold {interact} at the blast door to crank it up.", "Slow and loud, but no door can keep you in."],
	["clones", "Leave a blood sample at the cloning tank with {interact}.", "Alone: once it has grown, which takes a loud minute, the first time you are caught you wake up in here."],
	["mates", "Watch it grow.", "In co-op, carry a teammate's remains here instead, and they walk out again. The pinger, {tool_pinger}, finds the living and the dead."],
	["tracker", "Take the tracker with {interact}.", "In a real run it lies in the occupant's own chamber."],
	["press", "Select the tracker, {tool_tracker}, and press {use_tool}.", "It sets off the occupant's collar, so you hear where it is. That enrages it. The third time, it tears the collar off."],
	["vat", "Go to the coolant bay, and watch from the door.", "It gnaws at the vats when it is left in peace."],
	["cold", "Go through the bay, past it, and out of the gas.", "A vat has burst. For a minute the occupant is too cold to hear or hunt. The gas stays, and freezes the tool in your hand."],
	["ice", "Hold {smack} to beat the ice off.", "Loud. Away from the gas it also thaws by itself."],
	["hatch", "The gate is jammed. Climb through the hatch in the floor with {interact}.", "Maintenance tunnels join the far ends of the building. You crawl, and have no room for tools."],
	["recess", "Crawl on, and squeeze into the recess in the wall.", "Hold {crouch} to go quietly, and slower. The signs point to the hatches."],
	["still", "Something is coming. Keep still.", "It is far faster than you in here, and loud. Out of its way and motionless, it goes past."],
	["water", "The sprinklers are on. Crawl to the other hatch and climb out.", "They come on when one panel is left, and the tunnels fill up: louder, then slower, then no air."],
	["panel", "Break the panel.", "Each kind of lock works differently. The line at the bottom says how."],
	["hush", "Get out of this room, and ready to run.", "Dark and quiet, for a few seconds. Then the alarm."],
	["run", "RUN. Hold {sprint}. Follow the EXIT mark.", "It is a little faster than you. In a real run it wrecks the rooms by the exit, and comes when it hears you."],
]

func steps() -> Array:
	return MORE

func heading() -> String:
	return "ADVANCED TUTORIAL"

func ending() -> Array[String]:
	return ["CLEARANCE GRANTED", "Everything else, you find out in there."]

func behind() -> Vector2i:
	return AdvancedMap.BEHIND

func threat() -> bool:
	return now() in ["still", "run"]

func _stand() -> void:
	game.player.global_position = game.facility.cell_pos(AdvancedMap.START + Vector2i.ONE)
	game.player.rotation.y = PI * 0.25
	game.player.radar.battery = 1.0
	for h: CrawlHatch in game.facility.crawl.hatches + game.facility.crawl.ladders:
		h.remove_from_group("interactable") # each has its turn

func _begin_step() -> void:
	var p := game.player
	var f := game.facility
	match now():
		"airlock":
			_point(f.blast_doors[AdvancedMap.Door.IN].global_position, "AIRLOCK")
		"silence":
			_point(_middle(AdvancedMap.ECHO), "ACOUSTICS")
		"wind":
			p.lidar.charge = minf(p.lidar.charge, 0.2)
			if p.tool != Player.Tool.LIDAR:
				p.select(Player.Tool.LIDAR)
		"dock":
			_gate(AdvancedMap.Door.ECHO)
			_point(f.ranging.cradle.global_position + Vector3.UP * 1.2, "LIDAR TEST")
		"lift":
			_gate(AdvancedMap.Door.RANGE)
			_point(f.blast_doors[AdvancedMap.Door.HAND].global_position, "DOOR")
		"clones":
			_point(_intake(), "CLONING")
		"tracker":
			game._lay_tracker(f.cell_pos(AdvancedMap.TRACKER))
			_point(game.tracker.global_position + Vector3.UP * 0.2, "TRACKER")
		"vat":
			_gate(AdvancedMap.Door.BAY)
			_point(_middle(AdvancedMap.BAY), "COOLANT")
		"cold":
			_point(f.cell_pos(Vector2i(AdvancedMap.WARM, AdvancedMap.VAT.y)) + Vector3.UP, "THIS WAY")
		"ice": # there may not have been time for it
			p._warm = 0.0
			p._ice[p.tool] = 1.0
		"hatch":
			f.crawl.hatches[0].add_to_group("interactable")
			_point(f.crawl.hatches[0].global_position + Vector3.UP * 0.2, "HATCH")
		"recess":
			_point(_recess(), "RECESS")
		"still":
			_send_through()
		"water":
			game.break_system("sprinklers")
			f.crawl.ladders[1].add_to_group("interactable")
			_point(f.crawl.ladders[1].global_position + Vector3.UP * 0.6, "HATCH")
		"panel":
			_point(f.panels[0].global_position, "PANEL")

func _middle(r: Rect2i) -> Vector3:
	return (corner(r.position) + corner(r.end)) / 2 + Vector3.UP * 1.2

## Where the blood goes in.
func _intake() -> Vector3:
	var lab := game.facility.clone_lab
	for n: Node3D in get_tree().get_nodes_in_group("interactable"):
		if n == lab or lab.is_ancestor_of(n):
			return n.global_position
	return _middle(AdvancedMap.CLONES)

## The one in the tunnel that is nearest to its middle.
func _recess() -> Vector3:
	var w := game.facility.crawl
	var best := Vector3.INF
	var least := INF
	for c: Vector2i in w.niches:
		var at := Crawlways.foot(c)
		var off := absf(w.distance(w.ladders[0].global_position, at) - w.distance(at, w.ladders[1].global_position))
		if off < least:
			least = off
			var side: Vector2i = w.niches[c]
			best = at + Vector3(side.x, 0, side.y) * (Crawlways.WIDTH + Crawlways.NICHE) / 2 + Vector3.UP * 0.5
	return best

## From the far hatch to the one you came in by: it has you in its way.
func _send_through() -> void:
	var m := game.monster
	m.docile = 0.0
	m.leap = -1.0
	m.warning = 0.0
	m.prey = null
	m.state = Monster.S.WANDER
	m.target = game.facility.cell_pos(AdvancedMap.DOWN)
	m.global_position = game.facility.cell_pos(AdvancedMap.UP)
	m.burrow.stage = Burrow.ABOVE
	m.burrow.at = 1
	m.burrow.out = -1
	m.burrow.begin(Burrow.TEARING)

static func corner(c: Vector2i) -> Vector3:
	return Vector3(c.x, 0, c.y) * Facility.CELL

func _count(dt: float, _moved: float) -> void:
	var r := game.player.radar
	match now():
		"pulse", "scope": # never leave anybody stuck with a flat one
			r.battery = maxf(r.battery, 0.2)
		"water": # quicker than in a real run, but never so far that you drown
			game.rain_age = minf(game.rain_age + dt * 9.0, Tuning.CRAWL_FILL * 0.8)

func _in(kind: Facility.Kind) -> bool:
	return game.facility.kind_at(game.facility.cell_of(game.player.global_position)) == kind

func _done() -> bool:
	var p := game.player
	var f := game.facility
	var at := f.cell_of(p.global_position)
	match now():
		"pulse": return since > 1.0 and p.radar.echoes.any(func(e: Dictionary) -> bool: return e.kind == Radar.PULSE)
		"airlock": return at.x >= 8
		"silence": return _in(Facility.Kind.ANECHOIC)
		"wind": return _in(Facility.Kind.ANECHOIC) and p.lidar.charge >= 0.95
		"dock": return game.dock_holder != 0
		"scope": return since > 6.0 and game.radar_holder != 0 and f.ranging.echoes.any(func(e: Dictionary) -> bool: return e.kind == Radar.PULSE)
		"take": return game.dock_holder == 0 and game.radar_holder == 0
		"lift": return at.y >= 8
		"clones": return game.sample != Game.Sample.NONE
		"mates": return since > 7.0
		"tracker": return p.has_tracker()
		"press": return game.tracker_left > 0.0
		"vat": return game.frozen
		"cold": return since > 2.0 and at.x <= AdvancedMap.WARM and at.y >= AdvancedMap.BAY.position.y
		"ice": return since > 0.5 and p.frost(p.tool) < 1.0
		"hatch": return p.crawling()
		"recess": return f.crawl.in_niche(p.global_position)
		"still": return game.monster.burrow.stage in [Burrow.POUNDING, Burrow.UP] and game.monster.burrow.at == 0
		"water": return not p.crawling() and p.climbing <= 0.0
		"panel": return game.lifted()
		"hush": return game.escaping
	return false

## Caught in the tunnels: back into the recess, and here it comes again.
func put_back() -> void:
	if now() != "still":
		super()
		return
	game.player.global_position = start
	game.player.velocity = Vector3.ZERO
	since = 0.0
	hint = "Caught. Stay in the recess, and do not move."
	_send_through()

func _lead() -> void:
	var m := game.monster
	game.unseen = not threat()
	m.threat_set = 0.0
	if m.state in [Monster.S.KILL, Monster.S.STUN]:
		return
	if game.escaping:
		_hunt()
		return
	if m.docile > 0.0: # curled up for as long as you take
		m.docile = maxf(m.docile, Tuning.DOCILE_WAKE + 5.0)
		m.timer = maxf(m.timer, 2.0)
		return
	m.stalk_rest = 60.0
	m.leap_wait = maxf(m.leap_wait, 3.0)
	m.rage = 0.0
	m.aggression = 0.0
	m.scanned = 0.0
	if now() == "vat" and not game.frozen:
		m.state = Monster.S.CHEW
		m.vat = corner(AdvancedMap.VAT)
		m.timer = 5.0
		var f := game.facility
		if f.path_distance(game.player.global_position, f.cell_pos(AdvancedMap.VAT)) > 3.0 * Facility.CELL:
			m.chewed = 0.0 # not before you are there to see it
		else:
			m.chewed = maxf(m.chewed, Tuning.CHEW_LIMIT - 7.0)
		return
	if now() == "still":
		if m.state != Monster.S.CHASE:
			m.state = Monster.S.WANDER
			m.target = game.facility.cell_pos(AdvancedMap.DOWN)
		return
	m.state = Monster.S.WANDER
	m.target = game.facility.cell_pos(AdvancedMap.BEHIND if now() in ["water", "panel", "hush"] else AdvancedMap.LURK)
