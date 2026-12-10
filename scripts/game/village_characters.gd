extends RefCounted

# KayKit characters (2026-12-10): all 37 professions on the KayKit
# Adventurers models (CC0), customized to the moonlit gothic palette —
# per-profession tint, back prop and build — so characters match the
# KayKit environment instead of the old bolted-on hood/cloak dress layer,
# which is retired. Hoods only where they fit the character (ranger,
# scout, woodward, forager wear the hooded rogue); everyone else keeps
# their model's own silhouette: knight helmet, mage hat, barbarian hair,
# ranger hair+cape, rogue hair. Women are built thick (wide build scale).
# Animations come from the pack's Rig_Medium libraries, renamed to the
# game's clip contract (idle/walk/work/gather/attack/death).

# KayKit models stand ~2.2 m; 0.60 puts villagers at ~1.35 m, small
# against the 1.25x taller roofed buildings, trees above rooflines.
const KAYKIT_SCALE := 0.60
const WOMAN_BUILD := 1.38  # thick build: wider x/z, same height
const MODEL_DIR := "res://assets/kaykit/adventurers/"
# Game clip -> KayKit Rig_Medium clip.
const CLIPS: Dictionary = {
	"idle": "Idle_A", "walk": "Walking_A", "run": "Running_A",
	"work": "Interact", "gather": "PickUp", "attack": "Throw",
	"death": "Death_A", "hit": "Hit_A",
}
const RIG_FILES: Array[String] = ["Rig_Medium_General.glb", "Rig_Medium_MovementBasic.glb"]

const SPECS: Dictionary = {
	"builder": {"hood": Color("7a4a2b"), "trim": Color("d4b275"), "prop": "planks", "model": "Rogue", "woman": false},
	"farmer": {"hood": Color("b08a4f"), "trim": Color("e3c98a"), "prop": "wheat", "model": "Rogue", "woman": true},
	"lumberjack": {"hood": Color("5d3d26"), "trim": Color("c9a06b"), "prop": "log", "model": "Barbarian", "woman": false},
	"archer": {"hood": Color("44583a"), "trim": Color("d4b275"), "prop": "quiver", "model": "Ranger", "woman": false},
	"warrior": {"hood": Color("2c3a55"), "trim": Color("d4b275"), "prop": "plume", "model": "Knight", "woman": false},
	"mason": {"hood": Color("6b6259"), "trim": Color("cbb79b"), "prop": "stone", "model": "Barbarian", "woman": false},
	"apprentice": {"hood": Color("8a6d4f"), "trim": Color("d4b275"), "prop": "book", "model": "Mage", "woman": false},
	"armorer": {"hood": Color("4a4f5a"), "trim": Color("cbb79b"), "prop": "shield", "model": "Knight", "woman": false},
	"butcher": {"hood": Color("7a3b34"), "trim": Color("e3c98a"), "prop": "sack", "model": "Barbarian", "woman": true},
	"chorister": {"hood": Color("5a4a6b"), "trim": Color("d4b275"), "prop": "bell", "model": "Mage", "woman": true},
	"diver": {"hood": Color("2e5a66"), "trim": Color("c9a06b"), "prop": "basket", "model": "Rogue", "woman": false},
	"fisherman": {"hood": Color("3d6b6e"), "trim": Color("e3c98a"), "prop": "fish", "model": "Ranger", "woman": false},
	"forager": {"hood": Color("5f6b35"), "trim": Color("d4b275"), "prop": "basket", "model": "Rogue_Hooded", "woman": true},
	"haggler": {"hood": Color("8a5a2e"), "trim": Color("e8c87a"), "prop": "sack", "model": "Rogue", "woman": true},
	"halberdier": {"hood": Color("3a4458"), "trim": Color("d4b275"), "prop": "polearm", "model": "Knight", "woman": false},
	"healer": {"hood": Color("7d8a6a"), "trim": Color("e8ddc4"), "prop": "lantern", "model": "Mage", "woman": true},
	"heartwarden": {"hood": Color("6b3a4a"), "trim": Color("e3c98a"), "prop": "lantern", "model": "Mage", "woman": true},
	"leatherworker": {"hood": Color("6e4a33"), "trim": Color("c9a06b"), "prop": "hide", "model": "Rogue", "woman": false},
	"longbowman": {"hood": Color("3d5230"), "trim": Color("cbb79b"), "prop": "quiver", "model": "Ranger", "woman": false},
	"miller": {"hood": Color("c9b98f"), "trim": Color("8a6d4f"), "prop": "sack", "model": "Rogue", "woman": true},
	"miner": {"hood": Color("4f4238"), "trim": Color("c9a06b"), "prop": "pick", "model": "Barbarian", "woman": false},
	"mudlark": {"hood": Color("5a5f4a"), "trim": Color("cbb79b"), "prop": "basket", "model": "Rogue", "woman": false},
	"oathsworn": {"hood": Color("232c42"), "trim": Color("e8ddc4"), "prop": "plume", "model": "Knight", "woman": false},
	"pikewoman": {"hood": Color("54455e"), "trim": Color("d4b275"), "prop": "polearm", "model": "Knight", "woman": true},
	"ranger": {"hood": Color("33482e"), "trim": Color("c9a06b"), "prop": "quiver", "model": "Rogue_Hooded", "woman": false},
	"sapper": {"hood": Color("6b5636"), "trim": Color("d4b275"), "prop": "barrel", "model": "Barbarian", "woman": false},
	"sawyer": {"hood": Color("7a5c38"), "trim": Color("e3c98a"), "prop": "planks", "model": "Barbarian", "woman": false},
	"scholar": {"hood": Color("4a3d5c"), "trim": Color("d4b275"), "prop": "book", "model": "Mage", "woman": false},
	"scout": {"hood": Color("55663f"), "trim": Color("cbb79b"), "prop": "scroll", "model": "Rogue_Hooded", "woman": false},
	"shepherd": {"hood": Color("8a7a5a"), "trim": Color("e3c98a"), "prop": "crook", "model": "Ranger", "woman": true},
	"smelter": {"hood": Color("5c3a2e"), "trim": Color("e8a87a"), "prop": "ingot", "model": "Barbarian", "woman": false},
	"squire": {"hood": Color("6a6f7a"), "trim": Color("d4b275"), "prop": "shield", "model": "Knight", "woman": false},
	"tidecaller": {"hood": Color("2c4a6b"), "trim": Color("cbb79b"), "prop": "lantern", "model": "Mage", "woman": true},
	"toolsmith": {"hood": Color("63584a"), "trim": Color("e3c98a"), "prop": "pick", "model": "Barbarian", "woman": false},
	"warden": {"hood": Color("3f4a3a"), "trim": Color("d4b275"), "prop": "polearm", "model": "Knight", "woman": false},
	"weaponsmith": {"hood": Color("4e3a30"), "trim": Color("e8c87a"), "prop": "ingot", "model": "Barbarian", "woman": true},
	"woodward": {"hood": Color("2f4a2c"), "trim": Color("c9a06b"), "prop": "log", "model": "Rogue_Hooded", "woman": false},
}

