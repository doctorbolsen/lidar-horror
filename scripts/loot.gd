class_name Loot
extends Node
## Valuables: where they lie, who has them, and which were brought out. The host decides who
## gets one, as with the tracker.
##
## Each has a kind of room of its own, and it lies there on something, or else on the floor by
## a wall. Places are worked out from what the building is made of, never by asking the physics,
## so that they are the same on every computer; and nothing is added to the building itself.

## name: what players call it. lore: for whoever brought it out. home: its kind of room, or -1
## for the maintenance tunnels. rules: what in a level's rules says whether there is such a
## room, the first of these that it has; nothing if there always is. maybe: ordinary rooms,
## which a building may turn out to have none of, so nobody is sent for it by name.
const ITEMS := {
	"documents": {name = "classified documents", home = Facility.Kind.LOBBY, lore = "Every line is blacked out but one: do not answer it."},
	"blood": {name = "entity's blood work", home = Facility.Kind.CLONING, lore = "Nine tries at a second one. The labels all end in the same word: no."},
	"blueprints": {name = "lidar blueprints", home = Facility.Kind.RANGING, rules = ["rangings", "ranging", "lidar_rooms", "lidars", "tests"], lore = "The cradle is drawn twice. The second hand added a switch."},
	"interface": {name = "experimental lidar interface", home = Facility.Kind.CONTAINMENT, lore = "Made to give it eyes. The needles go on the inside."},
	"coolant": {name = "experimental coolant", home = Facility.Kind.COOLANT, rules = ["bays", "coolant", "coolants", "bay"], lore = "One breath, and the occupant goes quiet. So would you."},
	"tapes": {name = "audio tapes", home = Facility.Kind.ANECHOIC, rules = ["anechoics", "anechoic", "acoustics", "acoustic", "echo_rooms", "tests"], lore = "Six hours of an empty room. Near the end, it is not."},
	"usb": {name = "USB key", home = Facility.Kind.SECURITY, rules = ["offices"], lore = "One folder, named DO NOT OPEN. Opened 41 times."},
	"pda": {name = "broken PDA", home = -1, rules = ["hatches"], lore = "One note, never sent: it learns too fast, I have seen to the cradle."},
	"drive": {name = "server drive", home = Facility.Kind.SERVERS, maybe = true, lore = "A map of every room it has been in. It has been in all of them."},
	"collar": {name = "spare collar", home = Facility.Kind.STORAGE, maybe = true, lore = "One size up from the last. So was the last."},
}

## Where there is room on what stands in those rooms: [what, its variant or -1, and then places
## on it: where, and how far it is turned].
const TOPS := {
	"documents": [["counter", -1, [Vector3(-0.55, 1.096, 0.60), 0.0], [Vector3(0.0, 1.096, 0.60), 0.0], [Vector3(0.55, 1.096, 0.60), 0.0]]],
	"blood": [["cln_bench", -1, [Vector3(0.33, 0.861, 0.44), 0.15], [Vector3(-0.87, 0.861, 0.44), -0.1]]],
	"blueprints": [["dev_bench", 1, [Vector3(-0.05, 0.926, 0.555), 0.0]]],
	"usb": [["desk", -1, [Vector3(-0.50, 0.763, 0.25), 0.0]]],
	"coolant": [["cryo", 0, [Vector3(0.58, 1.02, 0.81), 0.0], [Vector3(-0.58, 1.02, 0.81), 0.0], [Vector3(0.58, 1.02, -0.81), PI], [Vector3(-0.58, 1.02, -0.81), PI]],
		["cryo", 1, [Vector3(0, 0.94, 0.755), 0.0], [Vector3(-0.755, 0.94, 0), -PI / 2]]],
	"tapes": [["subject", -1, [Vector3(0.95, 0.0, 0.15), 0.5], [Vector3(-0.95, 0.0, 0.15), -0.5], [Vector3(0.25, 0.0, 0.88), 0.2]]],
	"collar": [["pallet", 0], ["pallet", 1], ["pallet", 2]], # on top of the cases: see _on_cases
}

