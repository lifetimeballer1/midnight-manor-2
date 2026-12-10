extends Node3D

# Ambience layer (looks pass 3): atmosphere only, no simulation effect.
# A child node of the game like the soundscape; it only reads the game.
#   * Layered ground-fog banks pooled around the forest edge and hollows,
#     drifting slowly. Density follows the sky: heaviest at dawn/dusk,
#     a cool thinner layer at night, almost gone at midday, thicker in rain.
#   * Fireflies over the grass and forest edge after dark.
#   * A procedural wind bed and a rare distant chime, synthesised here,
#     following the game's Sound switch (music/soundscape already exist).
# Everything is quality/battery gated and pooled; nothing is saved.

const FOG_COUNT: int = 16
const FOG_COUNT_LITE: int = 8
const FOG_DAY := Color(0.96, 0.88, 0.72)    # warm dawn/dusk mist
const FOG_NIGHT := Color(0.62, 0.69, 0.84)  # moonlit, matches village_polish MIST_MOON
const FIREFLY_COUNT: int = 36
const FIREFLY_COUNT_LITE: int = 14
const WIND_DB: float = -26.0
const SILENT_DB: float = -60.0
const MIX_RATE: int = 22050

var game: Node
var _fog: Array[Dictionary] = []  # {node, material, base, phase, speed, alpha}
var _fireflies: CPUParticles3D
var _wind := AudioStreamPlayer.new()
var _chime := AudioStreamPlayer.new()
var _chime_clock: float = 45.0
var _time: float = 0.0
var _lite: bool = false


func setup(owner_game: Node) -> void:
	game = owner_game
	_lite = bool(game.call("_quality_lite")) or bool(game.battery_saver)
	_build_fog()
	_build_fireflies()
	_wind.bus = "SFX"
	_wind.stream = _wind_loop()
	_wind.volume_db = SILENT_DB
	add_child(_wind)
	_chime.bus = "SFX"
	_chime.stream = _chime_tone()
	add_child(_chime)


