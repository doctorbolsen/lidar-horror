# Detection

First-person horror stealth in total darkness. Made with Godot 4.8.

You are thieves, here for an experimental lidar. You picked a night when nobody would be
in. Lift it off its cradle and the building locks itself down, and you are not alone in it.

## Playing

Download the version for your computer from the Releases page, unzip it and run it.
You do not need Godot. Windows may warn that the publisher is unknown, because the
game is not signed: choose More info, then Run anyway. On Linux, if it does not
start, make it executable first: `chmod +x Detection.x86_64`.

F11 switches full screen on and off. The options menu has that too, with a volume
for each kind of sound, mouse sensitivity, equipment cards and every key. What you choose is kept in `settings.cfg`,
in the game's own folder of saved files.

If it does not run smoothly, open Options, then Graphics. LOW takes less than half the
work of HIGH where it is needed most, in the red alarm light, and you can make out as
much. Below the three presets are the separate settings, and the frame rate is in the
corner. A computer without a graphics card of its own begins on LOW.

Your best time for each difficulty is kept too, with one of its own for co-op. It counts
if you get out yourself, except in practice and in a CUSTOM building.

**Warning:** this game has flashing red lights, which may cause seizures in people with
photosensitive epilepsy, and sudden loud noises, jumpscares and blood. Red lights pulse in
the opening scene, and the emergency bypass board makes them flash for several seconds.
The game says so too each time it starts.

## Working on it

This needs Godot 4.8 (Godot 3 cannot open it). After downloading the source, run
`godot --path . --import` once. Then play with `godot --path .`, or edit with
`godot -e --path .`. `tools/export.sh` builds the Windows and Linux versions.

## Co-op (up to 8 players)

Everyone needs the same version of the game.

1. One player chooses CO-OP, then HOST, and gets a code such as `ABCD-EFGH-JKLM`. [C] copies it.
2. The others choose CO-OP, then JOIN, and type it in. On the same network there is no need:
   the game is listed there by itself.
3. If somebody does not get in within a few seconds, their screen shows a code of its
   own. They tell the host, who presses [R] and types it in. That opens most routers.

Nobody needs an account or has to set up a router. A few networks (some mobile and
office ones) are closed to all of this, and the game says so. Then use a VPN such as
Tailscale and type the host's address there instead of a code, or forward UDP port
24565 to the host. Your firewall may ask about Detection the first time: allow it.

How it works: the game asks two public STUN servers (Google's and Cloudflare's) what
your address looks like from outside, and your router, by UPnP, to open one UDP port
until you leave. The game itself runs directly between the players. A code contains the
internet address of whoever made it, so give it only to people you mean to play with.

You can tell each other apart: player 1 has a hood up and a skull over the mouth, player
2 a beanie, a respirator and a denim vest, player 3 a long coat and headphones, player 4
dyed hair, a gas mask and a skateboard, player 5 a dark red hood over a gas mask, player
6 a rust coat and a blue beanie, player 7 a balaclava and a green hood, and player 8 an
orange puffer and a skull over the mouth. The lidar draws their shapes too. Whoever is
caught is left lying there.

They need not stay dead. Take their remains (E), one teammate at a time, carry them to
the cloning chamber and put them in the tank. After 45 seconds they step out, and 15
more for each time they have been through it before. You need not wait there, and may
not want to: the tank can be heard, but only from close by. They come out with their old
dots but a nearly empty lidar, and the entity does not notice them for six seconds. If
whoever carries the remains is caught, leaves or gets out, the remains stay behind. The
run still ends when nobody is left alive inside, even with somebody in the tank.

The lobby lists who is in it, by name. CUSTOMISE on the title sets yours (up to 16 letters), its colour, an
effect on it, and the trail you leave on the map at the end. Some of these have to be unlocked with an achievement.
Teammates see your name as you want it on the pinger, in the lobby and on that map. Whoever chooses no colour gets one
by their number.

## Three ways to play

PLAY asks how, and then how hard. In co-op the host chooses both in the lobby, with the arrow keys or the
mouse. The game remembers the last choice.

