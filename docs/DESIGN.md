# 灰松林 (working title: GREYPINE) — Design

An ORIGINAL top-down extraction shooter / survival roguelite in the same genre as
ZERO Sievert 2. Mechanics feel similar; names, world, characters, maps, art, audio
are all our own. Never copy the reference game's names, map layouts, factions,
text, art or music.

## Decisions (confirmed with the user)
- **Look (2026-12-16, replaces the pixel art of 12-12): real 3D in the style of ZERO Sievert 2.** Everything that stands in the
  world is a 3D model: people, animals, mutants, the guns in their hands, trees, bushes, houses, furniture, crates. Never again
  flat sprites in a 3D world. Seen from above at an angle (camera 47 degrees down, 27 degree lens), full resolution, real sun,
  shadows and lamps, thin ink outlines, muted warm colours with purple-brown shadows, soft focus and vignette at the rims.
  Pictures: `art_refs/3d_before_after.png`.
- All art and sound is made by code (Python in `tools/`, meshes built in GDScript, Godot shaders). Nothing is downloaded. The
  reference game is only looked at for style; none of its assets, names or maps come into the project.
- UI language: Chinese (zh-CN), Microsoft YaHei from the system. Panels share one look (`Kit`), item pictures are photos of the
  3D models.
- Priority when in conflict: **feel & visual polish** over breadth of systems.
- Gameplay stays a 2D top-down simulation; the 3D view mirrors it (see PROGRESS.md "3D view").
- Systems: skill tree + weapon attachments, base building in the camp, large seamless maps with a dynamic world. No co-op.
- Engine: Godot 4.6.2 (D:\soft\Godot\Godot_v4.6.2-stable_win64\), GDScript, Forward+.

### Camp building (M10, built)
The camp has fixed plots (staked construction sites). Facilities cost money + scavenged materials and
some need power: 工作台 (crafting tiers: ammo/meds -> grips/brakes/mags -> suppressors/optics),
发电机 (power, lamps), 无线电台 (daily intel; Lv2 marks event sites on the map), 医疗站 (bandages /
painkillers / medkits per day, daily healing), 净水器 (water), 熏肉架 (food), 宿营帐篷 (cheaper rest,
+max hp/stamina), 仓库扩建 (bigger stash). Production lands in the stash each day; a camp report shows it.

### Dynamic world (M11, built)
The forest is bigger (270x190 m with 20 sites since 2026-12-18; first 180x124 m) incl. 农场 and 中继站 with its radio mast landmark.
Factions fight each other: raiders (掠夺者), friendly warden squads (守林人), hound packs. Each day rolls a
threat level and 1-2 events: 空投 (plane + parachute crate + red smoke, raiders converge), 掠夺者集结
(an elite-led camp plus a squad marching in later), 兽群迁徙, 巡逻队, 守林人巡逻, 天气突变. Without a
radio the player learns about events only when they happen (radio chatter notices, distant gunfire).

### Hazards, gear wear and tools (built after M11)
- 辐射热点: dead yellowed clearings off the roads; the geiger counter clicks faster near the centre, dose
  lowers effective max hp, a lead-sealed stash in the middle holds soil samples (scientist quest) and
  medicine. Institute deserters (研究所逃兵, gas masks, heavy vests, a fourth faction hostile to all)
  patrol around most of them.
- Weapon condition: every shot wears the gun; below 75% it can jam (R clears). The workbench repairs up
  to 80/95/100% depending on its level; worn guns sell for less.
- 信号棒: light it to call a warden truck to the nearest road (~50 s); the red smoke draws raiders in.
- F-1 手雷 (G): bouncing grenades with a fuse; enemies throw them when you hide behind cover.
- Knife (V): sneak up behind an unaware raider for a silent takedown; head-on it is only a cut + shove.
  Time it as a hound leaps at you and the knife meets it in the air.
- Time passes inside a raid: a dusk raid gets dark after ~8-20 minutes (shorter sight for everyone,
  head lamp, night sounds), so lingering changes how the map plays.
- The end screen says how you died (who, with what) and breaks kills down by type, with raid XP.
- Night has its own play: raiders carry flashlights - you see the beams through the trees long before
  you see them, but a beam that sweeps over you spots you from much further than eyes can.
  Your own flashlight (F) is a choice: on, you see further; off, you are much harder to spot.
  A guard having a smoke gives himself away: the ember flares in the dark with every drag.
