# A playable raid against a neighbour: a small, phone-first tactical fight on the
# same diorama style as the Frontier battle map. It never touches the village save;
# the realm owns the mission and settles it exactly once when this view returns.
extends Node3D

signal return_requested(status: String)
signal save_requested
signal pause_changed(value: bool)

const Kit = preload("res://scripts/game/village_ui.gd")
const Characters = preload("res://scripts/game/village_characters.gd")
var characters = Characters.new()

var sim
var realm
var model_factory: Callable
var site_id: String = ""
var battle: Dictionary = {}
var status: String = "running"
var clock: float = 0.0
var paused: bool = false
var rallied: bool = false
var kit = Kit.new()
var camera := Camera3D.new()
var actors: Array[Dictionary] = []
var status_label: Label
var rally_button: Button
var withdraw_button: Button
var _rail: Control


# Called before add_child, so _ready can build from the supplied mission.
func configure(p_sim, p_realm, p_factory: Callable, p_site: String, p_battle: Dictionary) -> void:
	sim = p_sim
	realm = p_realm
	model_factory = p_factory
	site_id = p_site
	battle = p_battle.duplicate(true)
	status = str(battle.get("status", "running"))
	clock = maxf(0.0, float(battle.get("clock", 0.0)))
	rallied = bool(battle.get("rallied", false))


func _ready() -> void:
	position = Vector3(2000, 0, 0)
	add_child(kit)
	var floor_mesh := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(32, 0.2, 26)
	floor_mesh.mesh = slab
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("4a4239")
	material.roughness = 1.0
	floor_mesh.material_override = material
	floor_mesh.position = Vector3(14, -0.1, 11.0)
	add_child(floor_mesh)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_color = Color("d6def3")
	sun.light_energy = 0.9
	add_child(sun)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("0a0f18")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("5a6478")
	environment.ambient_light_energy = 0.4
	camera.environment = environment
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.far = 150.0
	add_child(camera)
	camera.position = Vector3(34, 36, 40)
	camera.look_at(global_position + Vector3(14, 0, 11.0), Vector3.UP)
	camera.make_current()
	var hall: Node3D = model_factory.call("hall_t3")
	hall.position = Vector3(27.0, 0, 11.0)
	add_child(hall)
	var wall: Node3D = model_factory.call("wall_t2")
	wall.position = Vector3(21.0, 0, 4.0)
	add_child(wall)
	_spawn_bodies()
	_build_ui()
	_sync()


func _spawn_bodies() -> void:
	for group: String in ["army", "enemies"]:
		var bodies: Variant = battle.get(group, [])
		if not (bodies is Array):
			continue
		for body: Dictionary in bodies:
			var role: String = str(body.get("type", "warrior"))
			if group == "enemies":
				role = {"raider": "warrior", "scout": "ranger", "breaker": "halberdier", "ram": "sapper"}.get(role, "warrior")
			var model: Node3D = model_factory.call("char_" + role)
			model.position = Vector3(float(body.get("x", 3.0)), 0.0, float(body.get("y", 4.0)))
			add_child(model)
			if group == "enemies":
				_tint(model)
			else:
				characters.dress(model, role)
			var health := Label3D.new()
			health.position.y = 2.2
			health.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			health.font = Kit.font("strong")
			health.font_size = 28
			health.pixel_size = 0.01
			health.outline_size = 8
			health.outline_modulate = Color(0.09, 0.06, 0.04, 0.9)
			health.modulate = Color("da978d") if group == "enemies" else Color("c0d1a7")
			model.add_child(health)
			actors.append({"body": body, "model": model, "health": health,
				"player": model.find_child("AnimationPlayer", true, false), "clip": "",
				"enemy": group == "enemies"})


func _tint(node: Node) -> void:
	var materials: Dictionary = {}
	for child: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = child as MeshInstance3D
		if mesh == null or mesh.material_override == null:
			continue
		var source: Material = mesh.material_override
		if not materials.has(source):
			var copy: Material = source.duplicate()
			if copy is StandardMaterial3D:
				(copy as StandardMaterial3D).albedo_color = (copy as StandardMaterial3D).albedo_color.lerp(Color("8d3b32"), 0.35)
			materials[source] = copy
		mesh.material_override = materials[source]


func _build_ui() -> void:
	_rail = VBoxContainer.new()
	_rail.anchor_left = 0.0
	_rail.anchor_right = 1.0
	_rail.anchor_top = 1.0
	_rail.anchor_bottom = 1.0
	_rail.offset_left = 24.0
	_rail.offset_right = -24.0
	_rail.offset_top = -190.0
	_rail.offset_bottom = -24.0
	_rail.add_theme_constant_override("separation", 8)
	add_child(_rail)
	status_label = kit.body("Raid in progress", _rail, 16)
	rally_button = kit.command_button("Rally  ·  heal the warband once", _rally, _rail, 44.0)
	withdraw_button = kit.command_button("Withdraw  ·  keep your fighters", _withdraw, _rail, 44.0)
	kit.command_button("Save", _save, _rail, 44.0)