- **ESCAPE**: get out. Nothing else is asked of you.
- **CONTRACTED**: choose a contract, get out, and earn up to three stars on the way. What else is asked of you, you
  learn inside. Tab (hold View on a controller) slides the list away and back.
- **PRACTICE**: try things out, with the function keys. No best times, and but one achievement.

### Contracted

Each of the three can be switched off before the run. Getting out without stars is still getting out, and best
times and achievements count.

- **Valuables**: bring out any few of those lying about, or one in particular. Each has a kind of room where it
  belongs. Your lidar shows them in amber; take them with E. Whoever is caught drops theirs on the spot. What
  anybody in your game has ever taken is kept under ACHIEVEMENTS, on the page ITEMS, with more to read about it.
- **A contract**: something to do in there, such as scanning most of a room, hacking every panel, having the entity
  smash some, scanning the entity itself, or crawling from one hatch to another. You choose one of three. In co-op
  everybody votes: the count comes when all have voted, or 30 seconds after the first vote, and chance settles a tie.
- **A challenge**: something nobody on the team may do, drawn at random: use the tunnels, the bypass board or an
  office board, let a tool freeze, fail a hack, lose anybody, and so on. It never rules out the contract or the valuables.

### Practice

| Key | What it switches |
| --- | --- |
| F1 | You cannot be killed: being caught plays the scene and lets you go |
| F2 | Lights, for your eyes only |
| F3 | The entity does not notice you |
| F4 | Where the entity is, and what it is doing |
| F5 | Where the panels are |
| F6 | Tools stay charged |
| F7 | Sprint twice as fast, without tiring |
| F8 | Every place worth finding |
| F9 | Panels give in at once |
| F10 | Folds the list away |

They are in the pause menu too. In co-op the host's switches count for everybody.

## Difficulty

| | OUTPOST (easy) | STATION (normal) | FACILITY (hard) | COMPLEX (unfair) |
| --- | --- | --- | --- | --- |
| Building | small, without the generator hall | medium | large | vast |
| Panels | 3 | 4 | 5 | 8 |
| Security offices | 1 | 1 | 2 | 3 |
| Echo test chambers, lidar test rooms | 1 of each | 1 of each | 1 of each | 2 of each |
| Hatches to the tunnels | 3 | 4 | 4 | 12 |
| The sprinklers come on | never | after the 3rd panel | after the 4th panel | after the 6th panel |
| What it has learned (see below) | nothing | a little | most of it | everything |
| The entity | hears and reaches less, warns you longer, can always be outrun, never breaks doors down | as described below | searches the rooms one after another, more often in the part of the building where somebody is, keeps passing the panels, and hears and reaches further | the same, but sharper, sooner and faster, above all through the tunnels; it warns you a little less |

Everything that differs is in `scripts/levels.gd`.

**CUSTOM** is a building of your own: its size, how many panels, offices, coolant bays, lidar and acoustic rooms, how
far the tunnels reach, how aggressive and how cunning the entity is, when the sprinklers come on, and how many batteries,
speakers and blast doors there are. Start from any of the four, change what you like, and press PLAY
on the same page. SAVE PRESET keeps up to twelve buildings under names of their own, and LOAD PRESET brings one back, in
the co-op lobby too. A small building has room for less. No achievements or best times there, and no new items.

## The controls

These are the keys to begin with; the CONTROLS page changes them.

| Key | What it does |
| --- | --- |
| W A S D | Walk |
| Shift / Ctrl | Sprint (loud) / crouch (quiet, unless you walk into something) |
| Space | Hold your breath: you stand still, and it can pass right by you |
| E | Interact, climb through a hatch; hold it to crank a blast door open |
| 1, 2, 3 | Lidar, radar, emergency bypass board |
| 4 | Tracker, once you have found it |
| 0 | Pinger (co-op): marks teammates, alive or dead |
| Q | Next tool |
| Left mouse | Use the tool |
| R | Crank the lidar or the bypass board (noisy) |
| F | Hold to beat the ice off a frozen tool (loud) |
| Mouse wheel | Width of the lidar beam |
| Tab | Slide the objectives of a contracted run away, or back |