var _materials: Dictionary = {}


func has_spec(profession: String) -> bool:
	return SPECS.has(profession)


# Dress a freshly spawned actor model. Call after the model is inside the tree
# (global transforms must be valid) and before it is moved/rotated.
# base_scale carries a spawn-site scale the dress must preserve (tower
# sentries stand at 0.42); the reproportion multiplies it, never replaces it.
# Spawn a KayKit character for a profession, with the game's animation
# clips attached. Returns an empty Node3D for unknown professions so
# callers keep their old fallback behaviour.
static var _scenes: Dictionary = {}
static var _library: AnimationLibrary = null


func spawn(profession: String) -> Node3D:
	if not SPECS.has(profession):
		return Node3D.new()
	var model_name: String = str(SPECS[profession]["model"])
	if not _scenes.has(model_name):
		_scenes[model_name] = load(MODEL_DIR + model_name + ".glb")
	var scene: Variant = _scenes[model_name]
	if not scene is PackedScene:
		return Node3D.new()
	var model := (scene as PackedScene).instantiate() as Node3D
	model.set_meta("kaykit_profession", profession)
	_apply_build(model, profession, 1.0)
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	model.add_child(player)
	player.add_animation_library("", _animation_library())
	return model


func _animation_library() -> AnimationLibrary:
	if _library != null:
		return _library
	_library = AnimationLibrary.new()
	var by_name: Dictionary = {}
	for file in RIG_FILES:
		var rig := (load(MODEL_DIR + file) as PackedScene).instantiate()
		var rig_player := rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if rig_player != null:
			for clip in rig_player.get_animation_list():
				by_name[clip] = rig_player.get_animation(clip)
		rig.free()
	for game_clip in CLIPS:
		var source: Variant = by_name.get(CLIPS[game_clip])
		if source is Animation:
			_library.add_animation(game_clip, source)
	return _library


func _apply_build(model: Node3D, profession: String, base_scale: float) -> void:
	var build: float = WOMAN_BUILD if bool(SPECS[profession].get("woman", false)) else 1.0
	model.scale = Vector3(build, 1.0, build) * KAYKIT_SCALE * base_scale


