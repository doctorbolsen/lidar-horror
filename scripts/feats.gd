extends Node
## Achievements: when they are earned, and which this player has. Autoloaded as Feats.
## What there is, is in Achievements; here are the rules. Each computer judges for its own
## player, from what it is told anyway, so guests earn them like the host.
##
## "Get out" is out of the hatch alive. What you must not use is a matter of your own hands,
## but for the speakers, which belong to everybody, as does whatever the entity broke.
## Nothing counts in practice, on a custom level or in the tutorials, but for finishing
## those, and for "unaided", which is for practice alone.

const FILE := "user://achievements.cfg" ## beside the settings. Like those, the tests never touch it
const LESSONS: Array[String] = ["basic", "advanced"]

const SHOCKS := 5 ## uses of the bypass board
const UP_CLOSE := 2.0
const UNDERGROUND := 600.0
const DRAUGHT := 300.0
const BREATHLESS := 180.0
const CHORUS := 4
const ALL_OF_IT := 90 ## percent, as the map at the end says it
const HARDLY_ANY := 10
const ALOOF := 16.0 ## metres from the entity
const UNSEEN_FOR := 300.0
const IMPOSTOR := "drbolsen"

var done := {} ## id -> when, in seconds since 1970
var lessons := {} ## the tutorials finished, one of LESSONS -> true
var found := {} ## items of Loot.ITEMS that were ever found -> when, as above
var waiting: Array[String] = [] ## earned, and not shown yet

# This run
var game: Game
var lidar := false ## you have fired it
var radar := false
var shocks := 0
var announced := false ## somebody has used a speaker
var crawled := 0.0
var breathless := 0.0
var open_for := 0.0
var aloof := 0.0 ## seconds since you were last near the entity
var helped := false ## a cheat was on, if only for a moment, yours or the host's
var _look := 0.0

func _ready() -> void:
	load_file()
	Settings.changed.connect(_named) # and that is read before this: see the autoloads
	_named()

# --- What Game and the tools tell us ---

func begin(g: Game) -> void:
	game = g
	lidar = false
	radar = false
	shocks = 0
	announced = false
	crawled = 0.0
	breathless = 0.0
	open_for = 0.0
	aloof = 0.0
	helped = g.practice.bits() != 0
	for s in g.facility.speakers:
		s.turned_on.connect(func(_s: Speaker) -> void: announced = announced or not g.lifted()) # the alarm is not your doing

## Does this run count at all, and is it still going?
func counts() -> bool:
	return is_instance_valid(game) and game.fair and not game.tutorial

func _running() -> bool:
	return counts() and game.state == Game.State.PLAY and game.player != null

func _inside() -> bool:
	return _running() and game.player.alive and not game.player.escaped

## You are using the "lidar" or the "radar".
func used(tool: String) -> void:
	if is_instance_valid(game) and game.state == Game.State.PLAY: # the opening scene does not count
		set(tool, true)

func shocked() -> void:
	shocks += 1
	if not _inside():
		return
	if shocks >= SHOCKS:
		award("overstimulated")
	var me := game.player.global_position
	var it := game.monster.global_position
	if Crawlways.inside(me) == Crawlways.inside(it) and Vector2(me.x - it.x, me.z - it.z).length() <= UP_CLOSE: # it may be on the ceiling
		award("smell")

## The collar sounds, whoever pressed the button.
func called() -> void:
	if _inside() and game.tracker_holder == game.player.peer_id and game.facility.speakers.filter(func(s: Speaker) -> bool: return s.on).size() >= CHORUS:
		award("cecil")

func came_back() -> void:
	if _inside():
		award("back")

## Something was switched on in practice, by whoever may.
func cheated() -> void:
	helped = true

## The name in the settings, which is only there once it has been written to the end.
func _named() -> void:
	if Profiles.clean(Settings.called).to_lower() == IMPOSTOR:
		award("itsme")

## Our own player is out of the hatch.
func got_out() -> void:
	if not counts():
		return
	_look_round()
	var f := game.facility
	award(["zero", "mawson", "progress", "alone"][game.level])
	if not game.frozen:
		award("cooling")
		if not f.speakers.any(func(s: Speaker) -> bool: return s.dead) and not f.panels.any(func(p: Panel3D) -> bool: return p.smashed) and not f.blast_doors.any(func(d: BlastDoor) -> bool: return d.broken):
			award("love")
	if _left_lidar() and game.level >= Levels.MEDIUM:
		award("keep")
	if not lidar:
		award("undetected")
	if not radar:
		award("echolocation")
	if shocks == 0 and not announced:
		award("ethical")
	if game.level >= Levels.MEDIUM and _has_ice():
		award("forbidden")

## It is over for everybody, and the map is drawn.
func finished(won: bool) -> void:
	if not is_instance_valid(game):
		return
	if game.tutorial:
		if won:
			learned(LESSONS[int(game.advanced)])
		return
	if won and game.player.escaped:
		_judge_stars()
		if game.mode == Game.Mode.PRACTICE and game.level != Levels.CUSTOM and not helped and game.practice.bits() == 0:
			award("unaided")
	if not game.fair or game.level < Levels.HARD:
		return
	var mapped := roundi(game.recap.share * 100.0)
	if mapped >= ALL_OF_IT:
		award("plan")
	elif mapped < HARDLY_ANY and game.player.escaped:
		award("blueprints")

