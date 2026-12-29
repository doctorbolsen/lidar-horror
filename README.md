# Lidar Horror (prototype)

Play: `godot --path .`   Edit: `godot -e --path .`

- `scripts/tuning.gd`: every balance number (speeds, noise radii, timers)
- `scripts/monster.gd`: entity behaviour
- `scripts/facility.gd`: maze generation and item placement
- `scripts/random_events.gd`: radio bursts, ghost echoes, scan corruption
- `tools/make_audio.py`: generates the placeholder sounds (needs numpy)

Tests: `godot --headless --fixed-fps 60 --path . res://tests/smoke.tscn`
