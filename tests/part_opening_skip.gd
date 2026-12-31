## The opening scene, left at many different moments.
const Opening := preload("res://tests/part_opening.gd")

static func run(t) -> void:
	await t.fresh()
	var bad := []
	for when: float in [0.1, 2.0, Intro.BLIP + 0.1, 6.5, Intro.FETCH + 0.5, Intro.TAKE + 0.5, Intro.WEAR + 0.02, Intro.DOTS + 0.3, Intro.REACH + 0.5, Intro.LIFT + 0.3, Intro.CUT + 0.02, Intro.LOCK + 0.1, Intro.BACK + 0.02, Intro.GO + 0.7, Intro.SHUT + 1.0, Intro.SLAM + 0.05, Intro.SLAM + 0.7, Intro.TURN + 0.3, Intro.DARK + 0.6, Intro.SCAN + 0.1, Intro.END - 0.1]:
		var g: Game = await Opening.start(t, 7)
		var held: int = g.player.cam.get_child_count()
		await t.until(func() -> bool: return g.intro == null or g.intro.clock >= when, 40.0)
		t.press(KEY_ENTER)
		await t.frames(3)
		if not Opening.as_new(g) or g.player.cam.get_child_count() != held - 4:
			bad.append(when)
		await t.frames(50) # the hatch was still moving, perhaps
		if g.facility.door.rotation.y != 0.0 or g.facility.hatch_bolts.scale != Vector3.ONE or absf(fposmod(g.facility.hatch_wheel.rotation.z + 1.0, TAU) - 1.0) > 0.01:
			bad.append(-when)
	t.check(bad.is_empty(), "Enter leaves it at 21 different moments, with nothing left behind %s" % [bad if bad else ""])
	t.g.skip_intro = true