- Stealth must be readable: a guard who is making you out shows a filling "?" (or, out of sight, an
  amber arc pointing at him); when he spots you it is a red "!" and a short musical stinger.
- Extracts: three free ones on the map edges plus one special exit per raid - a ranger post that lets
  you through for money, or a locked railway tunnel that needs a key found in the forest. Colour code:
  green free, amber paid, blue keyed (map, minimap and the flare smoke).
- Rain can bring a thunderstorm: lightning lights the whole forest for a heartbeat. Rain also keeps
  boot prints (and a pack's paw prints) in the mud for a minute - fresh ones tell you someone just
  went this way (a reading of the world, not a UI marker; the AI does not track prints).
- Snipers watch from the checkpoint and the relay mast. While one lines up a shot his scope glints -
  a white star you can spot through the dusk (or a blinking marker at the screen edge if he is out of
  view). The glint is your cue to break line of sight; he fires every ~2.6 s and hits hard.
- 货运站 (freight yard): rows of boxcars make a maze of hard cover along two tracks; open cars have
  crates of industrial loot by the door, and a sniper watches the yard from under the water tower.
- Fog days: nobody sees far, the forest fades into pale grey a few steps away - gunfire still carries.
- At night hound eyes glow red in the dark - you often see the eyes before the hound.
- Getting hit flashes a red arc around you pointing at the shooter.
- Morning raids start in a low ground mist that burns off over the first ten minutes or so.
- Gunfights read by ear and eye: bullets kick up wood chips from trees, dust off concrete and brick,
  sparks off metal; shots ring inside buildings; a small cross by the crosshair confirms a hit (red on a
  kill); below a third of your health a heartbeat thumps and the world drains of colour.
- The forest breathes: fireflies drift between the pines from dusk on, pollen floats in the morning
  light. Bushes rustle when someone pushes through - you hear a raider coming through the undergrowth,
  and he hears you unless you walk slowly (Ctrl).
- Walls muffle sound: a firefight behind a building sounds like it is behind a building.
- Suppressive fire works: rounds cracking past a raider spoil his aim and can drive him into cover; it
  also throws a sniper off his aim.
- A grenade going off next to you leaves your ears ringing - the world goes dull for a few seconds.
  Gusts of wind roar through the pines and blow needles across the clearing.
- Dying slows the moment down; the world goes muffled and grey before the end screen.
- Crows peck in clearings and along roads. Walk (or worse, sprint) into them and the flock bursts up
  cawing - raiders nearby come to see what scared them. Gunfire sends every flock around flying.

### Content pack "白塔" (M20, user decision 2026-12-16: content before a trial build)
Goal: a longer game with a real ending. Everything original. [x] = in the game.
- [x] **Guns 5 -> 12**: BK-41 (cheap 9x18 SMG), RV-44 (heavy revolver, 11mm), DB-12 (sawn-off double), KR-5 (5.45 carbine, the
  tower guard's gun), DR-10 (semi-auto marksman, 7.62x54), VK-9 (silent bullpup, 9x39), RL-75 (LMG, 75-round drum). 3 new
  ammo types, 8 new attachments, 白塔防护服 (radiation suit) and 陶瓷插板背心. Suppressed guns now sound suppressed.
- [x] **Region 2 白塔镇**: an evacuated town in the first snow north of the railway tunnel - a street grid with apartment
  blocks, shops, clinic, school, police station, garage yard, town hall on a square, substation; the walled 白塔研究所 at the
  far edge under the tower. Snow keeps boot prints. Chosen in the deploy dialog, unlocked by the story.
- [x] **Enemies**: 游荡者 (mutants: slow until they notice, then sprint; hunt by sound), 尖啸者 (screams to call every mutant
  around - kill it first), 巨怪 (mini boss: charge and ground slam), 白塔守备队 (guards: KR-5 / VK-9 / RL-75, good armour).
- [x] **Story** (main line, 10 steps in three chapters): find the line to the town -> open the tunnel gate (named deserter captain) ->
  scout the town, clinic files, power back on (the street lamps stay lit from then on) -> guard commander -> inside the
  institute -> start the transmitter and hold out -> choose: broadcast the truth or shut the tower down -> ending screen
  with the run's numbers; free play goes on.
- [x] **Side work**: 42 hand-written quests (18 old, 14 for the town, 10 that are not "kill" or "bring": bury caches, set up
  probes and a direction finder, look into homes, knife work, night raids, one big haul, a raid without a shot), and a notice
  board in the camp with three generated contracts a day (endless).
- [x] **Camp, last levels** that need goods from the town: workbench 4, generator 3, radio 3, medbay 4.

### Maps as scenes, bigger maps, the institute (user decision 2026-12-18)
- A map is a scene in `levels/` (camp, forest, town, institute), a model is a file in `models/`. Both open in the Godot editor; the
  game reads the same nodes. The layout is fixed, only loot, the number of enemies, the start, events and weather are random.
  The generators (MapGen, TownGen) are now a tool that makes the first version of a map (`tools/bake.ps1`), and a fallback.
  **Never add map content that exists only at run time.** For the user: `docs/地图编辑说明.md`.
- Forest 270x190 m, town 264x190 m, institute 180x140 m as a region of its own for chapters 8-10 (the gate card unlocks it).
- Every main quest has three parts; side quests belong to chapters.

## Core loop
基地 (hub) → 选择区域出击 → 搜刮/战斗/完成任务 → 到撤离点撤离 (keep loot)
or 死亡 (lose everything carried). Sell/buy at traders, upgrade, repeat.

## Systems (target)
1. Feel: WASD move, Shift sprint (stamina), mouse aim, LMB fire, R reload,
   recoil + spread bloom, muzzle flash, tracers, ejected casings, camera kick &
   shake, hit-stop, hit flash, blood, damage numbers, footstep dust.
2. Weapons: pistol, SMG, assault rifle, shotgun, bolt rifle. Calibers, magazines,
   fire modes, ADS (RMB: tighter spread + camera look-ahead).
3. Enemies: 掠夺者 (raiders: patrol/alert/investigate/combat/flee, use cover,
   flank), 变异猎犬 (mutant hounds: pack charge/bite/bleed), later 变异体.
4. Vision: player FOV cone + near radius; occluded by walls; outside = the picture
   gets darker and bluer, enemies hidden outside vision.
5. Survival: HP per body (simplified: HP + status), 流血, 骨折, 辐射, 饱食, 水分,
   体力. Items: bandage, medkit, splint, anti-rad, food, water.
6. Inventory: grid inventory (items occupy WxH cells), weight → move speed,
   containers to loot, drag & drop, rotate (R).
7. Hub: stash, traders (buy/sell), quests (kill X / fetch item / explore),
   faction reputation (simplified).
8. Maps: 第四林场 (forest + outposts) first; procedural layout from hand-made
   chunks; 2–3 extraction points per raid; raid timer.
9. Audio: procedural SFX (python → wav): gunshots per weapon, reload, footsteps,
   hits, hound growl, ambience wind/birds/fire.
10. Save/load (user://save.json).

## Original naming
- Region: 第四林场 · 南哨站 / 老锯木厂 / 沉降站 …
- Factions: 掠夺者 (raiders), 守林人 (wardens, traders at hub), 白塔研究所.
- Weapons: KR-7 突击步枪 (7.62x39), PM-9 手枪 (9x18), VSK 冲锋枪 (9x19),
  TK-12 霰弹枪 (12ga, id still toz12), MR-3 栓动步枪 (7.62x54R). Second batch: see content pack 白塔.

## Tech
- Project root = repo root. UI in units of 640x360 (`canvas_items`, so text and lines are sharp at any size), the 3D world in
  full resolution with MSAA.
- `scripts/` (autoloads: Game, Sfx, AutoTest), `scenes/`, `assets/` (generated), `shaders/hd/`, `tools/` (generators, run with
  `python -I`), `tests` = `scripts/tests/` + `tools/run_test.ps1` / `run_all.ps1`.
- Models: built at start from boxes, tubes, lathes and lofts (`MB`), one texture array for all materials
  (`tools/gen_textures.py`). People and beasts are skinned meshes animated by code (walk, aim, reload, hit, fall).
- Item pictures: `tools/gen_icons.py` from photos of the models (scenario `icons`).
- Sounds: `tools/gen_sfx.py`. The old sprites (`tools/gen_sprites.py`) are still used for things on the 2D side (decal names,
  muzzle points); nobody sees them.
