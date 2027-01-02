class_name RunLog
extends RefCounted
## What happened in one run, for the map at the end of it. Unlike the dots on
## screen, nothing here is ever recycled, washed away or corrupted. In co-op every
## player's dots are sent to the others, a few bytes each, so the map is everyone's.

enum { WALL, ENTITY, OTHER, VALUABLE } ## what a beam hit: the building, it, smoke and people, or something worth taking
const IT := 0 ## its track, next to the players' (by peer id)
const FINE := 0.15 ## two readings closer together than this count as one place
const FINER := 0.04 ## and on a valuable, which is small
const MOST := 250000 ## a full map of COMPLEX fits
const STEP := 0.25 ## seconds between footprints
const SCALE := 0.005 ## metres per step in a packet: 6 bytes a dot
const LOW := Vector3(-60, -40, -150) ## the biggest custom building goes that far north

var points := PackedVector3Array()
var times := PackedFloat32Array()
var kinds := PackedByteArray()
var beams := 0 ## every reading there was, kept or not
var tracks := {} ## peer id or IT -> [positions, times]
var ends: Array[Dictionary] = [] ## {id, pos, time, out, back, drowned}: who was caught or got out, where, and when they were seen again (INF: never)
var breaks := {} ## peer id -> the footprints they did not walk to, but were grown again at
var closest := INF ## how near it came to you while you lived
var others := {} ## peer id -> the dots that player has put up, newest last
var amber := {} ## the exact places of all dots on valuables, anybody's -> whether the thing is still there
var _known := {}
var _known_fine := {}
var _queue := PackedByteArray() ## our own dots, not yet sent
var _wait := 0.0

func add(p: Vector3, kind: int, time: float) -> void:
	beams += 1
	if kind == OTHER or points.size() >= MOST:
		return
	var fine := kind == VALUABLE
	var at := Vector3i((p / (FINER if fine else FINE)).floor())
	var known := _known_fine if fine else _known
	if known.has(at):
		return
	known[at] = true
	points.append(p)
	times.append(time)
	kinds.append(kind)

# --- Sharing them ---

func queue(p: Vector3, kind: int) -> void:
	var v := ((p - LOW) / SCALE).round().clamp(Vector3.ZERO, Vector3(65535, 16383, 65535))
	var at := _queue.size()
	_queue.resize(at + 6)
	_queue.encode_u16(at, int(v.x))
	_queue.encode_u16(at + 2, int(v.y) | kind << 14)
	_queue.encode_u16(at + 4, int(v.z))

## At most this many bytes of what is waiting to be sent.
func packet(most := 3000) -> PackedByteArray:
	var out := _queue.slice(0, most)
	_queue = _queue.slice(out.size())
	return out

## A teammate's dots. Returns where they are.
func take(id: int, data: PackedByteArray, time: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for at in range(0, data.size() - 5, 6):
		var y := data.decode_u16(at + 2)
		var p := Vector3(data.decode_u16(at), y & 16383, data.decode_u16(at + 4)) * SCALE + LOW
		out.append(p)
		add(p, y >> 14, time)
		if y >> 14 == VALUABLE:
			amber[p] = true
	var all: PackedVector3Array = others.get(id, PackedVector3Array())
	all.append_array(out)
	if all.size() > Tuning.LIDAR_MAX_DOTS * 1.2:
		all = all.slice(-Tuning.LIDAR_MAX_DOTS)
	others[id] = all
	return out

# --- Footprints ---

func sample(game: Game, dt: float) -> void:
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = STEP
	for p in game.living():
		step(p.peer_id, p.global_position, game.run_time)
	step(IT, game.monster.global_position, game.run_time)
	if game.player.alive and not game.player.escaped:
		var by := game.apart(game.player.global_position)
		closest = minf(closest, by if by < Game.FAR else INF)

func step(id: int, p: Vector3, time: float) -> void:
	if not tracks.has(id):
		tracks[id] = [PackedVector3Array(), PackedFloat32Array()]
	var t: Array = tracks[id]
	var n: int = t[0].size()
	# Standing still only moves the last footprint on in time.
	if n > 1 and t[0][n - 1].distance_to(p) < 0.2 and t[0][n - 2].distance_to(p) < 0.2:
		t[1][n - 1] = time
		return
	t[0].append(p)
	t[1].append(time)

func gone(p: Player, out: bool, time: float, drowned := false) -> void:
	step(p.peer_id, p.global_position, time)
	ends.append({"id": p.peer_id, "pos": p.global_position, "time": time, "out": out, "back": INF, "drowned": drowned})

## Somebody who was caught is alive again, somewhere else.
func back(p: Player, time: float) -> void:
	for e in ends:
		if e.id == p.peer_id:
			e.back = minf(e.back, time)
	if not tracks.has(p.peer_id):
		tracks[p.peer_id] = [PackedVector3Array(), PackedFloat32Array()]
	var t: Array = tracks[p.peer_id]
	t[0].append(p.global_position)
	t[1].append(time)
	breaks.get_or_add(p.peer_id, []).append(t[0].size() - 1)
