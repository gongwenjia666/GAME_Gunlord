# Gunlord — Design

> 说明：本文件为上游英文开发设计文档，随上游保留、未翻译；游戏内界面已全部汉化。

A portrait mobile crowd shooter. Your squad holds the bottom of a lane while
everything else comes down it toward you. You drag the squad left and right,
and where you stand decides what you shoot. Every second is a choice between
two things. You can shoot the horde that will kill you, or shoot the objects
that make you stronger.

The reference is the combat mode of an existing mobile strategy game. We take
the format and the mechanics. Name, art, characters and levels are our own.

## Scope

Decision: combat only. There is no base building, no resources, no heroes, and
nothing that carries over from one run to the next. A level is a self-contained
run. Meta-progression is left out on purpose until the combat proves fun alone.

**v1** is a single-player game made of the systems in this document.
**Later**, and deliberately out of v1: multiplayer, meta-progression, and
monetization. v1 keeps one extension point visible for them: the simulation
is deterministic in fixed ticks. Nothing beyond that is built for them yet.

## Camera and input

- Portrait screen. A tilted top-down camera looks up the lane toward the
  horizon, and the world moves toward the player.
- The only input is a horizontal drag that moves the squad left and right
  across the deck. The squad does not move forward or back.
- The player never aims or fires. Units fire on their own, aimed by their
  weapon (see Weapons).

## Lane objects

Everything that comes down the lane is one concept: a **lane object**. It has
a position, a speed, hit points and two effects.

| Field        | Meaning                                                          |
|--------------|------------------------------------------------------------------|
| `hp`         | Hits needed to destroy it. Shown as a number or a health bar.    |
| `on_destroy` | Payout when its `hp` reaches 0 (add units, apply a modifier…).   |
| `on_contact` | What happens when it reaches the squad (it fights, or it passes) |

Kinds are just data that fill in these fields:

| Kind           | `on_destroy`                      | `on_contact`               |
|----------------|-----------------------------------|----------------------------|
| Soldier        | nothing                           | melee: kills squad units   |
| Runner         | nothing                           | fast, low hp, melee        |
| Brute (boss)   | add units (bounty)                | heavy melee, keeps coming  |
| Manpower block | add N units with the base weapon  | passes, payout lost        |
| Multiplier     | multiply the base-weapon units ×N | passes, payout lost        |
| Trap block     | remove N units (or ÷N)            | passes harmlessly          |
| Weapon crate   | add N units carrying that weapon  | passes, payout lost        |
| Modifier gate  | apply a modifier (e.g. ATK +20%)  | passes, payout lost        |

Pickups pay out only when shot down. The squad never walks into one: the only
way to claim it is to shoot it, and anything that gets past you is lost.
Where pickups and enemies arrive is the stage's plan (see Endless map); on a
plan with lanes, low walls hold enemies to their lane until they near the
squad.

Traps punish standing in the wrong place, because `straight` weapons hit
whatever is in front of them. `auto` weapons never target traps. Otherwise
auto-aim would become a liability.

## Squad

- The squad is a mix of units. Each unit carries its own weapon, so the squad
  is a count of units per weapon (e.g. 30 bows, 8 guns, 2 cannons).
- Every pickup adds units or modifies a stat. Pickups convert existing units
  in one case only: when the squad is full, a weapon crate replaces rim units
  (the base weapon) one-for-one, so a full squad can still upgrade. Heavy weapons come in small numbers (+1 cannon), light ones in large
  numbers (+20 bows).
- Formation: the units form a tight blob that moves together. Melee contact
  kills units from the front rows first.
- The squad's rim stops at the edge of the deck, so a bigger squad moves less
  far sideways and covers the side lanes with its rim instead.
- The run is lost when the unit count reaches 0.
- The squad has a **maximum size** (the level sets it, 120 in Level 1). Payouts
  above the cap are lost and announced as "MAX". The cap keeps the late game
  readable and the crowd inside the bridge. A strong run fills it; a weak run
  doesn't.

## Weapons

A weapon is one data record. Each new weapon is a new record, not new code.

