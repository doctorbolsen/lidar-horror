class_name Tuning
## Every balance number worth fiddling with lives here, but for what differs between
## easy, medium and hard: that is in Levels.
## Distances are metres, times are seconds. One maze cell is 4 m.

# --- Player ---
const WALK_SPEED := 2.8
const CROUCH_SPEED := 1.4
const SPRINT_SPEED := 5.0
const ACCEL := 14.0
const STAMINA_TIME := 6.0
const STAMINA_REGEN := 0.6
const MOUSE_SENS := 0.0022
## Speed into a wall needed to count as touching it. Crouched, you can brush along one
## (up to an angle of 30 degrees), but not walk into it.
const BUMP_SPEED := 0.5
const BUMP_SPEED_CROUCHED := 0.7
## Holding your breath: seconds from fresh to gasping for air. It comes out of your stamina,
## so whoever has just sprinted has none to hold. At least this much of it to begin.
const BREATH_TIME := 9.0
const BREATH_LEAST := 0.15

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
## Letting your breath go in time, and running out of it.
const NOISE_BREATH := 2.5
const NOISE_GASP := 14.0
const NOISE_CRANK := 12.0
const NOISE_RADIO := 45.0
const NOISE_HACK_FAIL := 60.0
## Every switch thrown on a security board clunks.
const NOISE_BOARD := 15.0
## The projector in the lidar test room, over and over while it runs.
const NOISE_PROJECTOR := 9.0
const PROJECTOR_NOISE_EVERY := 3.5
## The cloning tank, over and over while somebody grows in it. Only an entity that is close
## by comes to look, and it has time to lose interest again. At 70 m every 7 s it stood at
## the tank 8 times out of 10 when they stepped out; now about 2 in 10, and 1 in 10 would be
## chance. Measured with tests/tank.tscn.
const NOISE_CLONE := 14.0
const CLONE_NOISE_EVERY := 15.0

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
## Docked in its test room it charges and cools by itself: seconds from empty to full.
const DOCK_CHARGE_TIME := 30.0
const DOCK_COOL_TIME := 9.0

# --- Radar ---
## In your hands: how wide a cone it listens to, in degrees, and seconds for the beam to
## cross it once.
const RADAR_CONE := 70.0
const RADAR_RAKE_TIME := 0.8
const RADAR_RANGE := 32.0
## Seconds of use in a full battery. Looking all the way round takes five or six seconds.
const RADAR_BATTERY_TIME := 45.0
const RADAR_START_BATTERY := 0.6
const BATTERY_PICKUP := 0.4
## Seconds an echo stays on the scope, so that whatever moves leaves a trail, and how
## bright it is if it keeps still (1 if it moves).
const RADAR_ECHO_LIFE := 3.2
const RADAR_STILL := 0.35
## Seconds between ticks right on top of it, and at the edge of its range, and how much
## higher they get for every metre per second it comes closer.
const RADAR_TICK := Vector2(0.07, 0.95)
const RADAR_DOPPLER := 0.13
## Chance per crossing that it also picks up the hum of a panel or an office board.
const RADAR_HUM_CHANCE := 0.12
const RADAR_HUM_LIFE := 9.0
const RADAR_GHOST_TIME := 20.0 ## how long a false echo fools it
## Docked: seconds to a turn, and how long what it finds stays on the big screen.
const RADAR_SWEEP_TIME := 5.0
const RADAR_DOT_LIFE := 8.0
## Chance per turn that it also picks up a panel or an office board.
const RADAR_INSTALLATION_CHANCE := 0.35
const RADAR_INSTALLATION_LIFE := 20.0
## Docked in the lidar test room it sweeps by itself, further, and lasts longer: seconds
## from a full battery to an empty one.
const DOCK_RADAR_RANGE := 48.0
const DOCK_RADAR_TIME := 120.0