### With a controller

Plug one in and press something: the words on the screen change to its buttons, and change back when
you touch the keyboard or mouse. Xbox, PlayStation and Nintendo controllers go by their own names. The
CONTROLS page changes the buttons too, if a controller opened it.

| Button (Xbox) | What it does |
| --- | --- |
| Left stick / right stick | Walk / look |
| Left stick, pressed | Sprint, until you stop |
| B | Crouch, and stand up again |
| LB | Hold your breath |
| A | Interact; hold it to crank a blast door open |
| RT / LT | Use the tool / crank it |
| D-pad left, right | Lidar, radar |
| Y | Emergency bypass board |
| Right stick, pressed | Tracker |
| View | Pinger; hold: slide the objectives away, or back |
| RB | Next tool |
| X | Hold to beat the ice off a frozen tool |
| D-pad up, down | Width of the lidar beam |
| Menu | Pause |

In menus A chooses and B goes back. A join code can be spelled with the D-pad, or pasted with X.

## The tutorial

A tiny fixed map that teaches the basics one step at a time, in about four minutes.
Getting caught there only sends you back a little. `-- --tutorial` starts it directly.
The steps are in `scripts/tutorial.gd` and the map in `scripts/tutorial_map.gd`.

The advanced tutorial covers the rest: machines on the radar, airlocks, the echo test chamber, a valuable to scan and take,
the lidar test room with lidar and radar docked, cranking a blast door, a blood sample at the
cloning tank, the tracker, the coolant bay with its ice, and the maintenance tunnels: the entity comes
through while you lie in a recess, and then the sprinklers flood them. `-- --advanced` starts it directly. It is in
`scripts/tutorial_advanced.gd` and `scripts/tutorial_advanced_map.gd`.

## The entity

It gets worse as you go. At first it keeps away and does not hunt at all. Then it is
timid: it hears less, finds you only from close by, is slower than your sprint and
soon gives up. Every panel destroyed makes it bolder, and it learns to leap, then
to stalk, then to break doors down. Listen for it: each time, it screams. With one panel left it is at
its worst. Whenever it finds somebody it rears up and screams before it attacks.

It is blind. It finds anyone within a few metres by echo: less if you crouch, or
have not moved for a moment. Light does not help it. It is quiet until it is after you,
but never silent for long: within about 12 m you hear its weight and its breath, and it
cannot find you before you have had a second and a half of that. Stalking, it gives
itself away only when it is almost upon you, with one wet breath.

When you hear it, get to a wall and hold your breath. It then has to all but walk into you.
You have nine seconds from fresh, out of the same stamina as sprinting, and if you run
out you gasp, loudly. It does not help once it has you.

Crouched you can brush along a wall without a sound, but walking into one is a thud it
can hear from 9 m. Waiting is no way out either: left alone for a minute or two, it drifts
towards somebody, roughly. After it has pressed you hard, or passed you by, it goes elsewhere for a while.

The radar finds it within 32 m, stalking or not, if you point it that way. It only listens to
a cone ahead of you, and shows what it finds on its scope: where, how far, and a trail if it
moves. It ticks faster the closer something is, higher if it is coming and lower if it is
leaving. What moves comes back bright, what keeps still faint. So an entity that waits for
you looks just like a machine.

It keeps mostly to the floor, but now and then takes to a wall or the ceiling, so
scan up as well as ahead. It also leaps. When it hunches, step aside: it cannot
turn in the air, and it needs a moment to get up again. Late in a run it is faster
than you over a long straight, except in the OUTPOST.

Left alone it roams the whole building, seldom by the same way twice, and has its
habits, all of which you can hear: it snuffles at doorways, drags its claws along a
wall, hangs rattling from the ceiling, throws itself about in some room until it
stops dead, and gnaws at the vats in the coolant bay. Any noise puts an end to that.
If the vats get enough of it they burst, and for a minute the cold leaves it curled
up and harmless.

