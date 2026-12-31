extends RefCounted
## The lobby in every state, and the place to type a code.
static func run(t: Node) -> void:
	var g: Game = t.g
	var r := g.reach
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
	r.way = Reach.Way.KNOCK
	r.code = code
	g.ask_address()
	await t.snap("l_host_typing")
	g.close_address()
	r.way = Reach.Way.NONE
	r.code = ""
	g.menu_note = "Connecting"
	await t.snap("l_guest")
	r.code = Reach.encode("44.44.44.20", 40112, Reach.Kind.ANSWER)
	await t.snap("l_guest_answer")
