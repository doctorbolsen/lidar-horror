extends RefCounted
## The contracts before a run: alone, with a full house voting, and with a controller.
const FakeJob := preload("res://tests/fake_job.gd")

static func run(t: Node) -> void:
	var g: Game = t.g
	g.job.queue_free()
	g.job = FakeJob.new()
	g.add_child(g.job)
	await t.wait(2.5)
	g.choose_mode(Game.Mode.CONTRACTED)
	g.start()
	await t.wait(0.2)
	await t.snap("b_alone")
	t.get_viewport().push_input(_key(KEY_RIGHT))
	t.get_viewport().push_input(_key(KEY_RIGHT))
	await t.snap("b_alone_long")
	# As if seven others were here
	g.profiles = load("res://tests/view_lobby.gd").Crowd.new()
	var b := Crowded.new()
	b.game = g
	g.brief.get_parent().add_child(b)
	b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.offers = g.brief.offers
	g.brief.visible = false
	b.visible = true
	b.left = 21.0
	b.votes = {3: 0, 1: 1, 2: 1}
	await t.snap("b_votes")
	b.votes = {3: 0, 1: 0, 2: 0, 4: 0, 5: 0, 6: 0, 7: 0, 8: 0}
	b.left = 6.0
	await t.snap("b_full")
	b.picked = 0
	await t.snap("b_settled")
	b.queue_free()
	g.to_menu()
	Pad.active = true
	g.start()
	await t.snap("b_pad")
	Pad.active = false
	g.to_menu()

static func _key(k: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	return e

## Draws itself as if everybody in `votes` were connected.
class Crowded extends Brief:
	func alone() -> bool:
		return false
	func present(_id: int) -> bool:
		return true
	func _process(_dt: float) -> void:
		queue_redraw()