func _soft_disc() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([
		Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	return tex


# Fog banks sit in a broken ring at the forest edge (just outside the mist
# patches village_terrain already lays over the village) at two heights, so
# the layers parallax as the camera moves.
func _build_fog() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 913
	var fade := _soft_disc()
	var count: int = FOG_COUNT_LITE if _lite else FOG_COUNT
	for index in count:
		var plane := PlaneMesh.new()
		plane.size = Vector2(rng.randf_range(11.0, 17.0), rng.randf_range(6.0, 9.0))
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.albedo_texture = fade
		var alpha: float = rng.randf_range(0.10, 0.18)
		material.albedo_color = Color(FOG_DAY, 0.0)
		var node := MeshInstance3D.new()
		node.name = "FogBank%d" % index
		node.mesh = plane
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var side: float = float(index) / float(count) * TAU + rng.randf_range(-0.25, 0.25)
		var radius: float = rng.randf_range(17.0, 24.0)
		var base := Vector3(cos(side) * radius, 0.35 + 0.45 * float(index % 2), sin(side) * radius * 0.78)
		node.position = base
		node.rotation.y = rng.randf_range(0.0, TAU)
		add_child(node)
		_fog.append({"node": node, "material": material, "base": base,
			"phase": rng.randf_range(0.0, TAU), "speed": rng.randf_range(0.04, 0.10), "alpha": alpha})


func _build_fireflies() -> void:
	_fireflies = CPUParticles3D.new()
	_fireflies.name = "Fireflies"
	_fireflies.amount = FIREFLY_COUNT_LITE if _lite else FIREFLY_COUNT
	_fireflies.lifetime = 6.0
	_fireflies.preprocess = 6.0
	_fireflies.local_coords = false
	_fireflies.position = Vector3(0.0, 0.8, 0.0)
	_fireflies.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_fireflies.emission_box_extents = Vector3(20.0, 0.7, 15.0)
	_fireflies.direction = Vector3(0, 1, 0)
	_fireflies.spread = 180.0
	_fireflies.gravity = Vector3.ZERO
	_fireflies.initial_velocity_min = 0.08
	_fireflies.initial_velocity_max = 0.3
	_fireflies.orbit_velocity_min = 0.05
	_fireflies.orbit_velocity_max = 0.2
	_fireflies.scale_amount_min = 0.5
	_fireflies.scale_amount_max = 1.0
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	ramp.colors = PackedColorArray([
		Color(1.0, 0.85, 0.45, 0.0), Color(1.0, 0.85, 0.45, 0.9),
		Color(1.0, 0.8, 0.4, 0.15), Color(1.0, 0.85, 0.45, 0.9),
		Color(1.0, 0.85, 0.45, 0.0)])
	_fireflies.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.14)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _soft_disc()
	quad.material = material
	_fireflies.mesh = quad
	_fireflies.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fireflies.emitting = false
	add_child(_fireflies)


# Fog density for a 0..1 day blend: golden-hour peak, night layer, thin noon.
static func fog_density(day_blend: float, rain: float) -> float:
	var b: float = clampf(day_blend, 0.0, 1.0)
	var golden: float = maxf(0.0, 1.0 - pow(absf(b - 0.38) / 0.38, 2.0))
	var night: float = 1.0 - smoothstep(0.0, 0.35, b)
	var density: float = 0.12 + 0.75 * golden + 0.45 * night
	return clampf(density * (1.0 + 0.5 * clampf(rain, 0.0, 1.0)), 0.0, 1.25)


func _process(delta: float) -> void:
	if game == null:
		return
	var paused: bool = bool(game.sim.paused)
	if not paused:
		_time += delta
	var b: float = clampf(float(game.day_blend), 0.0, 1.0)
	var density: float = fog_density(b, float(game.rain_level))
	var night: float = 1.0 - smoothstep(0.0, 0.35, b)
	var tint: Color = FOG_DAY.lerp(FOG_NIGHT, night)
	for bank: Dictionary in _fog:
		var t: float = _time * float(bank["speed"]) + float(bank["phase"])
		(bank["node"] as MeshInstance3D).position = (bank["base"] as Vector3) \
			+ Vector3(sin(t) * 2.4, sin(t * 0.6) * 0.12, cos(t * 0.8) * 1.6)
		var material := bank["material"] as StandardMaterial3D
		var breathe: float = 0.8 + 0.2 * sin(t * 1.7)
		material.albedo_color = Color(tint, float(bank["alpha"]) * density * breathe)
	_fireflies.emitting = night > 0.45 and not paused and not bool(game.battery_saver)
	_audio(delta, b, night, paused)


func _audio(delta: float, day_blend: float, night: float, paused: bool) -> void:
	var on: bool = bool(game.sound) and bool(game.started) \
		and not is_instance_valid(game.battle_view)
	var want: float = SILENT_DB
	if on:
		# Wind rises with rain and after dark; drops while paused like the beds.
		want = WIND_DB + 6.0 * clampf(float(game.rain_level), 0.0, 1.0) \
			+ 2.0 * night - (10.0 if paused else 0.0)
	_wind.volume_db = move_toward(_wind.volume_db, want, 12.0 * delta)
	if want > SILENT_DB + 1.0 and not _wind.playing:
		_wind.play()
	elif want <= SILENT_DB + 1.0 and _wind.volume_db <= SILENT_DB + 1.0 and _wind.playing:
		_wind.stop()
	if not on or paused or day_blend > 0.55:
		return
	_chime_clock -= delta
	if _chime_clock <= 0.0:
		_chime_clock = randf_range(50.0, 110.0)
		_chime.volume_db = -30.0
		_chime.pitch_scale = randf_range(0.94, 1.06)
		_chime.play()


# Looping wind: low-passed noise with a slow swell, cross-faded at the seam.
func _wind_loop() -> AudioStreamWAV:
	var seconds: float = 6.0
	var count: int = int(seconds * float(MIX_RATE))
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var low: float = 0.0
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		low = low * 0.985 + rng.randf_range(-1.0, 1.0) * 0.015
		var t: float = float(i) / float(count)
		var swell: float = 0.65 + 0.35 * sin(TAU * (2.0 * t) + 1.3)
		samples[i] = low * 6.0 * swell
	var seam: int = MIX_RATE / 2
	for i in seam:
		var w: float = float(i) / float(seam)
		samples[i] = lerpf(samples[count - seam + i], samples[i], w)
	for i in count:
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = count
	stream.data = bytes
	return stream


# One distant bell-chime: two decaying partials, quiet.
func _chime_tone() -> AudioStreamWAV:
	var seconds: float = 3.0
	var count: int = int(seconds * float(MIX_RATE))
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		var t: float = float(i) / float(MIX_RATE)
		var sample: float = sin(TAU * 587.33 * t) * exp(-t * 1.6) \
			+ 0.4 * sin(TAU * 880.0 * t) * exp(-t * 2.4)
		bytes.encode_s16(i * 2, int(clampf(sample * 0.25, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = bytes
	return stream