Everywhere but in the OUTPOST the sprinklers come on once enough panels are gone: with one left,
or two in the COMPLEX. They stay on until the last one goes. The water covers some of every other sound, yours as well, but it puts the
entity on edge: from then on it never really calms down. Puddles form little by little.
Stepping in one is loud, even crouched, but there is always a dry way round. In the dark
the lidar now and then catches a drop as it falls.

When the last panel goes, everything stops: the water, the hum and every light. For a few
seconds there is nothing but the dark. Then the lamps come on one after another towards the
way out, the hatch opens, and the sirens, the red light and the sprinklers start all at
once. Until then the entity is down with the rest, and the alarm stuns it for four seconds
more. Then it makes for the rooms around the way out and tears up one after another.
Adrenaline keeps you going: you can sprint without tiring until you are out. But it is now
a little faster than you, on every difficulty, and it still hears you run: it rears up,
screams, and comes to where the noise was. So listen where it is. While it throws itself
about in a room it notices less, and it finds nobody where you no longer are.

### What it has learned

In the bigger buildings it is cleverer. Each of these can be noticed, and each has an answer:

- It stops dead, goes silent and listens. Keep still until it moves again.
- If you keep hiding from it in rooms, it starts to sniff along their corners. It is slow then: slip out behind it.
- After a failed hack it may leave with a growl, come back quietly and hang over that panel. It
  rattles, and the radar shows it. A noise elsewhere draws it off.
- It follows wet footprints, sniffing. They dry, and a shut blast door ends the trail.
- It brings a blast door down behind it. There is always another way round, and the door can be cranked open.
- It drops out of a chase to come at you from the front. Its steps fade, then it clicks ahead of you: turn back. (COMPLEX)
- It pretends to give up. But it clicks once more as it goes, so be somewhere else soon. (COMPLEX)

In co-op it leaves whoever it has killed alone for a while, so that the others can fetch them: longest in the
OUTPOST, hardly at all in the COMPLEX.

### Speakers

A speaker lures it if it is close enough to place the sound; further off it
rampages instead. Leave one on for two minutes and it goes straight there from
anywhere and destroys it.

## The emergency bypass board

Press 3 to hold it and click to overload the circuit. Every light in the
building stutters and every speaker blares for five seconds. That stuns the entity
wherever it is, and then it is enraged. Cranking the tool up again takes 25 seconds
and is noisy. It does nothing once the exit is open.

## The echo test chamber

The COMPLEX has two of them. It lets no sound in or out. The entity cannot hear or echo-locate you there, only
bump into you, but you cannot hear it coming either.

## The lidar test room

Every building has one, and the COMPLEX two: a black room with charts on the walls and a cradle under an
old projector. Put the lidar in the cradle (E) and the screen comes down and shows every
dot it still remembers: the whole plan, a closer look at what is around the room, then
all of it at an angle, with an amber mark where you are. The lidar slowly charges and
cools meanwhile, but you cannot use it until you take it back, and the entity can hear
the projector from 9 m. In co-op everybody sees the screen, which holds one lidar at a time.

Beside the cradle is a stand for the radar. There it sweeps by itself, out to 48 m, and
its echoes are drawn over the dots: rings for anything with a pulse or a motor, squares for
panels and office desks. It uses its battery slowly, about two minutes from full, and a battery
you pick up meanwhile still goes into it. Either works without the other, and in co-op two
people can each put in one.

## The cloning chamber

A few steps from the entity's own chamber they tried to make more of it. The tanks along
the walls show how far they got. The big one in the middle still works, on people: in
co-op a teammate can be grown again there from what is left of them. The remains go into
the intake beside it, a dim amber lamp in the dark. Its pump hums for as long as it
runs, no further than somebody sprinting can be heard, and the light of the tank shows
through the doorway. Then it drains, the glass swings aside, and they step out. There is
a way in that does not lead through the entity's chamber, and usually a second one.

Alone, it is a second life, if you have been there first. Leave a blood sample at the
intake (E): the pump runs for a minute, and ends the quiet start of a run. You need not
stay. Two slow heartbeats tell you that it is done, wherever you are: now a body waits
in the tank, in a dim light. If you are caught after that, you come to in there and go
on in the same run, with the same dots, panels and clock, a nearly empty lidar, and the
entity somewhere else. The tracker lies where you dropped it, beside your old body. It
works once in a run, and on the way out too, but a sample can no longer be left once the
last panel is down. Without one, or if the tank is not done, being caught is the end.