# --- The floor plan in the security offices ---
## The sensors under the floor report every so many seconds, and the screen is so many
## seconds behind them. They only notice what has moved this far since, in metres.
const FEED_EVERY := 3.0
const FEED_LAG := 1.5
const FEED_MOVED := 1.5
const FEED_LIFE := 8.0 ## seconds a report takes to fade

# --- Pinger (co-op only) ---
const PINGER_COOLDOWN := 4.0
const PINGER_DOT_LIFE := 10.0

const TOOL_SWAP_TIME := 0.8

# --- Growing a caught teammate again (co-op only) ---
## Seconds in the tank, and how many more for every time they have been in it before.
const CLONE_TIME := 45.0
const CLONE_TIME_MORE := 15.0
## Seconds after stepping out in which the entity does not notice them.
const CLONE_SAFE := 6.0
## What is left in the lidar they come out with.
const CLONE_CHARGE := 0.15
## Alone you can leave a sample of yourself there instead, once in a run. Seconds the tank
## is at it before a body waits in it in case you are caught.
const SAMPLE_TIME := 60.0
const SAMPLE_LESSON := 12.0 ## the same in the tutorial, which has other things to show
## Coming to in there: seconds until the glass opens, and until you stand in front of it.
const WAKE_OPEN := 2.6
const WAKE_TIME := 5.2
## If the entity is closer than this by corridor it has wandered off by then, and for so
## many seconds after you stand there it hunts nobody.
const WAKE_DISTANCE := 36.0
const WAKE_MERCY := 12.0

# --- Threat: how dangerous the entity is, from 0 (a new run) to 1 (one panel left) ---
## Everything written as Vector2(calm, late) slides from the first number to the
## second as the threat rises. Losing panels is what raises it (`steps` in Levels says
## how far each one does); time adds a little.
## Above 1, the curve makes most of the change come late.
const THREAT_CURVE := 1.5
const THREAT_TIME := 0.2
const THREAT_TIME_FULL := 900.0 ## seconds until that little is all there
## Until this many seconds in, or the first panel falls, it keeps its distance and
## does not hunt: it only notices who it touches. Overloading the lights or setting
## off its collar ends that at once.
const GRACE_TIME := 75.0
const GRACE_DISTANCE := 32.0 ## metres of corridor it tries to keep from everybody
## What it learns, and at what threat.
const THREAT_POUNCE := 0.25
const THREAT_STALK := 0.5
const THREAT_DOORS := 0.7 ## before this, a closed blast door stops a hunt

