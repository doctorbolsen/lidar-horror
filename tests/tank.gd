extends Node
## Measures whether the entity camps the cloning tank: where it is when somebody steps out.
## Not part of run.sh. Each trial is another map, with the entity somewhere on it, somewhat
## angry, and nobody to hunt. Prints one line of JSON for all of them:
##   godot --headless --fixed-fps 60 --path . res://tests/tank.tscn -- LEVEL FIRST_SEED TRIALS [RADIUS EVERY]
## RADIUS and EVERY stand in for Tuning.NOISE_CLONE and CLONE_NOISE_EVERY. Radius 0 is a tank
## without any noise: how often it is there by chance.
const CLOSE := 14.0 ## metres on foot: it finds them, or they run into it, within seconds

var g := Game.new()

func _ready() -> void:
	Settings.persist = false
	Reach.online = false
	var a := OS.get_cmdline_user_args()
	var radius := float(a[3]) if a.size() > 3 else Tuning.NOISE_CLONE
	var every := float(a[4]) if a.size() > 4 else Tuning.CLONE_NOISE_EVERY
	g.skip_intro = true
	add_child(g)
	var camped := 0
	var came := 0
	var near := 0.0
	for i in int(a[2]):
		g._begin(5000 + int(a[1]) + i, PackedInt32Array([1, 2]), false, int(a[0]))
		g.set_physics_process(false) # nobody is there to send anything to
		seed(31 + int(a[1]) + i)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		g.events.timer = 1e9
		g.tips.close()
		var f := g.facility
		var m := g.monster
		for p: Player in g.players.values():
			p.set_physics_process(false)
			p.safe = 1e9
			p.global_position = f.cell_pos(f.exit_cell)
		g.run_time = 400.0
		m.threat_set = randf_range(0.3, 1.0) * g.rules.threat
		m.global_position = f.cell_pos(f.random_cell())
		var tank := f.to_global(f.clone_lab.out_spot)
		for k in 60 * 15: # let it get into its stride
			await get_tree().physics_frame
		g.players[2].alive = false
		g.in_tank = 2
		g.tank_left = 1e9
		var wait := 0.0
		var was_close := false
		for k in int(60 * Tuning.CLONE_TIME):
			g._tank_noise = 1e9 # the game keeps quiet, this does it instead
			wait -= 1.0 / 60.0
			if wait <= 0.0 and radius > 0.0:
				wait = every
				NoiseBus.emit_noise(tank, radius)
			await get_tree().physics_frame
			if _close(f, m, tank):
				near += 1.0 / 60.0
				was_close = true
		camped += int(_close(f, m, tank))
		came += int(was_close)
	print(JSON.stringify({level = int(a[0]), radius = radius, every = every, trials = int(a[2]), camped = camped, came = came, near = near}))
	get_tree().quit()

func _close(f: Facility, m: Monster, tank: Vector3) -> bool:
	return not Crawlways.inside(m.global_position) and f.path_distance(m.global_position, tank) < CLOSE
