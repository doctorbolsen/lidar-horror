class_name AdvancedTutorial
extends Tutorial
## The second lesson, for whoever knows the first: the rooms and tools that take some
## explaining. It works the same way, and the entity is only let off its lead at the end.

const MORE := [
	["pulse", "Select the radar, {tool_radar}, hold {use_tool}, and turn until the scope finds something.", "Machinery has a pulse too, and keeps still. Close by you can hear it hum. The occupant does not hum."],
	["airlock", "Go through the airlock. {interact} works its doors.", "Only one opens at a time, and it takes a while. Do not be in a hurry when you need one."],
	["silence", "Go into the acoustics room.", ""],
	["wind", "Hold {crank} to wind the lidar.", "No sound leaves this room. In here the occupant neither hears nor finds you, unless it walks into you."],
	["dock", "In the lidar test room, dock the lidar with {interact}.", "The projector shows all you have scanned. It can be heard close by."],
	["scope", "Dock the radar on the stand beside it, and wait.", "It sweeps by itself, further than in your hand, and its echoes go over the map. That slowly drains it."],
	["take", "Take both back.", "The lidar has been charged. Red was the occupant."],
	["lift", "Hold {interact} at the blast door to crank it up.", "Slow and loud, but no door can keep you in."],
	["clones", "Look into the cloning chamber.", "For co-op. Carry a teammate's remains to the tank and they walk out again, loudly. The pinger, {tool_pinger}, finds the living and the dead."],
	["tracker", "Take the tracker with {interact}.", "In a real run it lies in the occupant's own chamber."],
	["press", "Select the tracker, {tool_tracker}, and press {use_tool}.", "It sets off the occupant's collar, so you hear where it is. That enrages it. The third time, it tears the collar off."],
	["vat", "Go to the coolant bay, and watch from the door.", "It gnaws at the vats when it is left in peace."],
	["cold", "Go through the bay, past it, and out of the gas.", "A vat has burst. For a minute the occupant is too cold to hear or hunt. The gas stays, and freezes the tool in your hand."],
	["ice", "Hold {smack} to beat the ice off.", "Loud. Away from the gas it also thaws by itself."],
	["on", "Go on, through the last gate.", ""],
	["panel", "Break the panel.", "Each kind of lock works differently. The line at the bottom says how."],
	["run", "RUN. Hold {sprint}. Follow the EXIT mark.", "It is a little faster than you. In a real run it wrecks one room after another: stay out of its way."],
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
	return now() == "run"

func _stand() -> void:
	game.player.global_position = game.facility.cell_pos(AdvancedMap.START + Vector2i.ONE)
	game.player.rotation.y = PI * 0.25
	game.player.radar.battery = 1.0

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
			_point(_middle(AdvancedMap.CLONES), "CLONING")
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
		"on":
			_gate(AdvancedMap.Door.LAST)
			_point(f.blast_doors[AdvancedMap.Door.LAST].global_position, "THIS WAY")
		"panel":
			_point(f.panels[0].global_position, "PANEL")

func _middle(r: Rect2i) -> Vector3:
	return (corner(r.position) + corner(r.end)) / 2 + Vector3.UP * 1.2

static func corner(c: Vector2i) -> Vector3:
	return Vector3(c.x, 0, c.y) * Facility.CELL

func _count(dt: float, _moved: float) -> void:
	var r := game.player.radar
	match now():
		"pulse", "scope": # never leave anybody stuck with a flat one
			r.battery = maxf(r.battery, 0.2)
		"clones":
			if _in(Facility.Kind.CLONING):
				amount += dt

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
		"clones": return amount > 3.0
		"tracker": return p.has_tracker()
		"press": return game.tracker_left > 0.0
		"vat": return game.frozen
		"cold": return since > 2.0 and at.x <= AdvancedMap.WARM and at.y >= AdvancedMap.BAY.position.y
		"ice": return since > 0.5 and p.frost(p.tool) < 1.0
		"on": return at.x >= AdvancedMap.LAST and at.y >= AdvancedMap.BEHIND.y and _shut_behind()
		"panel": return game.escaping
	return false

func _shut_behind() -> bool:
	var gate := game.facility.blast_doors[AdvancedMap.Door.LAST]
	if not gate.closed and not game.move_door(gate.index, true):
		return false
	var m := game.monster
	m.docile = 0.0
	m.state = Monster.S.WANDER
	m.global_position = game.facility.cell_pos(AdvancedMap.BEHIND)
	return true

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
	m.state = Monster.S.WANDER
	m.target = game.facility.cell_pos(AdvancedMap.BEHIND if now() == "panel" else AdvancedMap.LURK)
