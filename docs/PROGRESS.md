# Progress log

Start: 2026-12-12. Budget: ~36h autonomous iteration.

## Milestones
- [x] M0 art style chosen (A pixel) — art_refs/
- [x] M1 project skeleton, autotest screenshots (tools/run_test.ps1, scripts/tests/*)
- [x] M2 feel: move/aim/shoot/recoil/fx
- [x] M3 ground/light/fog rendering
- [x] M4 enemies AI (raiders: hold angle, max 2 pushers, aim settle; hounds)
- [x] M5 loot, grid inventory, health/status (inv_ui.gd, quick-use 3-6)
- [x] M6 extraction loop, hub (camp map = Raid mode "hub"), trader, quests, save
- [ ] M7 audio, polish, balance
- [x] M8 ZS2 direction: isometric 3D view layer (scripts/view3d/), gameplay unchanged (first version: pixel billboards)
- [x] M9 skill tree + weapon attachments
- [x] M10 base building in camp (8 facilities, crafting, daily production, stash expansion)
- [x] M11 larger map + dynamic world (patrols, factions fight each other, daily world events, radio intel)
- [x] M20 content pack "白塔" (user decision 2026-12-16: content before a trial build): a story with two endings, the town
  白塔镇 as second region, 7 new guns, mutants, garrison and two captains, 52 quests + daily contracts, late camp levels
- [x] M21 **real 3D like ZS2** (user decision 2026-12-16: "不是说好3d的吗"): people, beasts, guns, trees, props, walls, camp and
  town are 3D models, full resolution, new light, effects, interface and item pictures. No sprites stand in the world any more.

## How to run tests
`.\tools\run_test.ps1 -Scenario <name> [-Import] [-Timeout 150]`
Scenarios: mods, v3d, v3d_dbg, smoke, raid_basic, perf, inventory, hub, loop, combat, hounds, title, pois, weather, economy,
hub_base (camp building / crafting / production), events (forces every world event on one raid),
rad (radiation hotspot: dose, hp cap, props, map circle), intro (raid start title card),
wear (weapon condition, jams, workbench repair, sell price), flare (signal flare -> truck extraction),
deserters (institute deserter faction around radiation zones), grenade (player + enemy throws, blast),
endscreen (death cause / kills by type / raid XP), melee (knife takedown + cut),
nightfall (dusk raid turning into night), torches (night flashlights, dropped light, lightning),
crows (flocks scared by approach / gunfire, alerting raiders), sniper (scope glint, long-range shots), railyard (freight-yard POI: boxcars block sight/bullets),
impacts (bullet hits by material, indoor echo, hit / kill markers, low-health heartbeat, barrel smoke,
stealth readout "?" / "!" + stinger, flies, gusts, master volume / pause menu),
quality (picture quality switched in a raid with real Esc keys and mouse clicks; a full round gives the first picture back).
Content pack 白塔: guns (all 12 guns fired: rate, damage, noise, attachments), mutants (hearing, scream, charge into a
wall, counter), bosses (灰獾 and 白鸦: phases, calls for help, boss bar, line-up of all kinds), townmap (town generator over
many seeds: every place reachable; `--n=40`), town_ops (doors, keys, breakers, power, prints in the snow, hazard suit),
story_a (steps 1-3, quest screen, deploy choice, contracts, save round trip), story_b (steps 4-10, both endings, ending
screens), side_work (places to work at, knife quests, night, haul, no-shot raid). townshots takes pictures of every place
in town (`--region=town --seed=N`), not in run_all.
Scenario names starting with hub / story / side / town start in camp (main.gd), `--start=hub|raid|title` overrides that.
playtime (not in run_all) is a model, not a test: see "How long is the game".
Pictures only, not in run_all: look (light tuning), closeup (falls, blood, prints, doors, scope, torch, lightning, beasts:
`--what=gore,prints,... --tod= --region= --rain=1`), lab (models on their own: `--lab=town` all 81 of the town and the camp on 16
sheets, `--pick=statue,car_b` only some, `--snow=1`; also props trees men moves guns camp things beasts), icons, townshots,
versus (scenes laid out like the official pictures of ZERO Sievert 2: `--what=farm|yard|camp|room|snow`), perf3d (where the
time goes). **Look at a model at full size after changing it** - contact sheets hid wooden cars for a day.
walls (walls that go down in front of the player's room: every cell of wall checked in rooms, doorways and outside;
`--region=forest|town|hub`, the forest one is in run_all).
events also checks the raid-clock radio calls and the keyed tunnel extract (blocked without the key).
Note: a node with PROCESS_MODE_DISABLED also drops its hitbox from physics (CollisionObject2D disable_mode),
so tests that freeze an actor cannot shoot it. `tools/run_all.ps1` runs the suite. Screenshots -> test_shots/.
Scenarios whose name starts with "hub" start in camp; others start in a raid.
Test windows start off-screen and are moved to virtual desktop 2 (tools/vdesk.ps1) so they never
disturb the user's desktop 1. `-Desktop -1` disables that. They make no sound (`--audio-driver Dummy`; the user works next to
them, 2026-12-17); `-Sound` lets one be heard. A recording still gets its sound. They must not take the keyboard focus either:
* Godot runs from a one-way copy of the project (%TEMP%/greypine_run, robocopy /MIR before every run) whose
  project.godot also has window/size/no_focus=true, so the window is never activated. Screenshots still land in
  the project's test_shots/ (`--shots=<dir>`).
* Godot is started through WMI (Win32_Process.Create - its parent is the WMI host, which may not bring windows to
  the foreground, unlike anything started from the app the user is typing in), output in
  `--log-file $TEMP/greypine_<scenario>.log`.
* Safety net: if the window still became the active one, run_test hands the foreground back and prints
  "FOCUS TAKEN at <t> s" with the time, the desktop on screen and how long the user had been idle (run_all: "[FOCUS TAKEN]").
  That would be a bug - unless the user opened the test window on desktop 2 himself: then it only says so and leaves him there.
Demo video: `python -I tools/record_demo.py` runs the hub_demo scenario (title -> camp and the trader's house, inventory ->
firefight at dusk -> the clinic's car park and mutants in the snowy town -> a camp of raiders in the rain at night) under Godot's Movie Maker
(`--write-movie`, fixed 60 fps, AVI, same WMI / desktop-2 launch), cuts it at the scenario's "MARK" log lines and encodes
demo/greypine_3d_demo.mp4 with ffmpeg (demo/greypine_demo.mp4 is the video of the old pixel look). Movie Maker takes the size of the
picture from the project settings, not from `--resolution`, hence its `-Set`. `--keep` keeps the raw recording in %TEMP%, `--encode`
encodes it again. `-UserArgs "--start=title --pics=1"` tries the scenario out without recording (a small picture every half second,
test_shots/demo_NNN.jpg). hub_demo is not part of run_all.
Five minute play video: `python -I tools/record_demo.py --long` (scenario play_demo: the parts of hub_demo plus free play, the hero
with endless ammunition; five recordings, one per scene, about 20 min) -> demo/greypine_play_5min.mp4. PNG frames instead of AVI took 0.6 s a frame.
run_test.ps1 passes `-Extra` (engine arguments) and `-UserArgs` (game arguments, e.g. `--start=title`) through.
`-Name x` runs under another project name (its own copy and its own user:// folder), `-Set "section/key=value;..."` changes or adds
lines in that copy's project.godot, `-Frozen` does not refresh the copy.
Cold starts: `tools/cold_start.ps1 -Times 16 -Scenarios title,intro` starts the game with an empty shader cache each time, like
somebody who has never started it (see "Start crash" in the log of 2026-12-16).

## Architecture notes
- main.gd routes: Main.next = "hub" | "raid". Both use Raid node (mode differs).
- Gear lives in Game.gear {w0,w1,armor,bag} as item dicts. raid.sync_player_from_gear()/sync_gear_from_player().
- Save: user://save.json (disabled under autotest). Saved on raid end, stash/trader close, rest, deploy.
- Quests: scripts/core/quests.gd (LIST, STOCK). Game.quest_event("kill", kind).
- 3D view (real 3D since 2026-12-16): ALL gameplay stays 2D (px, 16 px = 1 cell = 1 m). View3D (child of Raid, built last in
  _ready) mirrors it every frame; Raid hides its 2D CanvasItems. GREYPINE_NO3D=1 runs the plain 2D renderer (debugging only).
  Older notes further down name functions of the first view layer (billboards, 640x360); the list here is what counts now.
  * space: to3(p, h) = (x/16, h, y/16); lp3() for points with a baked height (muzzle, bullets, aim point: 10 px -> GUN_Y 1.25 m).
    Camera: yaw 45, pitch 47 degrees down, 27 degree lens, 33 m away. Screen right = (.707, 0, -.707), down the screen =
    (.707, 0, .707). **WASD follows the screen** (W = up the picture), maps in the HUD are turned the same way.
  * mb.gd (MB): mesh builder for everything solid (box, tbox, obox, rod, tube, cyl, ellipsoid, lathe, loft, pipe, quad ...) with
    bevelled edges; each vertex carries its material layer (planks, brick, fabric, rust ...) -> one shader, prop.gdshader.
    PAINT and PLASTER chip and rust at the rims; CARD is the clean one (skin, glass, polished metal, small items; with a gloss above
    .86 it has no grain at all: panes of glass). Always say the material: `b.m(MB.PAINT, gloss)`; m(-1) guesses it from the colour, and
    that made wooden cars and rusty sofas.
  * people3d.gd / rig3d.gd: skinned bodies per kind and their movement (steps that match the speed, hips / chest turned apart,
    two-bone arms on the gun, reload, strike, throw, a body that falls). beast3d.gd: the hound and the flocks of crows.
    guns3d.gd: 12 guns with every attachment. A dead man's gun lies beside him until it is taken out of his pockets.
  * flora3d.gd (trees, bushes), walls3d.gd, props3d.gd, camp3d.gd (facilities), yard3d.gd (life in the camp: palisade, tents,
    lights, people at the fire), street3d.gd (what stands outdoors in the town: vehicles, statue, kiosk, playground, mast ...),
    models3d.gd (furniture, doors, fences; INFO = the footprints the map generator uses) + town3d.gd (town), scenery3d.gd puts a
    map together, also the closed forest beyond its border. Grass: grass.gdshader grows it around the camera from the terrain map;
    `pressed` keeps spots flat. Walls are thinner than their cells: _under_walls() gives each quarter of a wall cell the ground of its own
    side, so floors end under the walls.
  * daylight3d.gd: LOOK = sun, sky, exposure, contrast, mist per time of day (the camp has its own values). Lit like a film since
    2026-12-17: one hard key from the side, little light from the sky, `film()` = a colour table over the whole picture (shade to blue-green,
    light to amber, yellow greens calmed), mist on the ground. Tune it with the `look` scenario (test_shots/look.json: places x variants;
    `"wide": 2.2` whole places from further away, `0.3` close-ups; `"at": "lamp:hook:1"`). Mean brightness now: morning ~47, dusk ~45,
    camp ~55, night 25-40 with lamps, snow 60-75. With ambient light from the sky its strength is env.background_energy_multiplier.
  * mist: Daylight3D.bank is a FogVolume (fogbank.gdshader) that follows the camera: a noise field 4 m high that wanders with the wind,
    thinner round the player and in rooms; volumetric fog is empty apart from it. Lamps light it (`Lamps3D.mist_e`). At the lowest
    quality there is no volumetric fog: veil.gdshader lays the same field (mist.gdshaderinc) flat over the picture (`lie`).
  * lamps: LampPlan (scripts/world/lamp_plan.gd) decides after the map is made what burns where, with dice of its own, so maps stay what
    they are per seed: posts, solar lamps, lanterns on hooks, nails and floors, candles, shrines, door lamps, bulbs, work lights, beacons,
    signals, fire drums -> map.lamps. Every light has a thing it comes from; lights the map makers leave in the air out of doors get a
    post (`_hang`). lamps3d.gd builds the things and burns them (steady, loose contact, flame, beacon, dead). In the town the mains are
    dead at first: only batteries, oil, wood and panels give light there.
  * people have a line of light on their upper edge (`rim` in prop.gdshader, set by Daylight3D), so they stand out in the dark.
  * post.gdshader multiplies ink lines and the dark outside the field of view onto the picture; veil.gdshader lays fog weather,
    blood at the rims and flashes over it. Draw order (render_priority): grass -41, leaves -40, old decals -24, prints -23,
    blood and holes -22, smoke -15, post -10, silhouettes 5, rings 8, tracers and glints 9 / 10.
  * see-through: hole_at() in common.gdshaderinc dithers away what is in front of the player (upright body: the reference depth
    follows his height on the screen); trees always, walls only while one hides him. xray.gdshader draws silhouettes behind things.
  * Indoors the walls between the player's room and the camera go down to a kerb, **always whole pieces with square ends**
    (Walls3D.follow): _rooms() numbers the rooms (doorways of 1-3 cells and locked doors part them) and keeps for each the wall cells
    that hide it (`front`); every vertex of a wall carries its owner cell (UV2.y = -2 - index, doors and window frames take the cell
    they stand in) and the shaders read from `cut_tex` (one texel per cell) how far down that cell is. Faces break where two cells do
    not always go down together (`alike`), _ends() closes the gap. A doorway opens both rooms; a room where he sees somebody opens too
    (for 1.5 s more). Never lower single vertices: that bent long walls into ramps. Scenario `walls` checks all of it.
  * fx3d.gd: particles, tracers, fires, rain, snow, blood, prints, flies, embers. Decal atlas: tools/gen_textures.py.
- Interface (2026-12-16): Kit (scripts/ui/kit.gd) has the sizes, colours, panels, key caps, bars and text helpers for every
  screen; coordinates are 640x360 units, text is rendered at the real resolution (Game.ui_scale). The inventory shows the
  player as a live 3D figure (doll.gd).
- Who is worked out how often (2026-12-16, for the frame rate; a town raid has ~45 men and ~80 mutants that fight each other):
  * Actor.NEAR / FAR (430 / 900 px from the camera): reach() = one physics step in 1, 2 or 4 (with the time of all of them),
    lazy() = frame work every 1st, 4th or 8th frame. Far off and idle: one step in six, and the time passes at a sixth too -
    **whoever is on his way somewhere that matters needs `errand = true`** (packs, the wardens of the finale), or he crawls.
    Raid.crowded (more than 9 near the picture): heads of men and beasts work every other step, feet every step.
  * Raid.men() / beasts() / around(p) (400 px patches, sorted 5 times a second), friends / snipers / titled: use these, not loops
    over raid.enemies. make_noise: one noise per raider and 300 ms. Raid.open_cell(c) for doors and gates: it keeps the list
    of connected pieces of the map right; find_path goes to the nearest cell that can be reached (a search for an unreachable
    place used to walk the whole map: 8.6 ms). AStarGrid2D.jumping_enabled is slower here, leave it off.
  * HUD: four `Plates` (place and clock, map, health, weapon) are drawn anew only when _shows() has changed, and turn see-through
    while an enemy or the crosshair is under them. Kit draws circles, arcs and gradients from textures (assets/ui/marks.png,
    tools/gen_marks.py): draw_circle / draw_arc / draw_polyline / StyleBoxFlat make new GPU buffers on every call.
  * Lamps redraw their shadow maps whenever something in their range moves - and a shader with TIME always counts as moving. So
    the swaying leaves and blinking lights use the global `gp_time`, and anything big that moves (crows, birds, particles) must not cast
    shadows with a map-sized custom_aabb.
  * Game.ms() instead of Time.get_ticks_msec(): the same clock, but right in a recorded film too.
  * Raid.park_truck(p, ang): a truck that stands in the way like a wall; WorldEvents._parking finds a free place for it.
- Item pictures: Items3D (a small model per item) -> scenario `icons` photographs all of them and the faces of all people into
  test_shots/icons -> `python -I tools/gen_icons.py` -> assets/icons/*.png -> import. Icons.of(item) makes pictures of guns with
  attachments while the game runs. Run the three steps again after changing a gun, an item model or a face.
- Attachments (M9): item type "mod" {slot, fits, fx} in items.gd. Weapon item stores it.data.mods {slot: id}.
  Gunsmith.build_def(id, mods, for_player) = base def x mod fx (x Skills.weapon_mul() for the player);
  WeaponState/Actor.equip take mods. Gunsmith.sprite_for() composites att_* sprites onto the gun at the
  anc_<slot> anchors from gen_sprites.py and registers the result in Game caches (muzzle moves with devices).
  UI: InvUI F on a weapon -> ModUI (child of InvUI); dragging a mod onto a weapon installs/swaps it.
  Enemies roll mods (_enemy_mods: elites 65%/slot); corpses drop the gun with its mods.
- Skills (M9): Skills.TREE (3 branches x 5-6 nodes, ranks + prereqs), ranks in Game.skills; Game.add_xp()
  (kill 45 / elite 120 / hound 20, search 8 / safe 40, extract 120 + value/250, quest 80 + money/40),
  1 point per level, Skills.xp_need(lv). Effects are pulled via Skills.*_mul() helpers at each use site.
  SkillUI on K (hud.open_skills). Saved in save.json.
- UI modals: hud.inv_ui holds the open modal (InvUI / TraderUI / Dialog / CraftUI); they emit `closed`.
- Camp building (M10): Base.FAC (scripts/core/base.gd) = facilities with fixed plots (cell/size), per-level
  cost (money + materials, prereqs) and effect text; levels in Game.base. MapGen.generate_hub() makes every
  plot footprint solid and adds a "facility" prop + "plot" interact; hud.plot_dialog() builds/upgrades
  (Base.build, materials from stash + carried) and offers facility actions (workbench -> CraftUI, radio ->
  intel). View3D._facility() builds a procedural model per facility/level (construction site at Lv0),
  refresh_facility() rebuilds it; lamps appear once the generator exists. Base.RECIPES (bench level gates),
  output goes to the stash. Game.next_day() (raid end / campfire rest) = weather + Base.daily_output()
  into the stash + medbay heal + World.roll(); lines go to Game.base_log -> HUD "营地报告" on camp entry.
  Tent raises max hp/stamina (Skills.max_hp adds Base.hp_bonus), storage grows the stash grid.
  Materials: scrap, wires, battery, radio_parts, gas_filter, cloth, gunpowder, tools.
- World state (M11): World.roll() picks threat 1-3 and 1-2 events per day (airdrop, reinforce, hounds,
  patrol, wardens, storm) into Game.world. The radio (Lv1) shows them in the deploy dialog, Lv2 also
  puts markers on the map (raid.markers -> minimap/big map).
- WorldEvents (scripts/world/events.gd, child of Raid, built in _spawn_enemies): every raid gets a raider
  patrol walking POI road points (squad: leader with Raider.route ping-pong, followers keep follow_off
  behind Raider.leader); plus today's events: reinforcement camp at a far POI and a squad that walks in
  from the edge later, two hound packs whose home drifts across the map, a friendly warden squad (team 0,
  body_guard sprite) entering from a road end, a supply drop (plane sfx + 3D plane shadow, parachute crate
  model, red smoke, "airdrop" LootBox with a manifest, 5 nearest raiders re-home there), a weather turn
  (raid.set_rain() fades rain/fog in or out). HUD.notify() shows the radio lines.
- Factions: Actor.team 0 = player + wardens, 1 = raiders, 2 = hounds; Actor.hostile_to(). Raiders spot the
  player through the stealth meter and other factions on sight (roaming hound packs only when close);
  hounds hunt the nearest human (raiders only within 110 px). AI bullets pass through their own side;
  the player's bullets still hit wardens (killing one: wardens rep -5). raid.spawn_ai() spawns any AI.
- Raid map is 180x124 cells, up to 9 POIs (new: 农场 farm with barn/hay/tractor, 中继站 relay with a
  lattice mast landmark + tech crates), 3 extracts, extra forest track; MapData.roads keeps the polylines.
- Distant gunfire: shots > 700 px from the player also play "shot_far" on a long-range pool (Sfx.play_far).
- Radiation hotspots: MapGen._rad_zones() -> MapData.rad_zones {pos, r, power, seen} (2-3 per raid, off-road
  clearings). Raid._survival() adds dose (power * falloff) to Game.rad, plays "geiger" clicks (also within
  60 px outside), toasts once and reveals the zone on the big map. Game.rad_hp_cap(): rad > 50 lowers the
  effective max hp (down to 50% at 200); the HUD hp bar shows the lost part in olive. Visuals: ground3d
  shader tints the clearing (rad_zones uniform), dead trees (View3D._deadtree), rusty barrels, radiation
  signs, a lead-sealed "radstash" box (View3D._lead_box, green light) with rad_sample/antirad loot,
  rising glow motes (Raid._rad_motes) and edge grain in post3d (rad_fx). Cures: antirad -60, vodka -15,
  -5/day, medbay Lv3 -20/day, scientist treatment (2500 + 25/rad).
- Weapon condition: weapon items keep data.cond (0-100, missing = 100). Player._wear_weapon() takes
  Items.wear_of(id) per shot from Game.gear.w<slot>; Items.jam_chance(cond) (0 above 75%, up to 8%/shot)
  sets WeaponState.jammed (trigger only clicks); R starts a 0.8 s clear (WeaponState.clearing reuses the
  reload timer). Loot weapons roll 45-95%, corpse weapons 30-80%. Sell price x(0.3 + 0.7*cond). Workbench
  "维修武器" (hud._repair_dialog -> Base.repair): cap 80/95/100% by bench level, cost by weapon price.
  HUD weapon panel shows cond % and 卡壳/排障; inventory tooltip shows 状态.
- Signal flare (item signal_flare, type "flare", right-click in a raid, once per raid): WorldEvents.use_flare()
  -> red smoke + flickering 3D flare light (View3D.flare_model), noise every 9 s and the 4 nearest raider
  leaders re-home to it; after FLARE_WAIT (50 s) a warden truck (View3D.truck_model, "truck" sfx) parks at
  the nearest road point and a temporary extract "守林人卡车" is appended to raid.extracts for TRUCK_STAY
  (100 s). Sold by the trader, found in airdrops and on deserters.
- Institute deserters (kind "deserter", team 3 = hostile to everyone): WorldEvents._deserters() puts a
  2-3 man squad (gas masks, heavy vests, modded kr7/vsk/toz12) walking a loop around most radiation zones.
  Loot table "deserter" (antirad, rad samples, filters, flares), 90 XP, scientist kill quest 逃兵.
- Grenades (scripts/combat/grenades.gd, Raid.grenades): G throws an F-1 grenade (item "grenade", type
  "throwable") at the aim point; flight is 2D + height z with gravity, wall/tree bounces (LAYER_SOLID) and
  ground bounces; fuse 2.6 s; explode() = light flash, fireball quads, sparks, clods, dust ring, delayed
  rolling smoke, scorch px decals, "explosion"/"explosion_far" sfx, damage to every actor within 80 px with
  a clear line (125 * falloff, pen 3, killer = thrower so XP/quests work), camera trauma, noise.
  Raiders carry grenades (elite 1, deserter 2, warden 1, others 20%) and throw at last_known after losing
  sight for > 1 s at 85-220 px (Raider._maybe_grenade, 10 s cooldown). HUD: blinking "!" over enemy
  grenades near the player, "G×n" in the weapon panel. View3D._sync_grenades() draws them.
- End screen: Raid._cause_of(killer) -> Game.last_result.cause; kills grouped by type; raid XP
  (Raid.xp_raid from Game.xp_gained).
- Ambience: at dusk/night WorldEvents plays a far-off hound howl (Sfx.play_far "howl") every 35-80 s.
- Melee (Player.melee, V): 0.55 s cooldown, picks the closest enemy within ~34 px in a 72 deg arc.
  A Raider that is IDLE/PATROL/INVESTIGATE, not targeting the player and facing away (aim_dir) dies
  silently (takedown, +25 XP "暗杀", no noise); anything else takes 34 dmg + a 140 px/s shove and the
  swing makes a small noise. Sfx "swoosh"/"stab".
- Nightfall (Raid._update_nightfall): dusk raids blend to the night preset between raid_time 480 and
  1200 s (cone/near sight for both sides, lamp energies, a head lamp fading in, canvas modulate, post
  fog, View3D.set_night for sun angle/colour/energy + ambient). At k 0.55 Game.raid_tod becomes "night"
  (HUD text, howls) with a radio line. The HUD zone header freezes when the raid ends (the day/weather
  roll over at that moment).
- Flashlights: Raider.torch (65%, elite 90%, deserter 85%, warden 100%) turns on when
  Raid.night_level() > 0.45 (night raids, or a dusk raid after nightfall). View3D._sync_torch adds a
  shadowed SpotLight3D + glowing lens per lit raider (lens only while the raider is visible; the beam
  shows through the fog of war). A dead raider's light lies on the ground and keeps shining. Within
  +-0.45 rad of the beam a raider sees the player out to 330 px even at night. The player gets a
  visual-only beam along the aim (View3D._sync_player_torch).
- Thunderstorms: in rain WorldEvents.lightning(dist01) every 26-64 s -> View3D.lightning(power)
  (two-stroke flash tween on lightning_k: sun + ambient energy spike, fog of war lifted by 80%, bluish
  post flash), then "thunder"/"thunder_close" after a distance delay.
- Crows (scripts/world/crows.gd, Raid.crows): up to 8 flocks of 4-8 birds in tree-free spots away from
  the spawn. They hop/peck; walking within 64 px (sprinting 120 px), any actor within 56 px, or a noise
  (Raid.make_noise -> Crows.on_noise, 0.8 x radius) makes the flock take off (wings + caws) and itself
  calls make_noise(260) so raiders nearby investigate. Scared flocks resettle at another spot out of
  sight after 45-80 s. Drawn in View3D._draw_crows (fx mesh: body/head/beak quads, flapping wing
  segments, ground shadow).
- Snipers (kind "raider_sniper", MR-3): one at the relay mast foot, 60% of checkpoints. Sight 430 px in a
  +-0.35 rad cone (any direction once in combat); in combat he never moves: Raider._sniper_fire charges
  `glint` 0->1 over 1.6 s while on target, fires one shot, re-aims after 1 s. Losing sight he holds for
  8 s, then back to IDLE overwatch. View3D draws the glint as an HDR star on the rifle (shows through
  fog / dark); HUD._draw_sniper_warnings puts a blinking star at the screen edge when he is off-screen.
- One-time tips (Raid.hint(key, text), Game.hints saved): grenade carried, night flashlights, signal
  flare carried, crows scared by the player. Contextual "[V] 暗杀" prompt over a raider the knife would
  take down silently (Player.melee_target / can_takedown).
- Freight yard POI "货运站" (MapGen._poi_railyard, 28x17 cells, one of the 6 big POI kinds; big maps
  now pick 4 of 6): two tracks ("rails" props), boxcars ("boxcar", 6-7 cells, solid; their colliders sit
  on a SOLID|BULLET|VISION body so they block sight too), open boxcars have a "freight" crate by the
  door, a wooden station hut, crates, a water tower ("watertower") with a sniper at its foot.
  3D: View3D._rails / _boxcar / _watertower (merged meshes). Snipers use body_raider_sniper (hooded,
  olive; tools/gen_sprites.py PALS).
- Morning mist: View3D.mist drives a light height fog on morning raids; it lifts between raid_time 240 and 720 s. On a clear
  morning it is thin (0.22): more lays a grey film over the shade under the trees, and the forest floor looks like asphalt.
- Fog weather (Game.raid_fog, 35% of dry mornings, 10% otherwise; HUD text "雾"): cone/near sight x0.62/
  x0.9 for both sides (also through nightfall), post3d `fog_white` turns the unseen world pale grey
  (fog_amount >= 0.85) and adds distance haze inside the cone.
- Bullet impacts by material (Bullets._impact): the collision shape's "mat" meta (Raid._rect_collider
  mat arg; trees, crates, logpiles, hay "wood"; cars / barrels / boxcars / mast / tower / pumps "metal";
  sandbags "sand"), else the wall material under the hit (concrete, brick, wood, metal).
  Wood: pale chips + "hit_wood"; concrete / brick / sand: chips + dust puff (+1 spark) + "hit_concrete";
  metal: sparks + "ricochet". Fx.chips / Fx.puff.
- Indoor echo: Sfx routes world sounds through a "World" bus with an AudioEffectReverb; Raid.is_indoors
  (walls within 6 cells in 3 of 4 directions, checked every 0.2 s) eases Sfx.set_indoors(k): wet 0.3,
  forest ambience -5 dB.
- Hit markers: Actor.take_hit calls Player.hit_confirm(kill, armored) when the player's bullet / knife /
  grenade lands; HUD draws a diagonal cross by the crosshair (white, blue-grey on armour, bigger red on
  a kill) with "hitmark" / "killmark" ticks.
- Low health (< 35% of max): View3D plays a heartbeat (faster when lower) and post3d `hurt` washes the
  colour out with a dark red edge pulsing with each beat.
- Ambient motes (View3D._update_motes / _draw_fx): fireflies from dusk on (26, glow pass, blinking -
  they show through the dark), pollen / dust drifting on the breeze on dry mornings (36, fx pass);
  none in rain, fog, the camp or indoors; they respawn on a ring 220-285 px around the player.
- Bushes: Raid.bush_grid (cell -> pos) / bush_near(); Actor._on_step within 11 px of a bush plays
  "rustle" + Fx.leaves; the player's rustle is a 75 px noise (x skill noise mul) unless walking (Ctrl).
- Death moment: Raid.on_player_died -> Game.hitstop(0.9, 0.3) (skipped under AutoTest), Sfx.on_death
  (World bus low-pass 9000 -> 520 Hz, ambience -10 dB, one last heartbeat), View3D hurt -> 1;
  Raid._exit_tree -> Sfx.reset_world_fx().
- Sound occlusion: Sfx.play raycasts (Raid.line_of_sight, VISION layer: walls, boxcars) from the player
  to the sound; blocked sounds go to an "Occluded" bus (low-pass 1100 Hz, -4 dB) that sends to "World".
  Raid sets Sfx.occluder = self in _ready and clears it in _exit_tree.
- Morning birds (Events): on dry mornings every 12-30 s a woodpecker ("bird_peck") or a songbird
  ("bird_song" x3) somewhere 220-420 px from the player.
- Suppression: a player bullet passing within 26 px of a raider (and not hitting) calls Raider.suppress:
  supp +0.3 (decays 0.35/s) multiplies his spread by (1 + supp), takes 0.5 off a sniper's glint, puts an
  unaware raider into combat with a rough idea of the shooter's position, and at supp > 0.6 may send him
  to cover with a "suppressed" bark.
- Close blasts (< 130 px) call Sfx.deafen(k): World low-pass drops to 2600..420 Hz and eases back
  over ~2-4 s while a "tinnitus" whine fades. Close thunder adds camera trauma 0.3.
- Wind gusts (Events, every 45-95 s, 25-50 s in rain): "wind_gust" roar + View3D.gust() - 60 needles /
  leaves blown in from the west, fluttering down (View3D.blown, drawn in the fx pass).
- Hound counter: V on a hound in WINDUP / LUNGE (Player.can_counter) stabs it mid-leap - 80 dmg (a
  hound has 55 hp), cancels the bite, knocks it back, +10 XP "反击"; HUD shows "[V] 反击" over it.
- HUD weapon panel: fitted attachments as small tags above it (last word of the mod name, 2 chars;
  magazines read "扩容").
- Wet footsteps: in rain, grass / dirt steps play "step_wet" (x4, squelch) with a dark mud fleck.
- Master volume: pause menu "音量" steps mute / 25 / 50 / 75 / 100 % (Sfx.cycle_volume, Master bus),
  kept in user://settings.cfg (not the save game; never written under AutoTest).
- Flashlight toggle (F, after dark): Player.torch / torch_lit(); lit = Raid.player_cone() x1.3 (view
  cone + fog of war) but raiders' sight radius vs the player x1.4; off = stealthier, shorter sight, no
  beam. One-time hint "flashlight" after the raiders' torch hint. Title shows the controls on 2 lines.
- Sfx._exit_tree removes the runtime "World" / "Occluded" buses (avoids leaked-resource reports at quit).
- Raid clock: Events radio calls at 5:00 and 1:00 left ("radio" blip + notify); the HUD timer turns
  amber under 5 minutes and blinks red in the last minute.
- Flies: corpses dead > 20 s (Actor.died_ms) within 260 px get 4 tiny circling flies (View3D fx pass);
  within 70 px a "flies" buzz plays every 2.4 s (Events).
- Cigarette embers: 40% of raiders / wardens (not deserters - gas masks - or snipers) are smokers;
  after dark (night_level > 0.4) a relaxed one (IDLE / PATROL) within 420 px shows an orange ember in
  the glow pass that flares for ~1.6 s every 7 s - a tell that shows through the dark like a beam.
- Breath: on dry mornings and at night, actors within 300 px puff a faint breath every 2.2-3.2 s
  (faster when moving fast) - Actor._breathe.
- Special extracts: MapGen adds one extra exit per raid (own rng, so the rest of the seed's layout is
  unchanged): 护林员哨卡 (pay 2500 from the account, amber) or 铁路隧道 (needs 隧道钥匙 / key_tunnel, blue;
  the key stays in the lock). Raid.extract_ok / extract_tag / _pay_extract; the HUD points at the nearest
  extract you can use, the map / minimap / flare smoke are coloured by kind, the progress panel shows
  what is missing. key_tunnel: cabinets, elites, freight crates. One-time tip "special_extract".
- Stealth readout (HUD._draw_detect): a raider whose detection meter (Raider.spot) is filling shows a
  ring + "?" over his head; one you cannot see shows an amber arc around you in his direction; when he
  spots you (Raider.alert_ms, set in _enter_combat) a red "!" for 1.1 s; a hound pack that starts
  running at you gets the "!" too (Hound.alert_ms, no "?" - hounds have no slow detection). Being spotted plays a short
  "stinger" (low hit + minor-second swell) - Raid.spotted_stinger: first contact only (no other raider
  already fighting / hound already chasing the player), at most once every 30 s; a hound pack starting
  to chase the player plays it too (Hound._aggro).
- Rare finds: Items.is_rare (valuables / keys >= 5600, attachments >= 7500, the big backpack - not
  weapons / armour, every corpse has those). Revealing one while searching chimes ("find_rare", two soft
  bell notes) and flashes a gold border (InvUI.rare_flash); rare items always carry a gold corner.
- Reload bark: a raider who runs dry in a fight shouts it 60% of the time ("换弹！" ...) - a cue to push.
- Barrel smoke: Actor.heat (+1 per shot, -1.5/s); above 4, 0.25 s after the last shot, wisps rise from
  the muzzle (near the player only). Casings tink on concrete / asphalt / wood (quieter on dirt, silent
  on grass), throttled to one per 0.06 s within 170 px (Fx._casing_tink, sfx casing x3).
- Fullscreen: F11 or the pause menu ("全屏：开/关（F11）"), saved as video/fullscreen in
  user://settings.cfg and applied at start (Game._load_video); tests never touch the window mode.
- Rain boot prints: in rain, every step of a raider / warden / the player on grass or dirt (not the
  walkable rim of a pond) leaves a print (Raid.add_footprint: [pos, angle, born_ms, paw], left / right
  offset, within 500 px of the player, max 500, gone after 60 s). Hounds leave small round paw prints,
  but only one per 40 px each (Actor.last_print) - they take ~7 steps a second and a pack would flood
  the list. View3D._draw_prints puts them in their own opaque ImmediateMesh (prints3d.gdshader: water
  standing in the print, a touch paler than the mud, dithered dissolve over the last 20 s), lit and
  fogged like the ground so they darken at night by themselves. Not in the fx pass: fx is drawn over the
  post pass, and rain fog swallows dark fx completely (dark dabs never showed; only bright ones did).
  Raid.rain_on() is false in the camp (no rain is shown there), so no wet steps or prints there.
- Hit direction: Player.take_hit records {src, t, k} in hit_marks (shooter position, or back along the
  bullet); HUD._draw_hit_marks draws fading red arcs on a ring around the player toward each source.
- Hound eyes: after dark (night_level > 0.4) View3D draws two red glow dots on hounds within 280 px
  that are visible or looking at the player - so eyes show in the dark before the hound does.
- 铁路运单 (waybill, valuable): 60% of open-boxcar freight crates carry one (+ the freight table);
  trader quest w_waybills wants 3.
- View3D._merge(root): models made of many thin boxes (dead trees, the relay mast lattice, sign posts)
  merge children that share a material into one mesh via SurfaceTool.append_from.
- Raid intro card: HUD._draw_intro_card() fades in from black and shows region/day/weather/threat for the
  first 4.5 s (HUD.intro_card is off under autotest except the intro scenario).
- Regions (scripts/core/regions.gd): LIST = name, texts, minutes; Game.raid_region; generate() picks MapGen (forest) or
  TownGen (town, unlocked by Game.flags.town). Everything region-specific asks map.region.
- Town (scripts/world/town_gen.gd, extends MapGen): 172x128 cells, 2 east-west x 3 north-south streets = 8 lots with fixed
  content in random order (square + town hall, school, clinic + shops, police, flats, garage, houses, park, substation) and
  the walled institute behind the north street. _put() places Models3D furniture and refuses anything that would cut a room
  in two (_cuts) or leave a searchable piece without a free side. MapData got inside (0 out, 1 under a roof, 2 laboratory),
  windows, doors, fences, marks, signs, places (name -> spot the story needs).
- Town view: Models3D.mesh(name) = 81 models (Yard3D.build, then Street3D.build, then its own furniture; the alpha of a vertex colour
  = kind of surface: glow, glow with town power, blinking, wire mesh), Street3D.sign_() / number() write strokes of Chinese
  characters and digits on things; town3d.gd = multimeshes, fences, window frames, sliding doors, signs, power
  lines, lamps that come on with the mains. While the player is indoors the walls between his room and the camera go down
  (Walls3D.follow, View3D.cut_height; mouse aim respects it). Snow: uniform `snow`; everybody leaves prints in the snow (darker, 1.4x bigger than the wet ones).
- Devices (scripts/world/ops.gd, raid.ops): doors with keys (gate: lab_card, kept; server and vault: lab_card, swallowed,
  need power), three breakers in one raid -> Game.flags.power (stays on), hidden_spot() for reinforcements, captain_calls().
- Foes (scripts/core/foes.gd): the one table of enemy kinds: name, team, XP, loot table, sure drops.
- Mutants (scripts/entities/mutant.gd, extends Hound): bad eyes, ears x1.2-1.45 (Raid.make_noise -> hear). mutant: claws, comes
  in groups from several sides; screamer: keeps away, its scream calls everything within 620 px; brute: slam + charge, a
  wall ends the charge and dazes it. After the ending 60% fewer mutants are on the map.
- Garrison (kinds tower_guard / tower_officer / tower_sniper, team 3) and captains boss_badger / boss_crow are Raiders with
  a title (HUD boss bar): at 2/3 and 1/3 health smoke, fall back, RaidOps.captain_calls().
- Story: Quests.MAIN (10 steps) -> Story (which step, HUD line, what the forest map must contain) -> RaidStory
  (scripts/world/raid_story.gd, raid.story): prepare() puts things on the map before it is built, start() adds captains,
  devices and gold markers, use_device() / _hold() / _run() = "stay near while it works" with waves, finish() = the end.
  Flags: town, power, ending ("truth" / "silence"), ending_seen. ending.gd shows the closing pages after the last raid.
- Side work: Quests.LIST, types kill / fetch / do / visit / flag / haul / night. "do" with `spots` = places of a raid
  (RaidStory._side_spots: blue markers, only as many as are still missing, place names kept in the quest's `spots`).
  Contracts (scripts/core/contracts.gd): 3 a day (5 with radio 3), same fields, giver "guard", `c_N` ids.
- Quest screen: scripts/ui/quest_ui.gd, opened by the givers and with J (journal, nothing can be accepted there).
- Title screen: Main builds a hub Raid with title_mode (no player/HUD, camera circles the campfire) behind
  the title menu (title.gd backdrop = true). The gate guard (哨兵老周) tells today's threat level.

## Log
- 2026-12-12: art references generated (4 styles), user picked A.
- 2026-12-12: raid core done (map gen, walls, fog, AI, fx, sfx, HUD). Fixed vsync 2fps in background window.
- 2026-12-12: inventory UI, camp hub w/ trader/scientist/stash/rest/deploy, quests, save/load,
  full loop test passes. AI tuned (less rushing, enemy dmg x0.6, aim settle).

- 2026-12-12: FIXED bullets re-raycasting after hit (double/triple damage + fx spam). Particle cap 700,
  puffs drawn as pixel blobs (fps 60 -> 300 in combat). Hound attack token (1 biter at a time).
  Pause menu (Esc), title screen (continue/new/quit), campfire loop audio. run_all.ps1 regression.

- 2026-12-14: new POIs 锯木厂 (locked safe needs 锯木厂钥匙), 加油站, 检查站 (on road), road car wrecks
  (lootable). Elite raider (黑衣头目: armor, 130hp, better aim). 2 new quests. Weapon sell x0.35.
  Time of day per raid (清晨/黄昏/夜晚) + rain (overlay, rain loop, noise x0.7, shorter sight);
  night gives player a small light; enemy sight follows player cone. Seeded shuffle in map gen
  (maps are now deterministic per seed). Economy report test: ~120k container value per map.

- 2026-12-14: user: target is ZS2 not ZS1 -> chose iso 3D + pixel rendering, systems: skill tree +
  weapon mods, base building, bigger seamless map + dynamic world (no co-op). Prototype approved
  (art_refs/iso3d_*.png), then rebuilt the presentation as View3D. All 10 regression tests pass;
  200-250 fps steady in raid.

- 2026-12-14: M9 done: 14 attachments (optics, suppressors, brake, choke, grips, mags, stock) drawn on the
  gun, ModUI with stat compare, drag-to-install; 16-node skill tree with XP/levels, all effects wired
  (weapon handling, hp/stamina/carry, med speed, bleed, hunger, search speed, noise, sight, prices, loot).
  Suite (11 tests incl. new "mods") passes.

- 2026-12-14: M10 done: 8 camp facilities (workbench, generator, radio, medbay, water collector,
  smokehouse, tent, storage) with 2-3 levels each, procedural 3D models per level, 19 workbench recipes,
  daily production + camp report, generator hum/lamps, new materials (cloth, gunpowder, tools).
- 2026-12-14: M11 done: map 1.6x bigger (180x124), farm + relay station POIs, patrols on roads, factions
  fight each other (wardens vs raiders vs hounds), daily world events with radio intel and map markers,
  supply drops, mid-raid weather turns, distant gunfire. 4 new quests (tools, gunpowder, airdrop manifest,
  relay module). Suite: 13 scenarios incl. hub_base and events.
- 2026-12-14: radiation hotspots (dead clearings, geiger, hp cap, lead stash, soil-sample quest), title
  menu over the live 3D camp, gate guard rumours, vodka drinkable (-15 rad).
- 2026-12-14: weapon condition + jamming + workbench repair, raid intro title card. Suite: 16 scenarios.
- 2026-12-14: signal flare truck extraction, institute deserters (4th faction) at radiation zones.
  Fix: radiation hp cap only clamps when rad actually lowers it (tests' 99999 hp god mode works again).
  Suite: 18 scenarios.
- 2026-12-14: grenades (player + AI), end screen with death cause / kill breakdown / XP, night howls.
  Suite: 21 scenarios.
- 2026-12-14: knife (V, silent takedowns from behind), dusk raids turn into night, mesh merging for
  lattice/dead-tree models. Suite: 22 scenarios.
- 2026-12-14: night flashlights (raiders + player), thunderstorm lightning, crow flocks.
  raid_basic draw calls 554 -> 143 after the mesh merge. Suite: 24 scenarios.
- 2026-12-14: snipers with scope glint + off-screen warning, one-time tips, takedown prompt.
  Crows scared by a louder noise or by raiders don't alert anyone (only the player's approach does).
  Suite: 25 scenarios.
- 2026-12-14: freight yard POI, morning ground mist. Suite: 26 scenarios.
- 2026-12-14: hit-direction arcs, hound eyes at night, waybill quest, sniper one-time tip, fog weather.
- 2026-12-14: bullet impacts by material, indoor echo, hit / kill markers, low-health heartbeat.
  Player guide in Chinese: docs/玩法说明.md. Suite: 27 scenarios.
- 2026-12-14: fireflies / morning pollen, rustling bushes (noise), slow-motion muffled death moment.
- 2026-12-14: sound occlusion behind walls, morning birds, suppressive fire, ringing ears after close
  blasts, close-thunder shake, wind gusts blowing needles across.
- 2026-12-14: knife counter on leaping hounds, attachment tags on the HUD weapon panel, wet footsteps
  in rain, master volume in the pause menu, flashlight toggle (F) as a stealth trade-off,
  raid-clock radio calls, flies on old corpses, cigarette embers after dark, cold breath.
  Special extracts (paid ranger post / keyed railway tunnel). Stealth readout ("?" / "!" / arcs) and a
  spotted stinger; barrel smoke after long bursts; casing tinks on hard floors; fullscreen toggle (F11);
  reload barks; a chime + gold border for rare finds while searching; boot and paw prints in the rain
  that fade after a minute (fresh ones show where someone - or a pack - just went).
  Fixed: the trader's quest list ran into the option buttons (locked quests now collapse into one
  "还有 N 个委托要声望 X 以上" line); the title's controls line ran off screen (now 2 lines).
  Fixed: blood per hit was 6 + dmg/6 uncapped, so a 9999 takedown spawned ~1670 particles (saturating
  the 700 cap and splattering hundreds of decal pixels) - now capped at 26.
  Fixed (found by the user playing): Tab / I / Esc / E / K did nothing on the inventory, skills, workbench
  and mod screens. Each screen grabbed focus and its _gui_input accepted every event, keys included (and Tab
  is also Godot's own "focus next" key), so _unhandled_key_input never saw them; the tests only ever called
  close(). Screen keys are now read in _input (before the GUI), _gui_input only accepts mouse events (F11
  now works with a screen open too), and the inventory / hub_base tests press real keys
  (Input.parse_input_event): inventory Tab/I/Esc/E, skills Tab/K/Esc, mods Esc, pause Esc, workbench Esc.
  Test tip: grep run_test.ps1's output for errors (since the WMI launch everything is in the one .log).
  Fixed (found by the user): test windows took the keyboard focus from whatever the user was working in
  (Godot was a descendant of the foreground app). Now started through WMI (see "How to run tests").
  启动游戏.bat in the project root starts the game without the editor (GBK-encoded - cmd reads .bat
  files in the console code page; GREYPINE_GODOT overrides the Godot path; extra args are passed on).
  Fixed (found by the user playing): sprites cut by the 3D world. A character standing in front of a wall
  lost his head and chest into it, everyone's boots / legs vanished into the ground (the warden showed only
  from the waist up), and the see-through patch sat ~20 px left of the player (its centre used lp3, which
  adds a baked height to y) on whatever wall was there, with 20% dots left in it. Now billboards take
  upright-board depth (see View3D notes), the hole is centred on the figure and fully clear, and walls
  open only when one really hides the player.
  Added (asked by the user): silhouettes of characters hidden by walls / buildings / big props (see
  View3D notes); on the way, a gun aimed at the camera no longer vanishes below the boots.
  Added (asked by the user): a demo video, demo/greypine_demo.mp4 (34 s, 1080p60: title, camp walk past the
  wall hole and silhouettes, dusk raid firefight with red silhouettes of raiders behind walls, searching a
  body), made by tools/record_demo.py (see "How to run tests").
  Fixed: the recording still took the focus once although Godot was started through WMI. Windows lets any
  process take the foreground after the user has not touched keyboard or mouse for ForegroundLockTimeout
  (200 s here) - and Godot asks for it when its window opens. run_test.ps1 now remembers the user's last
  foreground window and hands the foreground straight back; "FOCUS TAKEN" says when and whether it worked.
  Fixed for good (2026-12-16): that still flashed the focus for a moment on every run while the user was idle. Tests
  now run from a copy of the project with window/size/no_focus=true (see "How to run tests"): 0 grabs in a full
  suite run, including 9 scenarios with the user idle for more than 200 s (before, each of those grabbed it).

- 2026-12-16: content pack 白塔 (asked by the user: "先加内容"). Second region, story with two endings, 12 guns, 22 attachments,
  6 new enemy kinds + 2 captains, 52 quests + contracts, quest screen, late camp levels, 43 new sounds. See the notes above.
  Actor pictures of everybody but the player are redrawn every other frame when more than 8 are on screen (a whole town
  hunting the player: 39 -> 54 fps). TOZ-12 is now called TK-12 (the old name is a real gun; the id stays toz12).

- 2026-12-16: **real 3D** (the user: "不是说好3d的吗，怎么又是2d的了 ... 参考的是2代3d风格啊"). The first view layer stood pixel
  billboards in a 3D world at 640x360. Everything was made new as models in one day: people and beasts with skinned bodies and
  movement of their own, 12 guns with attachments, trees, bushes, grass, props, walls, camp, town, effects, light, interface
  (Kit) and 113 item pictures. Gameplay, maps, story and save files did not change. WASD now follows the screen.
  Notes: "3D view (real 3D ...)" above. Style reference: the screenshots on the Steam page of ZERO Sievert 2 (looked at only).
- 2026-12-16, after the first full test of the 3D version: rain was far too dark (mean brightness 34, people hardly visible) ->
  52 at dusk, and people carry a little light of their own (Rig3D.FILL); morning shade under trees no longer grey; fuller
  explosions; names on the big map keep clear of each other; the rescue truck shows through trees.
  Finale: the two wardens who come for the player got stuck in a fight with the gate guards. The garrison between gate and
  player that he does not see is dead when the truck arrives (RaidStory._take_gate), and the two go on when they have lost
  sight of somebody.
  **Start crash**: one test run of many died 6 s after its start (0xc0000374, heap corruption). The dump shows Godot's own
  shader compiler (glslang) in a worker thread; that code runs only for shaders that are not cached yet, i.e. at the first
  start or after shader changes. No game code is on the stack. tools/cold_start.ps1: 16 starts with an empty cache, 0 crashes. So it
  is rare and not cured; if it comes back: `-Set "threading/worker_pool/max_threads=4"`, and the shader baker for exports.
- 2026-12-16, evening: frame rate doubled to tripled (see "Frame rate"; the biggest finds: the hidden 2D figures still worked every
  frame, 2000 props were filtered every frame where no camp fire burns, searches for unreachable places, shapes drawn with
  draw_arc / draw_circle, lamps that redrew their shadows for swaying leaves). Sounds are read in the background at the start.
  Also: the flare truck parks in the open and is solid; prompts and shouts keep off the player and off the HUD plates, plates
  turn see-through over enemies; smoother sun shadows (posts in the snow had speckled ones).
  Finale: far-off people without a patrol route pass their time at a sixth - that had slowed down the two wardens on their way in,
  and guards from farther off killed them. Now `errand`, 320 health, and the garrison within 700 px of their way is dead (7 of 7
  runs of story_b pass, before 5 of 9).
- 2026-12-16, late evening: picture quality 高 / 中 / 低 (title and pause menu, Game.QUALITY, see "Frame rate"); the demo video was
  recorded again with the 3D look; the "!" over a man's head keeps off what his neighbour shouts.
- 2026-12-16, night: looking at the video at full size showed long walls bent into ramps and twisted window frames whenever the
  player was in a house (single vertices were lowered, and merged walls are long). Now whole pieces of wall go down room by room,
  see "Indoors the walls ..." above and scenario `walls`. Bullet holes were three times too small to be seen. run_all now also
  fails on shader errors (the headless compile check cannot see them). Crows got real wings.
- 2026-12-17: **the town's models made again**. They still let the builder guess the material from the colour: cars, containers and
  sandbags had wood grain, sofas and beds flaked rust. street3d.gd (37 models outdoors) and models3d.gd (furniture) now say what
  everything is made of, with rounder shapes and more to look at: cars with doors, lights and luggage, a bus with a number, a statue, a
  kiosk 日用品, stocked shelves, laid tables, made beds. Round things (drums, lamp posts, pots) no longer lose their paint all over,
  glass is smooth, floors end under the walls instead of sticking out. Frame rate as before.
- 2026-12-17: fog weather: the wisps were read at the point the look ends at, so every wall showed them as long vertical streaks.
  They now hang at 0.4 and 2.2 m, between the camera and whatever is behind (veil.gdshader, `over`), and tree tops close to the camera
  are no longer whiter than the ground they hide (`mist_lean`). "卡壳 / 换弹" stands in the place of the weapon's name instead of on its
  picture. A gun with attachments shows them on the HUD from the start of a raid (its picture is made in the game and came too late
  for a plate that is only drawn when something changes: `Icons.made`). New scenario `quality`; run_all: 38 of 38 ok.
- 2026-12-17: **side by side with the original** (asked by the user): art_refs/compare_zs2.png, five scenes and people at the same
  scale; left the official Steam pictures, right scenario `versus`. Measured on 1920x1080 (brightness 0-255 | saturation | fine
  detail = what a 3 px blur removes, in % of the brightness):

  | Scene | original | ours |
  |---|---|---|
  | fight in the open | 57, 0.30, 10.2 | 67, 0.55, 15.5 |
  | camp | 58, 0.36, 8.3 | 74, 0.41, 15.5 |
  | night | 12, 0.21, 13.8 | 44, 0.46, 13.4 |
  | indoors | 40, 0.31, 6.5 | 80, 0.37, 10.2 |
  | snow | 96, 0.33, 5.3 | 120, 0.19, 7.8 |

  So ours is brighter (most of all at night and indoors), more colourful in the woods and busier on the ground. By eye: their people have
  thick black outlines and inked folds and shadows, ours thin lines and soft shading; their firs are several times bigger, with
  visible branches; their houses have roofs; props lie everywhere. Same size of people on the screen (about a tenth of its height).
  Order by effect on the look: ink on people, dark nights with strong torches, calmer grass and snow, roofs that fade, bigger
  firs, more clutter. art_refs has a .gdignore now: nothing in it can get into the game.

2026-12-17 (evening), 0.2.0: the visual rework the user asked for (list in the user's words: darker film light, mist, aged things, own hero,
real needles, calm ground, thick snow with prints, shops after real ones, adverts, messy sparking wires). What was added, by file:
- light and mist: `daylight3d`, `lamps3d`, `lamp_plan`, `post`/`veil`/`fogbank` shaders. The edge of sight is a half shade of 11 rays.
- ground and snow: `land3d` (maps made by `land.glsl`), `snow3d` (prints, `prints.glsl`), `bend3d` (grass, `bend.glsl`), compute helper `gpu`;
  textures from `tools/gen_ground.py`. Without a compute device (headless) everything falls back to flat ground.
- trees: `flora3d` + `flora_cells` + `tools/gen_foliage.py` (the atlas and the cells belong together). Crowns thin out round the player and
  towards the bottom of the screen (`front`, `keep` in `leaf.gdshader`).
- ageing: `mb.age`, `prop.gdshader` `old`, `wear3d`, `palisade3d`, `junk3d`, states of models `Models3D.variant("name#k")`.
- hero: `hero3d` + `hero.gdshader`, made by `tools/gen_hero.py`. Others get more rim light (`Mats.NPC_RIM`).
- houses: `houses3d`, `facade3d`, `roof3d`, `paper3d`, `glyphs3d` (own letters, no system font), `dress3d`, `wires3d` (poles, sparks).
- An independent art director (agent) accepted it in the second round.
- Import settings matter: ground_a/n and pine_bark_a/n are 2D array textures; copied without their `.import` the ground is a chequerboard.
- `tools/pack/common.ps1` imports twice: during the first scan of a fresh copy class names are not known yet.
- The package crashed once in `inventory` (0xC0000005 at address 0, not the driver crash of 0.1.x): the dump shows the script machine on a
  worker thread while it made an object; `Flora3D.warm` was the only place with scripts on threads. It builds on the main thread now.
- Frame rate (perf3d, 1920x1080, high, RTX 5070 Ti): forest dusk 212, town night 281, town morning 310. UHD 770 at low: forest 34, town 41
  at 1920x1080; 62 and 72 at 1280x720.
- Open: cloth of the hero's cape creeps about 1 mm per frame at 144+ fps when he stands still (not visible; not looked into further);
  "resources still in use at exit" in some tests; nobody has listened to the new snow and spark sounds.

2026-12-18, 0.2.1 (packaged): asked by the user after the five minute video.
- **Screen shake**: not at every shot any more. `Player._on_fired` counts the shots fired in one go and shakes at every n-th, n = 15 % of the
  magazine, at least 2 (KR-5: 5 times in 28 shots). Half as strong at most (3 px instead of 6), a smooth wobble instead of a new random
  spot every frame, gone sooner. The camera's push against the aim went with it. Pause menu: "镜头抖动" off / weak / normal
  (`Game.shake_i`, settings.cfg video/shake). Scenario `guns` counts it.
- **Sound** (`sfx.gd`): limiter on Master (-1 dB; the old video went over full scale), light compressor on "World", wind / rain / room hum on
  their own bus "Amb" that ducks under gunfire, the same sound twice within 12 ms is played once, ambience fades in, own shots outdoors
  roll back from the distance (`Sfx.tail`), a light rattle with the last fifth of a magazine.
- **Story video**: scenario `story_demo` plays the ten steps of the main line one per run, `python -I tools/record_story.py` records and joins
  them (demo/主线通关/: ten chapters and the whole).

2026-12-18, **0.3.0** (packed and tested; run_all 41 of 41 after a fix in the scenario `bosses`): the raids felt too short, and the maps could not be seen in the editor. The user set the order:
tasks, maps as scenes, maps 1.5x, the institute as a map of its own.
- **Tasks**: every main quest has three parts (`Quests.parts`: `pre` / `post` round its own goal; use, clear or reach something, some of them
  loud, with waves). Side quests belong to a chapter (`ch`) and twelve of them have a part before the old "fetch / kill". Scenario `quest_parts`.
- **Maps are scenes** (hard requirement of the user): `levels/<map>.scn` + `levels/<map>/` (grid, walls, frames) and `models/` (one file per
  model). `scripts/level/`: `Level` (root), `LevelHouse` (a whole house with its cells, moves in whole metres), `LevelItem` (one thing and the
  cells it blocks), `LevelGrid` (terrain, walls outside houses), `LevelLoad` (scene -> MapData, then loot / enemies / start at random),
  `LevelBake` (map makers -> scene, with an exact round-trip check), `ModelLib`. The editor's ground and daylight come from
  `levels/<map>/preview`, which is not packed. `tools/bake.ps1` writes all of it, keeps a backup in `build/levels_backup/` and **refuses to
  overwrite a map that was edited by hand** unless `-Force`. Scenarios: `level_move` (a house moved, copied, deleted and a thing moved in the
  scene arrive in the game), `level_look` (pictures of places: `--levels=town --at=113x55,...`). Checked in the real editor: all four open on
  a view of the whole map and read the same after the editor has saved them. Guide for the user: `docs/地图编辑说明.md`.
  Not movable yet: wires, grass, decals, fences outside houses, the ground itself; a house cannot be turned.
- **Bigger maps**: forest 180x124 -> 270x190 m, 9 -> 20 sites (new: 林场新村, 采石场, 军需库, 瞭望塔); town -> 264x190 m, 33 sites (new: 文化宫,
  汽水厂, 酒店, 消防队, 集贸市场, 镇口加油站, 仓库, 林区卫生所, 火车站, 货场, 研究所岗哨). The start is one of those far from the story target.
- **The institute** is a region of its own (180x140 m, 15 sites, chapters 8-10), unlocked by the gate card; old saves that already have the card
  get it too.

## How long is the game (model, 2026-12-16)
`playtime` plays the story, the side work and the camp 60 times on real generated maps with a simple model of a player.
Distances, loot, prices, rewards and gates are the game's numbers; walking / fighting / deciding speed and death rates are
assumptions (PROFILES), nobody has been timed. Hours are time in the game without reading and breaks; 10th - 90th percentile
in brackets. "Before" = the same model on the old content (`--old=1`).

| Player | Before: all 18 quests | Before: camp built | Now: ending | Now: all 52 quests | Now: camp built |
|---|---|---|---|---|---|
| speedrun (story only) | - | - | 0.6 h, 12 raids | - | - |
| expert, everything | 0.7 h | 0.8 h | 1.5 h (1.3-1.7) | 1.5 h (1.4-1.8) | 1.4 h (1.2-1.8) |
| average | 3.4 h (2.1-5.0) | 4.4 h (3.2-6.0) | 3.2 h (2.9-3.8), 18 raids | 5.9 h (4.6-7.0), 33 raids | 6.5 h (5.5-8.2) |
| careful beginner | 6.9 h (3.7-10.1) | 8.2 h (6.3-10.4) | 5.2 h (4.5-6.2), 24 raids | 10.0 h (7.9-12.2) | 11.5 h (9.2-14.9) |

**Since 2026-12-18** (three-part main quests, bigger maps, the institute; same model, old value in brackets): to the ending speedrun 0.9 h (0.6),
expert 2.2 h (1.5), average 4.2 h (3.2), careful beginner 6.6 h (5.2); all 52 quests average 6.9 h (5.9), careful 11.3 h (10.0).

## Frame rate (scenario `perffight`, 1920x1080, vsync off, RTX 5070 Ti + i7-12700K)
Measured on 2026-12-16 in alternating runs, two of each; "before" = the first complete 3D version of the same day.

| Scene | before | now |
|---|---|---|
| forest: quiet / fight / fight with own shooting | 64-83 / 50-63 / 56-67 fps | 181-205 / 150-155 / 160-163 fps |
| town: the same | 67-76 / 43-47 / 43-45 | 187-191 / 98-99 / 90-95 |
| town with 10 more men around the player | - | 213 / 116 / 108 |
| camp with everything built | - | 163 |

With the new town models (2026-12-17, one run): town 190 / 106 / 99, forest 207 / 137 / 147.
With the maps as scenes and 1.5x per side (2026-12-18, one run; quiet / fight / fight with own shooting): forest 210 / 198 / 192,
town 303 / 189 / 169, institute 273 / 134 / 145. The longest single frame in the fights was 16 ms.
With another program taking most of the processor all of these fell to a half or a third (town fight 32-51 fps).
Built-in graphics (Intel UHD 770, `-Extra "--gpu-index 1"`), quiet forest: high 6 fps (162 ms of graphics work a frame), middle 13 (72 ms),
**low 27** (32 ms); town at low 36 quiet, 34 in a fight. The old pixel look ran at 91-119 fps there.
Quality (title, pause menu; Game.QUALITY, settings.cfg, tests: `--quality=0..2`): resolution of the 3D picture 0.5 / 0.77 / 1 with FSR,
antialiasing, size and softness of shadows, at low no occlusion and no shadows from lamps, fewer and wider tufts of grass. First start:
low on built-in graphics, else high. What is left at low: trees, grass and ground ~16 ms, sun shadow ~8, the rest ~9.

How to measure: `run_test.ps1 -Scenario perffight -Extra "--resolution 1920x1080" -UserArgs "--start=none --short=1 --region=town"`
(`--hub=1` the camp, `--n=10` more men around the player, `--quiet=2` what makes the lamps redraw their shadows, `--parts=1` the cost
of lamps, sun, occlusion, scenery). Other programs on the computer change the result by a third from one minute to the next: compare versions
only in alternating runs, or look at the line "speed of the computer". `-Affinity 0xFFFF` keeps the game on the fast cores,
`-AsGame` starts it without the test helpers, `-Extra "-d --profiling"` prints Godot's own function profile.
Frame = F / (1 - P / 16.67), F = scripts + drawing, P = one physics step: when a frame takes longer than a step, two steps are due in the
next one. So a millisecond saved in physics counts double in a slow scene.

## Release readiness (checked 2026-12-16, asked by the user; content lines updated the same day)
Verdict: a feature-complete playable prototype. Not ready for a paid / Early Access release; a free test build for
friends needs only the short list below.
Checked on a real Windows release export (default preset, made from a temp copy): 0 export errors, exe 105 MB +
pck 5 MB, 27/27 scenarios pass on the exported build, a clean first start works.
Release build fps (vsync off, 5 s samples at the raid start and in fights of 3-16 enemies):
(old pixel look, before 2026-12-16) RTX 5070 Ti + i7-12700K 95-187 | UHD 770 91-119 | 4 E-cores only 75-84 | 4 E-cores + UHD 770 57-80 (1% low 42-65).
2026-12-17: first real package, 0.1.0: `tools/build_win.ps1` -> build/GREYPINE_0.1.0_win64.zip (100.7 MB, about a minute, no window),
`tools/test_pack.ps1` tries it out; everything about it in docs/打包说明.md. Build it again after changing the game.
Before giving it to anyone:
- [x] title: Esc / E / Tab / I no longer closes the menu (title.gd has its own `close()`), and the picture quality it shows is the
  real one (menu written anew on `Game.quality_changed`); scenario `title` (0.1.1, 2026-12-17)
- [x] title: "新的开始" asks first when there is a save; the old one stays as save_old.json (`Game.put_save_aside`)
- [x] saves are written to a temporary file and swapped in, the one before stays as save_backup.json; a save that cannot be read is
  put aside and the backup used, and the title says so (`Game.save_note`)
- [x] closing the window mid-raid counts as abandoning the raid (fixed 0.4.1: `Main._close_requested` drops carried gear and saves; the pause menu's quit already counted as death)
- [x] icon, version number, export preset (without scripts/tests, scripts/proto, art_refs, test_shots, demo, docs, tools)
- [x] licences: Godot's and the third-party notices ship as LICENSES.txt next to the game
- [ ] no code signature (Windows warns about an unknown publisher); tried on this one computer only
Before a store page:
- [ ] human playtests: feel, difficulty, economy, audio levels (M7) - the user's save has 0 finished raids
- [x] content: was one region, 5 guns, 14 attachments, 18 quests, 5 hostile kinds and no ending; now two regions, 12 guns,
  22 attachments, 52 quests + daily contracts, 11 hostile kinds + 2 captains, a story with two endings (about 6 h, see above)
- [ ] key rebinding, gamepad, separate music / sfx volumes, English
- [ ] ship an OFL font with Chinese characters: 微软雅黑 is read from C:/Windows/Fonts and may not be shipped; without it text
  falls back to another system font
- [x] measure the real 3D look on weak graphics cards and add quality settings (see "Frame rate": UHD 770 27 fps at low). Still to
  do: a common mid-range card, nobody has tried one
- [ ] export with Godot's shader baker, so that shaders are not compiled on the player's machine at the first start (see
  "Start crash" in the log of 2026-12-16)
- [x] TOZ-12 was a real gun's model name: renamed TK-12
- [ ] Steam asks to disclose AI-generated content players see or hear

## TODO next
- playtest feel with a human; listen to audio levels (geiger, distant shots, generator hum, heartbeat,
  hit ticks, birds, occluded / indoor mixes) - all procedural, none heard by a person yet
- more extract variety: done (paid / key); could add a timed one (a train passing) later
- perf of the 3D look: the graphics card has little to do (1.6-2 ms at 1920x1080 on an RTX 5070 Ti), scripts and physics on one
  processor core decide (see "Frame rate" below)
- looks: roofs that fade when one walks in, a slightly closer camera (33 -> 30 m); shaders/ still holds the shaders of the old pixel
  look (everything outside shaders/hd; iso_*, ground and post are used by iso_proto and the 2D fallback)
- melee: a dedicated knife slot / better knives could come later
- music (only the "spotted" stinger so far)
- a timed extract (e.g. a train) would need rails across the map - today rails exist only in the freight yard