| Field       | Meaning                                                |
|-------------|--------------------------------------------------------|
| `damage`    | hp removed per hit                                     |
| `fire_rate` | shots per second, per unit                             |
| `aim`       | `straight` (fires up the lane) or `auto` (nearest target) |
| `spread`    | projectiles per shot and their angle spread            |
| `pierce`    | how many objects one projectile passes through         |
| `splash`    | blast radius on impact (0 = none)                      |

`aim` is fixed per weapon. A `straight` weapon hits whatever is directly ahead
of it, so the player's drag is what aims it. An `auto` weapon picks its own
target within range, so its value lies in covering what the drag cannot.

Starting set:

| Weapon  | Aim      | Character                                        |
|---------|----------|--------------------------------------------------|
| Bow     | straight | base unit, cheap, slow                           |
| Gun     | straight | faster, pierces 1                                |
| Gatling | auto     | very high rate, low damage, slight spread        |
| Cannon  | auto     | slow, heavy, splash; for brutes and big counters |

Modifiers apply to the whole squad or to one weapon type (`ATK +20%`,
`Gatling rate +50%`).

**Surges** are rare weapons that run for seconds (`Content.SURGES`): chain
lightning (every hit arcs to the two nearest enemies, 10 s), flames (a cone
just ahead of the squad, 8 s), rockets (homing, 10 s) and freeze (the lane
and its clock stand still while the squad fires, 6 s). Flames and rockets
grow with the squad. A stage plans one or two surge slots; which surge fills
a slot is drawn afresh on every attempt. A surge picked up while another
runs replaces it; the same one again restarts its clock. The HUD shows the
running surge's icon and countdown.

**Luck never wins a stage.** The forge tunes and the CI probe judges every
stage with its surge slots empty (`Stages.NO_LUCK`). With each surge in its
slots, the best margin is recorded as `lucky`, to show luck does not make a
stage trivial: surges thin the waves mid-stage, and the margin is settled
later, at the boss.

## Level structure

- A level is a scripted timeline of waves (target: about 20 waves over about
  90 seconds), with a brute every few waves and one final brute.
- The script also schedules the pickups. Their size and toughness grow
  further up the lane and later in the run: +1 blocks early and near, +99
  blocks late and tough.
- Themed lanes (bridge, towers…) change the setting, not the rules; the
  layout is the stage's plan (see Endless map).
- The campaign is five levels, each a spec turned into a timeline by one
  generator (`src/content/levels.gd`). Each level has its own time of day:

  | # | Level | Time | Character |
  |---|---|---|---|
  | 1 | Riverbridge | dawn | 12 waves, no runners or brutes; learn the lanes |
  | 2 | Old Crossing | noon | the full mix: 20 waves, a brute every 5 |
  | 3 | Runners' Gauntlet | afternoon | lighter horde, many runners, more traps |
  | 4 | Brute Bridge | dusk | a brute every 4 waves, cannons early |
  | 5 | Warlord's Gate | night | everything, faster, a 5,200 hp warlord |

  Calibration (`tests/simulate.gd`): on every level the sweeping bot wins and
  the careless bots lose. The sweeper keeps 87%, 72%, 55%, 35% and 21% of
  capacity on levels 1–5.
- Flow: the level menu, then the battle (with pause), then results with next,
  replay or retry, and levels. Winning a level unlocks the next. Progress and
  the best result per level stay on the device (`user://progress.cfg`).
- Win: kill the final brute. Lose: the unit count reaches 0. The clock sets the
  pace of the waves; it does not decide the result.
- Pacing rule: challenge grows linearly and rewards grow exponentially. Lane
  speed is the main difficulty setting. Current values: brute hp 300 + 250 per
  tier, a bounty of +30 units per brute kill, warlord hp 2000.
- Combat happens on screen. Weapon reach (18–40 m, each weapon its own: gatling close, crossbow middle, cannon far, gun farthest) is shorter than the visible
  lane (50 m), so enemies are fought mid-screen, not at the horizon.
- What the store shows is what you play. Marketing material shows only real
  gameplay.

## Endless map

Stages are composed, not authored. A stage is a set of **blocks**, and each
block has its own tunable numbers:

