extends RefCounted
## Codes, addresses, what strangers on the network may say, and the lobby. Nothing
## here talks to anybody outside; tests/nat.sh tries it all behind pretend routers.
static func run(t: Node) -> void:
	var same := true
	var typo := 0
	var seen := {}
	for i in 3000:
		var ip := "%d.%d.%d.%d" % [randi_range(1, 223), randi() % 256, randi() % 256, randi() % 256]
		var port := randi_range(1, 65535)
		var kind: Reach.Kind = i % 2
		var code := Reach.encode(ip, port, kind)
		seen[code.left(4)] = true
		var got := Reach.decode((" " + code.to_lower().replace("-", " ")) if i % 3 else code)
		if got != {ip = ip, port = port, kind = kind}:
			same = false
		var at := randi() % 14
		if code[at] != "-":
			var other := Reach.LETTERS[(Reach.LETTERS.find(code[at]) + randi_range(1, 31)) % 32]
			if Reach.decode(code.left(at) + other + code.substr(at + 1)):
				typo += 1
	t.check(same, "a code says where the host is, however it is typed")
	t.check(typo < 8, "and a slip of the finger is noticed (%d of 3000 were not)" % typo)
	t.check(Reach.decode("").is_empty() and Reach.decode("AAAA-AAAA-AAA0").is_empty() and Reach.decode("192.168.1.10").is_empty(), "nonsense is no code")
	t.check(Reach.address("192.168.1.10") == {ip = "192.168.1.10", port = Reach.PORT} and Reach.address(" a.example:99 ") == {ip = "a.example", port = 99} and Reach.address("a.b:99999").is_empty() and Reach.address("hello").is_empty(), "addresses still work, with a port or without")
	t.check(Reach.is_private("100.70.1.1") and Reach.is_private("172.20.0.1") and not Reach.is_private("172.40.0.1") and not Reach.is_private("8.8.8.8"), "and it knows a home address from a real one")
	# STUN: a right answer, and wrong ones
	var q := Reach._question()
	var a := PackedByteArray([1, 1, 0, 12]) + q.slice(4) + PackedByteArray([0, 0x20, 0, 8, 0, 1, 0x5f ^ 0x21, 0xf5 ^ 0x12, 203 ^ 0x21, 0 ^ 0x12, 113 ^ 0xA4, 7 ^ 0x42])
	t.check(Reach._read(a, q) == {ip = "203.0.113.7", port = 0x5ff5}, "reads its own address from outside")
	var held := true
	for i in 500:
		var bad := a.duplicate()
		bad.resize(randi() % (a.size() + 1))
		if bad.size() > 24:
			bad[randi_range(20, bad.size() - 1)] = randi() % 256
		Reach._read(bad, q)
		held = held and Reach._read(a, Reach._question()).is_empty()
	t.check(held, "and takes no answer it did not ask for")
	# The menu and the lobby
	var g := Game.new()
	t.g = g
	g.skip_intro = true
	t.add_child(g)
	await t.frames(2)
	for plate: String in ["CO-OP", "JOIN"]:
		while g.title.items()[g.title.choice] != plate:
			t.press(KEY_DOWN)
		t.press(KEY_ENTER)
	await t.frames(2)
	t.check(g.address.visible and g.reach._voice != null, "JOIN asks for a code and calls out")
	var r := g.reach
	for said: String in ["DETECTION! 0.1 5 2 -", "DETECTION! %s x 2 -" % Reach.VERSION, "DETECTION!", "hello there all of you"]:
		r._heard("10.0.0.9", said.split(" "))
	t.check(r.nearby.is_empty(), "other versions and nonsense are not listed")
	for i in 9:
		r._heard("10.0.0.%d" % (i + 2), ("DETECTION! %s 24565 77 -" % Reach.VERSION).split(" "))
	t.check(r.nearby.size() == 3 and r.nearby[0].count == Game.MAX_PLAYERS, "nor more than fit")
	r.nearby.clear()
	g.join_game("ABCD-EFGH-JKLM")
	t.check(g.state == Game.State.MENU and g.menu_note.contains("mistake"), "a wrong code is refused at once")
	g.join_game(Reach.encode("203.0.113.9", 5000, Reach.Kind.ANSWER))
	t.check(g.state == Game.State.MENU and g.menu_note.contains("host"), "so is one meant for the host")
	r.way = Reach.Way.KNOCK
	t.check(not r.answer(Reach.encode("203.0.113.9", 5000, Reach.Kind.HOST)) and r.answer(Reach.encode("203.0.113.9", 5000, Reach.Kind.ANSWER)) and r._knocks.size() == 1, "and the host only takes answers")
	g.to_menu()
	t.check(r._knocks.is_empty() and r.way == Reach.Way.NONE and not g.address.visible, "leaving forgets it all")