# --- Entity ---
const ENTITY_WANDER_SPEED := Vector2(1.5, 1.9)
## Going to look at a noise: not angry, and at its angriest.
const ENTITY_SLOW := Vector2(1.6, 2.0)
const ENTITY_FAST := Vector2(3.0, 5.2)
const ENTITY_SEARCH_FAST := Vector2(2.2, 3.6)
## Seconds it looks around after losing you or finding nothing, and how many more if angry.
const SEARCH_TIME := Vector2(3.0, 5.0)
const SEARCH_TIME_ANGRY := Vector2(2.0, 7.0)
## It hears this share of the distances listed under Noise, and each noise makes it
## this much of the usual angrier.
const HEARING := Vector2(0.7, 1.0)
const ANGER := Vector2(0.4, 1.0)
## How far from the noise it goes to look, in cells.
const HEARING_ASTRAY := Vector2(2.4, 0.0)
## The most a sight of you, the lidar or a rage can anger it.
const ANGER_TOP := Vector2(0.5, 1.0)
## It rears up and screams before it comes at you. For this long it neither moves
## nor grabs, so there is always a moment to run.
const CHASE_WARNING := Vector2(1.8, 0.4)
## Found again within this many seconds, you only get half of that.
const CHASE_WARNED := 6.0
## Early on a chase is slower than your sprint (5.0), and it soon gives up. Late in
## a run it starts just under it and passes it after 2.7 seconds. Your stamina lasts
## 6, so then a straight race is lost: break away early, turn a corner, or make it
## leap and miss (see below), which costs it about 3 m on a sprinter.
const ENTITY_CHASE_SPEED := Vector2(3.2, 4.4)
const ENTITY_CHASE_GAIN := Vector2(0.03, 0.22) ## metres per second, every second
const ENTITY_CHASE_TOP := Vector2(3.6, 6.0)
## Seconds before it tires of a chase, and how long it then leaves everybody alone.
const CHASE_LIMIT := Vector2(7.0, 45.0)
const CHASE_TIRED := Vector2(10.0, 3.0)
## Once the exit is open it holds one speed instead.
## Just over your sprint, on every difficulty: you cannot tire, but it is faster.
const ENTITY_ESCAPE := SPRINT_SPEED * 1.04
const ENTITY_RAMPAGE_SPEED := 6.2
## Seconds for a full aggression bar to calm down to nothing.
const ENTITY_CALM_TIME := Vector2(35.0, 100.0)
## It is blind. Every few seconds it clicks, and the echo finds people this close:
## further the angrier it is, less if you crouch or did not move since the last one.
const CLICK_CALM := Vector2(2.4, 1.7)
const CLICK_ANGRY := Vector2(1.4, 0.9)
const CLICK_CHASE := 0.3
## Hardly any of those clicks can be heard, and only from close by: finding it is
## the radar's job. Seconds between audible ones, idle and in a chase.
const CLICK_HEARD := Vector2(18.0, 40.0)
const CLICK_HEARD_CHASE := Vector2(1.6, 3.2)
## Seconds before it will screech again.
const SCREECH_REST := 25.0
const ECHO_CALM := Vector2(3.0, 5.0)
const ECHO_ANGRY := Vector2(4.2, 6.8)
const ECHO_CROUCHED := 0.75
const ECHO_STILL := 0.75
## Once it is chasing you it is harder to shake off.
const ECHO_CHASE := Vector2(4.6, 6.0)
const ECHO_CHASE_CROUCHED := Vector2(2.8, 4.0)
## With the exit open: while it looks for you, the share of that if you crouch, and once
## it is after you. It hears you run from further off (see ESCAPE_HEARING).
const ECHO_ESCAPE := 8.0
const ECHO_ESCAPE_CROUCHED := 0.55
const ECHO_ESCAPE_CHASE := 11.0
## Between clicks, and while stalking (when it does not click at all).
const CLOSE_TOUCH := 1.9
const CLOSE_STALK := 3.2
## Somebody who stands still and holds their breath, unless it already has them. Down the
## middle of a hall it passes 1.5 m from the walls.
const CLOSE_HELD := 0.8
## The same off the middle of the floor, when it was not coming for a noise there.
const CLOSE_ASIDE := 0.45

# --- It can always be heard before it can find anybody ---
## Metres of corridor at which its weight and its breath give it away, or so many seconds
## of its way if it is fast. And seconds between those sounds.
const TELL_RANGE := 12.0
const TELL_AHEAD := 3.0
const TELL_EVERY := Vector2(2.4, 3.8)
## Stalking it keeps quiet until it is this close.
const TELL_STALK := 6.0
## Nobody is found until they have had this many seconds since the first of those sounds,
## and it counts as the first again once it has been away for so many.
const TELL_REACT := 1.5
const TELL_FORGET := 6.0

# --- Pacing: how hard it has pressed everybody lately, 0 to 1 (see Monster.pressure) ---
const PRESSURE_NEAR := 30.0 ## seconds within PRESSURE_RANGE from none to full
const PRESSURE_CHASE := 12.0 ## and of a chase
const PRESSURE_FALL := 90.0 ## seconds to forget all of it
const PRESSURE_RANGE := 12.0
const PRESSURE_HIGH := 0.8 ## then it takes itself off: see `away` in Levels
## Once it has passed somebody by it does not come straight back: seconds.
const PASSED_BY := 25.0
const AWAY_FROM := 28.0 ## metres of corridor it then keeps from everybody
## Left alone for too long (see `quiet` in Levels) it drifts somebody's way: to within so
## many cells of them each way, never to where they are.
const DRIFT_ASTRAY := 4
## Stalking, it gives up this long after it has given itself away.
const STALK_TOLD := 10.0
## And stands still for this long first.
const STALK_POISE := 2.5
const LOSE_SIGHT_TIME := Vector2(1.5, 3.0)
const KILL_RANGE := 1.3
## Chance that an idle wander drifts towards the player's part of the map.
const WANDER_BIAS := Vector2(0.08, 0.52)
## Chance that it wanders to a security office instead.
const WANDER_OFFICE := 0.17