# Dress a freshly spawned KayKit actor: moonlit profession tint plus the
# oversized back prop that reads at phone size. No hood/cloak layer —
# the model's own silhouette carries it. Call after the model is inside
# the tree; base_scale carries a spawn-site scale (tower sentries 0.42).
func dress(model: Node3D, profession: String, base_scale: float = 1.0) -> void:
	if not SPECS.has(profession) or model.has_meta("kaykit_dressed"):
		return
	model.set_meta("kaykit_dressed", true)
	_apply_build(model, profession, base_scale)
	var spec: Dictionary = SPECS[profession]
	_tint(model, spec["hood"])
	var skeleton := _find_skeleton(model)
	if skeleton == null:
		return
	_add_back_prop(model, skeleton, str(spec["prop"]), spec["trim"])


# Moonlit recolour: multiply the atlas material by the profession colour
# lifted toward moonlight, so stock KayKit brights sit in the gothic
# palette while each profession keeps a unique read.
func _tint(node: Node, colour: Color) -> void:
	if node is MeshInstance3D:
		var part := node as MeshInstance3D
		if part.mesh != null:
			for surface in part.mesh.get_surface_count():
				var base := part.mesh.surface_get_material(surface) as StandardMaterial3D
				if base == null:
					continue
				var tinted := base.duplicate() as StandardMaterial3D
				tinted.albedo_color = colour.lerp(Color("cfd8ee"), 0.55)
				tinted.roughness = 0.92
				part.set_surface_override_material(surface, tinted)
	for child in node.get_children():
		_tint(child, colour)


