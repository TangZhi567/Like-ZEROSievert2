class_name Doll
extends IconStage
## The player as he is dressed now, for the inventory: the same 3D figure as in the world, seen from the front.

var rig := Rig3D.new()
var t := 0.0
var turn := 0.45        # looks over the shoulder of the viewer
var want := 0.45


func _init() -> void:
	super._init()
	root.add_child(rig)
	rig.setup("player")
	rig.mi.material_override = Hero3D.material(0.02, 0.0)
	rig.wind = false
	for m in rig.gun_mi:
		m.material_override = Mats.prop({"own": 1.0, "out": 0.0, "wear": 0.22, "line": 0.005})
	rig.stance = Rig3D.RELAX
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 18.0
	cam.near = 0.1
	cam.far = 30.0
	cam.basis = Basis.from_euler(Vector3(-0.13, 0, 0))
	cam.position = Vector3(0.14, 0.95, 0) + cam.basis.z * 6.6        # room for the muzzle


func _ready() -> void:
	cam.make_current()
	render_target_update_mode = SubViewport.UPDATE_ALWAYS


## Gear as in Game.gear.
func dress() -> void:
	rig.wear(View3D.wear_of(Game.gear))
	var w: Dictionary = Game.gear.w0 if not Game.gear.w0.is_empty() else Game.gear.w1
	rig.set_gun(str(w.get("id", "")), Gunsmith.mods_of(w))


func _process(dt: float) -> void:
	pose(dt)


func pose(dt: float) -> void:
	t += dt
	turn = lerp_angle(turn, want, 1.0 - exp(-6.0 * dt))
	rig.face = turn
	rig.update(minf(dt, 0.05))
	rig.paint(0.0)