const ROOM := 0.26 ## what one takes up, from its middle
const REACH := 4.0 ## the host sees others where they were a moment ago

var game: Game
var goal := {} ## {any = how many}, {one = id}, or nothing
var spots := {} ## id -> where each lay at first
var lying := {} ## id -> its Valuable
var held := {} ## id -> who has it, by peer id
var out := {} ## id -> who got out with it
var _solids := {} ## cell -> what stands on the floor there, as rectangles

# --- Before a run ---

## Host only, before a run: which to ask for in a building with these rules. Either
## {any = how many, of whatever there is} or {one = id}.
static func draw(rules: Dictionary, people: int) -> Dictionary:
	var sure := ITEMS.keys().filter(func(id: String) -> bool: return not ITEMS[id].has("maybe") and _has_room(rules, id))
	if randf() < 0.5:
		return {one = sure.pick_random()}
	var big: bool = rules.has("halls") and rules.halls.z >= 90
	var many := 2 + int(big) + int(people >= 4) + int(people >= 7)
	return {any = clampi(many, 1, sure.size() - 1)}

static func _has_room(rules: Dictionary, id: String) -> bool:
	for key: String in ITEMS[id].get("rules", []):
		if rules.has(key):
			var many: Variant = rules[key]
			return many > 0 if many is int or many is float else many.x > 0 if many is Vector2i else many != false
	return true

static func name_of(id: String) -> String:
	return ITEMS[id].name if ITEMS.has(id) else ""

static func words(what: Dictionary) -> String:
	what = checked(what)
	if what.has("one"):
		return "Bring out the %s" % name_of(what.one)
	if what.has("any"):
		return "Bring out any %d valuables" % what.any if what.any > 1 else "Bring out any valuable"
	return ""

## It came over the network.
static func checked(from: Variant) -> Dictionary:
	if from is Dictionary:
		if from.get("one") is String and ITEMS.has(from.one):
			return {one = from.one}
		if from.get("any") is int and from.any > 0:
			return {any = mini(from.any, ITEMS.size() - 1)}
	return {}

# --- Laying them out ---

## Lay them out, the same on every computer. Uses its own random numbers, never the global
## ones, and runs after the building is finished: maps must not change because of it.
## `goals` are all of this run's, since a challenge can rule places out.
func begin(goals: Dictionary, map_seed: int) -> void:
	clear()
	goal = checked(goals.get("valuables"))
	if goal.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("valuables %d" % map_seed)
	var rule: Variant = goals.get("challenge")
	var barred := _barred(str(rule.get("id", "")) if rule is Dictionary else "")
	# Anything that has a place of its own in here, in no order
	var order := ITEMS.keys()
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var was: String = order[i]
		order[i] = order[j]
		order[j] = was
	var homes := {}
	for id: String in order:
		homes[id] = [] if barred.has(id) else _home(id)
	var fits := order.filter(func(id: String) -> bool: return not homes[id].is_empty())
	fits.append_array(order.filter(func(id: String) -> bool: return homes[id].is_empty())) # those come last
	var chosen: Array[String] = []
	var many: int = goal.get("any", 0) + 1
	if goal.has("one"):
		chosen.append(goal.one)
		many = rng.randi_range(3, 5)
	for id: String in fits:
		if chosen.size() < many and not chosen.has(id):
			chosen.append(id)
	for id in chosen:
		var places: Array = homes[id]
		if places.is_empty():
			places = _anywhere(barred.has("coolant"))
		var clear_of_others := places.filter(func(at: Transform3D) -> bool:
			return spots.values().all(func(o: Transform3D) -> bool: return o.origin.distance_to(at.origin) > 3.0))
		if not clear_of_others.is_empty():
			places = clear_of_others
		if places.is_empty():
			places = [Transform3D(Basis(), game.facility.cell_pos(game.facility.lair + game.facility.deck_way))]
		spots[id] = places[rng.randi_range(0, places.size() - 1)]
		_put(id, spots[id], game.facility.kind_at(game.facility.cell_of(spots[id].origin)) == Facility.Kind.COOLANT and id == "coolant" and not Crawlways.inside(spots[id].origin))
	for id: String in spots:
		if absf(spots[id].origin.y) < 0.01:
			game.facility.goods.append(spots[id].origin)
	_solids.clear()

