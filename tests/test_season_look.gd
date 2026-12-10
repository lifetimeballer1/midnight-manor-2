extends SceneTree

# Phase 3: the seasonal shader uniforms exist and compile, and the season cursor maps
# to the right look. Rendering itself needs a real phone; this is the headless gate.

const SeasonRules = preload("res://scripts/game/season_rules.gd")

var checks: int = 0
var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		printerr("FAIL ", message)


func _uniforms(shader: Shader) -> Array[String]:
	var names: Array[String] = []
	for item: Dictionary in shader.get_shader_uniform_list():
		names.append(str(item["name"]))
	return names


func _run() -> void:
	for spec: Dictionary in [
		{"path": "res://shaders/realm_ground.gdshader", "names": ["frost", "spring_bloom", "dry_summer", "night_wash"]},
		{"path": "res://shaders/realm_water.gdshader", "names": ["frozen"]},
		{"path": "res://shaders/realm_trees.gdshader", "names": ["frost"]},
	]:
		var shader: Shader = load(str(spec["path"]))
		check(shader != null, "%s loads" % spec["path"])
		if shader == null:
			continue
		var names: Array[String] = _uniforms(shader)
		for name: String in spec["names"]:
			check(names.has(name), "%s declares %s" % [spec["path"], name])
		var material := ShaderMaterial.new()
		material.shader = shader
		for name: String in spec["names"]:
			material.set_shader_parameter(name, 0.5)
			check(is_equal_approx(float(material.get_shader_parameter(name)), 0.5), "%s accepts %s" % [spec["path"], name])

	check(str(SeasonRules.season_at(0).get("id", "")) == "spring", "cursor 0 is spring")
	check(str(SeasonRules.season_at(8).get("id", "")) == "summer", "cursor 8 is summer")
	check(str(SeasonRules.season_at(16).get("id", "")) == "autumn", "cursor 16 is autumn")
	check(str(SeasonRules.season_at(24).get("id", "")) == "winter", "cursor 24 is winter")
	check(is_equal_approx(SeasonRules.modifier("mood_drift", 24, 0.0), -0.05), "winter mood drift is authored")
	check(SeasonRules.should_long_night(28, -1) and not SeasonRules.should_long_night(4, -1), "the Long Night owns the night wash")

	print("test_season_look: %d checks, %d failures" % [checks, failures.size()])
	if failures.is_empty():
		print("PASS test_season_look")
	quit(0 if failures.is_empty() else 1)
