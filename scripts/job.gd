class_name Job
extends Node
## The optional objectives of a CONTRACTED run: what can be asked for, what was, and how it
## is going. The host decides; the others are told.
##
## `goals` is plain data, for the network: {valuables = {}, contract = {}, challenge = {}},
## each empty if it is not asked for. Valuables are Loot's business, the other two are ours.

enum State { OPEN, DONE, FAILED }

var game: Game
var goals := {}

## Host only, before a run: what to ask for, going by what was switched on (see Game.wants).
## Returns {valuables, challenge, offers}: up to three contracts to choose from, none of
## which clash with the challenge.
func draw(_rules: Dictionary, _wants: Dictionary, _people: int) -> Dictionary:
	return {valuables = {}, challenge = {}, offers = []}

## A goal in words, for the cards before a run and the list during it.
func words(_kind: String, _goal: Dictionary) -> String:
	return ""

## A run begins, on every computer; the building and the players are there.
func begin(asked: Dictionary) -> void:
	goals = asked

## The run is cleared away.
func clear() -> void:
	goals = {}

## Every goal of this run: {kind, text, progress, state}, in the order of `goals`.
func results() -> Array[Dictionary]:
	return []