func clear() -> void:
	goal = {}
	spots = {}
	lying = {} # they go with the world
	held = {}
	out = {}
	_solids = {}

## What cannot lie at home, or the challenge could not be kept.
static func _barred(challenge: String) -> Array[String]:
	var bars: Array[String] = []
	var said := challenge.to_lower()
	for rule: Array in [["pda", ["tunnel", "crawl"]], ["coolant", ["cold", "froz", "freez", "frost", "coolant"]], ["interface", ["chamber", "lair", "vault"]]]:
		if rule[1].any(func(word: String) -> bool: return said.contains(word)):
			bars.append(rule[0])
	return bars

## Every place for it in its own kind of room, on the best sort of thing there is.
func _home(id: String) -> Array[Transform3D]:
	var f := game.facility
	var places: Array[Transform3D] = []
	if id == "pda":
		return _in_tunnels()
	if id == "interface":
		return _in_vault()
	var kind: int = ITEMS[id].home
	for n: Node in f.get_children():
		if not n.has_meta("kind") or not TOPS.has(id) or f.kind_at(f.cell_of(n.position)) != kind:
			continue
		for top: Array in TOPS[id]:
			if n.get_meta("kind") != top[0] or top[1] >= 0 and (n.get_meta("variant") % 3 if top[0] == "cryo" else n.get_meta("variant")) != top[1]:
				continue
			for spot: Array in _on_cases(top[1]) if id == "collar" else top.slice(2):
				var at: Transform3D = n.transform * Transform3D(Basis(Vector3.UP, spot[1]), spot[0])
				if at.origin.y > 0.1 or _free(at.origin, f.cell_of(at.origin)):
					places.append(at)
	if places.is_empty() and kind != Facility.Kind.COOLANT: # the mist on the floor there swallows every beam
		places = _on_floor(f.cells.filter(func(c: Vector2i) -> bool: return f.kind_at(c) == kind))
	return places