# --- Left to itself: it goes all over the building, and has its habits ---
## Seconds after which it no longer cares that it has been somewhere.
const ROAM_MEMORY := 700.0
## Of this many places it picks the one with the least trodden way to it.
const ROAM_CHOICES := 24
## How much longer a way may seem to it for no reason, and for having just been there.
const ROAM_WHIM := 1.0
const ROAM_STALE := 5.0
## Chance that it trots all the way to the next place, and how much faster that is.
const ROAM_TROT := 0.4
const ROAM_TROT_SPEED := 1.6
## On its rounds (see Levels): chance that it looks at a panel after a room (after
## a panel it is always a room), how many corners of a room it looks into, and seconds of
## sniffing in each.
const PATROL_PANEL := 0.7
const PATROL_CORNERS := 3
const PATROL_SNIFF := Vector2(1.0, 2.0)
## How much faster it goes from one stop to the next. Still slower than your sprint.
const PATROL_TROT := 2.0
## Its rounds lean towards the part of the building somebody is in, which it only knows
## roughly: out by up to so many cells each way, and it thinks again every so many seconds.
## A place counts as so many metres further away for every metre it is from there.
const INKLING_ASTRAY := 6
const INKLING_EVERY := Vector2(30.0, 60.0)
const INKLING_LEAN := 1.5
## Seconds between its habits, and how long each lasts.
## The worse it gets, the less it dawdles: how fast the first three of these come round.
const HABITS := Vector2(1.0, 0.4)
const SNIFF_REST := Vector2(20.0, 45.0)
const SNIFF_TIME := Vector2(2.2, 4.5)
const SNIFF_TURN := 0.3 ## chance that it then goes somewhere else instead
const DRAG_REST := Vector2(45.0, 100.0)
const DRAG_TIME := Vector2(6.0, 12.0)
const DRAG_SPEED := 1.1
const HANG_REST := Vector2(70.0, 160.0)
const HANG_TIME := Vector2(6.0, 13.0)
## The coolant bay bursts once it has had this many seconds of chewing in all: about
## three to five minutes into a run if nobody ever disturbs it.
const CHEW_LIMIT := 34.0
const CHEW_REST := Vector2(45.0, 95.0)
const CHEW_TIME := Vector2(16.0, 28.0)
const CHEW_WALK := 0.9
const CHEW_REACH := 1.05 ## metres from the middle of it to what it bites
const CHEW_MARKS := 26
## It throws itself about in one room, then lies still for a while.
const FRENZY_REST := Vector2(110.0, 220.0)
const FRENZY_TIME := Vector2(9.0, 15.0)
const FRENZY_STILL := 5.0
const FRENZY_RATE := 1.5 ## times as fast as its other leaps
const FRENZY_LAND := 0.22 ## and of the landing, it only takes this much
## Chilled by the burst: seconds it lies still at a time, how long it takes to come
## to at the end, and how long it lets everybody be after that.
const DOCILE_CURL := Vector2(5.0, 12.0)
const DOCILE_SPEED := 0.45
const DOCILE_WAKE := 7.0
const DOCILE_TIRED := 4.0
## It never calms below this much aggression, times the threat.
const MENACE_AGGRESSION := 0.45
## With the sprinklers on it is on edge until the end: it never calms below this, which a
## chase or a rage (see ANGER_TOP) still goes well beyond. But the water drowns some of
## what there is to hear, for it as well. Seconds between its own splashes.
const RAIN_AGGRESSION := 0.7
const RAIN_HEARING := 0.85
const RAIN_SPLASH := Vector2(1.6, 3.2)

