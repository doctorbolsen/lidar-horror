# Lidar Horror (prototype)

First-person horror stealth in total darkness. Made with Godot 4.8.

Play: `godot --path .`   Edit: `godot -e --path .`

## Co-op (up to 4 players)

Everyone needs the same version of this project. One player presses H to host
and shares an address shown on screen; the others press J and type it in.
This works directly on a home network. Over the internet the host must forward
UDP port 24565, or everyone can use a VPN such as Tailscale.

## The entity

It is blind. It finds anyone within a few metres by echo: less if you crouch, or
have not moved for a moment. Light does not help it. It makes hardly any noise
until it is after you, so do not count on hearing it: the radar marks it on every
full sweep within 32 m, stalking or not (and marks machinery just the same).

It keeps mostly to the floor, but now and then takes to a wall or the ceiling, so
scan up as well as ahead. It also leaps. When it hunches, step aside: it cannot
turn in the air, and it needs a moment to get up again. Over a long straight run
it is faster than you.

A speaker lures it if it is close enough to place the sound; further off it
rampages instead. Leave one on for two minutes and it goes straight there from
anywhere and destroys it.

## The tracker

Its chamber holds the remote for the collar it still wears. Press 5 to hold it and
click to set the collar off for five seconds, so everyone can hear exactly where
the entity is. That enrages it, and after three uses it tears the collar off. In
co-op, a dead player drops the remote. It does nothing once the exit is open.

## Testing cheats (solo, or as the host)

F1 turns god mode on: gear never runs out, and being caught plays the whole
scene but lets you go. With it on, F2 lights the building (for you only) and F3
stops the entity from noticing you. F1 again turns everything off.

## Where things are

- `scripts/tuning.gd`: every balance number (speeds, noise radii, chances, timers)
- `scripts/game.gd`: menus, networking, winning and losing
- `scripts/title.gd`, `scripts/intro.gd`: the title screen and the opening scene
- `scripts/outside.gd`: the forest beyond the hatch
- `scripts/facility.gd`: building generation, puddles, smoke, lights
- `scripts/furniture.gd`, `scripts/kit.gd`: every object in the building, modelled in code
- `scripts/hack_ui.gd`: the six panel locks
- `scripts/monster.gd`: entity behaviour
- `scripts/entity_body.gd`, `shaders/flesh.gdshader`: how the entity looks and moves
- `tools/make_entity.py`: sculpts the entity into `models/` (needs numpy)
- `scripts/tracker.gd`: the tracker to pick up; its rules are in `scripts/game.gd`
- `scripts/security_board.gd`, `scripts/board_ui.gd`: the office desk and its screen
- `scripts/pressure_plate.gd`: floor sensors
- `scripts/ambience.gd`: background noises, only for show
- `shaders/dread.gdshader`: tunnel vision
- `scripts/random_events.gd`: radio bursts, ghost echoes, light flickers, door faults
- `scripts/blast_door.gd`: blast doors
- `scripts/looks.gd`, `shaders/`: materials, fog, ambient occlusion and displacement (`displaced.gdshader`)
- `scripts/puddle_mirror.gd`: puddle reflections
- `tools/make_audio.py`: generates the placeholder sounds (needs numpy)

## Checks

`tests/run.sh` runs everything, including a three-player co-op session.
Frame rates: `godot --path . res://tests/shots.tscn -- /tmp fps`, with nothing else running.
`tests/shots.tscn` and `tests/model.tscn` take screenshots of the game and the entity.
