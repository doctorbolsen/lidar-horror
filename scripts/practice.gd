class_name Practice
extends Node
## Practice: the function keys and what they switch on. Only in Game.Mode.PRACTICE.
## The host's switches count for everybody: guests are told of every change and can turn
## nothing themselves. What you see of it is in PracticeHud and PracticePage.

enum Switch { INVINCIBLE, LIGHTS, UNSEEN, ENTITY, PANELS, CHARGE, SPRINT, PLACES, HACK } ## F1 to F9, in this order
const KEYS: Array[Key] = [KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6, KEY_F7, KEY_F8, KEY_F9]
const FOLD := KEY_F10 ## puts the strip of keys away, or back. Everybody's own
const NAMES: Array[String] = ["INVINCIBLE", "LIGHTS", "UNNOTICED", "ENTITY", "PANELS", "FULL CHARGE", "SPRINT X2", "PLACES", "INSTANT HACK"]
const ALL := (1 << 9) - 1

var game: Game
# The first three are Game.god, Game.bright and Game.unseen
var entity := false ## a marker on it
var panels := false ## and on every panel still up
var charge := false ## tools use nothing
var sprint := false ## twice as fast, and it does not tire you
var places := false ## a marker on everything worth finding
var instant := false ## a panel gives in at once
var folded := false ## only the lamps are on the screen, without the names

## Is this a run in which any of it is allowed?
func active() -> bool:
	return game.mode == Game.Mode.PRACTICE and not game.tutorial

## A run begins, or is over: everything off.
func clear() -> void:
	take(0)

## True if the key was used.
func key(k: Key) -> bool:
	if not active() or game.state != Game.State.PLAY:
		return false
	if k == FOLD:
		folded = not folded
	elif not flip(k):
		return false
	MenuRows.tick(game, "key")
	return true

## Turn the switch on this key over, whatever the mode. Only for the host, or alone.
func flip(k: Key) -> bool:
	var i := KEYS.find(k)
	if i < 0 or game.state != Game.State.PLAY or not multiplayer.is_server():
		return false
	take(bits() ^ (1 << i))
	if game.co_op():
		_told.rpc(bits())
	return true

func is_on(i: int) -> bool:
	return bits() & (1 << i) != 0

## All of them in one number, for the network.
func bits() -> int:
	var out := 0
	var on: Array[bool] = [game.god, game.bright, game.unseen, entity, panels, charge, sprint, places, instant]
	for i in on.size():
		out |= int(on[i]) << i
	return out

func take(lit: int) -> void:
	if lit:
		Feats.cheated()
	var on := func(i: Switch) -> bool: return lit & (1 << i) != 0
	game.god = on.call(Switch.INVINCIBLE)
	game.unseen = on.call(Switch.UNSEEN)
	entity = on.call(Switch.ENTITY)
	panels = on.call(Switch.PANELS)
	charge = on.call(Switch.CHARGE)
	sprint = on.call(Switch.SPRINT)
	places = on.call(Switch.PLACES)
	instant = on.call(Switch.HACK)
	if game.bright != on.call(Switch.LIGHTS):
		game.bright = on.call(Switch.LIGHTS)
		game.light_up()

@rpc("authority", "call_remote", "reliable")
func _told(lit: int) -> void:
	if active() and game.state in [Game.State.INTRO, Game.State.PLAY]: # the host may be a moment ahead
		take(lit & ALL)