## Panels and offices

The security offices (two in the FACILITY, three in the COMPLEX, otherwise one) share the speakers and blast doors. Most panels
have a speaker beside them, so the entity can be lured into smashing them. One panel
(two in the FACILITY, three in the COMPLEX) is nowhere near a speaker, and the entity cannot break it:
somebody has to hack it.

The lockdown has shut nearly everything down, and the office screen shows what little is
left: the panels still up, the doors, the speakers and whatever has failed. Its log says
only what has happened, and some of that was before you came. Every office has the same one.

Its floor plan also shows roughly where the entity has been: sensors under the floor
report every three seconds, a little late, to the nearest cell. They feel only what
moves, and there are none in the echo test chamber.

## The cold

If the entity chews on the coolant vats for long enough, one of them bursts. The cold
leaves it docile for a minute, but freezing gas stays in the bay and the rooms and halls
near it for the rest of the run. The tool in your hands freezes there: it cranks, turns
or recharges at 0.4 of its speed. Beat it with your hands for five seconds, which is
loud, or keep out of the cold for thirty.

## The maintenance tunnels

Here and there in the hallways by the edges of the building is a lid in the floor. Under it
runs a low bore that joins the far corners of the map, often a good deal shorter than the way
above. You go on hands and knees: faster than a walk, but loud, or quietly and slowly with
Ctrl held. There is no room to use anything, and no need of the lidar, for there are lamps.
You can drag a teammate's remains through. You are not the only one who knows the way, and
the other one is at home there.

Under the COMPLEX lies nearly a kilometre of them, with twelve hatches, and signs at the forks say where
they lead. It goes that way often, and races through as long as nobody is inside.

Once the sprinklers are on, the water has to go somewhere, and it takes about three and a half
minutes. It makes every move louder, then slower, and in the end there is no air left. From
then on a hatch opens only from below. Whoever is still inside has sixteen seconds. What the
water finds down there it brings up by the nearest hatch. Nothing drowns on the OUTPOST, which
has no sprinklers.

## The entity's chamber

In the middle of the room stands a steel vault, braced again after each time it nearly
got out. Tonight it did not have to: the round door stands open, its bolts drawn, and
the clamps have let go. Look at the lock's box beside the way to the deck. In the vault
hangs what they put on its head, and outside it the targets they taught it with, which
the lidar draws as people. The lidar also reaches through the deck's glass.

The old hole in the ceiling is closed with plate, so nothing gets out there. The entity
cannot crawl on the ceiling in that corner, or on the outside of the vault.

## The tracker

In the vault, on the post its collar was charged at, lies the remote for that collar.
The entity still wears it. Press 4 to hold it and
click to set the collar off for five seconds, so everyone can hear exactly where
the entity is. That enrages it, and after three uses it tears the collar off. In
co-op, a dead player drops the remote. It does nothing once the exit is open.

## Out of the run, and after it

In co-op, once you are dead or out you see through a living teammate's eyes, with
the dots their lidar has drawn. Click or press Q for the next one.

When a run is over, Tab shows its lidar map and figures: only what was scanned, filling in as it did at
the time, with your route and the entity's.

Panels blink red while they hold. Hacked ones shine a steady green; ones the
entity smashed are dark.

## Achievements

There are 30. ACHIEVEMENTS on the title lists them, with what to do for each, and a small note comes up in the
corner when you earn one. They are kept on your own computer, in co-op too. Some
unlock a colour or an effect, and say so. Practice and CUSTOM do not count, but for "??", which is earned in practice,
and the tutorials count only towards "Lidar Certified!".

## Where things are

