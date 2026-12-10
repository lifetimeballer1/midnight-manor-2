extends RefCounted

# Character hybrid pilot (2026-12-10): reference B's hoods, cloaks, layered
# gothic outfits and gold trim at reference A's little caricature proportions.
# See docs/character-art-bible.md.
#
# The delivered GLBs come from the user's Game Assets.blend (never overwritten;
# no Blender in the build environment), so the pilot is a runtime dress layer
# over the untouched skinned models: a chibi reproportion scale plus hood,
# cloak, trim and an oversized back prop attached to the existing head/chest
# bones. Animation clips, catalog entries and saves are unchanged. A Blender
# pass can later bake this silhouette into the meshes using the art bible.
#
# Attachment transforms are solved from the skeleton rest pose at spawn, so
# they are correct whatever scale the importer baked into the rig, and the
# pieces then follow the animated bones rigidly.

# Little-caricature reproportion: wider and shorter, feet stay planted because
# the model pivot is base_center.
const CHIBI_SCALE := Vector3(1.08, 0.90, 1.08)

# Pilot six. Hood/cloak colour is the profession read at phone size, backed by
# the held prop already in the GLB and the oversized back prop added here.
# Colours stay inside the shared autumn palette family (russet, moss, gold,
# moonlit navy, warm stone).
const PILOT: Dictionary = {
	"builder": {"hood": Color("7a4a2b"), "trim": Color("d4b275"), "prop": "planks"},
	"farmer": {"hood": Color("b08a4f"), "trim": Color("e3c98a"), "prop": "wheat"},
	"lumberjack": {"hood": Color("5d3d26"), "trim": Color("c9a06b"), "prop": "log"},
	"archer": {"hood": Color("44583a"), "trim": Color("d4b275"), "prop": "quiver"},
	"warrior": {"hood": Color("2c3a55"), "trim": Color("d4b275"), "prop": "plume"},
	"mason": {"hood": Color("6b6259"), "trim": Color("cbb79b"), "prop": "stone"},
}

var _materials: Dictionary = {}


func is_pilot(profession: String) -> bool:
	return PILOT.has(profession)


# Dress a freshly spawned actor model. Call after the model is inside the tree
# (global transforms must be valid) and before it is moved/rotated.
func dress(model: Node3D, profession: String) -> void:
	if not PILOT.has(profession) or model.has_meta("hybrid_dressed"):
		return
	model.set_meta("hybrid_dressed", true)
	model.scale = CHIBI_SCALE
	var spec: Dictionary = PILOT[profession]
	var skeleton := _find_skeleton(model)
	if skeleton == null:
		return
	var hood_color: Color = spec["hood"]
	var trim_color: Color = spec["trim"]
	# Hood: hemisphere shell over the head, pushed back so the face stays open,
	# with a gold-trim torus rim framing the face (reference B's hood + trim).
	var hood := _mesh(_sphere(0.37, true), hood_color)
	_attach(model, skeleton, "head", hood, Vector3(0.0, 1.40, -0.07), Vector3(1.0, 1.08, 1.05))
	var rim := _mesh(_torus(0.27, 0.335), trim_color)
	rim.rotation_degrees = Vector3(78.0, 0.0, 0.0)
	_attach(model, skeleton, "head", rim, Vector3(0.0, 1.40, 0.10), Vector3.ONE)
	# Cloak: flattened tapered cone down the back (-Z is the model's back;
	# the carry sack already sits there), gold clasp at the chest.
	var cloak_mesh := CylinderMesh.new()
	cloak_mesh.top_radius = 0.30
	cloak_mesh.bottom_radius = 0.47
	cloak_mesh.height = 0.98
	cloak_mesh.radial_segments = 10
	var cloak := _mesh(cloak_mesh, hood_color.darkened(0.18))
	_attach(model, skeleton, "chest", cloak, Vector3(0.0, 0.76, -0.20), Vector3(1.0, 1.0, 0.48))
	var clasp := _mesh(_sphere(0.055, false), trim_color)
	_attach(model, skeleton, "chest", clasp, Vector3(0.0, 1.10, 0.25), Vector3.ONE)
	_add_back_prop(model, skeleton, str(spec["prop"]), trim_color)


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