| Block | Numbers |
|---|---|
| Plan | the deck's layout, the wave formations it draws from, the pickup pattern, the opening squad |
| Horde | soldiers in the first wave, soldiers added per wave |
| Runners | first wave they appear, runners added per wave |
| Brutes | a brute every N waves, hp, hp added per brute |
| Boss | the warlord's hp and scale, and companions who march with it |
| Pacing | waves, seconds between waves, lane speed and its rise |
| Economy | block payout and its growth, block toughness and its growth, pickup gap, multiplier and trap frequency, the crates on offer |
| Theme | time of day |

**Map.** An endless line of nodes. Nodes 1–5 are the original levels,
rewritten in blocks. Every later node is forged from its own seed.

**Generate, then verify.** For each node the forge draws a character
(horde, rush, siege, elite or mixed). It then scales all the threats with one
intensity knob until the sweeping bot's margin (squad left over capacity) lands
on that node's target. A variant the idle bot wins is unsound and is passed
over while a sound one exists: standing still must never win. The target falls
from 60% at node 6 towards 15%. Every fifth node is a boss node, harder than
the curve; the node after it is a breather, easier.

**Plans.** A stage's layout is its own, not a fixed centre lane flanked by
pickups. Three plans (`Stages.PLANS`): *lanes*, a middle lane for enemies
between low walls and side lanes for pickups; *split*, one wall down the
middle and both lanes carrying both; *open*, no walls, with each wave on any
stretch of the deck and pickups among the enemies. Each wave takes a
formation drawn from the stage's character: block, line, wedge, columns or
stream. Pickups arrive alternating, in pairs, in bursts or scattered. The
opening squad is the stage's own too: ten crossbows, sixteen, six guns, or a
mix. These draws depend on the node alone, so every attempt plays the
verified stage. The five authored nodes use all three plans: lanes, split,
open, open, lanes.

**Relics** are gear the squad keeps from stage to stage (`Relics`):
orbiting blades that cut the enemies they touch, drones that fire beside
the squad, and a shield arc that takes the front line's blows and
recharges. Beating a boss node (every fifth) earns the next step of a fixed
schedule: a new relic, or a level on one held, up to level III each, all
three maxed by node 46. Relics amplify the squad, never replace it: their
strength follows its size (full at 50 units, double at 100), so a squad that
never grows gets little from them. Without that, relics alone killed brutes,
each bounty grew the squad, and standing still won. A node can only be reached by beating every boss
before it, so the loadout at a node is a fact of the map: everyone arrives
with the same, the forge verifies each stage with exactly it, a replay of an
earlier node plays with that node's loadout, and nothing is stored.

