class_name Tuning
## Every balance number worth fiddling with lives here.
## Distances are metres, times are seconds. One maze cell is 4 m.

# --- Player ---
const WALK_SPEED := 2.8
const CROUCH_SPEED := 1.4
const SPRINT_SPEED := 5.0
const ACCEL := 14.0
const STAMINA_TIME := 6.0
const STAMINA_REGEN := 0.6
const MOUSE_SENS := 0.0022
## Speed into a wall needed to count as touching it. Crouching is always silent.
const BUMP_SPEED := 0.5

# --- Noise: how far away the entity can hear each thing ---
## Walking itself is silent. Touching a wall is not: a brush makes at least
## NOISE_SCRAPE, a head-on walk NOISE_BUMP, and a sprint even more.
const NOISE_SCRAPE := 6.0
const NOISE_PUDDLE := 12.0
const NOISE_PINGER := 10.0
## Steel catwalks, unless you crouch.
const NOISE_GRATE := 8.0
const NOISE_SPRINT := 14.0
const NOISE_BUMP := 18.0
const NOISE_CRANK := 12.0
const NOISE_RADIO := 45.0
const NOISE_HACK_FAIL := 60.0
## Every switch thrown on a security board clunks.
const NOISE_BOARD := 15.0

# --- Lidar ---
const LIDAR_BEAMS_PER_SEC := 110.0
const LIDAR_CHARGE_TIME := 16.0
const LIDAR_CRANK_TIME := 4.5
const LIDAR_RANGE := 28.0
const LIDAR_MAX_DOTS := 40000
const LIDAR_HEAT_TIME := 14.0
const LIDAR_COOL_TIME := 18.0
## Above this heat, dots start to corrupt and vanish.
const LIDAR_CORRUPT_HEAT := 0.75
const LIDAR_CORRUPT_DOTS := 350

# --- Radar ---
const RADAR_SWEEP_TIME := 5.0
const RADAR_RANGE := 32.0
const RADAR_BATTERY_TIME := 32.0
const RADAR_START_BATTERY := 0.6
const BATTERY_PICKUP := 0.4
const RADAR_DOT_LIFE := 8.0
## Chance per sweep that the radar also picks up a panel or an office board.
const RADAR_INSTALLATION_CHANCE := 0.35
const RADAR_INSTALLATION_LIFE := 20.0

# --- Pinger (co-op only) ---
const PINGER_COOLDOWN := 4.0
const PINGER_DOT_LIFE := 10.0

const TOOL_SWAP_TIME := 0.8

# --- Entity ---
const ENTITY_WANDER_SPEED := 1.3
const ENTITY_SLOW := 1.4
const ENTITY_FAST := 4.4
## A chase starts slower than your sprint and ends faster: break away early.
const ENTITY_CHASE_SPEED := 3.8
const ENTITY_CHASE_GAIN := 0.2 ## metres per second, every second
const ENTITY_CHASE_TOP := 5.6
## Once the exit is open it holds one speed instead.
const ENTITY_ESCAPE_CHASE := 4.5
const ENTITY_RAMPAGE_SPEED := 5.2
## Seconds for a full aggression bar to calm down to nothing.
const ENTITY_CALM_TIME := 100.0
## It is blind. Every few seconds it clicks, and the echo finds people this close:
## further the angrier it is, less if you crouch or did not move since the last one.
const CLICK_CALM := 1.7
const CLICK_ANGRY := 0.9
const CLICK_CHASE := 0.3
const ECHO_CALM := 5.0
const ECHO_ANGRY := 7.0
const ECHO_CROUCHED := 0.6
const ECHO_STILL := 0.75
## Once it is chasing you it is harder to shake off.
const ECHO_CHASE := 6.0
const ECHO_CHASE_CROUCHED := 3.2
## With the exit open.
const ECHO_ESCAPE := 11.0
## Between clicks, and while stalking (when it does not click at all).
const CLOSE_TOUCH := 1.9
const CLOSE_STALK := 3.2
const LOSE_SIGHT_TIME := 3.0
const KILL_RANGE := 1.3
## Chance that an idle wander drifts towards the player's part of the map.
const WANDER_BIAS := 0.45
## Chance that it wanders to a security office instead.
const WANDER_OFFICE := 0.25
## Every panel lost makes it worse. With all but the last gone it never calms
## below this much aggression.
const MENACE_AGGRESSION := 0.45