# --- Leaping: it hunches, flies in a straight line, and needs a moment to get up ---
## Seconds hunched, in the air, and recovering. It aims as it takes off and cannot
## turn after that, so stepping aside when it hunches saves you. While recovering
## it cannot grab anybody.
const LEAP_WIND := 0.45
const LEAP_AIR := 0.5
const LEAP_LAND := 0.75
const LEAP_MAX := 7.0
## It only hunches with its prey between these distances, in a straight clear hall.
const POUNCE_NEAR := 2.4
const POUNCE_FAR := 5.5
## In the air it has to hit you squarely (compare KILL_RANGE).
const LEAP_HIT := 1.0
## Seconds between leaps: in a chase, and just getting about.
const LEAP_REST_CHASE := Vector2(3.5, 6.5)
const LEAP_REST := Vector2(12.0, 28.0)

# --- What it crawls on: seconds at a stretch on the floor, and on anything else ---
const SURFACE_FLOOR := Vector2(12.0, 26.0)
const SURFACE_HIGH := Vector2(7.0, 15.0)

# --- Stalking: it goes silent and comes to wait near you. Only the radar tells ---
const STALK_RANGE := 40.0
const STALK_SPEED := 2.6
const STALK_TIME := 32.0
## Seconds between stalks.
const STALK_REST := Vector2(80.0, 30.0)

# --- It feels the lidar: beams on its body add up, and fade at this rate ---
const SCAN_LIMIT := Vector2(60.0, 24.0)
const SCAN_FADE := 3.0

# --- Speakers (measured along the corridors, not through walls) ---
const LURE_PATH := 44.0
## A confused, rampaging entity finds the speaker if it blunders this close.
const FIND_PATH := 10.0
## Seconds a speaker can blare before the entity, wherever it is, makes straight for it.
const SPEAKER_PATIENCE := 120.0

# --- Panels ---
const HACK_COOLDOWN := 20.0
## Seconds allowed: needle, memory, signal, tumbler, circuit, pressure.
const HACK_TIMES: Array[float] = [12.0, 24.0, 18.0, 26.0, 26.0, 15.0]
## A slip in the memory or tumbler puzzle costs this much time. A needle miss fails.
const HACK_SLIP := 4.0
const HACK_LOCKS := 3
## The tumbler dial, in marks per second (100 to a turn): by key, with Shift, and
## the fastest you can still feel anything. Then marks per pixel of mouse.
const TUMBLER_SLOW := 16.0
const TUMBLER_FAST := 55.0
const TUMBLER_FEEL := 26.0
const TUMBLER_MOUSE := 0.04
## Spun faster than that, it rattles.
const NOISE_TUMBLER := 10.0

# --- Blast doors ---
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
const AIRLOCK_CYCLE := 3.2

# --- Emergency lighting tool: overloads every lamp and speaker in the building ---
## The entity is stunned for this long, and then enraged (see RAGE_TIME).
const OVERLOAD_TIME := 5.0
const FLASH_CRANK_TIME := 25.0

# --- The coolant bay, once the entity has chewed it open ---
## Seconds it is too cold to care about anybody.
const DOCILE_TIME := 60.0
## Cells from the bay that the gas gets to, and seconds it takes over each.
const COLD_REACH := 3
const COLD_SPREAD := 1.6
## How thick the gas stays for the rest of the run, and seconds before lidar gets through it.
const COLD_HAZE := 0.13
const COLD_BLIND := 14.0
## Seconds in the gas before the tool in your hands has frozen, and how fast it is cranked,
## or turns, or recharges after that.
const FREEZE_TIME := 2.5
const FROZEN_SPEED := 0.4
## Holding a frozen tracker's button down this long gets it to go in.
const FROZEN_BUTTON := 1.5
## Seconds of hitting it, or of keeping out of the cold, that free it. Stop hitting and
## that much is lost again every second.
const SMACK_TIME := 5.0
const SMACK_EVERY := 0.42
const SMACK_SLIP := 0.08
const THAW_TIME := 30.0
const NOISE_SMACK := 18.0
const NOISE_BURST := 80.0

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
## Seconds between background noises. They are only for show.
const AMBIENT_MIN := 16.0
const AMBIENT_MAX := 45.0