**Protected opening.** Every forged stage opens fairly, whatever its
character: no brute before wave 5, and a weapon crate (gun, gatling or
cannon, the stage's draw) at about ten seconds.
Without it, a siege stage's early brute meets a squad of crossbows that cannot
hit it, and no intensity setting rescues the stage.

**Variants.** A stage with a cliff (won easily just below some intensity, lost
just above it) cannot be tuned to a target. The forge then tries the node's
next variant (a different draw from the same node), up to four, and keeps the
closest. The variant is stored with the intensity.

**Forged offline.** One verification runs a whole battle, so verifying
dozens of candidates on a phone would take minutes. `tools/forge_map.gd` forges
nodes ahead of time into `assets/map/forged.json`, committed as content: it is
expensive to regenerate, and it is the level data. Only the variant, intensity
and measured margin per node are stored; the stage itself is re-derived. Nodes past the forged range
are generated on the device with the plateau intensity; they are deliberately
unverified.

**Fixed per node, varied per attempt.** A node is the same stage for everyone
and on every retry, so a lost stage can be learned. Each attempt varies only
in ways that keep it fair: the whole stage may be mirrored left-to-right, and
the horde's formation shifts slightly.

**Drift check.** Forged margins are recorded. CI replays a sample of nodes, and
a change to the simulation that moves a margin out of tolerance fails the
build. The map is then re-forged on purpose, never silently.

**Next blocks.** A block only adds variety if it plays differently. Planned:
enemies that fire back (boss arms, archers), and tougher elite soldiers drawn
at a larger size.

## Technology

- **Godot 4**: open source, exports to Android and iOS.
- The simulation keeps units, lane objects and projectiles in flat arrays, and
  updates them in one tick that the game scene owns.
- Rendering draws each mesh kind in one batched draw call (`MultiMeshInstance3D`),
  so drawing a few hundred bodies costs a handful of draw calls.
  The renderer repacks and re-uploads every instance a MultiMesh holds each
  frame, drawn or not, and on the web it does so inside the frame's scripts.
  So each batch holds room only for what it draws (a power of two, grown at
  once, shrunk lazily), and an empty one sends nothing.
- The simulation and the per-frame filling of the crowds are native code
  (`native/`, C++ through godot-cpp). On an Honor 70 the GDScript loops cost
  16–20 ms a frame in crowded waves (issue #21). The port reproduces the
  GDScript simulation bit for bit (its 64-bit script floats and 32-bit stored
  ones), so the forged map and its recorded margins stand. Every build carries
  the library: the web through Godot's dlink template, Android (arm64), and
  Linux, where the tests run. GDScript keeps the content, the stages, the
  screens and the order of the frame.
- Every build renders with Godot's Compatibility renderer (OpenGL ES 3 /
  WebGL 2), the only one the web has. One renderer means one look: the
  Mobile renderer lit the same scene dimmer and greyer on Android (issue #26),
  so art tuned on one build drifted on the other.
- Hit checks run on a uniform grid laid over the lane. Projectiles only test
  objects in their own grid cell.
- Weapons, lane objects and levels are data resources, kept separate from the
  simulation code.

## Visuals

Bright, stylized low-poly fantasy-medieval look, with firearms in it. The
player's side is blue/teal and the enemy is crimson, so the sides read at a
glance even in a crowd of hundreds.

### Art sources

| Role | Source | Notes |
|---|---|---|
| Squad, crossbow | KayKit Rogue_Hooded + `crossbow_1handed` | recoloured to the player team |
| Squad, gun | KayKit Knight + in-house musket | |
| Squad, gatling | KayKit Barbarian + in-house gatling | |
| Squad, cannon | in-house wheeled cannon, no crew | static mesh with a recoil kick |
| Soldier | KayKit Knight | recoloured crimson |
| Runner | KayKit Rogue | crimson, smaller |
| Brute / Warlord | KayKit Barbarian, scaled ×2.6 / ×3.4 | the warlord has its own bake: bareheaded, an in-house gold crown, darker crimson |
| Bridge, walls, towers | Kenney Castle Kit + in-house deck | |
| Water, sky | in-house shaders | |
| Pickups | in-house glass panels (+N, ×N, −N) and stone pedestals carrying the weapon model | |
| Projectiles | KayKit arrow (as a bolt), in-house tracer and cannonball | |
| VFX | in-house particle pools | muzzle flash, hit sparks, blast, dust, payout burst |
| Font | Lilita One (SIL OFL) | |

All third-party files live under `assets/third_party/<pack>/`, together with
the pack's license and source URL. `CREDITS.md` lists them.

### Crowd animation

- Characters are drawn as vertex-animated MultiMeshes. One draw call covers
  each character kind, and the CPU does no per-unit skinning.
- **The baker** (`tools/bake_crowd.gd`, run headless) works per character:
  1. Load the glTF and keep only the body plus one weapon.
  2. For each clip, step through frames at 15 fps. At each frame, skin the mesh
     on the CPU (`bake_mesh_from_current_skeleton_pose`) and transform any
     bone-attached props.
  3. Write vertex positions (8 bits per axis within the character's bounds,
     a few millimetres of error at crowd scale) and normals into textures,
     one texture row per frame.
  4. Output the rest mesh, the textures and a clip table as resources.
  5. Output a crowd mesh: the same vertices, a quarter of the triangles
     (Godot's simplifier). Battles draw it, since a figure there stands some
     25 pixels tall; the whole mesh is for portraits. On a phone the GPU's
     per-vertex animation was the frame's largest cost (issue #17).
- **The shader** reads the clip and phase for each instance from
  `INSTANCE_CUSTOM`, and the team colour and hit flash from `COLOR`. It blends
  between neighbouring frames.
- **Clips:**
  - squad: `shoot`, `strafe`, `cheer`
  - enemies: `run`, `attack`, `death`
  - bosses: `walk`, `attack`, `death`

### Presentation events

The simulation appends events to one feed, and the view drains it each frame.
Event kinds:
- `payout`
- `death`, carrying position and kind
- `fire`, carrying weapon and origin
- `hit`
- `contact`
- `max`

Corpses, muzzle flashes, sparks and screen shake all come from this feed. The
view never infers them from diffs of the simulation state.

### Stage and lighting

- Stone bridge over animated water, with castle walls and towers along the
  edges. The lane dividers are low stone walls, drawn where the stage's plan
  puts them, or none.
- One sun, casting real shadows from set pieces, drones and blades; every
  character and projectile has a soft blob instead. Real crowd shadows drew
  hundreds of characters a second time and, on a phone, cost the GPU more
  than the rest of the frame. The sun stands no higher than 40°
  at any time of day, so shadows always fall across the deck.
- Depth cues: the camera sits low and close behind the squad (13.5 m up,
  10 m back, looking 14 m ahead), so units read as figures, not dots. Haze
  fades the far end of the bridge into the horizon's colour. Glow catches
  only what burns brighter than daylight: shots, sparks, blasts.
- Characters: rim light, a little sheen, darker toward the feet, a dark
  silhouette edge (a cheap outline), and each figure a shade lighter or
  darker than its neighbours. Team colour dyes the cloth but keeps its folds.
- The deck is darker, warmer sandstone with worn slab edges.
- Relics and rockets are models: the knight's sword sweeping edge-first,
  trailing a ribbon of light and throwing sparks where it cuts; a camera
  quadcopter (graphite body, gold spine, counter-rotating props blurred into
  discs, white lights ahead and red behind), the drones taking turns to fire;
  a two-course honeycomb of glass; rockets trailing smoke. The sword is
  polished steel, so the sky's reflection shades it instead of daylight
  washing it pale.
- The shield's honeycomb is its charge: its cells go out from the ends
  inward as it takes blows and relight as it recharges; a spent cell stays as
  a dim outline. Each blow it holds flashes it, with a glassy knock.
- Graphics setting: full, or light (no shadows, glow or haze) for weaker
  devices.
- The 3D scene renders at a pixel budget, not the device's resolution
  (`Resolution`): about 1.25 times the 720x1280 design frame, scaled up
  bilinearly; the HUD stays at full resolution. The scale is fixed for the
  window's size: it does not adapt to load, since a browser exposes no GPU
  timer to tell pixel cost apart (issues #19, #20). Phone cost was measured
  on an Honor 70 (see issue #17).

### Feedback

- Damage flash and death fade on every unit.
- A boss health bar, and the boss's number above its head.
- Screen shake on brute contact and on cannon blasts.
- A short pause (hit-stop) when a boss dies.
- Payout callouts that pop and fade.

### Interface

- The HUD shows pause, the volume button, the clock and
  wave, the squad count with its capacity bar, the boss bar, and one badge
  per weapon (that unit's portrait and its count). The badges stand in a
  column at one edge, a little above the middle, clear of the steering
  thumb; the side (right by default, or left) is a setting.
- The gear row hugs the badges' side under the boss bar: one chip per relic
  (its glyph and level, outermost; the shield's also carries its charge as a
  bar, so it reads without looking at the honeycomb) and, while one runs, the
  surge's icon and countdown.
- Pedestals show the unit's icon above their payout and hit points.
- The volume button is the one sound control outside Settings, in the battle
  bar, on the map and in the pause overlay: a speaker that, tapped, opens a
  vertical slider beneath it, whose bottom is silence (the speaker then shows
  muted). Tapping the speaker again, or anywhere else, closes it; while it is
  open, a drag is the slider's, never the map's.
- Settings are overall volume, music volume, effects volume, the badges'
  side, graphics, a performance readout, and reset progress (tap twice); kept on the device in
  `user://settings.cfg`, acting through the audio buses Master, Music and SFX.
- The map shows every node from 1 up to 4 locked ones past the frontier,
  opening on the frontier. It builds only the rows within a screen of the
  view and rebuilds them as it scrolls, so it costs the same at any length
  (issue #29).
- Away from the frontier, a button names it ("LEVEL 60", an arrow pointing
  up) and glides the map back to it (issue #30). It holds still while the
  map moves, so it takes the first tap even mid-glide (issue #31).
- The map scrolls by dragging (finger or mouse) or the mouse wheel. A press
  that travels more than 14 px is a scroll, never a tap on the node beneath it;
  like a phone's own lists, those first 14 px are not applied, so the path
  doesn't jump when the drag is recognised. A flick glides on after the finger
  lifts, at the speed of the drag's last tenth of a second, and slows to a
  stop (or stops at either end); a finger that rests before lifting leaves no
  glide. A touch on a gliding map catches it and is no tap (issue #28).
- Escape, or Android's back button, pauses a battle.
- Leaving the game (minimised, or another app or tab in front) pauses a
  battle and silences everything; coming back restores the sound, the battle
  waiting on its pause screen. A browser never tells the engine its page was
  hidden, so the web build listens for that itself.
- Music: "Determined Pursuit" (Emma_MA) loops through a battle; "Fantasy
  Orchestral Theme" (Joth) plays on the map. Tracks crossfade over 1.2 s, and
  the battle track fades out as the battle is decided, under its jingle.
- On the web, effects play as samples (handed to the browser: low latency),
  but music streams through Godot's mixer, decoded a little at a time.
  Sample playback decodes a whole track at once (about 105 MB for both
  tracks), which phones can fail to play. Streaming needs the game to keep
  the mixer fed between frames, and a crowded wave on a phone runs frames of
  45–55 ms (issue #22), so the web audio buffer is 340 ms; Godot rounds it to
  a power of two of samples, 16384 at 48 kHz. Only music pays that latency.
- All effects share a budget of voices, so a battle never sums dozens of
  sounds into clipping (which also broke up the music). Each sound has a tier:
  busy ones (rapid fire, hits) start only while at most 6 voices play, loud
  ones (cannon, blasts, the fallen, the shield) while at most 10 do, and ones
  that tell the player something (pickups, surges, jingles) always. Many of
  one sound asked for in the same frame start once, up to 6 dB louder.
- The performance readout (off by default) sits under the pause button in a
  battle: frames per second, the average and worst frame, how the frame
  divides between the simulation, the game's other scripts and the engine
  (rendering, and on the web waiting for the GPU and the browser), the
  renderer's CPU time and pixel size, and the GPU instances sent against
  those drawn. It exists to measure lag on a player's device. Godot's own
  process time is no use here: it includes the whole rendering pass.
- Shared style (font, palette, buttons, chips, bars) lives in `src/view/ui.gd`.

### Own art and loading

- `tools/render_art.gd` renders the unit icons, the game icon (a crossbowman
  on a gold-rimmed badge) and the key art (a battle at dusk under the title)
  from the game's own scene and models. The outputs are committed, because
  rendering needs a display, which CI does not have.
- The key art is the engine's boot splash and the web loading page's
  background. The web page (`web/shell.html`) is Godot's shell restyled: the
  art fills a portrait screen, and on wider screens stands whole over a
  blurred copy, with a gold progress bar. The game icon is the favicon and
  Android's fallback icon.
- Android's launcher icon is adaptive: a navy background layer and the
  crossbowman in front, which the launcher crops to its own shape. Honor's
  MagicOS launcher crops nothing and shows the whole layer as a square, so
  the background is itself a rounded tile; its corners curve outside the
  part a cropping launcher shows (issue #24).

### Versions and updates

- The version is the git tag; a build between tags describes itself from the
  last one (`0.2.0-3-gab12cd3`). CI writes that one string into the game
  (shown on the map and in settings), the Android package, the web page and
  `version.json`.
- GitHub Pages lets browsers cache every file for ten minutes. The loading
  page tags its requests for the game's own files with `?v=<version>`, so a
  new release is never answered from an old cache entry, and a cached page
  stays consistent with its own files.
- Each time the map appears (at most every two minutes), the web build
  fetches `version.json` past every cache. If a different version is
  published, the map offers "New version … tap to update". It never
  interrupts a battle; local builds do not check.
- The APK checks the same way against the latest GitHub release (its tag
  and the APK attached to it), since an installed APK has no page beside
  it. The update tap opens that APK in the browser, which downloads it to
  install over the current one, progress kept. The APK declares the
  internet permission for this check alone (issue #27).
- The web build is an installable app (Godot's progressive web app export):
  a manifest (standalone, portrait, the game icon) and a service worker that
  keeps the build for offline play, one cache per build. The worker serves
  its cache first, so the version check is what notices a new build; the
  update tap drops the worker and its cache and loads the page afresh. CI
  teaches Godot's worker to see past the `?v=` tags and to fill its cache
  past the browser's, so a build's cache holds only that build's files.
  Offline starts from the installed app (`index.html`); the bare site address
  needs the network.

### Budget

Peak scene: 120 squad + ~300 enemies + ~1,500 projectiles.

| Target | Measured (desktop CPU, `tests/frame_cost.gd`) | Status |
|---|---|---|
| Simulation tick under 8 ms on a mid-range phone | 0.44 ms median, 1.6 ms max | met with margin (estimated ×4 on a phone) |
| View buffer writes | 1.3 ms median, 4.3 ms max | met |
| Under 30 draw calls for crowds and projectiles | 7 characters + 3 projectile kinds + shadows + effects + pickups ≈ 16 | met |
| Under ~2.5k vertices per baked character | 3.7k–4.6k | **open**: about 1.4M vertices per frame at peak; needs a device test, and mesh simplification (index-only, VAT unchanged) if it is too heavy |
| Web download (gzip, as GitHub Pages serves it) | 8.4 MB data + 10.1 MB engine = 18.5 MB | met for now: positions are 8-bit within each character's bounds; the engine is the remaining bulk |

### Phases

| Phase | Delivers | Status |
|---|---|---|
| V0 | Squad maximum (gameplay) | done |
| V1 | Asset intake and CREDITS | done |
| V2 | The baker and the VAT shader; the soldier horde animated on screen; a performance check | done |
| V3 | All characters, team colours, the event feed, corpses | done |
| V4 | Stage: bridge, walls, towers, water, sky, lighting, blob shadows | done |
| V5 | Pickups and projectiles | done |
| V6 | VFX, screen shake, boss bar, HUD styling and font | done |
| V7 | Web build and review | done; review is with the user |

## Decision ledger

| # | Decision                                                  | Status |
|---|-----------------------------------------------------------|--------|
| 1 | Combat only; no meta systems                              | Active |
| 2 | Squad is a mix of units; each unit carries its weapon     | Active |
| 3 | Pickups add units or modifiers; they never convert units  | Refined by 19 |
| 4 | Aim mode (`straight` / `auto`) belongs to the weapon      | Active |
| 5 | Low-poly 3D, portrait, tilted top-down camera             | Active |
| 6 | Godot 4; flat-array simulation; batched rendering         | Active |
| 7 | Win: kill the final brute; the clock sets the pace only   | Active |
| 8 | Multiplier and trap blocks; `auto` aim never targets traps | Active |
| 9 | Runner enemy type                                          | Active |
| 10 | Linear challenge, exponential reward; speed is the dial  | Active |
| 11 | v1 single player; multiplayer and meta are later          | Active |
| 12 | Store and ad material shows real gameplay only            | Active |
| 13 | Squad has a level-set maximum; overflow is lost ("MAX")   | Active |
| 14 | Crowd animation via an in-house VAT baker inside Godot    | Active |
| 15 | Base art: KayKit (CC0) characters and Kenney (CC0) set pieces; signature weapons are ours | Active |
| 16 | The simulation emits presentation events; the view only reads them | Active |
| 17 | Crowds cast blob shadows, not real shadows               | Superseded by 42 |
| 18 | The base weapon is a crossbow (matches the art); id `bow` is renamed `crossbow` | Active |
| 19 | At capacity, weapon crates swap base units one-for-one   | Active |
| 20 | Five-level campaign from one generator; a time of day per level | Refined by 23 |
| 21 | Progress (unlocks, best result) is the only state kept between runs, on the device | Active |
| 22 | Sound: weapons and drums synthesized in code; impacts, UI and jingles from Kenney (CC0) | Refined by 32 |
| 23 | Endless map of composed stages; the five levels become nodes 1–5 | Active; refines 20 |
| 24 | Each node forged from a seed and verified by the bots against a margin target | Active |
| 25 | The map is forged offline and committed; nodes beyond it are generated unverified | Active |
| 26 | Fixed stage per node; per-attempt variation is only mirroring and formation jitter | Active |
| 27 | CI replays sampled nodes and fails on margin drift | Active |
| 28 | A second forge knob, the warlord's hp, tunes stages that one intensity cannot | Active |
| 29 | Icons over text: unit portraits rendered from our models; UI glyphs from Kenney (CC0) | Active |
| 30 | Settings (music, sound) and progress are the only state kept on the device | Active; refines 21 |
| 31 | Own art (icon, key art, loading page) rendered from the game itself and committed | Active |
| 32 | Music: two CC0 tracks from OpenGameArt, chosen by ear (battle loop, map theme), crossfaded; the synthesized drums are retired | Active |
| 33 | Volumes (overall, music, effects) as sliders; mute keeps the levels | Active; refines 30 |
| 34 | Weapon badges in a side column (right or left, a setting), clear of the steering thumb | Active |
| 35 | Web updates: version-tagged file requests, and a version.json check offering a reload on the map | Active |
| 36 | One volume button (a speaker opening a vertical slider; its bottom is mute) replaces mute plus inline slider | Active; refines 33 |
| 37 | The plan is a block: each stage draws its layout (lanes, split, open), wave formations, pickup pattern and opening squad; walls are stage data | Active; refines 23 |
| 38 | Reach sets each weapon's role: gatling 18 m, crossbow 26, cannon 34, gun 40 | Active |
| 39 | Surges: rare timed weapons in planned slots, drawn per attempt; stages verified without them, `lucky` recorded | Active |
| 40 | Relics (blades, drones, shield) earned on boss nodes on a fixed schedule; the loadout is derived from the node, verified with, never stored | Active |
| 41 | Relics scale with the squad's size; the forge passes over any variant the idle bot wins | Active; refines 24, 40 |
| 42 | Graphics pass: low close camera, real crowd shadows, haze, glow, shaded and outlined characters, modelled relics; a light setting | Active; supersedes 17 |
| 43 | Installable web app: Godot's PWA export, its worker taught the version tags; the update tap clears the offline build | Active; refines 35 |
| 44 | Sound budget: tiered voice limit and same-frame grouping, instead of a limiter (web samples bypass bus effects) | Active |
| 45 | Drones take turns across steps (the left one never fired); the map re-forged for it | Active; refines 40 |
| 46 | Leaving the game pauses and silences it; the web build watches the page's visibility | Active |
| 47 | A performance readout in Settings (frame times, script and render time, GPU instances sent and drawn), to measure lag on the player's device | Active |
| 48 | Batches hold room only for what they draw: sized buffers instead of full capacity every frame | Active |
| 49 | Characters and projectiles cast no real shadows, only blobs | Active; refines 42 |
| 50 | The 3D scene renders at a pixel budget (900x1600) and adapts to the frame time | Refined by 51, then 52 |
| 51 | The resolution adapts to the engine's share of the frame, not the whole frame: CPU-bound frames keep their pixels | Superseded by 52 |
| 52 | The pixel budget is fixed per window size; no adaptation, since the web exposes no GPU timer | Active; refines 50 |
| 53 | The web build loads native code (dlink template, GDExtension in C++); first a probe measures the gain on the device | Refined by 54 |
| 54 | The simulation and the crowds' drawing move to native code, bit for bit with the GDScript they replace; every platform carries the library; the probe is gone | Active; refines 53 |
| 55 | The web audio buffer is 340 ms, so streamed music outlasts a phone's slowest crowded frames | Active |
| 56 | Battles draw each figure from a quarter of its triangles; portraits keep the whole mesh | Active |
| 57 | Every build renders with the Compatibility renderer, so the web and Android look the same | Active |
| 58 | The relic sword is polished steel | Active |
| 59 | The APK checks the latest GitHub release for updates and downloads its APK | Active |
| 60 | The adaptive icon's background is a rounded tile, for launchers that apply no mask | Active |
| 61 | The map's scroll glides after a flick and a touch catches it, as a phone's own lists do | Active |
| 62 | The map shows every node from 1, building only the rows near the view | Active |
| 63 | A button glides the map back to the frontier while it is out of view | Active |
| 64 | A touch on the level button is a tap even mid-glide; only the moving nodes need a catch first | Active |