- `scripts/levels.gd`: the four difficulties; `scripts/custom_rules.gd`, `scripts/custom_ui.gd`, `scripts/preset_ui.gd`: a building of your own, and saved ones; `scripts/name_line.gd`: writing their names
- `scripts/job.gd`, `scripts/job_ui.gd`: contracts and challenges, how they are judged, and the stars
- `scripts/loot.gd`, `scripts/valuable.gd`, `scripts/loot_icons.gd`: the valuables; `scripts/items_ui.gd`: the page with what was found
- `lore/`: what LEARN MORE says about each item, in plain text files. An empty line starts a new paragraph; `lore/README.txt` says which is which. Export again after changing them
- `scripts/brief.gd`, `scripts/lobby.gd`: the briefing with its vote, and the co-op lobby
- `scripts/practice.gd`, `scripts/practice_hud.gd`, `scripts/practice_page.gd`: the function keys in practice
- `scripts/profiles.gd`, `scripts/customise_ui.gd`: names, colours, effects and trails, and what unlocks them; `scripts/name_tag.gd`: what the effects look like; `shaders/trail_effects.gdshaderinc`: what trails look like
- `scripts/tuning.gd`: every other balance number (speeds, noise radii, chances, timers)
- `scripts/game.gd`: menus, networking, winning and losing
- `scripts/title.gd`, `scripts/intro.gd`: the title screen and the opening scene
- `scripts/research.gd`, `shaders/eyepiece.gdshader`: the device room the scene starts in, the radar and lidar you hold, and the eyepiece that shows the dots
- `scripts/settings.gd`: saved options and best times, the volume channels and the default keys
- `scripts/pad.gd`: controllers: what their buttons do in menus, at panels and at the office board, and what they are called
- `scripts/graphics.gd`: the graphics presets, and what is left out because nobody could see it
- `scripts/warning_ui.gd`: the warning when the game starts
- `scripts/sfx.gd`: playing sounds, and which volume channel each one is on
- `scripts/cues.gd`, `scripts/lock_sign.gd`: what the building does and shows when something changes, in place of messages
- `scripts/options_ui.gd`, `scripts/pause_ui.gd`, `scripts/tips_ui.gd`: options and controls, the pause menu, the cards about each tool and the objectives
- `scripts/style.gd`, `scripts/menu_rows.gd`: the steel, the letters, and the distances every screen keeps to
- `scripts/gauges.gd`, `shaders/plate.gdshader`: the instruments, and the light that runs along them
- `tools/make_plates.py`: brushes and scratches the steel in `ui/` (needs numpy and pillow)
- `scripts/outside.gd`: the forest beyond the hatch
- `scripts/facility.gd`: building generation, puddles, smoke, lights
- `scripts/furniture.gd`, `scripts/kit.gd`: every object in the building, modelled in code
- `scripts/hack_ui.gd`: the six panel locks
- `scripts/monster.gd`: entity behaviour
- `scripts/wits.gd`: the tricks it has learned
- `scripts/tracks.gd`, `shaders/footprint.gdshader`: wet footprints
- `scripts/achievements.gd`: the list of achievements; `scripts/feats.gd`: when they are earned
- `scripts/feat_note.gd`, `scripts/feats_ui.gd`, `scripts/feat_icons.gd`: the note, the list and the icons
- `scripts/entity_body.gd`, `shaders/flesh.gdshader`: how the entity looks and moves (`SIZE` is how big it is)
- `tools/make_entity.py`: sculpts the entity into `models/` (needs numpy)
- `scripts/thief.gd`, `shaders/thief.gdshader`: what the players look like to each other, how they move, what they hold, and how they end
- `tools/make_thieves.py`: dresses the eight of them, one for each player number, into `models/` (needs numpy and scipy, takes about five minutes)
- `scripts/remains.gd`, `shaders/stain.gdshader`: what is left of a caught teammate; the rules are in `scripts/game.gd`
- `scripts/chamber.gd`: the entity's vault, the targets, the lock that was tampered with, and the observation deck
- `scripts/crawlways.gd`: the maintenance tunnels: where they go, the way through them, and the water. Being in them is in `scripts/player.gd`, drowning in `scripts/game.gd`
- `scripts/crawl_hatch.gd`: the hatches into them
- `scripts/crawl_look.gd`, `shaders/bore.gdshader`, `shaders/crawl_*.gdshader`: what they look like, their lamps and the water
- `scripts/crawl_sound.gd`: what is heard down there, and through the floor
- `scripts/burrow.gd`: the entity in them
- `scripts/tracker.gd`: the tracker to pick up; its rules are in `scripts/game.gd`
- `scripts/security_board.gd`, `scripts/board_ui.gd`: the office desk and its screen
- `scripts/heavy.gd`: heavy plant and raw concrete: coolant tanks, the generator, ribs, cable trays
- `scripts/reach.gd`: codes, finding games on the network, and getting through routers
- `scripts/sight.gd`: leaves out lamps and parts of the building that the camera cannot see, for speed
- `scripts/ranging.gd`, `shaders/ranging_*.gdshader`: the lidar test room, its projector and its picture; who has the cradle is up to `scripts/game.gd`
- `scripts/clone_lab.gd`, `shaders/vat_*.gdshader`: the cloning chamber, its machine and the failures; who may use it is up to `scripts/game.gd`
- `tools/make_clones.py`: sculpts what is in its tanks into `models/` (needs numpy)
- `scripts/frost.gd`, `shaders/frost_view.gdshader`: the burst coolant bay, its gas and its ice
- `tools/make_skin.py`: draws the entity's scars, pores and dirt in `textures/`, on the head from `tools/make_entity.py` (needs numpy, scipy and pillow)
- `tools/make_frost.py`: grows the frost in `textures/` (needs numpy, scipy and pillow)
- `scripts/ambience.gd`: background noises, only for show
- `shaders/dread.gdshader`: tunnel vision
- `scripts/run_log.gd`, `scripts/recap.gd`: what a run leaves behind, and the map made of it
- `scripts/random_events.gd`: radio bursts, ghost echoes, light flickers, door faults
- `scripts/blast_door.gd`: blast doors
- `scripts/looks.gd`, `shaders/`: materials, fog, ambient occlusion and displacement (`displaced.gdshader`)
- `scripts/puddle_mirror.gd`: puddle reflections
- `scripts/deluge.gd`, `shaders/rain.gdshader`, `shaders/struck_drop.gdshader`: the sprinklers, and the puddles with their dry ways
- `scripts/rain_sound.gd`: what the sprinklers sound like, and how they cover everything else
- `scripts/dot_cloud.gd`: draws the lidar's dots, without those behind you or behind walls
- `tools/make_audio.py`: generates every sound; the entity's voice is at the end (needs numpy)