# --- Co-op ---
## Seconds a slow computer gets to build the map before it counts as gone.
const LOADING_TIME := 45

# --- Fear ---
## The entity closer than this starts to get to you, sooner if it is after you.
const DREAD_RANGE := 10.0
## How much of your sight fear takes: how far it closes in (0 to 1), and how many
## degrees the view narrows.
const DREAD_TUNNEL := 0.8
const DREAD_ZOOM := 8.0
## Your own heart only speaks up when it is this close.
const HEART_RANGE := 8.0
## Being caught (see KillScene): seconds from the grab until you hit the floor, until it
## strikes, and until it is all over. The strike and the moment its face is still before
## it are (after a chase, if it caught you without one).
const KILL_SLAM := 0.26
const KILL_STRIKE := Vector2(1.0, 2.05)
const KILL_HELD := Vector2(0.22, 0.95)
## From the start of the strike to black. Its head has only begun to come apart by then.
const KILL_CUT := 0.11
const KILL_TIME := 2.9
const KILL_HUNTED := 2.5 ## seconds of chase that make it a quick one
## How bright it is as you go down, and once you lie there. You should not see much.
const KILL_LIGHT := Vector2(1.1, 0.55)
const KILL_THROW := 1.15 ## metres it throws you, where there is room
## Film grain over the picture, 0 for none.
const FILM_GRAIN := 0.075
## The last panel stuns it for this long, wherever it is. Then it wrecks one room after
## another, for so many seconds each if there is space to throw itself about in.
const ESCAPE_STUN := 4.0
const HAVOC_TIME := Vector2(1.2, 3.2)
## It keeps to so many rooms, the nearest to the way out by corridor. The last cells before
## the exit are not for it: it goes there after somebody, and never stays.
const HAUNT_ROOMS := 5
const DOORSTEP := 4
## What it hears of you then, as a share of what it would without the sirens. And what is
## left of that while it throws itself about in a room, or is after a noise already. In a
## room its echo suffers as much.
const ESCAPE_HEARING := 1.1
const HAVOC_DULLED := 0.6
## At a noise it rears up and lets you know for so many seconds (times `warning` in Levels,
## and half as long if it finds you by its echo), then runs to where that was, and sniffs
## about there for so many.
const ESCAPE_WARNING := 1.5
const ESCAPE_SEARCH := 1.6
## It has to have been near for this long before it finds you: compare TELL_REACT.
const ESCAPE_REACT := 0.6
## Between the last panel and the alarm: everything stops, the water as well, and for so
## many seconds there is nothing to see. It calls, somewhere. Then the lamps come on, one
## after another from that panel to the way out, the hatch opens, and at HUSH_TIME all of
## it starts at once. The entity can do nothing until then, and its stun begins there.
const HUSH_DARK := 5.0
const HUSH_SCREAM := 3.0
const HUSH_ROLL := 2.2 ## for the lamps to get there
const HUSH_HATCH := 5.9
const HUSH_TIME := 7.6
## Seconds of alarm until it has wound itself up as far as it goes: the sirens' pitch, how
## fast the red swells (radians a second, so never near a flash), and your heart.
const ALARM_BUILD := 75.0
const ALARM_PITCH := 1.07
const ALARM_SWELL := Vector2(2.1, 3.4)
const ALARM_SWEEP := Vector2(0.7, 1.1)
## Until you are out you cannot tire, and your sight closes in a little, as if from
## this much fear (0 to 1, compare DREAD_TUNNEL). Real fear comes on top.
const ADRENALINE_SIGHT := 0.18
const ADRENALINE_PULSE := Vector2(0.46, 0.37) ## seconds between heartbeats, at first and in the end
## Metres past the hatch before you are out: through the tunnel, onto the snow.
const WAY_OUT := 7.0

