extends RefCounted
## The figure on the roof, on the title screen. The kill itself is the part "kill".
static func run(t: Node) -> void:
	await t.wait(0.5)
	t.g.title.age = Title.CYCLE - 1.9 + 0.55
	t.g.title.set_process(false)
	t.g.title._process(0.016)
	await t.snap("title_roof")