## Only now: some objectives are decided by whoever gets out last. The host has told
## everybody how they stand before it says that the run is over.
func _judge_stars() -> void:
	if not game.fair:
		return
	var stars := game.job.results().filter(func(r: Dictionary) -> bool: return r.state == Job.State.DONE).size()
	if stars >= 1 and game.level >= Levels.MEDIUM:
		award("hired")
	if stars >= 2 and game.level >= Levels.HARD:
		award("contractor")
	if stars >= 3 and game.level >= Levels.COMPLEX:
		award("spyware")

func learned(lesson: String) -> void:
	if not lessons.has(lesson):
		lessons[lesson] = true
		save()
	if LESSONS.all(func(l: String) -> bool: return lessons.has(l)):
		award("certified")

## Our own lidar lies in the cradle of a lidar test room.
func _left_lidar() -> bool:
	return game.dock_of(game.player.peer_id) != null

## Any tool that we have on us is frozen over, in our hands or not.
func _has_ice() -> bool:
	var me := game.player
	return range(Player.Tool.size()).any(func(t: int) -> bool:
		if t == Player.Tool.LIDAR and not me.has_lidar() or t == Player.Tool.RADAR and not me.has_radar() or t == Player.Tool.TRACKER and game.tracker_holder != me.peer_id:
			return false
		return me.frost(t) >= 1.0)

## As the crow flies, through floors too: the tunnels are no safer than a wall. The clock
## stands still while the entity is stunned or frozen, and in the quiet start, when it
## leaves everybody alone; but going near it then is still going near it.
func _keep_away(dt: float) -> void:
	var it := game.monster
	if game.player.global_position.distance_to(it.global_position) < ALOOF:
		aloof = 0.0
	elif not it.grace() and it.state not in [Monster.S.STUN, Monster.S.DOCILE]:
		aloof += dt
		if aloof >= UNSEEN_FOR:
			award("nobody")

func _process(dt: float) -> void: # stands still with the game
	if not _running():
		return
	if _inside():
		if game.player.crawling():
			crawled += dt
			if crawled > UNDERGROUND:
				award("ratman")
		if game.player.holding:
			breathless += dt
			if breathless > BREATHLESS:
				award("o2")
		if game.escaping:
			open_for += dt
			if open_for > DRAUGHT:
				award("tundra")
		_keep_away(dt)
	else:
		aloof = 0.0
	_look -= dt
	if _look <= 0.0:
		_look = 0.25
		_look_round()

## What everybody did together, for everybody who is still there to see it.
func _look_round() -> void:
	var f := game.facility
	if not f.speakers.is_empty() and f.speakers.all(func(s: Speaker) -> bool: return s.dead):
		award("address")
	if game.level >= Levels.MEDIUM and not f.batteries.is_empty() and f.batteries.all(func(b: Variant) -> bool: return b == null):
		award("radaro")

# --- Having them ---

func has(id: String) -> bool:
	return done.has(id)

func count() -> int:
	return Achievements.ALL.filter(func(a: Array) -> bool: return done.has(a[0])).size()

func award(id: String) -> void:
	if done.has(id) or not Achievements.known(id):
		return
	done[id] = int(Time.get_unix_time_from_system())
	waiting.append(id)
	save()

## Has this item ever been found?
func knows(item: String) -> bool:
	return found.has(item)

## Somebody in your game has just taken this item.
func find(item: String) -> void:
	if not counts() or not Loot.ITEMS.has(item):
		return
	if not found.has(item):
		found[item] = int(Time.get_unix_time_from_system())
		save()
	_count_items() # also if there was nothing new: another copy of the game may have found the rest

func _count_items() -> void:
	if Loot.ITEMS.keys().all(knows):
		award("collector")

func load_file(path := FILE) -> void:
	var f := ConfigFile.new()
	if (not Settings.persist and path == FILE) or f.load(path) != OK:
		return
	_add(f)
	_count_items()

## What is in the file on top of what we have. Ids we do not know are kept: they may be
## from a newer version.
func _add(f: ConfigFile) -> void:
	for id in f.get_section_keys("done") if f.has_section("done") else PackedStringArray():
		var when: Variant = f.get_value("done", id)
		if when is int and when > 0 and not done.has(id):
			done[id] = when
	for id in f.get_section_keys("found") if f.has_section("found") else PackedStringArray():
		var when: Variant = f.get_value("found", id)
		if when is int and when > 0 and not found.has(id):
			found[id] = when
	for l in LESSONS:
		if f.get_value("lessons", l, false) is bool and f.get_value("lessons", l, false):
			lessons[l] = true

func save(path := FILE) -> void:
	if not Settings.persist and path == FILE:
		return
	var f := ConfigFile.new()
	if f.load(path) == OK: # another copy of the game may have added to it
		_add(f)
	f = ConfigFile.new()
	for id: String in done:
		f.set_value("done", id, done[id])
	for id: String in found:
		f.set_value("found", id, found[id])
	for l: String in lessons:
		f.set_value("lessons", l, true)
	# In one go, or a crash halfway would cost everything
	if f.save(path + ".new") == OK:
		DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".new"), ProjectSettings.globalize_path(path))