# --- Tracker ---
const TRACKER_USES := 3
const TRACKER_TIME := 5.0
## Being blared at enrages it: for this long it is faster and hears further.
const RAGE_TIME := Vector2(7.0, 15.0)
const RAGE_SPEED := Vector2(1.0, 1.2)
const RAGE_ECHO := Vector2(1.1, 1.4)

# --- The sprinklers: from the last panel but one until the end ---
const DELUGE_OPENING := 2.5 ## seconds until all of them are on
## Drops in a cell of 4 x 4 m close by, and the share of them without the haze (LOW).
const DELUGE_DROPS := 240
const DELUGE_LOW := 0.5
## Share of the lidar's beams that meet a drop, and how long the dot falls.
const DELUGE_STRUCK := 0.03
const DELUGE_DOT_LIFE := 0.4
## Puddles begin between these two moments, and take so many seconds to spread.
const DELUGE_FIRST := 20.0
const DELUGE_LAST := 210.0
const DELUGE_SPREAD := Vector2(70.0, 150.0)
## Their radius in the end, and how many are tried in each cell.
const DELUGE_SIZE := Vector2(0.5, 1.7)
const DELUGE_TRIES := 14
## Metres they stay away from the middle of every dry way: a body (0.35), and some.
const DELUGE_DRY := 0.5
const DELUGE_WIND := 20.0 ## how much the dry ways wind about
const DELUGE_BUDGET := 2000 ## microseconds a frame for laying them out
## Lidar dots looked through in a frame for those under water, and seconds between
## telling the lidar test room about it.
const WASH_DOTS := 250
const WASH_TELL := 8.0

# --- The maintenance tunnels (see Crawlways) ---
## Going on your hands and knees, and easing yourself along without much noise. You
## scramble faster than you walk, but you cannot sprint, and the way is a good deal shorter.
const CRAWL_SPEED := 3.3
const CRAWL_QUIET := 1.7
const CRAWL_TIME := 1.4 ## seconds to climb through a hatch
## The entity is at home down there, and can be heard from one end to the other.
const ENTITY_CRAWL := 9.0
const ENTITY_CRAWL_TIME := 2.2 ## seconds to force itself through a hatch, the lid banging
## Noise of crawling, of easing yourself along, and of a hatch.
const NOISE_CRAWL := 9.0
const NOISE_CRAWL_QUIET := 2.5
const NOISE_HATCH := 12.0
## Seconds of sprinklers until they are full to the roof. First the water only makes
## everything that moves louder, up to so many times. From CRAWL_DEEP (a share of full) on
## it also slows everybody down, to CRAWL_DRAG of their speed in the end.
const CRAWL_FILL := 210.0
const CRAWL_SPLASH := 1.8
const CRAWL_DEEP := 0.4
const CRAWL_DRAG := 0.45
const CRAWL_AIR := 16.0 ## seconds you last with no air left in there
# The entity in there (see Burrow)
const ENTITY_KNOCK := 1.6 ## seconds it hammers at a lid before it comes through, in or out
const ENTITY_CRAWL_GAIN := 7.0 ## metres per second, every second
## Seconds until it first takes them for no reason, and between two such times. With a
## purpose it needs so many, and the way has to be this much quicker than by corridor,
## and no shorter than so many seconds.
const CRAWL_FIRST := Vector2(40.0, 110.0)
const CRAWL_REST := Vector2(100.0, 190.0)
const CRAWL_AGAIN := 30.0
const CRAWL_GAIN := 0.65
const CRAWL_WORTH := 12.0
const CRAWL_MARGIN := 15.0 ## seconds to spare before the water is up to the roof
## Chance that it comes in after a noise down there (calm, late), and seconds of rest after that.
const CRAWL_HUNT := Vector2(0.35, 0.75)
const CRAWL_HUNT_REST := 45.0
## How much further a noise carries along the bore, the share of it that gets through the
## floor right above, and what is left of its hearing while it is rushing along.
const CRAWL_CARRY := 2.5
const CRAWL_MUFFLED := 0.35
const CRAWL_DULLED := 0.5
## Metres at which its echo finds somebody down there: if they move, in a chase, and if
## they keep still in its way. In a recess, keeping still, they are not found at all.
const CRAWL_ECHO := 5.0
const CRAWL_ECHO_CHASE := 9.0
const CRAWL_TOUCH := 1.5
const RADAR_UNDER := 7.0 ## metres to the side within which the radar still gets a faint echo from the tunnels
## What it is like in there. Metres from one hand to the next; how far down and up you can
## look (radians); the highest your eyes can be, face against the roof.
const CRAWL_STRIDE := 0.95
const CRAWL_STRIDE_QUIET := 0.5
const CRAWL_LOOK := Vector2(0.85, 0.6)
const CRAWL_EYES := 0.95
const NOISE_CRAWL_BUMP := 13.0 ## a shoulder against the lining, at full speed
const CRAWL_AIR_BACK := 5.0 ## seconds to get all of your breath back, once you are out
const DROWN_TIME := 4.2 ## seconds from the last of your air until all is black and over
## Their lamps: seconds from bright to dim and back (never under 5: it must not flash), and
## the share of their light that is left at the dimmest.
const CRAWL_BREATH := 8.0
const CRAWL_DIM := 0.14

