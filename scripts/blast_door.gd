class_name BlastDoor
extends AnimatableBody3D
## A steel door that drops from the ceiling. Worked from some security boards,
## cranked open by hand, battered down by the entity, or moved by a fault.

var index := 0
var airlock := -1 ## which airlock this belongs to, if any
var cells: Array[Vector2i] = []
var closed := false
var broken := false
var hits := 0
var lift := 0.0 ## progress of someone cranking it open by hand
var _slide: Tween
var settle := 0.0 ## time left before it can move again

func _ready() -> void:
	sync_to_physics = false
	add_to_group("interactable")
	var mat := Looks.metal(Color(0.235, 0.26, 0.265), -Facility.DOOR_H / 2 + 0.35, 0.1)
	var rib := Looks.metal(Color(0.36, 0.375, 0.375), -100.0, 0.7)
	var k := Kit.new()
	k.box(Vector3.ZERO, Vector3(Facility.DOOR_W + 0.1, Facility.DOOR_H, 0.16), mat, true, Basis(), 0.012)
	for y: float in [-0.7, 0.1, 0.9]: # ribs, so a scan shows a door and not a wall
		k.box(Vector3(0, y, 0), Vector3(Facility.DOOR_W - 0.3, 0.12, 0.26), rib, true, Basis(), 0.014)
		for i in 10:
			for z: float in [-0.135, 0.135]:
				k.cyl(Vector3((i % 5 - 2) * 0.36, y, z), 0.02, 0.025, mat, false, Basis(Vector3.RIGHT, PI / 2), -1.0, 6)
	for x: float in [-0.5, 0.5]:
		k.box(Vector3(x, 0, 0), Vector3(0.10, Facility.DOOR_H - 0.5, 0.21), rib, false, Basis(), 0.012)
	Kit.fit(self, k.mesh(), k.solids)
	position.y = _height()
	_number.call_deferred() # once it knows which one it is

func _number() -> void:
	var k := Kit.new()
	var ink := Looks.metal(Color(0.62, 0.61, 0.56), -100.0, 0.0)
	for side: float in [0.0, PI]:
		k.text(Basis(Vector3.UP, side) * Vector3(0, 0.5, 0.084), "B-%02d" % (index + 1), 0.36, ink, Basis(Vector3.UP, side))
	Kit.fit(self, k.mesh(), k.solids)

func _height() -> float:
	return Facility.DOOR_H / 2 + (0.0 if closed else Facility.DOOR_H)

func _process(dt: float) -> void:
	settle = maxf(0.0, settle - dt)
	lift = maxf(0.0, lift - dt * 0.1)

func set_closed(v: bool) -> void:
	closed = v
	lift = 0.0
	if _slide:
		_slide.kill()
	_slide = create_tween()
	var time := 0.8 if v else (0.35 if broken else 1.3) # a wrecked door is thrown up
	settle = 1.5 if v else time + 0.2
	_slide.tween_property(self, "position:y", _height(), time).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)

## Space the slab fills when shut.
func opening() -> AABB:
	var half := Vector3(1.1, 0, 0.35) if absf(global_basis.x.x) > 0.5 else Vector3(0.35, 0, 1.1)
	return AABB(Vector3(global_position.x, 0, global_position.z) - half, half * 2 + Vector3.UP * Facility.DOOR_H)

func prompt() -> String:
	if not closed or broken:
		return ""
	if airlock >= 0:
		return ("[%s] Cycle airlock  (loud)" % Settings.key("interact")) if settle <= 0.0 else "Airlock cycling..."
	return "[Hold %s] Crank blast door open" % Settings.key("interact") + ("  %d%%" % int(lift * 100) if lift > 0.0 else "  (noisy)")

func interact(game: Game) -> void:
	if airlock >= 0 and settle <= 0.0:
		game.request_airlock(airlock, index)
	# Other doors are cranked by holding the key: see Player
