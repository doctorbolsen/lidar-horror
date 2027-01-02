extends RefCounted
## The lobby in every state, and the place to type a code.

## Names of every length, in colours that are hard to read on steel.
class Crowd extends Profiles:
	const CALLED := ["Mara", "xX_ShadowThief_Xx", "WWWWWWWWWWWWWWWWWWWW", "Ö", "Player 5", "jj", "the last of us", "Bo"]
	const HUES := [Color(0.3, 0.45, 1.0), Color(0.3, 0.8, 0.35), Color(0.9, 0.2, 0.2), Color(0.95, 0.85, 0.3), Color(1.0, 0.55, 0.15), Color(1.0, 0.5, 0.75), Color(0.3, 0.9, 0.95), Color(0.95, 0.95, 0.95)]
	func name_of(peer: int) -> String:
		return CALLED[(peer - 1) % 8]
	func colour_of(peer: int) -> Color:
		return HUES[(peer - 1) % 8]

## Eight names, though there is no network to bring them.
static func fill(g: Game, many := 8) -> void:
	g.lobby.set_process(false)
	g.lobby.here.assign(range(1, many + 1))
	g.lobby.visible = true
	g.lobby.queue_redraw()

static func run(t: Node) -> void:
	var g: Game = t.g
	var r := g.reach
	var crowd := Crowd.new()
	crowd.game = g
	g.profiles = crowd
	await t.wait(2.5)
	g.ask_address()
	await t.snap("l_join")
	g.address.text = "K7QM-2XRD"
	for i in 2:
		r.nearby.append({ip = "192.168.1.%d" % (23 + i * 90), port = Reach.PORT, count = i + 1, code = "-", age = -99.0})
	await t.wait(0.1)
	await t.snap("l_join_near")
	g.close_address()
	g.state = Game.State.LOBBY
	var code := Reach.encode("44.44.44.10", 24565, Reach.Kind.HOST)
	for way: Reach.Way in [Reach.Way.LOOKING, Reach.Way.KNOCK, Reach.Way.SHUT, Reach.Way.HOME]:
		r.way = way
		r.code = code if way in [Reach.Way.KNOCK, Reach.Way.SHUT] else ""
		await t.wait(0.2)
		await t.snap("l_host_%d" % way)
	r.way = Reach.Way.SHUT
	r.code = code
	Settings.best = {100: 612.0, 101: 754.0}
	g.choose_mode(Game.Mode.CONTRACTED)
	g.choose_level(Levels.CUSTOM)
	g.menu_note = "There is a mistake in that code."
	fill(g)
	await t.snap("l_full")
	g.lobby.on = "contract"
	fill(g)
	await t.snap("l_wants")
	g.lobby.on = "custom"
	g.menu_note = ""
	fill(g, 3)
	await t.snap("l_custom")
	g.lobby.on = "mode"
	g.choose_mode(Game.Mode.ESCAPE)
	g.choose_level(Levels.MEDIUM)
	fill(g, 1)
	await t.snap("l_mode")
	g.choose_mode(Game.Mode.CONTRACTED)
	g.lobby.set_process(true)
	r.way = Reach.Way.KNOCK
	g.ask_address()
	await t.snap("l_host_typing")
	g.close_address()
	r.way = Reach.Way.NONE
	r.code = ""
	g.menu_note = "Connecting"
	await t.snap("l_guest")
	r.code = Reach.encode("44.44.44.20", 40112, Reach.Kind.ANSWER)
	await t.snap("l_guest_answer")
	r.code = ""
	g.state = Game.State.MENU