# --- Tricks: see Wits, and `tricks` in Levels ---

const THREAT_TRICKS := 0.3 ## the ones in the middle of a chase only from here on
## Stopping dead to listen. Seconds between two times, and how long; how many times as far it
## then hears, and the moment before that in which you can still stop what you are doing.
const LISTEN_REST := Vector2(35.0, 70.0)
const LISTEN_TIME := 4.5
const LISTEN_KEEN := 2.0
const LISTEN_HUSH := 0.9
## Looking into corners: after losing people that way so many times (once where it knows it
## best), so many corners of the room. Metres at which it smells even who keeps quite still,
## while it has its nose down there, and the share of its echo that is left meanwhile.
const CORNERS_AFTER := 2
const CORNERS := 4
const CORNERS_NOSE := 2.2
const CORNERS_ECHO := 0.7
## Leaving, only to come back. It turns round after so many seconds at the latest, so many
## metres of corridor away (from, to).
const PLAN_OFF := 11.0
const PLAN_AWAY := Vector2(16.0, 36.0)
## Waiting over a panel: for so long at most, so often in a run at most (once below the top),
## seconds after the failed hack that it still thinks of it, and metres from there.
const LURK_TIME := 40.0
const LURKS := 2
const LURK_GRUDGE := 60.0
const LURK_NEAR := 30.0
const FEINT_REST := Vector2(90.0, 160.0)
## Wet feet: seconds until they are dry, and until a print is. It comes across one within so
## many metres, follows them this fast (from, to) and for so long at most.
const TRACK_WET := 20.0
const TRACK_LIFE := 30.0
const TRACK_FIND := 2.5
const TRACK_SPEED := Vector2(2.3, 2.9)
const TRACK_LONGEST := 25.0
const TRACK_REST := Vector2(25.0, 50.0)
## Round the other way: metres at most, cells ahead of them that it makes for, seconds at
## most, its speed compared with a chase, and seconds until the next time.
const CUT_LONGEST := 56.0
const CUT_AHEAD := 4
const CUT_TIME := 9.0
const CUT_SPEED := 1.1
const CUT_REST := Vector2(40.0, 80.0)
## Bringing down a blast door: seconds from the blow to when it falls, until the next one,
## how many of them stay down at a time, and cells that the way round has at most.
const SLAM_AFTER := 0.6
const SLAM_REST := Vector2(45.0, 90.0)
const SLAMS := 2
const SLAM_ROUND := 24