func _add_back_prop(model: Node3D, skeleton: Skeleton3D, prop: String, trim_color: Color) -> void:
	match prop:
		"planks":  # builder: plank bundle across the back
			for i in 2:
				var plank := _mesh(_box(Vector3(0.62, 0.09, 0.05)), Color("9a6b3f"))
				plank.rotation_degrees = Vector3(0.0, 0.0, 24.0)
				_attach(model, skeleton, "chest", plank, Vector3(0.0, 1.02 - 0.11 * float(i), -0.34), Vector3.ONE)
		"wheat":  # farmer: golden sheaf
			var sheaf_mesh := CylinderMesh.new()
			sheaf_mesh.top_radius = 0.16
			sheaf_mesh.bottom_radius = 0.05
			sheaf_mesh.height = 0.55
			sheaf_mesh.radial_segments = 8
			var sheaf := _mesh(sheaf_mesh, Color("d9a94e"))
			sheaf.rotation_degrees = Vector3(18.0, 0.0, -14.0)
			_attach(model, skeleton, "chest", sheaf, Vector3(0.16, 1.08, -0.32), Vector3.ONE)
		"log":  # lumberjack: carried log
			var log_mesh := CylinderMesh.new()
			log_mesh.top_radius = 0.11
			log_mesh.bottom_radius = 0.11
			log_mesh.height = 0.66
			log_mesh.radial_segments = 8
			var log_node := _mesh(log_mesh, Color("6e4a2a"))
			log_node.rotation_degrees = Vector3(0.0, 0.0, 68.0)
			_attach(model, skeleton, "chest", log_node, Vector3(0.0, 1.10, -0.34), Vector3.ONE)
		"quiver":  # archer: diagonal quiver with pale fletching tips
			var quiver_mesh := CylinderMesh.new()
			quiver_mesh.top_radius = 0.09
			quiver_mesh.bottom_radius = 0.07
			quiver_mesh.height = 0.52
			quiver_mesh.radial_segments = 8
			var quiver := _mesh(quiver_mesh, Color("4c3520"))
			quiver.rotation_degrees = Vector3(0.0, 0.0, -32.0)
			_attach(model, skeleton, "chest", quiver, Vector3(0.14, 1.02, -0.33), Vector3.ONE)
			for i in 3:
				var tip := _mesh(_box(Vector3(0.035, 0.16, 0.012)), Color("e8ddc4"))
				tip.rotation_degrees = Vector3(0.0, 0.0, -32.0)
				_attach(model, skeleton, "chest", tip, Vector3(0.24 + 0.05 * float(i - 1), 1.30, -0.33), Vector3.ONE)
		"plume":  # warrior: gold hood plume crest
			var plume := _mesh(_box(Vector3(0.05, 0.20, 0.52)), trim_color)
			plume.rotation_degrees = Vector3(-10.0, 0.0, 0.0)
			_attach(model, skeleton, "head", plume, Vector3(0.0, 1.80, -0.05), Vector3.ONE)
		"stone":  # mason: dressed stone block on the back
			var block := _mesh(_box(Vector3(0.40, 0.30, 0.16)), Color("9b958c"))
			block.rotation_degrees = Vector3(6.0, 0.0, -6.0)
			_attach(model, skeleton, "chest", block, Vector3(0.0, 1.00, -0.36), Vector3.ONE)
		"sack":  # bulging carry sack
			var sack := _mesh(_sphere(0.24, false), Color("a8895c"))
			_attach(model, skeleton, "chest", sack, Vector3(0.0, 0.98, -0.34), Vector3(1.0, 1.15, 0.8))
		"basket":  # woven gathering basket
			var basket_mesh := CylinderMesh.new()
			basket_mesh.top_radius = 0.24
			basket_mesh.bottom_radius = 0.16
			basket_mesh.height = 0.34
			basket_mesh.radial_segments = 8
			var basket := _mesh(basket_mesh, Color("9a7a4a"))
			_attach(model, skeleton, "chest", basket, Vector3(0.0, 0.94, -0.34), Vector3.ONE)
		"lantern":  # hanging lantern, warm emissive core
			var frame := _mesh(_box(Vector3(0.16, 0.24, 0.16)), Color("3a332a"))
			_attach(model, skeleton, "chest", frame, Vector3(0.28, 1.06, -0.30), Vector3.ONE)
			var core := _mesh(_sphere(0.07, false), Color("ffc474"))
			_attach(model, skeleton, "chest", core, Vector3(0.28, 1.06, -0.30), Vector3.ONE)
		"book":  # chunky tome
			var tome := _mesh(_box(Vector3(0.30, 0.40, 0.10)), Color("5c3a4a"))
			tome.rotation_degrees = Vector3(0.0, 0.0, 12.0)
			_attach(model, skeleton, "chest", tome, Vector3(0.0, 1.00, -0.34), Vector3.ONE)
		"shield":  # round shield on the back
			var shield_mesh := CylinderMesh.new()
			shield_mesh.top_radius = 0.30
			shield_mesh.bottom_radius = 0.30
			shield_mesh.height = 0.06
			shield_mesh.radial_segments = 12
			var shield := _mesh(shield_mesh, Color("6a6f7a"))
			shield.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			_attach(model, skeleton, "chest", shield, Vector3(0.0, 1.02, -0.36), Vector3.ONE)
			var boss := _mesh(_sphere(0.09, false), trim_color)
			_attach(model, skeleton, "chest", boss, Vector3(0.0, 1.02, -0.42), Vector3.ONE)
		"polearm":  # long shaft diagonal across the back, steel tip up
			var shaft_mesh := CylinderMesh.new()
			shaft_mesh.top_radius = 0.03
			shaft_mesh.bottom_radius = 0.03
			shaft_mesh.height = 1.35
			shaft_mesh.radial_segments = 6
			var shaft := _mesh(shaft_mesh, Color("6e4a2a"))
			shaft.rotation_degrees = Vector3(0.0, 0.0, 28.0)
			_attach(model, skeleton, "chest", shaft, Vector3(0.0, 1.12, -0.34), Vector3.ONE)
			var tip := _mesh(_box(Vector3(0.05, 0.24, 0.02)), Color("b8bcc2"))
			tip.rotation_degrees = Vector3(0.0, 0.0, 28.0)
			_attach(model, skeleton, "chest", tip, Vector3(-0.36, 1.72, -0.34), Vector3.ONE)
		"pick":  # pick head over the shoulder
			var handle_mesh := CylinderMesh.new()
			handle_mesh.top_radius = 0.03
			handle_mesh.bottom_radius = 0.03
			handle_mesh.height = 0.72
			handle_mesh.radial_segments = 6
			var handle := _mesh(handle_mesh, Color("7a5c38"))
			handle.rotation_degrees = Vector3(0.0, 0.0, -30.0)
			_attach(model, skeleton, "chest", handle, Vector3(0.0, 1.08, -0.34), Vector3.ONE)
			var head := _mesh(_box(Vector3(0.44, 0.06, 0.05)), Color("8a8f96"))
			head.rotation_degrees = Vector3(0.0, 0.0, -30.0)
			_attach(model, skeleton, "chest", head, Vector3(0.18, 1.40, -0.34), Vector3.ONE)
		"crook":  # shepherd's tall crook
			var crook_mesh := CylinderMesh.new()
			crook_mesh.top_radius = 0.025
			crook_mesh.bottom_radius = 0.025
			crook_mesh.height = 1.25
			crook_mesh.radial_segments = 6
			var crook := _mesh(crook_mesh, Color("8a6d4f"))
			crook.rotation_degrees = Vector3(0.0, 0.0, 10.0)
			_attach(model, skeleton, "chest", crook, Vector3(0.22, 1.10, -0.32), Vector3.ONE)
			var hook := _mesh(_torus(0.07, 0.11), Color("8a6d4f"))
			_attach(model, skeleton, "chest", hook, Vector3(0.11, 1.74, -0.32), Vector3.ONE)
		"bell":  # hand bell at the shoulder
			var bell_mesh := CylinderMesh.new()
			bell_mesh.top_radius = 0.06
			bell_mesh.bottom_radius = 0.15
			bell_mesh.height = 0.22
			bell_mesh.radial_segments = 10
			var bell := _mesh(bell_mesh, trim_color)
			_attach(model, skeleton, "chest", bell, Vector3(0.28, 1.18, -0.28), Vector3.ONE)
		"ingot":  # stacked metal ingots
			for i in 2:
				var ingot := _mesh(_box(Vector3(0.34, 0.09, 0.16)), Color("9aa0a8"))
				ingot.rotation_degrees = Vector3(0.0, 18.0 * float(i), 0.0)
				_attach(model, skeleton, "chest", ingot, Vector3(0.0, 0.92 + 0.10 * float(i), -0.34), Vector3.ONE)
		"hide":  # rolled hide
			var hide_mesh := CylinderMesh.new()
			hide_mesh.top_radius = 0.13
			hide_mesh.bottom_radius = 0.13
			hide_mesh.height = 0.58
			hide_mesh.radial_segments = 8
			var hide := _mesh(hide_mesh, Color("a87a52"))
			hide.rotation_degrees = Vector3(0.0, 0.0, 62.0)
			_attach(model, skeleton, "chest", hide, Vector3(0.0, 1.06, -0.34), Vector3.ONE)
		"fish":  # catch strung on the back
			var fish := _mesh(_sphere(0.20, false), Color("7a9aa8"))
			fish.rotation_degrees = Vector3(0.0, 0.0, 70.0)
			_attach(model, skeleton, "chest", fish, Vector3(0.10, 1.02, -0.34), Vector3(0.55, 1.4, 0.35))
		"barrel":  # small powder barrel
			var barrel_mesh := CylinderMesh.new()
			barrel_mesh.top_radius = 0.19
			barrel_mesh.bottom_radius = 0.19
			barrel_mesh.height = 0.42
			barrel_mesh.radial_segments = 10
			var barrel := _mesh(barrel_mesh, Color("7a5c38"))
			_attach(model, skeleton, "chest", barrel, Vector3(0.0, 0.96, -0.36), Vector3.ONE)
		"scroll":  # rolled map scroll
			var scroll_mesh := CylinderMesh.new()
			scroll_mesh.top_radius = 0.06
			scroll_mesh.bottom_radius = 0.06
			scroll_mesh.height = 0.52
			scroll_mesh.radial_segments = 8
			var scroll := _mesh(scroll_mesh, Color("e8ddc4"))
			scroll.rotation_degrees = Vector3(0.0, 0.0, -38.0)
			_attach(model, skeleton, "chest", scroll, Vector3(0.12, 1.10, -0.33), Vector3.ONE)


# Parent `node` to `bone` so that, at rest, it sits at `at` in model space with
# the given model-space scale (plus any rotation already set on the node).
func _attach(model: Node3D, skeleton: Skeleton3D, bone: String, node: MeshInstance3D, at: Vector3, node_scale: Vector3) -> void:
	var bone_index := skeleton.find_bone(bone)
	if bone_index < 0:
		return
	var attachment := BoneAttachment3D.new()
	attachment.bone_name = bone
	skeleton.add_child(attachment)
	attachment.add_child(node)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bone_world := skeleton.global_transform * skeleton.get_bone_global_rest(bone_index)
	var wanted := model.global_transform * Transform3D(Basis.from_euler(node.rotation) * Basis.from_scale(node_scale), at)
	node.transform = bone_world.affine_inverse() * wanted


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _sphere(radius: float, hemisphere: bool) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	mesh.is_hemisphere = hemisphere
	return mesh


func _torus(inner: float, outer: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 16
	mesh.ring_segments = 6
	return mesh


func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _mesh(mesh: Mesh, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _material(color)
	return node


func _material(color: Color) -> StandardMaterial3D:
	var key := color.to_html(false)
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.92
		_materials[key] = material
	return _materials[key]