func _rally() -> void:
	if status != "running" or rallied:
		return
	rallied = true
	for body: Dictionary in battle.get("army", []):
		var maximum: float = maxf(1.0, float(body.get("max_hp", 1.0)))
		body["hp"] = minf(maximum, float(body.get("hp", 0.0)) + maximum * 0.2)
	rally_button.disabled = true
	kit.body("The warband rallies.", _rail, 12)
	_sync()


func _withdraw() -> void:
	if status != "running":
		return
	status = "withdrawn"
	_finish()


func _save() -> void:
	save_requested.emit()


func _process(dt: float) -> void:
	if status != "running" or paused or not is_finite(dt) or dt <= 0.0:
		return
	clock += minf(dt, 0.1)
	for body: Dictionary in battle.get("army", []):
		_turn(body, battle.get("enemies", []), dt)
	for body: Dictionary in battle.get("enemies", []):
		_turn(body, battle.get("army", []), dt)
	_sync()
	if _alive(battle.get("enemies", [])) == 0:
		status = "won"
		_finish()
	elif _alive(battle.get("army", [])) == 0:
		status = "lost"
		_finish()
	elif clock >= 120.0:
		status = "lost"
		_finish()


func _turn(body: Dictionary, opponents: Array, dt: float) -> void:
	if float(body.get("hp", 0.0)) <= 0.0:
		return
	body["cooldown"] = maxf(0.0, float(body.get("cooldown", 0.0)) - dt)
	var nearest: Dictionary = {}
	var best: float = INF
	for other: Dictionary in opponents:
		if float(other.get("hp", 0.0)) <= 0.0:
			continue
		var dx: float = float(other.get("x", 0.0)) - float(body.get("x", 0.0))
		var dy: float = float(other.get("y", 0.0)) - float(body.get("y", 0.0))
		var distance: float = sqrt(dx * dx + dy * dy)
		if distance < best:
			best = distance
			nearest = other
	if nearest.is_empty():
		return
	if best <= maxf(1.0, float(body.get("range", 1.1))):
		if float(body["cooldown"]) <= 0.0:
			nearest["hp"] = maxf(0.0, float(nearest.get("hp", 0.0)) - float(body.get("damage", 5.0)))
			body["cooldown"] = 0.85
	else:
		var step: float = minf(float(body.get("speed", 2.0)) * dt, best - 1.0)
		body["x"] = float(body.get("x", 0.0)) + step * (float(nearest["x"]) - float(body.get("x", 0.0))) / maxf(best, 0.001)
		body["y"] = float(body.get("y", 0.0)) + step * (float(nearest["y"]) - float(body.get("y", 0.0))) / maxf(best, 0.001)


func _alive(bodies: Variant) -> int:
	if not (bodies is Array):
		return 0
	var count: int = 0
	for body: Dictionary in bodies:
		if float(body.get("hp", 0.0)) > 0.0:
			count += 1
	return count


func _sync() -> void:
	for actor: Dictionary in actors:
		var body: Dictionary = actor["body"]
		var model: Node3D = actor["model"]
		model.position.x = float(body.get("x", model.position.x))
		model.position.z = float(body.get("y", model.position.z))
		var health: Label3D = actor["health"]
		var hp: float = maxf(0.0, float(body.get("hp", 0.0)))
		health.text = "%d" % int(ceilf(hp))
		health.visible = hp > 0.0
		var player: AnimationPlayer = actor["player"]
		var clip: String = "walk" if hp > 0.0 and float(body.get("cooldown", 0.0)) > 0.1 else "idle"
		if player != null and player.has_animation(clip) and actor["clip"] != clip:
			player.play(clip)
			actor["clip"] = clip
	if status_label != null:
		status_label.text = "%s · %d of %d defenders · %d of %d attackers" % [
			"The raid is won" if status == "won" else ("The warband withdraws" if status == "withdrawn" else "Raid in progress"),
			_alive(battle.get("army", [])), (battle.get("army", []) as Array).size(),
			_alive(battle.get("enemies", [])), (battle.get("enemies", []) as Array).size()]


func _finish() -> void:
	paused = true
	pause_changed.emit(true)
	if rally_button != null:
		rally_button.disabled = true
	if withdraw_button != null:
		withdraw_button.disabled = true
	_sync()
	return_requested.emit(status)


func battle_state() -> Dictionary:
	var result: Dictionary = battle.duplicate(true)
	result["clock"] = clock
	result["status"] = status
	result["rallied"] = rallied
	return result


func set_paused(value: bool) -> void:
	paused = value
	pause_changed.emit(value)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		paused = true
		pause_changed.emit(true)
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		paused = false
		pause_changed.emit(false)