# --- Stalking: it goes silent, its heart stops, and it comes to wait near you ---
const STALK_RANGE := 40.0
const STALK_SPEED := 2.0
const STALK_TIME := 32.0
## Seconds between stalks: with every panel up, and with only one left.
const STALK_REST := 60.0
const STALK_REST_LATE := 28.0

# --- It feels the lidar: beams on its body add up, and fade at this rate ---
const SCAN_LIMIT := 24.0
const SCAN_FADE := 3.0

# --- Speakers (measured along the corridors, not through walls) ---
const LURE_PATH := 44.0
## A confused, rampaging entity finds the speaker if it blunders this close.
const FIND_PATH := 10.0
## Seconds a speaker can blare before the entity, wherever it is, makes straight for it.
const SPEAKER_PATIENCE := 120.0

# --- Panels ---
const PANELS_MIN := 3
const PANELS_MAX := 5
const HACK_COOLDOWN := 20.0
## Seconds allowed: needle, memory, signal, code, circuit, pressure.
const HACK_TIMES: Array[float] = [12.0, 24.0, 18.0, 18.0, 26.0, 15.0]
## A slip in the memory or code puzzle costs this much time. A needle miss fails.
const HACK_SLIP := 4.0
const HACK_LOCKS := 3

# --- Blast doors ---
const BLAST_DOORS := 8
## How many of the three security boards control doors.
const DOOR_BOARDS := 2
## Heard whenever a door moves, whoever or whatever moved it.
const NOISE_DOOR := 26.0
const NOISE_DOOR_CRANK := 12.0
const DOOR_LIFT_TIME := 5.0
## Hits the entity needs to wreck a closed door, and seconds between them.
const DOOR_HITS := 5
const DOOR_HIT_TIME := 1.2
## Extra cells the entity will walk to get around a door before it attacks it.
const DOOR_DETOUR := 8
## Seconds between malfunctions, divided by how often the system has failed.
const DOOR_FAULT_MIN := 18.0
const DOOR_FAULT_MAX := 40.0
const DOOR_FAULT_FASTEST := 3.0

# --- Airlocks: two doors, never both open ---
const AIRLOCKS := 2
const AIRLOCK_CYCLE := 3.2

# --- Emergency flash tool ---
const FLASH_CRANK_TIME := 14.0
## Chance that the lights catch in the room you are in, and in each one beside it.
const FLASH_HERE := 0.85
const FLASH_BESIDE := 0.5
const NOISE_FLASH := 14.0

# --- Secondary systems ---
const BREAK_CHANCE_ENTITY := 0.65
const BREAK_CHANCE_HACK_FAIL := 0.35
const BREAK_SECTIONS := 3
const FLICKER_MIN := 60.0
const FLICKER_MAX := 90.0

# --- World ---
const EVENT_MIN := 35.0
const EVENT_MAX := 80.0
## Share of the blue floor strips in an office that still work.
const OFFICE_LIT := 0.3
const BATTERIES := 9
const MACHINES := 3
## Stretches of hallway squeezed into a tunnel.
const TUNNELS := 4
## Rooms with pressure plates, reported on one office's board.
const SENSOR_ROOMS := 4
## Seconds between background noises. They are only for show.
const AMBIENT_MIN := 5.0
const AMBIENT_MAX := 16.0

# --- Fear ---
## The entity closer than this starts to get to you, sooner if it is after you.
const DREAD_RANGE := 13.0
## Being caught: seconds from the grab to the bite, and until it is over.
const KILL_BITE := 1.75
const KILL_TIME := 3.0
const ESCAPE_HEAD_START := 6.0
## Metres past the hatch before you are out: through the tunnel, onto the snow.
const WAY_OUT := 7.0