## Checks

`tests/run.sh` (and `tests/nat.sh`, which joins games through pretend home routers) runs everything, including a three-player co-op session, a full game of eight with a ninth at the door, one that players drop out of, one where somebody is caught and grown again, one where somebody drowns, and one each about the achievements, names, votes, contracts, valuables and practice.
A finished build can be tried with `Detection.x86_64 -- --start`, which skips the menu.
Frame rates: `godot --path . res://tests/shots.tscn -- /tmp fps`, with nothing else running.
`tests/shots.tscn` and `tests/model.tscn` take screenshots of the game and the entity.
`tests/danger.py run FILE --seeds 40`, then `show FILE`, measures how dangerous the entity is on each difficulty.
`tests/crew.py run FILE` does so for groups: one or four simulated people play whole runs and fetch each other. `--loud` makes them beginners.
`tests/mapstat.tscn` measures the buildings: size, tunnels and how long they take to make.
`tests/tank.tscn` measures how often the entity is at the cloning tank when somebody steps out.
`tests/escape.py FILE` does the same for the run to the exit.
`tests/sheet.tscn` makes contact sheets of the entity in every pose, by light and by lidar.

## Licence

Copyright (c) 2026-2027 doctorbolsen. All rights reserved: see `LICENSE`. You are welcome to
download the game and play it.

Made with [Godot Engine](https://godotengine.org), under the MIT licence. The fonts are Saira Stencil One
and Share Tech Mono (SIL Open Font License 1.1) and Special Elite (Apache License 2.0), with their licences in
`fonts/`. Every build has all of these in its `licences` folder; `tools/licences.gd` writes the ones for Godot.