## Some of the cases on a pallet have another on top of them: see Furniture._pallet, which
## this follows.
static func _on_cases(variant: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("pallet %d" % variant)
	var tops := []
	for i in 2:
		for j in 2:
			var high := rng.randf() >= 0.4
			tops.append([Vector3(-0.35 + i * 0.7, 1.352 if high else 0.742, -0.3 + j * 0.6), 0.4 + i + j * 2.0])
	return tops

## Under the head-rig it was made for, on the block that the frame stands on.
func _in_vault() -> Array[Transform3D]:
	var f := game.facility
	if f.kind_at(f.lair) != Facility.Kind.CONTAINMENT:
		return []
	var way := Vector3(f.deck_way.x, 0, f.deck_way.y)
	var vault := Transform3D(Basis(Vector3.UP.cross(way), Vector3.UP, way), f.cell_pos(f.lair))
	var places: Array[Transform3D] = []
	for x: float in [-0.22, 0.0, 0.22]:
		places.append(vault * Transform3D(Basis(Vector3.UP, x), Vector3(x, 0.22, -1.02)))
	return places

## In the recesses, where somebody else squeezed in before you.
func _in_tunnels() -> Array[Transform3D]:
	var w := game.facility.crawl
	var places: Array[Transform3D] = []
	if w == null:
		return places
	for c: Vector2i in w.niches:
		var side := Vector3(w.niches[c].x, 0, w.niches[c].y)
		places.append(Transform3D(Basis(Vector3.UP, atan2(-side.x, -side.z) + 0.3), Crawlways.foot(c) + side * (Crawlways.WIDTH / 2 + 0.45)))
	if places.is_empty():
		for c: Vector2i in w.bore:
			if not w.mouth(c) and w.bore[c].size() == 2:
				var way := Vector3(w.bore[c][0].x, 0, w.bore[c][0].y)
				places.append(Transform3D(Basis(), Crawlways.foot(c) + way * 1.2 + way.cross(Vector3.UP) * (Crawlways.WIDTH / 2 - 0.3)))
	return places

## For whatever has no room of its own in this building, or may not lie there.
func _anywhere(warm: bool) -> Array[Transform3D]:
	var f := game.facility
	var cold := Frost.reach(f) if warm else {}
	var way_out := f.cell_pos(f.exit_cell)
	var usual := [Facility.Kind.LOBBY, Facility.Kind.LAB, Facility.Kind.STORAGE, Facility.Kind.SERVERS, Facility.Kind.PLANT]
	for kinds: Array in [usual, [-1], []]:
		var places := _on_floor(f.cells.filter(func(c: Vector2i) -> bool:
			return (kinds.is_empty() or kinds.has(f.kind_at(c))) and f.kind_at(c) != Facility.Kind.COOLANT and not cold.has(c) and f.path_distance(way_out, f.cell_pos(c)) > Facility.CELL * 5))
		if not places.is_empty():
			return places
	return []

## On the floor of these cells, by a wall, and out of everybody's way.
func _on_floor(cells: Array) -> Array[Transform3D]:
	var f := game.facility
	var places: Array[Transform3D] = []
	for c: Vector2i in cells:
		if f.tunnels.has(c) or f.is_catwalk(f.kind_at(c)) or c == f.lair or c.y > Facility.GH - 7 or f.crawl and f.crawl.mouth(c) or f.airlocks.any(func(a: Array) -> bool: return a[0] == c):
			continue
		var walls := f.wall_dirs(c)
		for x: float in [-1.4, -1.1, -0.85, 0.85, 1.1, 1.4]:
			for z: float in [-1.4, -1.1, -0.85, 0.85, 1.1, 1.4]:
				var sides: Array[Vector2i] = [Vector2i(int(signf(x)), 0), Vector2i(0, int(signf(z)))]
				var wall := walls.find(sides[0]) if absf(x) > absf(z) else walls.find(sides[1])
				if wall < 0:
					continue
				var by_door := false
				for s in 2:
					by_door = by_door or f.is_door(c, c + sides[s]) and absf(z if s == 0 else x) < 1.35
				var at := f.cell_pos(c) + Vector3(x, 0, z)
				if not by_door and _free(at, c):
					places.append(Transform3D(Basis(Vector3.UP, atan2(-walls[wall].x, -walls[wall].y) + 0.25 * signf(x * z)), at))
	return places

## Nothing stands on this bit of floor, or wants room there.
func _free(at: Vector3, c: Vector2i) -> bool:
	var f := game.facility
	if _solids.is_empty():
		_measure()
	var p := Vector2(at.x, at.z)
	for r: Rect2 in _solids.get(c, []):
		if p.distance_to(p.clamp(r.position, r.end)) < ROOM:
			return false
	for d in f.puddles:
		if p.distance_to(Vector2(d.x, d.y)) < d.z + 0.4:
			return false
	for all: Array in [[f.panels, 1.2], [f.boards, 1.2], [f.batteries, 0.7], [f.blast_doors, 1.5]]:
		for n: Node3D in all[0]:
			if p.distance_to(Vector2(n.position.x, n.position.z)) < all[1]:
				return false
	return true

## Everything solid that comes near the floor, by the cells it reaches into.
func _measure() -> void:
	var f := game.facility
	for s: CollisionShape3D in f.find_children("*", "CollisionShape3D", true, false):
		var on := s.get_parent() as CollisionObject3D
		if on == null or not on.collision_layer & 1 or s.shape == null:
			continue
		var size := Vector3.ZERO
		if s.shape is BoxShape3D:
			size = s.shape.size
		elif s.shape is CylinderShape3D:
			size = Vector3(s.shape.radius * 2, s.shape.height, s.shape.radius * 2)
		else:
			continue
		var b := f.global_transform.affine_inverse() * s.global_transform * AABB(-size / 2, size)
		if b.end.y < 0.03 or b.position.y > 0.5:
			continue
		var r := Rect2(b.position.x, b.position.z, b.size.x, b.size.z)
		var from := Vector2i(((r.position - Vector2.ONE * ROOM) / Facility.CELL).floor())
		var to := Vector2i(((r.end + Vector2.ONE * ROOM) / Facility.CELL).floor())
		for x in range(from.x, to.x + 1):
			for y in range(from.y, to.y + 1):
				_solids.get_or_add(Vector2i(x, y), []).append(r)

func _put(id: String, at: Transform3D, strapped := false) -> void:
	var v := Valuable.new()
	v.id = id
	v.on_wall = strapped
	lying[id] = v
	game.world.add_child(v)
	v.transform = at.translated(Vector3.UP * Valuable.UP)

## It is not there any more, and neither are the dots on it.
func _pick_up(id: String) -> void:
	var v: Valuable = lying.get(id)
	if v == null:
		return
	lying.erase(id)
	var was := v.box()
	v.queue_free()
	var amber := game.record.amber
	for p: Vector3 in amber:
		if amber[p] and was.has_point(p):
			amber[p] = false
	game.player.lidar.forget_amber()

## These came in from a teammate, who may have fired them before hearing that it was gone.
func check_dots(dots: PackedVector3Array) -> void:
	var amber := game.record.amber
	if amber.is_empty():
		return
	var boxes := lying.values().map(func(v: Valuable) -> AABB: return v.box())
	for p in dots:
		if amber.get(p, false) and not boxes.any(func(b: AABB) -> bool: return b.has_point(p)):
			amber[p] = false

# --- Taking them, and losing them again ---

func request(id: String) -> void:
	_wanted.rpc_id(1, id)

@rpc("any_peer", "call_local", "reliable")
func _wanted(id: String) -> void:
	var p: Player = game.players.get(multiplayer.get_remote_sender_id())
	if multiplayer.is_server() and game.state == Game.State.PLAY and lying.has(id) and p in game.living() and p.global_position.distance_to(lying[id].global_position) < REACH:
		_taken.rpc(id, p.peer_id)

@rpc("authority", "call_local", "reliable")
func _taken(id: String, by: int) -> void:
	if not lying.has(id):
		return
	_pick_up(id)
	held[id] = by
	if by == game.player.peer_id:
		Sfx.play("pickup", -8.0)
		game.say(name_of(id).to_upper())

## What this player has with them, always in the same order.
func carried_by(peer: int) -> Array[String]:
	var ids: Array[String] = []
	for id: String in ITEMS:
		if held.get(id) == peer:
			ids.append(id)
	return ids

## What was brought out, by anybody.
func brought() -> Array[String]:
	var ids: Array[String] = []
	for id: String in ITEMS:
		if out.has(id):
			ids.append(id)
	return ids

## Host only: this player is caught, has drowned or has left. What they had stays there.
func drop(p: Player) -> void:
	var ids := carried_by(p.peer_id)
	if game.state != Game.State.PLAY or ids.is_empty():
		return
	var places := PackedVector3Array()
	var from := _findable(game.left_at(p.global_position))
	for id in ids:
		places.append(_beside(from, p.global_rotation.y, places))
	_dropped.rpc(p.peer_id, PackedStringArray(ids), places)

@rpc("authority", "call_local", "reliable")
func _dropped(by: int, ids: PackedStringArray, places: PackedVector3Array) -> void:
	for i in mini(ids.size(), places.size()):
		if held.get(ids[i]) == by:
			held.erase(ids[i])
			_put(ids[i], Transform3D(Basis(Vector3.UP, places[i].x * 7.0), places[i]))

## Nothing can be scanned in the mist on the floor of the coolant bay: then just outside it.
func _findable(at: Vector3) -> Vector3:
	var f := game.facility
	if Crawlways.inside(at) or f.kind_at(f.cell_of(at)) != Facility.Kind.COOLANT:
		return at
	var best := at
	var least := INF
	for c in f.cells:
		if f.room_of[c] < 0:
			var d := f.path_distance(at, f.cell_pos(c))
			if d < least:
				least = d
				best = f.cell_pos(c)
	return best

## Room for one on the floor around here: no wall in between, and floor under it.
func _beside(from: Vector3, yaw: float, others: PackedVector3Array) -> Vector3:
	var space := game.get_world_3d().direct_space_state
	for far: float in [0.8, 0.55, 1.15, 1.6]:
		for i in 12:
			var way := Vector3.RIGHT.rotated(Vector3.UP, yaw + i * TAU / 12.0)
			var at := from + way * far
			if Array(others).any(func(o: Vector3) -> bool: return o.distance_to(at) < 0.45) or lying.values().any(func(v: Valuable) -> bool: return v.global_position.distance_to(at) < 0.5):
				continue
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.3, at + Vector3.UP * 0.3 + way * ROOM, 1)).is_empty():
				continue
			var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 0.3, 1))
			if under.is_empty() or absf(under.position.y - from.y) > 0.08 or game.facility.in_puddle(at):
				continue
			return at
	return from + Vector3.RIGHT.rotated(Vector3.UP, others.size() * 1.3) * 0.25 * mini(1, others.size())

