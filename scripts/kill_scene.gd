class_name KillScene
## Being caught: seized, thrown onto the floor, and then its face comes down to yours.
## Game moves your eyes through it, EntityBody the entity, both by this clock. The numbers
## are in Tuning (KILL_*).
##
## Quick after a chase. Slow if it had been waiting, or came out of nowhere: then it takes
## its time over you.

## How it puts you down: flat on your back; on your face, and then it turns you over; or
## on your back, and hauled in under it by the legs.
enum Way { BACK, FACE, HAULED }

const LOW := 0.13 ## of your eyes as you hit the floor
const LIE := 0.18 ## and once you lie there
const ROOM := 0.22 ## metres your head keeps from walls
const TURNED := Vector2(0.14, 0.30) ## seconds after the slam in which it turns you over
const HAUL := Vector2(0.16, 0.34) ## or drags you in

## When it strikes, in seconds from the grab.
static func strike(slow: bool) -> float:
	return Tuning.KILL_STRIKE.y if slow else Tuning.KILL_STRIKE.x

## When its face has come down to yours. From there to the strike, it only breathes.
static func there(slow: bool) -> float:
	return strike(slow) - (Tuning.KILL_HELD.y if slow else Tuning.KILL_HELD.x)

## Nothing more to see.
static func black(k: float, slow: bool) -> bool:
	return k > strike(slow) + Tuning.KILL_CUT

## Where your head ends up: away from it if there is room, or else where there is most.
static func spot(space: PhysicsDirectSpaceState3D, from: Vector3, away: Vector3, side: float) -> Vector3:
	from.y = 0.0
	away = (away * Vector3(1, 0, 1)).normalized()
	var ball := SphereShape3D.new()
	ball.radius = ROOM
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.collision_mask = 1
	var best := from
	var most := 0.0
	for turn: float in [0.3, -0.3, 0.0, 0.8, -0.8, 1.3, -1.3]:
		var way := away.rotated(Vector3.UP, turn * side)
		q.motion = way * Tuning.KILL_THROW
		var free := 1.0
		for y: float in [0.27, 0.6, 0.95, 1.3, 1.6]: # the whole way down has to be clear
			q.transform.origin = from + Vector3.UP * y
			free = minf(free, space.cast_motion(q)[0])
		if free > most + 0.05:
			most = free
			best = from + q.motion * free
		if free >= 1.0:
			break
	return best