## Host only. Once the tunnels are full, what lay in them comes up by the hatches.
func float_up() -> void:
	for id: String in lying.keys():
		var at: Vector3 = lying[id].global_position
		if Crawlways.inside(at):
			_afloat.rpc(id, _beside(game.ashore(at), at.x, PackedVector3Array()))

@rpc("authority", "call_local", "reliable")
func _afloat(id: String, to: Vector3) -> void:
	if lying.has(id):
		_pick_up(id)
		_put(id, Transform3D(Basis(Vector3.UP, to.x * 7.0), to))

## Host only: this player is through the hatch, and so is everything they had.
func got_out(p: Player) -> void:
	var ids := carried_by(p.peer_id)
	if not ids.is_empty():
		_brought.rpc(p.peer_id, PackedStringArray(ids))

@rpc("authority", "call_local", "reliable")
func _brought(by: int, ids: PackedStringArray) -> void:
	for id in ids:
		if held.get(id) == by:
			held.erase(id)
			out[id] = by

# --- How it is going ---

func _needed() -> int:
	return goal.get("any", 1)

func _counting(ids: Array) -> int:
	return ids.size() if goal.has("any") else int(ids.has(goal.get("one")))

func state() -> Job.State:
	if goal.is_empty():
		return Job.State.OPEN
	if _counting(out.keys()) >= _needed():
		return Job.State.DONE
	var over := game.state not in [Game.State.PLAY, Game.State.INTRO]
	if over or _counting(out.keys() + held.keys() + lying.keys()) < _needed():
		return Job.State.FAILED
	return Job.State.OPEN

## Those that are out or on their way, of how many; and how many of them are out, as long as
## that is not the same.
func progress() -> String:
	if goal.is_empty():
		return ""
	var gone := _counting(out.keys())
	var all := gone + _counting(held.keys())
	return "%d / %d%s" % [all, _needed(), "  (%d out)" % gone if gone > 0 and gone < all else ""]
