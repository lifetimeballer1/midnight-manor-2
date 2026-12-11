extends Node3D

const Sim = preload("res://scripts/game/village_sim.gd")
const UI = preload("res://scripts/game/village_ui.gd")
const Details = preload("res://scripts/game/village_details.gd")
const Characters = preload("res://scripts/game/village_characters.gd")
const ManorScore = preload("res://scripts/game/manor_music.gd")
const BurstPool = preload("res://scripts/game/combat_burst_pool.gd")
const Atmosphere = preload("res://scripts/game/village_atmosphere.gd")
const Expansion = preload("res://scripts/game/village_expansion.gd")
const Threat = preload("res://scripts/game/village_threat.gd")
const Soundscape = preload("res://scripts/game/manor_soundscape.gd")
const Ambience = preload("res://scripts/game/village_ambience.gd")
const Legacy = preload("res://scripts/game/manor_legacy.gd")
const NeighbourRaid = preload("res://scripts/game/neighbour_raid.gd")
const SeasonRules = preload("res://scripts/game/season_rules.gd")
var neighbour_raid_view = null
var burst_pool = BurstPool.new()
var music = ManorScore.new()
var details = Details.new()
var characters = Characters.new()
const NAVY := Color("152334")
const GOLD := Color("d4b275")
const WORLD_TEXT_OUTLINE := Color(0.09, 0.06, 0.04, 0.9)   # warm dark rim for floating world text
const PAPER := Color("f2e7cc")
const TILE: float = 2.0
# Scale relationship (user feedback 2026-12-10): characters read too big
# against houses. Roofed buildings stand taller (footprint unchanged, so
# pathing/placement are untouched), characters a touch shorter, realm
# trees above the roofs. Cottage ~3.4 m, character ~1.4 m, pine ~3.6 m.
const BUILDING_HEIGHT_SCALE: float = 1.25
const FLAT_BUILDINGS: Array[String] = ["farm", "pond", "pasture", "trap", "fire_trap", "wall", "stonewall"]
const MAP_ORIGIN := Vector3(-20, 0, -16)
# Camera pan limits, widened so all four expansion plots can be viewed.
var pan_limit := Vector2(40.0, 36.0)   # the realm layer widens this to the open world
# Zoom-out limit: wide enough to see the whole potential 80x72 world at once.
var zoom_max: float = 90.0   # the realm layer raises this for the open world
# ground_parts indices of the base lip and skirt on each edge (order set in _ground()).
# A claimed plot covers its edge, so these are hidden while it is claimed.
const EXPANSION_EDGE_PARTS := {"west": [2, 6], "east": [3, 7], "north": [4, 8], "south": [5, 9]}
const ROAD_LIMIT: int = 320
const EFFECT_LIMIT: int = 40   # combat event budget (Phase 2); DOWN/defeat bypass it
const POP_MERGE_WINDOW: float = 0.4    # same-resource collect pops this close merge into one
const POP_STAGGER_PX: float = 18.0     # simultaneous collect pops step up by this many screen pixels
const POP_CAP: int = 6                 # live collect pops; the oldest is dropped first
const MODEL_LIMIT: int = 160
# Cousin models: the two types without exports reuse the closest delivered
# Mixar look. Every other type now resolves to its own exported tiers.
const MODEL_COUSINS := {"stone_quarry": "mine", "bathhouse": "cottage", "stone-road": "wall", "city-wall": "stonewall", "forge-quarter": "forge", "grand-watchtower": "tower", "manner-citadel": "manor_hall", "grand-granary": "storehouse", "manor-gardens": "grove", "market-square": "market", "monument": "oathstone", "fire-trap": "fire_trap"}
const ENEMY_MODELS := {"raider": "warrior", "scout": "ranger", "archer": "archer", "breaker": "halberdier", "ram": "sapper", "bombard": "sapper"}
# Resource glyphs stay monochrome brass so the numbers stay the loudest thing.
const RESOURCE_GLYPHS: Dictionary = {"wood": "W", "food": "F", "gold": "G", "lumber": "L", "stone": "S"}

var sim = Sim.new()
var camera := Camera3D.new()
var environment := Environment.new()
var sky := Sky.new()
var sky_material := ProceduralSkyMaterial.new()
var sun := DirectionalLight3D.new()
var fill := DirectionalLight3D.new()
var fireflies: CPUParticles3D
var mist: CPUParticles3D
var stars: MeshInstance3D
var rain: CPUParticles3D
var rain_material: StandardMaterial3D
var rain_level: float = 0.0
var rain_target: float = 0.0
var rain_clock: float = 100.0
var mist_base: int = 22
var rain_rings: Array[MeshInstance3D] = []
var low_power: bool = false
var device_tuned: bool = false
var building_layer := Node3D.new()
var actor_layer := Node3D.new()
var ghost_layer := Node3D.new()
var selection_marker := MeshInstance3D.new()
var wall_row_marker := MultiMeshInstance3D.new()
var range_marker := MeshInstance3D.new()   # true defense range ring (selected building)
var wall_row_preview: Dictionary = {}
var wall_row_details: Label
var wall_row_confirm_button: Button
var wall_row_cancel_button: Button
var models: Dictionary = {}
var tint_cache: Dictionary = {}
var player_paths: Dictionary = {}
var actors: Dictionary = {}
var building_views: Dictionary = {}
var catalog: Dictionary = {}
var hud := Label.new()
var raid_hud := Label.new()
var message := Label.new()
var inspect_text: Label
var inspect_hp: ProgressBar
var inspect_reserve: ProgressBar
var sidebar := PanelContainer.new()
var side_content := VBoxContainer.new()
var side_scroll: ScrollContainer = null
var sheet_header: HBoxContainer = null
var sheet_close_button: Button = null
var more_scroll: ScrollContainer = null
var more_box: VBoxContainer = null
var welcome_scroll: ScrollContainer = null
var _laying_out: bool = false
var welcome_intro: VBoxContainer = null
var bottom := PanelContainer.new()
var placement_box := PanelContainer.new()
var placement_label := Label.new()
var confirm_button: Button
var collect_button: Button
var upgrade_button: Button
var repair_button: Button
var move_button: Button
var hire_buttons: Dictionary = {}
var roster_count: int = -1
var welcome := PanelContainer.new()
var panel: String = ""
var selected_building: int = -1
var selected_unit: int = -1
var build_type: String = ""
var moving_id: int = -1
var paving: bool = false
# Bought west and north reaches have negative coordinates, so "no tile" needs a value no reach reaches.
const NO_TILE := Vector2i(-100000, -100000)
var preview_tile := NO_TILE
var ghost_signature: String = ""
var view_revision: int = -1
var tick_accumulator: float = 0.0
var ui_accumulator: float = 0.0
var save_accumulator: float = 0.0
var started: bool = false
var paused: bool = false
var focused: bool = true
var night: bool = true
var sound: bool = true
var alarm_latched: bool = false
var seen_raid_report: int = 0
var raid_report_details: Label
var dragging: bool = false
var panning: bool = false
var left_pressed: bool = false
var left_dragged: bool = false
var press_point := Vector2.ZERO
var last_pointer := Vector2.ZERO
var touches: Dictionary = {}
var pinch_dist: float = 0.0
var pinch_zoom: float = 0.0
var pinch_mid := Vector2.ZERO
var pinch_has_mid: bool = false
var pinch_active: bool = false
var pinch_angle: float = 0.0
var pinch_yaw: float = 0.0
var touch_mode: bool = false
var placement_anchor := NO_TILE
var placement_row: Array[Vector2i] = []
var actor_accumulator: float = 0.0
var hp_pips: Dictionary = {}        # body/building id -> {node, fill, last_hp, until}
var raid_arrows: Array[Label] = []
var order_ring: MeshInstance3D = null
var order_dots: Array[MeshInstance3D] = []
var order_ring_until: float = 0.0
var hit_merges: Dictionary = {}     # "x,y,friendly" -> {label, amount, born}
var press_clock: float = 0.0
var placement_stay_next: bool = false
var detail_accumulator: float = 0.0
var lamp_accumulator: float = 0.0
var save_blocked: bool = false
var save_path: String = "user://village-v1.json"
const SETTINGS_PATH := "user://manor-settings.json"
var show_grid: bool = true
var battery_saver: bool = false
var shadows_on: bool = true
var grid_layer := MeshInstance3D.new()
var grid_material: StandardMaterial3D
var grid_button: Button
var power_button: Button
var shadow_button: Button
# Graphics quality: "auto" picks Medium on phones and High elsewhere. Low also drops shadows and renders
# the 3D view at a lower resolution; Medium keeps the lighter phone effects; High uses the full desktop set.
const QUALITY_LEVELS: Array[String] = ["auto", "low", "medium", "high"]
var quality: String = "auto"
var quality_button: Button
var fps_label: Label
var fps_clock: float = 0.0
# TEMP raid-start instrumentation (removed before commit).
var spike_active: bool = false
var spike_lines: Array[String] = []
var spike_next: float = 0.0
var spike_worst_tick: float = 0.0
var spike_worst_actors: float = 0.0
var target := Vector3(0, 0, 0)
var yaw: float = 0.66
var tilt: float = 0.75
var zoom: float = 31.0
# Desired camera state (Phase 2): inputs write desired_*, _process eases the
# rendered target/yaw/tilt/zoom toward it. Drag-pan writes both (1:1 under
# the finger). Picking always uses the rendered camera, never desired_*.
var desired_target := Vector3(0, 0, 0)
var desired_yaw: float = 0.66
var desired_tilt: float = 0.75
var desired_zoom: float = 31.0
var cam_velocity := Vector3.ZERO   # release inertia, m/s on the ground plane
var cam_drag_velocity := Vector3.ZERO
var cam_drag_clock: float = 0.0
var orbit_key_speed: float = 0.0
var cam_tween: Tween = null
var pinch_start_mid := Vector2.ZERO
var pinch_start_dist: float = 0.0
var pinch_start_clock: float = 0.0
var pinch_tilt_mode: bool = false
var pinch_last_mid := Vector2.ZERO
var capture_path: String = ""
var no_save: bool = false
var sfx := AudioStreamPlayer.new()
var sfx_pool: Array[AudioStreamPlayer] = []
var sfx_index: int = 0
var sfx_cache: Dictionary = {}
var wind := AudioStreamPlayer.new()
var moon: MeshInstance3D
var motes: CPUParticles3D
var clouds: Array[MeshInstance3D] = []
var cricket_in: float = 3.0
const DAY_LENGTH := 480.0
var day_blend: float = 0.0
var last_blend: float = -1.0
var cycle_offset: float = 0.0
var alarm_pulse := ColorRect.new()
var sun_elev: float = -58.0
var ao_cache: Dictionary = {}
var carry_materials: Dictionary = {}
var carry_sack_mesh: SphereMesh = null
var ui: VillageUI
var left_dock := PanelContainer.new()
var left_content := VBoxContainer.new()
var resource_stack := PanelContainer.new()
var resource_rows: Dictionary = {}
var income_labels: Dictionary = {}        # resource -> the "+42/min" label beside its amount
var income_now: Dictionary = {}           # resource -> {source: amount a minute}, from _income_per_minute()
var income_shown: Dictionary = {}         # resource -> whole amount a minute last shown, to spot a rise
var income_clock_msec: int = -100000
const INCOME_REFRESH_MSEC: int = 1000
const INCOME_COLOR := Color("a8c98a")
const INCOME_RISE_COLOR := Color("d8f5b0")
var offline_card: PanelContainer = null   # "While you were away" card, built on first use
var offline_veil: ColorRect = null
var offline_earned: Dictionary = {}       # resource -> amount waiting on the card's Collect
var offline_seconds: float = 0.0
var focus_lost_unix: float = 0.0
var resource_bars: Dictionary = {}
var research_buttons: Dictionary = {}
var research_sheet_buttons: Dictionary = {}
var quest_label := Label.new()
var research_label := Label.new()
var build_cards: Dictionary = {}
var build_category_order: Array[String] = []
var workers_button: Button
var nav: HBoxContainer
var nav_shop: Button
var nav_attack: Button
var more_button: Button
var collect_all_button: Button
var collect_glow: bool = false
var repair_all_button: Button
var repair_glow: bool = false
var nav_compact: bool = false
var nav_sideways: bool = false
var resource_stack_box: VBoxContainer = null
var nav_plate: StyleBox = null
var inspect_collect: Button
var inspect_upgrade: Button
var path_button: Button
var research_button: Button
var row_upgrade_button: Button
var more_pave_button: Button
var more_chronicle_button: Button
var more_tech_button: Button
var more_frontier_button: Button
var more_board_button: Button
var more_doctrine_button: Button
var welcome_help: Label
var combat_banner := Label.new()
var toast := PanelContainer.new()
var toast_label := Label.new()
var repair_hint := PanelContainer.new()
var repair_hint_label := Label.new()
var more_sheet := PanelContainer.new()
var road_layer := Node3D.new()
var road_dirt := MeshInstance3D.new()
var road_stone := MeshInstance3D.new()
var road_revision: int = -2
var road_cells: int = 0
var ground_parts: Array[MeshInstance3D] = []
var effect_nodes: Array[Node] = []
var collect_pops: Array[Dictionary] = []   # live collect pops: {resource, amount, label, tween, born}
var effect_tweens: Array[Tween] = []
var capture_catalog: bool = false
var capture_showcase: bool = false
var capture_panel: String = ""
var research_list := VBoxContainer.new()
# --- Manor Chronicle surfaces -------------------------------------------------
var tech_branch: String = ""
var banner_panel := PanelContainer.new()
var banner_row := HBoxContainer.new()
var banner_label: Label
var banner_left: float = 0.0
var story_banner: Control
var title_label: Label
var crest_label: Label
var pop_label: Label
var level_bar: ProgressBar
var horn_label: Label
var objective_label: Label
var tech_node_buttons: Dictionary = {}
var mission_rows: Array[Dictionary] = []
var shown_mission: String = ""
var mentor_enabled: bool = true
var mentor_button: Button
var mentor_hint: Label
var reset_dialog := ConfirmationDialog.new()
var reset_was_paused: bool = false
var tech_summary: Label
var needs_label: Label
var needs_summary: Label
var hud_root: Control
var battle_view: Node3D
var soundscape: Node
var ambience: Node3D
var legacy = Legacy.new()
var renew_armed: bool = false
var expedition_region: String = ""
var expedition_crew: Array[int] = []
var expedition_launch: Button
var expedition_feedback: Label
var contract_views: Dictionary = {}
var shown_board_seed: int = -1
var expansion := Expansion.new()


func _ready() -> void:
	sim.paused = true
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture_path = arg.trim_prefix("--capture=")
			no_save = true
		if arg == "--no-save":
			no_save = true
		if arg == "--day":
			cycle_offset = 0.775 * DAY_LENGTH
		if arg == "--catalog": capture_catalog = true
		if arg == "--showcase": capture_showcase = true
		if arg.begins_with("--ui="): capture_panel = arg.trim_prefix("--ui=")
	var parsed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/catalog.json"))
	for entry: Dictionary in parsed["assets"]:
		catalog[entry["asset"]] = entry
	if not no_save and (FileAccess.file_exists(save_path) or FileAccess.file_exists(save_path + ".bak")):
		save_blocked = not sim.load_game(save_path)
	ui = UI.new()
	ui.name = "VillageUI"
	add_child(ui)
	ui.thumbnail_ready.connect(_apply_thumbnail)
	add_child(building_layer)
	add_child(actor_layer)
	burst_pool.name = "CombatBursts"
	add_child(burst_pool)
	add_child(ghost_layer)
	add_child(details)
	details.setup_warnings(self)
	add_child(music)
	music.set_enabled(false)
	_ground()
	expansion.setup(self, MAP_ORIGIN, TILE, (ground_parts[0].material_override as StandardMaterial3D).albedo_texture)
	_haunted_outskirts()
	_setup_roads()
	_lighting()
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	camera.far = 250
	_load_settings()
	if not no_save:
		legacy.load_from()
	_camera_update()
	_setup_marker()
	_build_grid()
	_sync_expansion(false)
	_setup_audio()
	soundscape = Soundscape.new()
	soundscape.name = "Soundscape"
	add_child(soundscape)
	soundscape.setup(self)
	ambience = Ambience.new()
	ambience.name = "Ambience"
	add_child(ambience)
	ambience.setup(self)
	_ui()
	_rebuild_buildings()
	_update_actors(0)
	_update_roads()
	_refresh_hud()
	get_viewport().size_changed.connect(_layout_ui)
	if not get_window().size_changed.is_connected(_layout_ui):
		get_window().size_changed.connect(_layout_ui)
	_layout_ui()
	if not capture_path.is_empty():
		_enter_village()
		if capture_showcase: _showcase()
		if capture_catalog: _open_panel("build")
		if not capture_panel.is_empty():
			_seed_capture_panel()
			_open_panel(capture_panel)
		_capture()


# Capture-only fixture so the Manor screens can be verified visually without a
# player's save. Never runs during normal play.
func _seed_capture_panel() -> void:
	sim.resources["wood"] = 4000
	sim.resources["food"] = 900
	sim.resources["gold"] = 600
	sim.xp = 1500
	sim.chronicle.act = 3
	sim.living.insight = 180
	sim.living.discoveries.assign(["stoneworking", "road_masonry", "moon_orchards"])
	sim.chronicle.grant_many(sim.chronicle.node("road_masonry").get("unlocks", []), "research:road_masonry")
	sim.chronicle.grant("watchfire", "test")
	sim.build("watchfire", 6, 2)
	for unit in [1.0, 2.0]:
		sim.tick(unit * 0.05)
	sim.raid_warning = true
	sim.raid_active = true
	sim.chronicle.queue_banner("Rue the turncloak", "The eastern road has gone quiet. Send a Wayfinder beyond the wall.")


func world_position(tile: Vector2, height: float = 0) -> Vector3:
	return MAP_ORIGIN + Vector3(tile.x * TILE, height, tile.y * TILE)


func _load_settings() -> void:
	if FileAccess.file_exists(SETTINGS_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
		if parsed is Dictionary:
			if (parsed as Dictionary).has("show_grid"):
				show_grid = bool((parsed as Dictionary)["show_grid"])
			if (parsed as Dictionary).has("sound"):
				sound = bool((parsed as Dictionary)["sound"])
			if (parsed as Dictionary).has("battery_saver"):
				battery_saver = bool((parsed as Dictionary)["battery_saver"])
			if (parsed as Dictionary).has("shadows_on"):
				shadows_on = bool((parsed as Dictionary)["shadows_on"])
			if parsed.get("mentor_enabled") is bool:
				mentor_enabled = parsed["mentor_enabled"]
			if str(parsed.get("quality", "")) in QUALITY_LEVELS:
				quality = str(parsed["quality"])
	_apply_power_settings()


# Safe JSON write shared by the realm/town saves, mirroring the village save:
# validate the payload round-trips, write beside the old file, read it back,
# rotate the old file to .bak, then rename into place. An existing file that
# no longer parses is never overwritten.
static func safe_write_json(path: String, data: Dictionary) -> bool:
	var text: String = JSON.stringify(data)
	if not JSON.parse_string(text) is Dictionary:
		return false
	if FileAccess.file_exists(path):
		var existing: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not existing is Dictionary:
			return false
	var tmp_path: String = path + ".tmp"
	var bak_path: String = path + ".bak"
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error != OK or FileAccess.get_file_as_string(tmp_path) != text:
		DirAccess.remove_absolute(tmp_path)
		return false
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(bak_path):
			DirAccess.remove_absolute(bak_path)
		if DirAccess.rename_absolute(path, bak_path) != OK:
			DirAccess.remove_absolute(tmp_path)
			return false
	if DirAccess.rename_absolute(tmp_path, path) != OK:
		if not FileAccess.file_exists(path) and FileAccess.file_exists(bak_path):
			DirAccess.rename_absolute(bak_path, path)
		return false
	return true


# First parseable save dictionary at path, else its .bak, else {}.
static func safe_read_json(path: String) -> Dictionary:
	for candidate in [path, path + ".bak"]:
		if FileAccess.file_exists(candidate):
			var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(candidate))
			if value is Dictionary:
				return value
	return {}


func _save_settings() -> void:
	if no_save:
		return
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"show_grid": show_grid, "sound": sound, "battery_saver": battery_saver, "shadows_on": shadows_on, "mentor_enabled": mentor_enabled, "quality": quality}))


func _apply_power_settings() -> void:
	Engine.max_fps = 30 if battery_saver else 0
	# Re-gate glow/vignette with quality/battery (single grade owner).
	Atmosphere.apply(self, environment)
	sun.shadow_enabled = shadows_on
	get_viewport().scaling_3d_scale = 0.75 if quality_level() == "low" else 1.0
	# MSAA 2x on Medium/High only; Low (and battery phones) keep it off.
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if quality_level() == "low" or battery_saver else Viewport.MSAA_2X
	if is_instance_valid(quality_button):
		quality_button.text = _quality_text()
	device_tuned = false
	if is_instance_valid(power_button):
		power_button.text = "Battery saver: On" if battery_saver else "Battery saver: Off"
	if is_instance_valid(shadow_button):
		shadow_button.text = "Shadows: On" if shadows_on else "Shadows: Off"


func _toggle_power() -> void:
	battery_saver = not battery_saver
	_save_settings()
	_apply_power_settings()
	sim.notice = "Battery saver on / 30 fps" if battery_saver else "Battery saver off / full fps"


func _on_phone() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")


# The level in force: "auto" resolves to Medium on phones and High elsewhere.
func quality_level() -> String:
	if quality == "auto":
		return "medium" if _on_phone() else "high"
	return quality


# True when the lighter effect set should be used (Low or Medium quality, or battery saver).
func _quality_lite() -> bool:
	return low_power or battery_saver or quality_level() != "high"


func _quality_text() -> String:
	var level: String = quality_level().capitalize()
	return "Quality: Auto (%s)" % level if quality == "auto" else "Quality: %s" % level


func _cycle_quality() -> void:
	quality = QUALITY_LEVELS[(QUALITY_LEVELS.find(quality) + 1) % QUALITY_LEVELS.size()]
	var level: String = quality_level()
	shadows_on = level != "low"
	# High lifts the lighter phone effects at once; going lighter applies now and fully on the next start.
	low_power = false if level == "high" else low_power
	_save_settings()
	_apply_power_settings()
	sim.notice = "%s · terrain and realm detail follow on the next start." % _quality_text()


func _refresh_fps(delta: float) -> void:
	if fps_label == null or not is_instance_valid(fps_label) or not fps_label.is_visible_in_tree():
		return
	fps_clock -= delta
	if fps_clock > 0.0:
		return
	fps_clock = 0.5
	fps_label.text = "Frame rate: %d fps · %s" % [int(Engine.get_frames_per_second()), quality_level().capitalize()]


func _toggle_shadows() -> void:
	shadows_on = not shadows_on
	_save_settings()
	_apply_power_settings()


func _build_grid() -> void:
	# 20x16 tile grid overlay plus claimed expansion plots, toggleable from Settings. One line mesh.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	var col := Color(0.91, 0.86, 0.75, 0.045)
	for gx in 21:
		_add_grid_line(st, Vector2(gx, 0), Vector2(gx, 16), col)
	for gz in 17:
		_add_grid_line(st, Vector2(0, gz), Vector2(20, gz), col)
	for id: String in sim.expansions:
		var rect: Rect2i = Sim.EXPANSION_PLOTS[id]["rect"]
		for gx in range(rect.position.x, rect.end.x + 1):
			_add_grid_line(st, Vector2(gx, rect.position.y), Vector2(gx, rect.end.y), col)
		for gz in range(rect.position.y, rect.end.y + 1):
			_add_grid_line(st, Vector2(rect.position.x, gz), Vector2(rect.end.x, gz), col)
	grid_layer.mesh = st.commit()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_receive_shadows = true
	grid_material = material
	grid_layer.material_override = material
	grid_layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grid_layer.visible = show_grid
	if grid_layer.get_parent() == null:
		add_child(grid_layer)


func _add_grid_line(st: SurfaceTool, a: Vector2, b: Vector2, col: Color) -> void:
	st.set_color(col)
	st.set_normal(Vector3.UP)
	st.add_vertex(world_position(a, 0.025))
	st.set_color(col)
	st.set_normal(Vector3.UP)
	st.add_vertex(world_position(b, 0.025))


func _toggle_grid() -> void:
	show_grid = not show_grid
	grid_layer.visible = show_grid
	_save_settings()
	if is_instance_valid(grid_button):
		grid_button.text = "Grid: On" if show_grid else "Grid: Off"


func _box(size: Vector3, at: Vector3, color: Color, parent: Node = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	node.material_override = material
	node.position = at
	if parent == null:
		parent = self
	parent.add_child(node)
	return node


func _haunted_outskirts() -> void:
	var outskirts := Node3D.new()
	outskirts.name = "HauntedOutskirts"
	add_child(outskirts)
	for location: Vector3 in [Vector3(-52, 0, -30), Vector3(52, 0, 30), Vector3(-52, 0, 26)]:
		var ruin := Node3D.new()
		ruin.position = location
		ruin.rotation.y = location.x * 0.025
		outskirts.add_child(ruin)
		var stone := Color("5c6370")
		_box(Vector3(0.7, 2.4, 0.7), Vector3(-1, 1.2, 0), stone, ruin)
		_box(Vector3(0.7, 2.4, 0.7), Vector3(1, 1.2, 0), stone, ruin)
		_box(Vector3(2.7, 0.6, 0.7), Vector3(0, 2.7, 0), stone.lightened(0.05), ruin)
		for slot in 3:
			var grave := Vector3(float(slot - 1) * 1.9, 0, 2.0 + slot * 0.3)
			_box(Vector3(0.8, 0.14, 1.6), grave + Vector3(0, 0.07, 0.4), stone.darkened(0.1), ruin)
			_box(Vector3(0.6, 0.95, 0.25), grave + Vector3(0, 0.475, -0.25), stone, ruin)


func _ground() -> void:
	ground_parts.clear()
	ground_parts.append(_box(Vector3(40, 0.32, 32), Vector3(0, -0.16, 0), Color("4d6038")))
	# 128px seamless FastNoiseLite grass (2 octaves) remapped to 0.88-1.06, plus a ~3% tone step per 20x16 tile.
	var grass_noise := FastNoiseLite.new()
	grass_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	grass_noise.frequency = 0.07
	grass_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	grass_noise.fractal_octaves = 2
	grass_noise.seed = 3
	var grass_source := grass_noise.get_seamless_image(128, 128)
	var noise_min := INF
	var noise_max := -INF
	for y in 128:
		for x in 128:
			var sample: float = grass_source.get_pixel(x, y).r
			noise_min = minf(noise_min, sample)
			noise_max = maxf(noise_max, sample)
	var noise_span: float = maxf(noise_max - noise_min, 0.0001)
	var grass := Image.create(128, 128, false, Image.FORMAT_RGB8)
	for y in 128:
		for x in 128:
			var sample: float = (grass_source.get_pixel(x, y).r - noise_min) / noise_span
			var tile_tone: float = 1.015 if (int(x * 20.0 / 128.0) + int(y * 16.0 / 128.0)) % 2 == 0 else 0.985
			var value: float = clampf(lerpf(0.88, 1.06, sample) * tile_tone, 0.0, 1.0)
			grass.set_pixel(x, y, Color(value, value, value))
	ground_parts[0].material_override.albedo_texture = ImageTexture.create_from_image(grass)
	# Soil band under the slab and a thin lighter lip on the top edge, so the map reads as a diorama chunk.
	ground_parts.append(_box(Vector3(40, 0.5, 32), Vector3(0, -0.55, 0), Color("4a3a2a")))
	var lip_color := Color("6f8553")
	for x in [-20.1, 20.1]:
		ground_parts.append(_box(Vector3(0.5, 0.05, 32.0), Vector3(x, 0.025, 0), lip_color))
	for z in [-16.1, 16.1]:
		ground_parts.append(_box(Vector3(40.0, 0.05, 0.5), Vector3(0, 0.025, z), lip_color))
	for x in [-20.2, 20.2]:
		ground_parts.append(_box(Vector3(0.4, 0.7, 32.8), Vector3(x, -0.35, 0), Color("243529")))
	for z in [-16.2, 16.2]:
		ground_parts.append(_box(Vector3(40, 0.7, 0.4), Vector3(0, -0.35, z), Color("243529")))
	# The fixed cross path strips are gone; worn ground is drawn from living.cells instead.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for index in 35:
		var x: float = rng.randf_range(-19, 19)
		var z: float = rng.randf_range(-15, 15)
		if absf(x) < 14 and absf(z) < 11:
			continue
		ground_parts.append(_box(Vector3(0.3, 0.12, 0.3), Vector3(x, 0.06, z), Color("65745a")))
	var patch_rng := RandomNumberGenerator.new()
	patch_rng.seed = 19
	var green_tones: Array[Color] = [Color(0.30, 0.38, 0.22), Color(0.25, 0.35, 0.21), Color(0.36, 0.44, 0.26)]
	var dry_tones: Array[Color] = [Color(0.47, 0.42, 0.26), Color(0.42, 0.38, 0.24)]
	var patch_fade := UI.soft_disc_texture()
	for index in 34:
		var shade: float = patch_rng.randf_range(-0.05, 0.05)
		var is_dry: bool = patch_rng.randf() < 0.2
		var palette: Array[Color] = dry_tones if is_dry else green_tones
		var tone: Color = palette[patch_rng.randi() % palette.size()]
		var disc := MeshInstance3D.new()
		var disc_mesh := PlaneMesh.new()
		disc_mesh.size = Vector2(2.0, 2.0)
		disc.mesh = disc_mesh
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Soft radial fade instead of a hard cylinder edge, so patches blend into the grass.
		var disc_material := StandardMaterial3D.new()
		disc_material.albedo_color = Color(tone.r + shade, tone.g + shade, tone.b + shade * 0.6, 0.8)
		disc_material.albedo_texture = patch_fade
		disc_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		disc_material.roughness = 0.95
		disc.material_override = disc_material
		disc.position = Vector3(patch_rng.randf_range(-16.5, 16.5), 0.004 + index * 0.0004, patch_rng.randf_range(-13.0, 13.0))
		disc.scale = Vector3(patch_rng.randf_range(1.2, 3.2), 1.0, patch_rng.randf_range(1.0, 2.4))
		disc.rotation.y = patch_rng.randf_range(0.0, TAU)
		add_child(disc)
		ground_parts.append(disc)
	# ~40 small grass tufts as one MultiMesh (per-instance color), same placement rule as the pebbles.
	var tuft_rng := RandomNumberGenerator.new()
	tuft_rng.seed = 29
	var tuft_xforms: Array[Transform3D] = []
	var tuft_colors: Array[Color] = []
	while tuft_xforms.size() < 40:
		var x: float = tuft_rng.randf_range(-19, 19)
		var z: float = tuft_rng.randf_range(-15, 15)
		if absf(x) < 14 and absf(z) < 11:
			continue
		var tuft_basis := Basis(Vector3.UP, tuft_rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * tuft_rng.randf_range(0.7, 1.4))
		tuft_xforms.append(Transform3D(tuft_basis, Vector3(x, 0.1, z)))
		tuft_colors.append(Color("5f7448").darkened(tuft_rng.randf_range(0.0, 0.2)))
	var tuft_mesh := CylinderMesh.new()
	tuft_mesh.top_radius = 0.0
	tuft_mesh.bottom_radius = 0.12
	tuft_mesh.height = 0.22
	tuft_mesh.radial_segments = 4
	var tuft_material := StandardMaterial3D.new()
	tuft_material.roughness = 0.95
	tuft_material.vertex_color_use_as_albedo = true
	# Not appended to ground_parts: that array is typed Array[MeshInstance3D].
	_add_multimesh(tuft_mesh, tuft_material, tuft_xforms, tuft_colors, self, false)
	_scenery()


func _add_multimesh(mesh: Mesh, material: Material, transforms: Array, colors: Array, parent: Node, casts_shadow: bool) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = not colors.is_empty()
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform(index, transforms[index])
		if multimesh.use_colors:
			multimesh.set_instance_color(index, colors[index])
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func _scenery() -> void:
	var scenery := Node3D.new()
	scenery.name = "Scenery"
	add_child(scenery)
	_box(Vector3(76, 0.5, 64), Vector3(0, -0.80, 0), Color("34452a"), scenery)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var pine_tones: Array[Color] = [Color("2b4a2e"), Color("264128"), Color("35532f")]
	var round_tones: Array[Color] = [Color("2f4f2c"), Color("3d5e33"), Color("283f27")]
	var shrub_tones: Array[Color] = [Color("3a5630"), Color("4a6236"), Color("33502c")]
	var rock_tones: Array[Color] = [Color("5e5d55"), Color("6f6a5e"), Color("54534d")]
	var trunk_xforms: Array[Transform3D] = []
	var pine_xforms: Array[Transform3D] = []
	var pine_colors: Array[Color] = []
	var round_xforms: Array[Transform3D] = []
	var round_colors: Array[Color] = []
	var shrub_xforms: Array[Transform3D] = []
	var shrub_colors: Array[Color] = []
	var rock_xforms: Array[Transform3D] = []
	var rock_colors: Array[Color] = []
	# About 60% of trees land in a ring just outside the exclusion zone, so the map edge reads denser.
	while pine_xforms.size() + round_xforms.size() < 140:
		var near_edge: bool = rng.randf() < 0.6
		var x: float = rng.randf_range(-46.0, 46.0) if near_edge else rng.randf_range(-50.0, 50.0)
		var z: float = rng.randf_range(-42.0, 42.0) if near_edge else rng.randf_range(-46.0, 46.0)
		if absf(x) < 41.5 and absf(z) < 37.5:
			continue
		var tree_scale: float = rng.randf_range(0.8, 1.5)
		var tree_basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * tree_scale)
		var tree_xform := Transform3D(tree_basis, Vector3(x, -0.55, z))
		trunk_xforms.append(tree_xform * Transform3D(Basis(), Vector3(0, 0.45, 0)))
		if rng.randf() < 0.5:
			pine_xforms.append(tree_xform)
			pine_colors.append(pine_tones[rng.randi() % pine_tones.size()].darkened(rng.randf_range(0.0, 0.12)))
		else:
			round_xforms.append(tree_xform * Transform3D(Basis(), Vector3(0, 1.55, 0)))
			round_colors.append(round_tones[rng.randi() % round_tones.size()].darkened(rng.randf_range(0.0, 0.12)))
	while shrub_xforms.size() < 38:
		var x: float = rng.randf_range(-50.0, 50.0)
		var z: float = rng.randf_range(-46.0, 46.0)
		if absf(x) < 41.5 and absf(z) < 37.5:
			continue
		var shrub_basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.7, 1.3))
		shrub_xforms.append(Transform3D(shrub_basis, Vector3(x, -0.34, z)))
		shrub_colors.append(shrub_tones[rng.randi() % shrub_tones.size()].darkened(rng.randf_range(0.0, 0.12)))
	while rock_xforms.size() < 32:
		var x: float = rng.randf_range(-50.0, 50.0)
		var z: float = rng.randf_range(-46.0, 46.0)
		if absf(x) < 41.5 and absf(z) < 37.5:
			continue
		var rock_basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(rng.randf_range(0.7, 1.4), rng.randf_range(0.6, 1.0), rng.randf_range(0.7, 1.4)))
		rock_xforms.append(Transform3D(rock_basis, Vector3(x, -0.52, z)))
		rock_colors.append(rock_tones[rng.randi() % rock_tones.size()].darkened(rng.randf_range(0.0, 0.12)))
	# One MultiMeshInstance3D per mesh type. Foliage/rock colors come from instance colors.
	var tint_material := StandardMaterial3D.new()
	tint_material.roughness = 0.9
	tint_material.vertex_color_use_as_albedo = true
	var trunk_material := StandardMaterial3D.new()
	trunk_material.albedo_color = Color("4a3524")
	trunk_material.roughness = 0.95
	var trunk_mesh := BoxMesh.new()
	trunk_mesh.size = Vector3(0.28, 0.9, 0.28)
	_add_multimesh(trunk_mesh, trunk_material, trunk_xforms, [], scenery, true)
	# Tall pine: three stacked cones merged into one mesh.
	var pine_st := SurfaceTool.new()
	pine_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tier in 3:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.9 - tier * 0.24
		cone.height = 1.0 - tier * 0.1
		cone.radial_segments = 6
		pine_st.append_from(cone, 0, Transform3D(Basis(), Vector3(0, 0.9 + tier * 0.5, 0)))
	_add_multimesh(pine_st.commit(), tint_material, pine_xforms, pine_colors, scenery, true)
	# Round bushy tree: low-poly squashed sphere crown.
	var round_mesh := SphereMesh.new()
	round_mesh.radius = 0.85
	round_mesh.height = 1.6
	round_mesh.radial_segments = 7
	round_mesh.rings = 4
	_add_multimesh(round_mesh, tint_material, round_xforms, round_colors, scenery, true)
	var shrub_mesh := SphereMesh.new()
	shrub_mesh.radius = 0.42
	shrub_mesh.height = 0.5
	shrub_mesh.radial_segments = 6
	shrub_mesh.rings = 3
	_add_multimesh(shrub_mesh, tint_material, shrub_xforms, shrub_colors, scenery, false)
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.28
	rock_mesh.height = 0.22
	rock_mesh.radial_segments = 5
	rock_mesh.rings = 3
	_add_multimesh(rock_mesh, tint_material, rock_xforms, rock_colors, scenery, false)
	var glow_ramp := Gradient.new()
	glow_ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	glow_ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var glow_material := StandardMaterial3D.new()
	glow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	glow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow_material.disable_receive_shadows = true
	glow_material.vertex_color_use_as_albedo = true
	glow_material.albedo_color = Color("ffffff")
	var glow_core := Gradient.new()
	glow_core.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	glow_core.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0)])
	var glow_texture := GradientTexture2D.new()
	glow_texture.gradient = glow_core
	glow_texture.fill = GradientTexture2D.FILL_RADIAL
	glow_texture.fill_from = Vector2(0.5, 0.5)
	glow_texture.fill_to = Vector2(1.0, 0.5)
	glow_texture.width = 64
	glow_texture.height = 64
	glow_material.albedo_texture = glow_texture
	var glow_quad := QuadMesh.new()
	glow_quad.size = Vector2(0.42, 0.42)
	glow_quad.material = glow_material
	fireflies = CPUParticles3D.new()
	fireflies.name = "Fireflies"
	fireflies.mesh = glow_quad
	fireflies.amount = 70
	fireflies.lifetime = 7.0
	fireflies.preprocess = 7.0
	fireflies.local_coords = false
	fireflies.position = Vector3(0, 1.6, 0)
	fireflies.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fireflies.emission_box_extents = Vector3(19, 1.4, 15)
	fireflies.direction = Vector3(0, 1, 0)
	fireflies.spread = 180.0
	fireflies.gravity = Vector3.ZERO
	fireflies.initial_velocity_min = 0.15
	fireflies.initial_velocity_max = 0.55
	fireflies.scale_amount_min = 0.7
	fireflies.scale_amount_max = 1.4
	fireflies.color_ramp = glow_ramp
	fireflies.color = Color("c9f070")
	fireflies.visible = night
	scenery.add_child(fireflies)
	var mist_ramp := Gradient.new()
	mist_ramp.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	mist_ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var mist_core := Gradient.new()
	mist_core.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	mist_core.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	var mist_texture := GradientTexture2D.new()
	mist_texture.gradient = mist_core
	mist_texture.fill = GradientTexture2D.FILL_RADIAL
	mist_texture.fill_from = Vector2(0.5, 0.5)
	mist_texture.fill_to = Vector2(1.0, 0.5)
	mist_texture.width = 128
	mist_texture.height = 128
	var mist_material := StandardMaterial3D.new()
	mist_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mist_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mist_material.vertex_color_use_as_albedo = true
	mist_material.albedo_texture = mist_texture
	mist_material.albedo_color = Color(0.62, 0.7, 0.85, 0.8)
	mist_material.disable_receive_shadows = true
	var mist_quad := QuadMesh.new()
	mist_quad.size = Vector2(8, 8)
	mist_quad.material = mist_material
	mist = CPUParticles3D.new()
	mist.name = "Mist"
	mist.mesh = mist_quad
	mist.amount = 22
	mist.lifetime = 20.0
	mist.preprocess = 20.0
	mist.local_coords = false
	mist.position = Vector3(0, 0.5, 0)
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	mist.emission_box_extents = Vector3(21, 0.1, 17)
	mist.direction = Vector3(1, 0, 0.3)
	mist.spread = 25.0
	mist.gravity = Vector3.ZERO
	mist.initial_velocity_min = 0.25
	mist.initial_velocity_max = 0.5
	mist.scale_amount_min = 0.7
	mist.scale_amount_max = 1.3
	mist.color_ramp = mist_ramp
	mist.visible = night
	scenery.add_child(mist)
	var star_image := Image.create(1024, 1024, false, Image.FORMAT_RGBA8)
	star_image.fill(Color(0, 0, 0, 0))
	var star_rng := RandomNumberGenerator.new()
	star_rng.seed = 77
	for star_index in 150:
		var sx: int = star_rng.randi_range(2, 1021)
		var sy: int = star_rng.randi_range(2, 1021)
		var bright: float = star_rng.randf_range(0.5, 1.0)
		var tint: Color = Color(0.85, 0.9, 1.0).lerp(Color(1.0, 0.95, 0.8), star_rng.randf())
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var falloff: float = 1.0 if dx == 0 and dy == 0 else (0.55 if dx == 0 or dy == 0 else 0.3)
				star_image.set_pixel(sx + dx, sy + dy, Color(tint.r, tint.g, tint.b, bright * falloff))
	star_image.generate_mipmaps()
	var star_material := StandardMaterial3D.new()
	star_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	star_material.albedo_texture = ImageTexture.create_from_image(star_image)
	star_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	star_material.uv1_scale = Vector3(10, 10, 1)
	star_material.disable_fog = true
	star_material.disable_receive_shadows = true
	var star_plane := PlaneMesh.new()
	star_plane.size = Vector2(400, 400)
	stars = MeshInstance3D.new()
	stars.name = "Stars"
	stars.mesh = star_plane
	stars.material_override = star_material
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stars.position = Vector3(0, -9.0, 0)
	stars.visible = night
	scenery.add_child(stars)
	rain_material = StandardMaterial3D.new()
	rain_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rain_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rain_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	rain_material.billboard_keep_scale = true
	rain_material.albedo_color = Color(0.75, 0.85, 1.0, 0.0)
	rain_material.disable_receive_shadows = true
	var rain_quad := QuadMesh.new()
	rain_quad.size = Vector2(0.035, 0.6)
	rain_quad.material = rain_material
	rain = CPUParticles3D.new()
	rain.name = "Rain"
	rain.mesh = rain_quad
	rain.amount = 500
	rain.lifetime = 0.85
	rain.preprocess = 1.0
	rain.local_coords = false
	rain.position = Vector3(0, 12, 0)
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(34, 0.2, 28)
	rain.direction = Vector3(0.15, -1, 0.05)
	rain.spread = 2.0
	rain.gravity = Vector3(0, -26, 0)
	rain.initial_velocity_min = 3.0
	rain.initial_velocity_max = 5.0
	rain.emitting = false
	rain.visible = false
	scenery.add_child(rain)
	# Rain ripples: a handful of looping ground rings, cheaper than splash
	# particles and shared with the pond-ripple look. Hidden unless raining.
	var ring_rng := RandomNumberGenerator.new()
	ring_rng.seed = 97
	for i in 6:
		var band := TorusMesh.new()
		band.inner_radius = 0.42
		band.outer_radius = 0.5
		band.rings = 16
		band.ring_segments = 6
		var ring_material := StandardMaterial3D.new()
		ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring_material.albedo_color = Color(0.75, 0.85, 0.95, 0.5)
		ring_material.disable_receive_shadows = true
		var ripple := MeshInstance3D.new()
		ripple.mesh = band
		ripple.material_override = ring_material
		ripple.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ripple.position = Vector3(ring_rng.randf_range(-18.0, 18.0), 0.06, ring_rng.randf_range(-14.0, 14.0))
		ripple.visible = false
		scenery.add_child(ripple)
		rain_rings.append(ripple)
		var swell := ripple.create_tween().set_loops()
		swell.tween_interval(0.45 * i)
		swell.set_parallel(true)
		swell.tween_property(ripple, "scale", Vector3.ONE * 1.6, 1.8).from(Vector3.ONE * 0.5)
		swell.tween_property(ring_material, "albedo_color:a", 0.0, 1.8).from(0.5)
	# Finished-game sky: a low moon with halo, day motes, drifting cloud
	# shadows. All share the UI soft-disc texture; zero new assets.
	var disc := UI.soft_disc_texture()
	var moon_material := StandardMaterial3D.new()
	moon_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	moon_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	moon_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	moon_material.albedo_color = Color(0.91, 0.93, 0.97, 1.0)
	moon_material.disable_fog = true
	moon_material.disable_receive_shadows = true
	var moon_quad := QuadMesh.new()
	moon_quad.size = Vector2(7, 7)
	moon_quad.material = moon_material
	moon = MeshInstance3D.new()
	moon.name = "Moon"
	moon.mesh = moon_quad
	moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	moon.position = Vector3(30, 32, -46)
	moon.visible = night
	scenery.add_child(moon)
	var halo_material := StandardMaterial3D.new()
	halo_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	halo_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_material.albedo_texture = disc
	halo_material.albedo_color = Color(0.55, 0.62, 0.8, 0.3)
	halo_material.disable_fog = true
	halo_material.disable_receive_shadows = true
	var halo_quad := QuadMesh.new()
	halo_quad.size = Vector2(20, 20)
	halo_quad.material = halo_material
	var halo := MeshInstance3D.new()
	halo.name = "MoonHalo"
	halo.mesh = halo_quad
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.position = moon.position
	halo.visible = night
	scenery.add_child(halo)
	moon.set_meta("halo", halo)
	var mote_material := StandardMaterial3D.new()
	mote_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mote_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mote_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mote_material.albedo_texture = disc
	mote_material.albedo_color = Color(1.0, 0.94, 0.72, 1.0)
	mote_material.disable_receive_shadows = true
	var mote_quad := QuadMesh.new()
	mote_quad.size = Vector2(0.22, 0.22)
	mote_quad.material = mote_material
	motes = CPUParticles3D.new()
	motes.name = "DayMotes"
	motes.mesh = mote_quad
	motes.amount = 26
	motes.lifetime = 9.0
	motes.preprocess = 9.0
	motes.local_coords = false
	motes.position = Vector3(0, 1.4, 0)
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(19, 1.2, 15)
	motes.direction = Vector3(0, 1, 0)
	motes.spread = 180.0
	motes.gravity = Vector3.ZERO
	motes.initial_velocity_min = 0.1
	motes.initial_velocity_max = 0.3
	motes.scale_amount_min = 0.5
	motes.scale_amount_max = 1.0
	motes.color = Color(1, 0.96, 0.8, 0.4)
	motes.visible = not night
	scenery.add_child(motes)
	var cloud_material := StandardMaterial3D.new()
	cloud_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cloud_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cloud_material.albedo_texture = disc
	cloud_material.albedo_color = Color(0.16, 0.2, 0.28, 0.42)
	cloud_material.disable_receive_shadows = true
	for i in 3:
		var shade := MeshInstance3D.new()
		shade.name = "CloudShade%d" % i
		var shade_quad := QuadMesh.new()
		shade_quad.size = Vector2(30 + i * 6.0, 15 + i * 2.5)
		shade_quad.material = cloud_material
		shade.mesh = shade_quad
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shade.rotation_degrees = Vector3(-90, 0, 15 * i)
		shade.position = Vector3(-30 + i * 22.0, 0.45 + i * 0.12, -8 + i * 7.0)
		shade.visible = not night
		scenery.add_child(shade)
		clouds.append(shade)


func _setup_roads() -> void:
	add_child(road_layer)
	var dirt := StandardMaterial3D.new()
	dirt.albedo_texture = UI.soft_disc_texture()
	dirt.vertex_color_use_as_albedo = true
	dirt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dirt.cull_mode = BaseMaterial3D.CULL_DISABLED
	dirt.roughness = 1.0
	dirt.render_priority = 1
	road_dirt.material_override = dirt
	road_layer.add_child(road_dirt)
	var cobble := StandardMaterial3D.new()
	cobble.albedo_texture = UI.cobble_texture()
	cobble.vertex_color_use_as_albedo = true
	cobble.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cobble.cull_mode = BaseMaterial3D.CULL_DISABLED
	cobble.roughness = 0.95
	cobble.render_priority = 2
	road_stone.material_override = cobble
	road_layer.add_child(road_stone)


# Two cached meshes, rebuilt only when the living system changes a trail stage.
func _update_roads() -> void:
	if road_revision == sim.living.revision:
		return
	road_revision = sim.living.revision
	var dirt := SurfaceTool.new()
	dirt.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cobble := SurfaceTool.new()
	cobble.begin(Mesh.PRIMITIVE_TRIANGLES)
	road_cells = 0
	var wet: float = 1.0 - 0.38 * rain_level
	for id: Variant in sim.living.cells.keys():
		if road_cells >= ROAD_LIMIT:
			break
		road_cells += 1
		var parts: PackedStringArray = str(id).split(",")
		if parts.size() != 2:
			continue
		var tile := Vector2i(int(parts[0]), int(parts[1]))
		var centre: Vector3 = world_position(Vector2(tile) + Vector2.ONE * 0.5, 0.02)
		var cell: Dictionary = sim.living.cells[id]
		var wear: float = clampf(float(cell.get("wear", 0.0)), 0.0, 1.0)
		if bool(cell.get("stone", false)):
			_road_quad(cobble, centre + Vector3(0, 0.014, 0), Color(0.78 * wet, 0.79 * wet, 0.78 * wet, 1.0))
			continue
		var faint: float = maxf(sim.living.faint_threshold(), 0.0001)
		var strength: float = clampf(wear / faint, 0.0, 1.0)
		var alpha: float = (0.16 + 0.6 * clampf(wear * 1.15, 0.0, 1.0)) * (0.45 + 0.55 * strength)
		_road_quad(dirt, centre, Color(0.45 * wet, 0.39 * wet, 0.3 * wet, alpha))
	road_dirt.mesh = dirt.commit()
	road_stone.mesh = cobble.commit()


func _lighting() -> void:
	var world := WorldEnvironment.new()
	world.environment = environment
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	sky.sky_material = sky_material
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.05
	# Colour grade lives in village_atmosphere.gd (_tune_environment) only.
	add_child(world)
	sun.rotation_degrees = Vector3(-58, -35, 0)
	sun.shadow_enabled = shadows_on
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = _shadow_distance()
	sun.shadow_bias = 0.03
	# No shadow_blur: the Compatibility renderer pays full price for it and the
	# bias-plus-opacity pair already reads soft at this tile scale.
	sun.shadow_opacity = 0.78
	add_child(sun)
	fill.rotation_degrees = Vector3(-14, 95, 0)
	fill.light_color = Color("8fb4e0")
	fill.light_energy = 0.28
	fill.shadow_enabled = false
	add_child(fill)
	Atmosphere.apply(self, environment)
	_apply_lighting()


# Ceiling: fixed 8-minute loop, night-heavy for the Manor mood. Dawn (~36s)
# and dusk (~24s) are smooth blends, not cuts; the day plateau is ~80s.
func _day_blend() -> float:
	var pos: float = fmod(sim.elapsed + cycle_offset, DAY_LENGTH) / DAY_LENGTH
	if pos < 0.55 or pos >= 0.8417:
		return 0.0
	if pos < 0.625:
		return smoothstep(0.55, 0.625, pos)
	if pos < 0.7917:
		return 1.0
	return 1.0 - smoothstep(0.7917, 0.8417, pos)


func _apply_lighting() -> void:
	var b: float = clampf(day_blend, 0.0, 1.0)
	environment.background_color = Color("0c172b").lerp(Color("6fa8d8"), b)
	environment.ambient_light_color = Color("5a6a94").lerp(Color("c9c4b4"), b)
	environment.ambient_light_energy = lerpf(0.34, 0.38, b)
	environment.fog_enabled = true
	environment.fog_light_color = Color("1d2a4a").lerp(Color("cfe4f2"), b)  # locked to sky horizon: no hard slab/sky cut
	# Depth fog, not exponential: the ortho camera sits ~60m out, so exponential
	# fog washed the village itself. Depth fog leaves the village clear and
	# separates the realm/outskirts layers instead.
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_depth_begin = lerpf(85.0, 110.0, b)
	environment.fog_depth_end = lerpf(170.0, 230.0, b)
	environment.fog_sky_affect = lerpf(0.0, 1.0, b)
	# The sky gradient follows the cycle: deep blue night zenith with a lit
	# horizon band, opening to pale blue day.
	sky_material.sky_top_color = Color("0a1122").lerp(Color("3a5570"), b)
	sky_material.sky_horizon_color = Color("1d2a4a").lerp(Color("cfe4f2"), b)
	sky_material.ground_bottom_color = Color("070b14").lerp(Color("5a6350"), b)
	sky_material.ground_horizon_color = Color("111a2e").lerp(Color("93a284"), b)
	# Night key is blue-silver moonlight; lamps/windows stay the warm source.
	sun.light_color = Color("b9c8ff").lerp(Color("fff1d6"), b)
	sun.light_energy = lerpf(0.52, 0.95, b)
	# Sun altitude stays high through night and day but dips through the middle
	# of each dawn/dusk ramp (b ~ 0.35) for the low dramatic side light.
	var dip: float = maxf(0.0, 1.0 - pow(absf(b - 0.35) / 0.3, 2.0))
	sun_elev = -90.0 + 34.0 - 22.0 * dip
	fill.light_energy = lerpf(0.28, 0.36, b)
	if rain_level > 0.0:
		environment.ambient_light_energy *= 1.0 - 0.28 * rain_level
		sun.light_energy *= 1.0 - 0.45 * rain_level
		environment.fog_depth_begin *= 1.0 - 0.35 * rain_level
		environment.fog_depth_end *= 1.0 - 0.35 * rain_level
		environment.fog_light_color = environment.fog_light_color.lerp(Color("5c6b7a"), 0.35 * rain_level)
	var dark: bool = b < 0.5
	if is_instance_valid(fireflies):
		fireflies.visible = dark and not battery_saver
	if is_instance_valid(mist):
		mist.visible = (dark or rain_level > 0.35) and not battery_saver
	if is_instance_valid(stars):
		stars.visible = dark
	if is_instance_valid(moon):
		moon.visible = dark
		if moon.has_meta("halo") and is_instance_valid(moon.get_meta("halo")):
			(moon.get_meta("halo") as MeshInstance3D).visible = dark
	if is_instance_valid(motes):
		motes.visible = not dark
	for shade in clouds:
		if is_instance_valid(shade):
			shade.visible = not dark
	if wind.stream != null:
		wind.volume_db = lerpf(-26.0, -31.0, b)
	_update_light_pool()


# Particle budget (phone-friendly): streaks 500/200, fireflies 70/28,
# mist 22/8 (+14 wet boost), motes 26/14, smoke capped at 8 buildings,
# transient poofs/projectiles capped at 24 nodes, pond + rain rings loop.
func _tune_for_device() -> void:
	device_tuned = true
	if not _quality_lite():
		return
	var caps: Array = [[fireflies, 28], [mist, 8], [rain, 200], [motes, 14]]
	for entry: Array in caps:
		var emitter: CPUParticles3D = entry[0]
		if is_instance_valid(emitter):
			emitter.amount = mini(emitter.amount, int(entry[1]))
	if is_instance_valid(mist):
		mist_base = mist.amount
	low_power = true


func _update_weather(delta: float) -> void:
	if not device_tuned:
		_tune_for_device()
	if not is_instance_valid(rain):
		return
	rain_clock -= delta
	if rain_clock <= 0.0:
		if rain_target > 0.0:
			rain_target = 0.0
			rain_clock = randf_range(110.0, 220.0)
		else:
			rain_target = randf_range(0.55, 1.0)
			rain_clock = randf_range(45.0, 90.0)
	var previous: float = rain_level
	rain_level = move_toward(rain_level, rain_target, delta / 8.0)
	if absf(rain_level - previous) > 0.0001:
		_rain_changed()


func _rain_changed() -> void:
	var active: bool = rain_level > 0.02
	rain.emitting = active
	rain.visible = active
	rain_material.albedo_color = Color(0.75, 0.85, 1.0, clampf(rain_level, 0.0, 1.0) * 0.55)
	if is_instance_valid(mist):
		mist.amount = mist_base + int(14.0 * rain_level)
	if not ground_parts.is_empty() and is_instance_valid(ground_parts[0]):
		(ground_parts[0].material_override as StandardMaterial3D).albedo_color = Color("4d6038").darkened(0.38 * rain_level)
		expansion.tint_ground(Color("4d6038").darkened(0.38 * rain_level))
	for ripple in rain_rings:
		if is_instance_valid(ripple):
			ripple.visible = rain_level > 0.35
	# Wet roads are a shader uniform (village_roads.gd); forcing a road_revision
	# regression here rebuilt both road meshes every frame of the rain ramp.
	_apply_lighting()


func _flicker_lamps() -> void:
	var t: float = Time.get_ticks_msec() / 1000.0
	# Alarm braziers: lamps burn hotter and faster while horns sound.
	var alarm: float = 1.3 if (sim.raid_active or sim.raid_warning) else 1.0
	var tempo: float = 11.0 if (sim.raid_active or sim.raid_warning) else 6.3
	for id in building_views:
		var lamp: OmniLight3D = building_views[id].get("lamp")
		if is_instance_valid(lamp) and lamp.visible:
			var phase: float = float(id) * 1.7
			if lamp.has_meta("forge"):
				# Forge fire: quicker, deeper licks and a bigger glow swell than the steady lamps.
				lamp.light_energy = 1.25 * alarm * (0.8 + 0.17 * sin(t * 17.0 + phase) + 0.07 * sin(t * 29.7 + phase * 2.3))
				var forge_glow: MeshInstance3D = building_views[id].get("glow")
				if is_instance_valid(forge_glow) and forge_glow.visible:
					forge_glow.scale = Vector3.ONE * (1.0 + 0.14 * sin(t * 17.0 + phase))
			else:
				lamp.light_energy = 1.0 * alarm * (0.92 + 0.05 * sin(t * tempo + phase) + 0.03 * sin(t * 13.1 + phase * 2.3))
				var flicker_glow: MeshInstance3D = building_views[id].get("glow")
				if is_instance_valid(flicker_glow) and flicker_glow.visible:
					flicker_glow.scale = Vector3.ONE * (1.0 + 0.06 * sin(t * 6.3 + phase))


func _update_light_pool() -> void:
	# Aggressive opt: max 6 nearest lamps visible, rest off. gl_compatibility safe.
	var scored: Array = []
	for view: Dictionary in building_views.values():
		var lamp: OmniLight3D = view.get("lamp")
		var root: Node3D = view.get("root")
		if not is_instance_valid(lamp) or not is_instance_valid(root):
			continue
		if not night:
			lamp.visible = false
			var day_glow: MeshInstance3D = view.get("glow")
			if is_instance_valid(day_glow):
				day_glow.visible = false
			continue
		scored.append([target.distance_squared_to(root.global_position), lamp, view.get("glow")])
	scored.sort_custom(func(a, b): return a[0] < b[0])
	for i in scored.size():
		var on: bool = i < 6
		(scored[i][1] as OmniLight3D).visible = on
		var pool_glow: MeshInstance3D = scored[i][2]
		if is_instance_valid(pool_glow):
			pool_glow.visible = on


# Screen area the region banners may use: the viewport inside its margin, stopping above the bottom bar.
func _banner_clip() -> Rect2:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var safe: float = 16.0 if _is_small() else UI.SAFE_MARGIN
	var bar_top: float = vp.y - maxf(UI.BOTTOM_BAR_H, bottom.get_combined_minimum_size().y) - safe - 10.0
	return Rect2(safe, safe, vp.x - safe * 2.0, bar_top - safe)


# HUD panels the region banners must not land on (they would be unreadable under them).
func _banner_avoid() -> Array[Rect2]:
	var avoid: Array[Rect2] = []
	for control: Control in [left_dock, resource_stack, banner_panel, placement_box, sidebar, more_sheet]:
		if control != null and is_instance_valid(control) and control.visible:
			avoid.append(control.get_rect())
	return avoid


func _clamp_camera() -> void:
	# Every input path funnels through _camera_update, so pan limits live here:
	# desired may overshoot by 4 m (spring-back in _smooth_camera), rendered
	# never leaves limit + 4.
	desired_target.x = clampf(desired_target.x, -pan_limit.x - 4.0, pan_limit.x + 4.0)
	desired_target.z = clampf(desired_target.z, -pan_limit.y - 4.0, pan_limit.y + 4.0)
	target.x = clampf(target.x, -pan_limit.x - 4.0, pan_limit.x + 4.0)
	target.z = clampf(target.z, -pan_limit.y - 4.0, pan_limit.y + 4.0)
	desired_tilt = clampf(desired_tilt, 0.42, 1.25)
	tilt = clampf(tilt, 0.42, 1.25)
	desired_zoom = clampf(desired_zoom, 12.0, zoom_max)
	zoom = clampf(zoom, 12.0, zoom_max)


func _sync_desired_camera() -> void:
	desired_target = target
	desired_yaw = yaw
	desired_tilt = tilt
	desired_zoom = zoom


# Ease rendered camera toward desired; inertia and overshoot spring live here.
func _smooth_camera(delta: float) -> void:
	if delta <= 0.0:
		return
	if cam_velocity.length() > 0.5 and not left_pressed:
		desired_target += cam_velocity * delta
		cam_velocity *= exp(-3.5 * delta)
		if cam_velocity.length() <= 0.5:
			cam_velocity = Vector3.ZERO
	# Soft overshoot: desired past the limit springs back at exp(-6/s).
	var clamped := Vector3(clampf(desired_target.x, -pan_limit.x, pan_limit.x), desired_target.y, clampf(desired_target.z, -pan_limit.y, pan_limit.y))
	if not left_pressed:
		desired_target = clamped + (desired_target - clamped) * exp(-6.0 * delta)
	var k_fast: float = 1.0 - exp(-10.0 * delta)
	var k_slow: float = 1.0 - exp(-8.0 * delta)
	var before_target: Vector3 = target
	target = target.lerp(desired_target, k_fast)
	zoom = lerpf(zoom, desired_zoom, k_fast)
	yaw = lerp_angle(yaw, desired_yaw, k_slow)
	tilt = lerpf(tilt, desired_tilt, k_slow)
	if target.distance_squared_to(before_target) > 0.0000001 or absf(desired_zoom - zoom) > 0.001:
		_camera_update()


func _camera_update() -> void:
	_clamp_camera()
	# Grid fades as the camera pulls back: a planning aid up close, not
	# graph paper over the whole village from afar.
	if grid_material != null:
		var fade: float = lerpf(1.0, 0.18, clampf((zoom - 16.0) / 30.0, 0.0, 1.0))
		grid_material.albedo_color = Color(1.0, 1.0, 1.0, fade)
	var size: Vector2 = get_viewport().get_visible_rect().size
	var ratio: float = size.x / maxf(size.y, 1)
	camera.size = zoom * maxf(1, 0.95 / ratio)
	camera.position = target + Vector3(sin(yaw) * cos(tilt), sin(tilt), cos(yaw) * cos(tilt)) * 60
	camera.look_at(target)
	expansion.place_banners(camera, _banner_clip(), _banner_avoid())
	# Bunny-judged yaw-follow: shadows fall away from viewer, offset 35deg right.
	# Elevation arcs with the cycle: high moon, low dramatic dawn/dusk sun.
	var sun_yaw_deg: float = rad_to_deg(yaw) - 35.0
	sun.rotation_degrees = Vector3(sun_elev, sun_yaw_deg, 0.0)
	sun.directional_shadow_max_distance = _shadow_distance()
	fill.rotation_degrees = Vector3(-14.0, rad_to_deg(yaw) + 95.0, 0.0)
	# The moon rides opposite the sun's yaw so sky disc and key light agree.
	if is_instance_valid(moon):
		var moon_yaw: float = deg_to_rad(sun_yaw_deg + 180.0)
		var moon_alt: float = deg_to_rad(38.0)
		moon.position = target + Vector3(sin(moon_yaw) * cos(moon_alt), sin(moon_alt), cos(moon_yaw) * cos(moon_alt)) * 58.0
		if moon.has_meta("halo") and is_instance_valid(moon.get_meta("halo")):
			(moon.get_meta("halo") as MeshInstance3D).position = moon.position


# Shadows render near the camera; zooming out must widen the frustum or the
# far side of the village loses them.
func _shadow_distance() -> float:
	return clampf(zoom + 60.0, 60.0, 120.0)


func _road_quad(tool: SurfaceTool, centre: Vector3, colour: Color) -> void:
	var half: float = TILE * 0.5 + 0.18
	var offsets := [Vector3(-half, 0, -half), Vector3(half, 0, -half), Vector3(half, 0, half),
		Vector3(-half, 0, -half), Vector3(half, 0, half), Vector3(-half, 0, half)]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]
	for index in offsets.size():
		tool.set_normal(Vector3.UP)
		tool.set_color(colour)
		tool.set_uv(uvs[index])
		tool.add_vertex(centre + offsets[index])


func _asset_exists(asset_key: String) -> bool:
	return catalog.has(asset_key) and ResourceLoader.exists("res://art/%s/%s.glb" % [asset_key, asset_key])


# Fake contact AO: one soft dark disc per footprint, meshes cached by size.
# Sells "finished game" grounding where real shadows soften or are off.
func _ao_disc(foot: float) -> MeshInstance3D:
	if not ao_cache.has(foot):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = UI.soft_disc_texture()
		mat.albedo_color = Color(0.03, 0.05, 0.03, 0.42)
		mat.disable_receive_shadows = true
		var quad := QuadMesh.new()
		quad.size = Vector2(foot, foot)
		quad.material = mat
		ao_cache[foot] = quad
	var disc := MeshInstance3D.new()
	disc.mesh = ao_cache[foot]
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.rotation_degrees = Vector3(-90, 0, 0)
	disc.position = Vector3(0, 0.035, 0)
	return disc


# No stone_quarry GLB has been exported, so the quarry adapts the mine model.
# Further types without exports resolve through MODEL_COUSINS instead.
# Every returned key is a real exported asset.
func model_asset(type_name: String, tier: int) -> String:
	var stem: String = MODEL_COUSINS.get(type_name, type_name)
	var key: String = "%s_t%d" % [stem, tier]
	if _asset_exists(key):
		return key
	var base: String = "%s_t1" % stem
	if base != key and _asset_exists(base):
		return base
	return "mine_t1" if _asset_exists("mine_t1") else key


func thumbnail_asset(type_name: String) -> String:
	return model_asset(type_name, 1)


func _model(asset_name: String) -> Node3D:
	# Characters are KayKit models now (village_characters.gd); the old
	# char_* GLBs stay in art/ as catalogue/thumbnail references only.
	if asset_name.begins_with("char_") and characters.has_spec(asset_name.trim_prefix("char_")):
		return characters.spawn(asset_name.trim_prefix("char_"))
	if not models.has(asset_name):
		if models.size() >= MODEL_LIMIT:
			models.clear()
		var path: String = "res://art/%s/%s.glb" % [asset_name, asset_name]
		models[asset_name] = load(path) if ResourceLoader.exists(path) else null
	var scene: Variant = models[asset_name]
	if not scene is PackedScene:
		return Node3D.new()
	return (scene as PackedScene).instantiate() as Node3D


func _model_factory(asset_key: String) -> Node3D:
	var holder := Node3D.new()
	var model: Node3D = _model(asset_key)
	holder.add_child(model)
	if catalog.has(asset_key) and not asset_key.begins_with("char_"):
		var dims: Array = catalog[asset_key]["dimensions_m"]
		var extent: float = maxf(float(dims[0]), float(dims[2]))
		if extent > 0.001:
			model.scale = Vector3.ONE * (2.0 / extent)
	return holder


func _apply_thumbnail(asset_key: String) -> void:
	var texture: Texture2D = ui.cache.get(asset_key)
	if texture == null:
		return
	for type_name: Variant in build_cards.keys():
		if is_instance_valid(build_cards[type_name]) and thumbnail_asset(str(type_name)) == asset_key:
			build_cards[type_name].icon = texture


func _building_asset(b: Dictionary) -> String:
	return model_asset("manor_hall" if b["type"] == "hall" else str(b["type"]), int(b["tier"]))


# What a building's 3D view is built from. Walls and gates also read which neighbours still stand
# (their joins), so a neighbour falling changes their signature too. HP, build progress and the
# ruined look are refreshed every frame in _update_actors and never need a rebuild.
func _view_signature(b: Dictionary) -> String:
	var signature: String = "%s|%d|%d|%d" % [_building_asset(b), int(b["x"]), int(b["y"]), int(b["size"])]
	if str(b["type"]) in ["wall", "stonewall", "gate"]:
		var mask: int = 0
		for other: Dictionary in sim.buildings:
			if other["type"] not in ["wall", "stonewall", "gate"] or other["hp"] <= 0: continue
			var dx: int = int(other["x"]) - int(b["x"])
			var dy: int = int(other["y"]) - int(b["y"])
			if absi(dx) + absi(dy) != 1: continue
			mask |= (1 if dx == 1 else 2) if dx != 0 else (4 if dy == 1 else 8)
		signature += "|%d" % mask
	return signature


# A raid destroys buildings one at a time and every loss bumps sim.revision. Rebuilding all 67
# models each time cost 250-500 ms per loss on a developed village, so views whose signature is
# unchanged are kept and only the changed ones are rebuilt.
func _rebuild_buildings() -> void:
	var wanted: Dictionary = {}
	for b: Dictionary in sim.buildings:
		wanted[int(b["id"])] = _view_signature(b)
	var kept: Dictionary = {}
	var kept_roots: Dictionary = {}
	var smoke_kept: int = 0
	for id: Variant in building_views.keys():
		var old: Dictionary = building_views[id]
		if is_instance_valid(old.get("root")) and wanted.get(id, "") == old.get("signature", null):
			kept[id] = old
			kept_roots[old["root"]] = true
			if old.has("smoke"): smoke_kept += 1
	details.smoke_count = smoke_kept
	for child in building_layer.get_children():
		if kept_roots.has(child): continue
		building_layer.remove_child(child)
		child.queue_free()
	building_views = kept
	for b: Dictionary in sim.buildings:
		if kept.has(int(b["id"])): continue
		var key: String = _building_asset(b)
		var root_node := Node3D.new()
		building_layer.add_child(root_node)
		root_node.position = world_position(sim.center(b))
		var model: Node3D = _model(key)
		root_node.add_child(model)
		var dims: Array = catalog[key]["dimensions_m"] if catalog.has(key) else [2.0, 2.0, 2.0]
		var factor: float = minf(1.6, (float(b["size"]) * TILE - 0.15) / maxf(float(dims[0]), float(dims[2])))
		var tall: float = 1.0 if str(b["type"]) in FLAT_BUILDINGS else BUILDING_HEIGHT_SCALE
		model.scale = Vector3(factor, factor * tall, factor)
		# Seeded lean (+/-2.5 deg) so neighbouring props don't read as clones.
		if str(b["type"]) not in ["wall", "stonewall", "gate"]:
			var lean_rng := RandomNumberGenerator.new()
			lean_rng.seed = hash(str(b["id"]))
			model.rotation.z = deg_to_rad(lean_rng.randf_range(-2.5, 2.5))
		var label := Label3D.new()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font = UI.font("strong")
		label.font_size = 30
		label.pixel_size = 0.012
		label.outline_size = 8
		label.outline_modulate = WORLD_TEXT_OUTLINE
		label.modulate = GOLD
		label.position.y = float(dims[1]) * factor + 0.5
		root_node.add_child(label)
		var lamp: OmniLight3D
		var glow: MeshInstance3D
		if b["type"] in ["hall", "cottage", "barracks", "tower", "archer_tower", "gate", "storehouse", "bathhouse", "forge"]:
			lamp = OmniLight3D.new()
			lamp.position = Vector3(0, 1.1, float(b["size"]) * 0.65)
			lamp.light_color = Color("ffc474")
			var forge_lamp: bool = b["type"] == "forge"
			if forge_lamp:
				# Forge fire: redder and hotter than the lamps; _flicker_lamps reads this tag.
				lamp.light_color = Color(1.0, 0.5, 0.2)
				lamp.set_meta("forge", true)
			lamp.light_energy = 0.8
			lamp.omni_range = 3.6
			lamp.visible = night
			root_node.add_child(lamp)
			var glow_material := StandardMaterial3D.new()
			glow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			glow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glow_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			glow_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			glow_material.albedo_texture = UI.soft_disc_texture()
			glow_material.albedo_color = Color(1.0, 0.5, 0.2, 0.6) if forge_lamp else Color(1.0, 0.72, 0.38, 0.5)
			glow_material.disable_receive_shadows = true
			var glow_quad := QuadMesh.new()
			glow_quad.size = Vector2(1.7, 1.7)
			glow_quad.material = glow_material
			glow = MeshInstance3D.new()
			glow.mesh = glow_quad
			glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			glow.position = lamp.position
			glow.visible = night
			root_node.add_child(glow)
		building_views[int(b["id"])] = {"root": root_node, "model": model, "label": label, "lamp": lamp, "glow": glow, "signature": wanted[int(b["id"])]}
		if b["type"] in ["hall", "cottage", "longhouse", "barracks", "storehouse", "schoolroom", "chapel", "forge", "armory", "workshop", "mill", "bakery", "market", "bathhouse"]:
			var panes: Array[MeshInstance3D] = []
			var count: int = 1 if int(b["size"]) == 1 else 2
			for k in count:
				var pane_material := StandardMaterial3D.new()
				pane_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				pane_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				pane_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
				pane_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				pane_material.albedo_texture = UI.soft_disc_texture()
				pane_material.albedo_color = Color(1.0, 0.6, 0.26, 0.7)
				pane_material.disable_receive_shadows = true
				var pane_quad := QuadMesh.new()
				pane_quad.size = Vector2(0.34, 0.34)
				pane_quad.material = pane_material
				var pane := MeshInstance3D.new()
				pane.mesh = pane_quad
				pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var spread: float = 0.0 if count == 1 else (0.45 * float(b["size"]) * (1.0 if k == 0 else -1.0))
				pane.position = Vector3(spread, 1.0 + 0.25 * float(b["size"]), float(b["size"]) * 0.65 + 0.12)
				pane.visible = night
				root_node.add_child(pane)
				panes.append(pane)
				# A framed emissive pane on the facade behind the glow disc,
				# so lit windows read as windows, not floating light blobs.
				var frame := MeshInstance3D.new()
				var frame_mesh := BoxMesh.new()
				frame_mesh.size = Vector3(0.30, 0.38, 0.04)
				frame.mesh = frame_mesh
				var frame_material := StandardMaterial3D.new()
				frame_material.albedo_color = Color("2e2620")
				frame_material.roughness = 0.9
				frame.material_override = frame_material
				frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				frame.position = pane.position + Vector3(0, 0, -0.03)
				frame.visible = night
				root_node.add_child(frame)
				panes.append(frame)
				var glass := MeshInstance3D.new()
				var glass_mesh := QuadMesh.new()
				glass_mesh.size = Vector2(0.22, 0.30)
				glass.mesh = glass_mesh
				var glass_material := StandardMaterial3D.new()
				glass_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				glass_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				glass_material.albedo_color = Color(1.0, 0.68, 0.32, 0.95)
				glass_material.disable_receive_shadows = true
				glass.mesh.material = glass_material
				glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				glass.position = pane.position + Vector3(0, 0, -0.005)
				glass.visible = night
				root_node.add_child(glass)
				panes.append(glass)
			building_views[int(b["id"])]["windows"] = panes
		root_node.add_child(_ao_disc(float(b["size"]) * TILE + 0.9))
		details.attach(self, b, building_views[int(b["id"])])
	view_revision = sim.revision
	_update_marker()


func _find_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var result: AnimationPlayer = _find_player(child)
		if result != null:
			return result
	return null


func _find_player_cached(asset_name: String, spawned: Node3D) -> AnimationPlayer:
	if player_paths.has(asset_name):
		var cached_path: NodePath = player_paths[asset_name]
		if cached_path == ^"":
			return null
		return spawned.get_node_or_null(cached_path) as AnimationPlayer
	var player: AnimationPlayer = _find_player(spawned)
	if player == null:
		player_paths[asset_name] = ^""
		return null
	player_paths[asset_name] = spawned.get_path_to(player)
	return player


func _enemy_asset(u: Dictionary) -> String:
	var role: String = str(u.get("role", "raider"))
	if role in ["archer", "bombard"]:
		return "char_archer"
	if role in ["breaker", "ram"]:
		return "char_builder"
	if role == "scout":
		return "char_lumberjack"
	return "char_warrior"


func _enemy_scale(role: String) -> float:
	match role:
		"scout": return 0.88
		"breaker": return 1.10
		"ram": return 1.22
		"bombard": return 1.08
	return 1.0


func _tint_enemy(node: Node, tint: Color) -> void:
	# Faction colour + role silhouette are deliberately restrained: readable at
	# phone zoom without multiplying enemy materials every frame.
	if node is MeshInstance3D:
		var mesh: Mesh = (node as MeshInstance3D).mesh
		if mesh != null:
			for surface in mesh.get_surface_count():
				var key := "%d/%d/%s" % [mesh.get_rid().get_id(), surface, tint.to_html(false)]
				if not tint_cache.has(key):
					var active: Material = (node as MeshInstance3D).get_active_material(surface)
					if active == null:
						continue
					var tinted: StandardMaterial3D = active.duplicate()
					tinted.albedo_color = tint
					tint_cache[key] = tinted
				(node as MeshInstance3D).set_surface_override_material(surface, tint_cache[key])
	for child in node.get_children():
		_tint_enemy(child, tint)


func _physical_to_canvas(px: float) -> float:
	if not touch_mode:
		return px
	var win := DisplayServer.window_get_size()
	var canvas: Vector2 = get_viewport().get_visible_rect().size
	if win.x <= 0 or win.y <= 0:
		return px
	return px * maxf(canvas.x / float(win.x), canvas.y / float(win.y))


func _touch_slop() -> float:
	return _physical_to_canvas(18.0) if touch_mode else 12.0


func _selection_radius() -> float:
	return _physical_to_canvas(30.0) if touch_mode else 18.0


func _actor_should_render(at: Vector3) -> bool:
	var elevated := at + Vector3(0, 0.8, 0)
	if camera.is_position_behind(elevated):
		return false
	var point: Vector2 = camera.unproject_position(elevated)
	return get_viewport().get_visible_rect().grow(_physical_to_canvas(96.0)).has_point(point)


# A small sack on a worker's back while they carry something. The prop is made once per
# actor on first use and cached on the model; its colour follows the carried resource.
func _update_carry_sack(model: Node3D, u: Dictionary) -> void:
	var carrying: bool = float(u.get("carry", 0.0)) >= 1.0
	if not carrying and not model.has_meta("carry_sack"):
		return
	var sack: MeshInstance3D
	if model.has_meta("carry_sack"):
		sack = model.get_meta("carry_sack")
	else:
		if carry_sack_mesh == null:
			carry_sack_mesh = SphereMesh.new()
			carry_sack_mesh.radius = 0.5
			carry_sack_mesh.height = 1.0
			carry_sack_mesh.radial_segments = 8
			carry_sack_mesh.rings = 4
		sack = MeshInstance3D.new()
		sack.mesh = carry_sack_mesh
		sack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sack.position = Vector3(0.12, 1.22, -0.26)
		sack.scale = Vector3(0.2, 0.17, 0.15)
		model.add_child(sack)
		model.set_meta("carry_sack", sack)
	sack.visible = carrying
	if carrying:
		sack.material_override = _carry_material(str(u.get("carry_resource", "")))


func _carry_material(resource: String) -> StandardMaterial3D:
	var key: String = resource if resource in ["wood", "stone", "food", "gold"] else ""
	if not carry_materials.has(key):
		var tint := Color(0.82, 0.7, 0.5)
		match key:
			"wood": tint = Color(0.42, 0.26, 0.12)
			"stone": tint = Color(0.52, 0.53, 0.56)
			"food": tint = Color(0.66, 0.8, 0.24)
			"gold": tint = Color(0.98, 0.78, 0.2)
		var material := StandardMaterial3D.new()
		material.albedo_color = tint
		material.roughness = 0.95
		carry_materials[key] = material
	return carry_materials[key]


func _update_actors(delta: float) -> void:
	var present: Dictionary = {}
	for enemy_group in [false, true]:
		var group: Array = sim.enemies if enemy_group else sim.units
		for u: Dictionary in group:
			var id: int = int(u["id"])
			present[id] = true
			if not actors.has(id):
				var asset: String = _enemy_asset(u) if enemy_group else "char_" + str(u["type"])
				var spawned: Node3D = _model(asset)
				actor_layer.add_child(spawned)
				if enemy_group:
					_tint_enemy(spawned, sim.faction_color(str(u.get("faction", "thornband"))))
					spawned.scale *= _enemy_scale(str(u.get("role", "raider")))
				else:
					# KayKit dress: moonlit profession tint + back prop;
					# enemies keep their faction-tint read.
					characters.dress(spawned, str(u["type"]))
				actors[id] = {"model": spawned, "player": _find_player_cached(asset, spawned), "clip": "", "previous": Vector3.ZERO, "prev_pos": world_position(sim.position_of(u)), "curr_pos": world_position(sim.position_of(u)), "interp_t": 1.0, "interp_step": 0.05}
				spawned.add_child(_ao_disc(1.4))
			var record: Dictionary = actors[id]
			var model: Node3D = record["model"]
			var destination: Vector3 = world_position(sim.position_of(u))
			var travel: Vector3 = destination - model.position
			var requested: String = str(u.get("phase", "idle"))
			if u["hp"] <= 0:
				requested = "death"
			if requested == "repair":
				requested = "work"
			var player: AnimationPlayer = record["player"]
			if requested == "gather" and (player == null or not player.has_animation("gather")):
				requested = "work"
			if player != null and not player.has_animation(requested):
				requested = "idle"
			var onscreen: bool = _actor_should_render(destination)
			model.visible = onscreen
			# Interpolation anchors: rendered position eases prev -> curr every
			# frame in _interpolate_actors (sim step stays 0.05 s).
			record["prev_pos"] = record.get("curr_pos", destination)
			record["curr_pos"] = destination
			record["interp_t"] = 0.0
			record["interp_step"] = maxf(delta, 0.001)
			model.position = destination
			if not enemy_group:
				_update_carry_sack(model, u)
			if not onscreen:
				if player != null:
					player.speed_scale = 0.0
				continue
			# Aim at the job or the struck enemy; walk facing follows real travel only.
			var facing: Vector3 = Vector3.ZERO
			if requested in ["work", "attack", "gather"]:
				facing = world_position(sim.facing_target(u)) - model.position
			elif travel.length_squared() > 0.00001:
				facing = travel
			if facing.length_squared() > 0.00001:
				var wanted: float = atan2(facing.x, facing.z)
				if delta > 0 and not sim.paused:
					model.rotation.y = rotate_toward(model.rotation.y, wanted, 9.0 * delta)
				elif delta <= 0:
					model.rotation.y = wanted
			if player != null:
				if record["clip"] != requested:
					player.get_animation(requested).loop_mode = Animation.LOOP_NONE if requested == "death" else Animation.LOOP_LINEAR
					player.play(requested, 0.12)
					record["clip"] = requested
				var actual_tiles: float = travel.length() / TILE / maxf(delta, 0.001)
				player.speed_scale = 0.0 if sim.paused else clampf(actual_tiles / 1.4, 0.7, 1.6)
	for id in actors.keys():
		if not present.has(id):
			actors[id]["model"].queue_free()
			actors.erase(id)
	for b: Dictionary in sim.buildings:
		var view: Dictionary = building_views.get(int(b["id"]), {})
		if view.is_empty():
			continue
		var model: Node3D = view["model"]
		model.visible = b["hp"] > 0
		model.scale.y = model.scale.x
		var label: Label3D = view["label"]
		var label_text: String = ""
		if b["hp"] <= 0:
			label_text = "RUINS / REPAIR"
		elif b["remaining"] > 0:
			label_text = _site_label(b)
		elif int(b["id"]) == selected_building:
			# Production text only for the selected building: persistent labels on
			# every producer read as clutter at phone zoom (2026-12-09 review).
			var resource: String = str(sim.building_specs[b["type"]].get("production", ""))
			label_text = ("+%d %s" % [int(b["reserve"]), resource.capitalize()]) if not resource.is_empty() and resource != "<null>" else ""
		if str(view.get("label_text", "###")) != label_text:
			label.text = label_text
			view["label_text"] = label_text
	_update_marker()
	_update_hp_pips()


# A construction's floating label. Zone-grown sites show what they wait for: missing materials,
# builders, or how far along the work is.
func _site_label(b: Dictionary) -> String:
	if not sim.materials.has_bill(b):
		return "Building · %.0fs" % ceilf(b["remaining"])
	var short: String = sim.materials.shortage(sim, b)
	if not short.is_empty():
		return "Needs %s" % short
	var total: float = maxf(0.001, float(b.get("work", b["remaining"])))
	var done: int = clampi(roundi(100.0 * (1.0 - float(b["remaining"]) / total)), 0, 99)
	if sim.materials.hands(sim, b) <= 0:
		return ("Fetching materials · %d%%" if not sim.materials.needed(b).is_empty() else "Waiting for builders · %d%%") % done
	return "Building · %d%%" % done


func _setup_marker() -> void:
	# Selected-only ring: shared 16-gon annulus, fill 0.28 + rim 0.85, y 0.03.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 16
	var r_fill_in: float = 0.80
	var r_rim_in: float = 0.88
	var r_out: float = 1.0
	var fill_col := Color(0.82, 0.90, 1.0, 0.28)
	var rim_col := Color(1.0, 0.84, 0.48, 0.85)
	for i in segs:
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		for quad in [[r_fill_in, r_rim_in, fill_col], [r_rim_in, r_out, rim_col]]:
			var pts := [
				Vector2(quad[0], a0), Vector2(quad[1], a0), Vector2(quad[1], a1),
				Vector2(quad[0], a0), Vector2(quad[1], a1), Vector2(quad[0], a1)]
			for v in pts:
				st.set_color(quad[2])
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(cos(v.y) * v.x, 0.03, sin(v.y) * v.x))
	selection_marker.mesh = st.commit()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.render_priority = 1
	material.disable_receive_shadows = true
	selection_marker.material_override = material
	selection_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(selection_marker)
	selection_marker.visible = false
	wall_row_marker.multimesh = MultiMesh.new()
	wall_row_marker.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	wall_row_marker.multimesh.mesh = selection_marker.mesh
	wall_row_marker.material_override = material
	wall_row_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wall_row_marker)
	wall_row_marker.visible = false
	# True range ring: 48-segment disc, fill 0.10 + rim 0.55, unit radius scaled
	# to the selected defense's sim range in _update_marker.
	var rst := SurfaceTool.new()
	rst.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 48:
		var a0: float = TAU * float(i) / 48.0
		var a1: float = TAU * float(i + 1) / 48.0
		for quad in [[0.0, 0.97, Color(1.0, 0.84, 0.48, 0.10)], [0.97, 1.0, Color(1.0, 0.84, 0.48, 0.55)]]:
			var pts := [
				Vector2(quad[0], a0), Vector2(quad[1], a0), Vector2(quad[1], a1),
				Vector2(quad[0], a0), Vector2(quad[1], a1), Vector2(quad[0], a1)]
			for v in pts:
				rst.set_color(quad[2])
				rst.set_normal(Vector3.UP)
				rst.add_vertex(Vector3(cos(v.y) * v.x, 0.03, sin(v.y) * v.x))
	range_marker.mesh = rst.commit()
	range_marker.material_override = material
	range_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(range_marker)
	range_marker.visible = false


func tier_roof_color(family_hue: float, family_sat: float, tier: int) -> Color:
	var t: int = clampi(tier, 1, 6)
	var v: float = 0.32 + 0.092 * float(t - 1)  # 0.32 -> 0.78 across T1-T6
	return Color.from_hsv(fposmod(family_hue, 1.0), clampf(family_sat, 0.0, 1.0), clampf(v, 0.0, 1.0))


func tier_trim_color(family_hue: float, family_sat: float, tier: int) -> Color:
	if tier >= 4:
		return Color("e8b64c")
	var c: Color = tier_roof_color(family_hue, family_sat, tier)
	return Color.from_hsv(c.h, c.s, c.v * 0.55)


func _update_marker() -> void:
	wall_row_marker.visible = panel == "wall_row_upgrade" and not wall_row_preview.is_empty()
	# Range ring while placing a defense.
	if _placement_active() and not paving and preview_tile != NO_TILE and sim.building_specs.has(build_type):
		var tiers: Array = sim.building_specs[build_type].get("tiers", [])
		if not tiers.is_empty() and float(tiers[0].get("damage", 0.0)) > 0.0 and float(tiers[0].get("range", 0.0)) > 1.0:
			var size: int = int(sim.building_specs[build_type]["size"])
			range_marker.position = world_position(Vector2(preview_tile) + Vector2.ONE * size * 0.5, 0.03)
			range_marker.scale = Vector3(float(tiers[0]["range"]) * TILE, 1, float(tiers[0]["range"]) * TILE)
			range_marker.visible = true
			selection_marker.visible = false
			return
	var b: Dictionary = sim.get_building(selected_building)
	var u: Dictionary = sim.get_unit(selected_unit)
	selection_marker.visible = not b.is_empty() or not u.is_empty()
	range_marker.visible = false
	if not b.is_empty():
		selection_marker.position = world_position(sim.center(b), 0.035)
		selection_marker.scale = Vector3(float(b["size"]), 1, float(b["size"]))
		# Defenses show their real reach (tier stats range, in tiles).
		var tiers: Array = sim.building_specs.get(str(b["type"]), {}).get("tiers", [])
		var tier_index: int = clampi(int(b["tier"]) - 1, 0, tiers.size() - 1)
		if not tiers.is_empty() and float(tiers[tier_index].get("damage", 0.0)) > 0.0:
			var reach: float = float(tiers[tier_index].get("range", 0.0))
			if reach > 1.0:
				range_marker.position = world_position(sim.center(b), 0.03)
				range_marker.scale = Vector3(reach * TILE, 1, reach * TILE)
				range_marker.visible = true
	elif not u.is_empty():
		selection_marker.position = world_position(sim.position_of(u), 0.035)
		selection_marker.scale = Vector3(0.5, 1, 0.5)


func _button(text: String, action: Callable, parent: Node) -> Button:
	return ui.button(text, action, parent)


func _paint_primary(node: Button, accent: Color) -> void:
	node.add_theme_stylebox_override("normal", ui.style(accent.darkened(0.62), accent))
	node.add_theme_stylebox_override("hover", ui.style(accent.darkened(0.42), accent.lightened(0.15)))
	node.add_theme_stylebox_override("pressed", ui.style(accent.darkened(0.76), accent))
	node.custom_minimum_size = Vector2(0, 64.0)
	node.add_theme_font_size_override("font_size", 19)
	node.add_theme_color_override("font_color", UI.PAPER)


func _paint_ring(node: Button, accent: Color, _d: float = 0.0) -> void:
	# Command-bar slot: a clipped plate with a drawn icon over a carved label. Every slot is the
	# same size, so the bar reads as one instrument; colour alone says which slot is special.
	var small: bool = nav_compact
	var spread: bool = small and not nav_sideways   # portrait phones share the width between slots
	# Repaints are requested every HUD refresh; rebuild the faces only when something changed.
	var painted: String = "%s/%s/%s" % [accent.to_html(), small, spread]
	if str(node.get_meta("nav_painted", "")) == painted:
		return
	node.set_meta("nav_painted", painted)
	node.set_meta("nav_accent", accent)
	# A sideways phone is short: its slots are lower and narrower so the village keeps the screen.
	var sideways: bool = small and nav_sideways
	node.custom_minimum_size = Vector2(0.0 if spread else (64.0 if sideways else (80.0 if small else 88.0)), 48.0 if sideways else (60.0 if small else 66.0))
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL if spread else Control.SIZE_FILL
	node.size_flags_vertical = Control.SIZE_SHRINK_END
	node.focus_mode = Control.FOCUS_NONE
	node.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	node.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	node.clip_text = true
	node.add_theme_constant_override("icon_max_width", 18 if sideways else (22 if small else 24))
	node.add_theme_constant_override("h_separation", 3)
	node.add_theme_font_override("font", UI.font("caps" if small else "display"))
	node.add_theme_font_size_override("font_size", 9 if sideways else (10 if small else 12))
	var state: String = "normal"
	if accent == UI.BLOOD:
		state = "danger"
	elif accent == UI.READY:
		state = "ready"
	elif accent == UI.GOLD:
		state = "gold" if node == nav_shop else "active"
	ui.paint_command(node, state)
	for face: String in ["normal", "hover", "pressed"]:
		var box: StyleBox = node.get_theme_stylebox(face)
		box.content_margin_left = 2
		box.content_margin_right = 2
		box.content_margin_top = (5 if sideways else 8) + (1 if face == "pressed" else 0)
		box.content_margin_bottom = (4 if sideways else 6) - (1 if face == "pressed" else 0)
	node.add_theme_stylebox_override("disabled", ui.command_box(UI.DISABLED, Color(UI.IRON_EDGE, 0.7), 0))
	var faded: StyleBox = node.get_theme_stylebox("disabled")
	faded.content_margin_left = 2
	faded.content_margin_right = 2
	faded.content_margin_top = 5 if sideways else 8
	faded.content_margin_bottom = 4 if sideways else 6
	var glyph: String = str(node.get_meta("nav_icon", ""))
	if not glyph.is_empty():
		node.icon = UI.icon(glyph, 24)
	if is_instance_valid(nav):
		nav.queue_redraw()


func _nav_glyph(node: Button, glyph: String) -> void:
	if str(node.get_meta("nav_icon", "")) != glyph:
		node.set_meta("nav_icon", glyph)
		node.icon = UI.icon(glyph, 24)


func _repaint_nav(node: Button) -> void:
	_paint_ring(node, node.get_meta("nav_accent", UI.SLATE))


# The command bar's backing plate, drawn behind whichever slots are showing.
func _draw_nav_plate() -> void:
	var span := Rect2()
	var any: bool = false
	for child in nav.get_children():
		if child is Button and (child as Button).visible:
			var r := Rect2((child as Control).position, (child as Control).size)
			span = r if not any else span.merge(r)
			any = true
	if not any:
		return
	if nav_plate == null:
		nav_plate = ui.frame(Color(UI.INK, 0.9), UI.BRASS_SOFT, 10.0, 8.0, 0.0)
		nav_plate.inner = Color(UI.BRASS, 0.14)
		nav_plate.studs = true
	nav.draw_style_box(nav_plate, span.grow(7.0))


func _action_button(text: String, action: Callable, parent: Node) -> Button:
	var made: Button = _button(text, action, parent)
	made.custom_minimum_size = Vector2(0, 56.0)
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return made


func _build_more_sheet(root_control: Control) -> void:
	# All secondary actions live here now; selection callbacks read
	# selected_building live, so reparenting changes nothing.
	more_sheet.add_theme_stylebox_override("panel", ui.sheet_box())
	root_control.add_child(more_sheet)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 8)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	more_sheet.add_child(scroll)
	mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(mv)
	more_scroll = scroll
	more_box = mv
	ui.heading("ACTIONS", mv)
	ui.rule(mv)
	ui.kicker("Command", mv)
	var command_grid := GridContainer.new()
	command_grid.columns = 3
	command_grid.add_theme_constant_override("h_separation", 8)
	command_grid.add_theme_constant_override("v_separation", 8)
	mv.add_child(command_grid)
	more_pave_button = _action_button("Pave Roads", _toggle_pave, command_grid)
	collect_button = _action_button("Collect", _collect_selected, command_grid)
	upgrade_button = _action_button("Upgrade", _upgrade_selected, command_grid)
	row_upgrade_button = _action_button("Upgrade Row", _upgrade_wall_row, command_grid)
	move_button = _action_button("Move", _move_selected, command_grid)
	repair_button = _action_button("Repair", _repair_selected, command_grid)
	workers_button = _action_button("People", _open_workers, command_grid)
	ui.kicker("Campaign", mv)
	var campaign_grid := GridContainer.new()
	campaign_grid.columns = 3
	campaign_grid.add_theme_constant_override("h_separation", 8)
	campaign_grid.add_theme_constant_override("v_separation", 8)
	mv.add_child(campaign_grid)
	more_chronicle_button = _action_button("Chronicle", _open_panel.bind("quests"), campaign_grid)
	more_tech_button = _action_button("Chart", _open_panel.bind("tech"), campaign_grid)
	more_frontier_button = _action_button("Frontier", _open_panel.bind("frontier"), campaign_grid)
	more_board_button = _action_button("Manor Board", _open_panel.bind("board"), campaign_grid)
	more_doctrine_button = _action_button("Doctrine", _open_panel.bind("doctrine"), campaign_grid)
	_action_button("Last Defense", _open_panel.bind("raid_report"), campaign_grid)
	_action_button("Stewards", _open_panel.bind("stewards"), campaign_grid)
	_action_button("Daily", _open_panel.bind("daily"), campaign_grid)
	_action_button("Drill", _open_panel.bind("drill"), campaign_grid)
	_action_button("The Vale", _open_panel.bind("vale"), campaign_grid)
	_action_button("Renewal", _open_panel.bind("renewal"), campaign_grid)
	ui.kicker("View & System", mv)
	var system_grid := GridContainer.new()
	system_grid.columns = 3
	system_grid.add_theme_constant_override("h_separation", 8)
	system_grid.add_theme_constant_override("v_separation", 8)
	mv.add_child(system_grid)
	_action_button("Orbit Left", _orbit_left, system_grid)
	_action_button("Orbit Right", _orbit_right, system_grid)
	_action_button("Pause / Save", _open_pause, system_grid)
	_action_button("Close", _toggle_more, system_grid)
	_action_button("Mentor", _open_panel.bind("mentor"), system_grid)
	_action_button("Village Life", _open_panel.bind("needs"), system_grid)
	more_sheet.hide()


func _toggle_more() -> void:
	_close_panel()
	more_sheet.visible = not more_sheet.visible
	_paint_more()
	_layout_ui()


func _paint_more() -> void:
	if more_button == null or not is_instance_valid(more_button):
		return
	_paint_ring(more_button, UI.GOLD if more_sheet.visible else UI.SLATE, 56.0)


func _label(text: String, parent: Node, large: bool = false) -> Label:
	return ui.heading(text, parent) if large else ui.body(text, parent)


func _ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var root_control := Control.new()
	hud_root = root_control
	root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(root_control)
	root_control.theme = ui.theme()
	expansion.attach_banners(root_control, ui)
	for label in [raid_hud, quest_label, research_label]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root_control.add_child(left_dock)
	left_dock.add_theme_stylebox_override("panel", ui.panel_box())
	# A panel grows with its content but never shrinks back by itself: when a HUD line hides or
	# unwraps, fit the dock to it again so it does not leave an empty slab over the village.
	left_content.minimum_size_changed.connect(_shrink_dock.call_deferred)
	left_content.add_theme_constant_override("separation", 6)
	left_dock.add_child(left_content)
	title_label = Label.new()
	title_label.text = "MIDNIGHT MANOR II"
	title_label.add_theme_font_override("font", UI.font("display"))
	title_label.add_theme_font_size_override("font_size", 12)
	title_label.add_theme_color_override("font_color", UI.BRASS)
	left_content.add_child(title_label)
	ui.rule(left_content)
	# Header: the act seal, then souls and level over the experience gauge.
	var crest_row := HBoxContainer.new()
	crest_row.add_theme_constant_override("separation", 10)
	left_content.add_child(crest_row)
	crest_label = ui.seal("I", crest_row, 38.0)
	crest_label.tooltip_text = "Settlement crest and act"
	var crest_column := VBoxContainer.new()
	crest_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crest_column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crest_column.add_theme_constant_override("separation", 4)
	crest_row.add_child(crest_column)
	var souls_row := HBoxContainer.new()
	souls_row.add_theme_constant_override("separation", 5)
	crest_column.add_child(souls_row)
	souls_row.add_child(UI.ResourceIcon.make("souls", 15.0))
	pop_label = Label.new()
	pop_label.add_theme_font_override("font", UI.font("strong"))
	pop_label.add_theme_font_size_override("font_size", 14)
	pop_label.add_theme_color_override("font_color", UI.PAPER)
	pop_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	souls_row.add_child(pop_label)
	hud.add_theme_font_override("font", UI.font("strong"))
	hud.add_theme_font_size_override("font_size", 13)
	hud.add_theme_color_override("font_color", UI.GOLD)
	hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# Neither line may widen the dock: on a narrow phone it must leave room for the resources.
	for line: Label in [pop_label, hud]:
		line.clip_text = true
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	souls_row.add_child(hud)
	level_bar = ui.bar(0, 1, crest_column)
	needs_label = ui.body(sim.needs.summary(sim), left_content, 12)
	quest_label.add_theme_color_override("font_color", GOLD)
	left_content.add_child(quest_label)
	path_button = ui.command_button("Chronicle", _open_panel.bind("quests"), left_content, 28.0)
	path_button.add_theme_font_size_override("font_size", 12)
	horn_label = raid_hud
	left_content.add_child(raid_hud)
	research_button = ui.command_button("Chart", _open_panel.bind("tech"), left_content, 28)
	var home_button := ui.command_button("Home", _recenter, left_content, 28)
	home_button.tooltip_text = "Recenter the camera on the village"
	research_button.add_theme_font_size_override("font_size", 12)
	research_label.add_theme_font_size_override("font_size", 13)
	left_content.add_child(research_label)
	left_content.add_child(research_list)
	research_list.hide()
	for id: Variant in sim.living.config["research"]["nodes"]:
		var node: Dictionary = sim.living.config["research"]["nodes"][id]
		var button: Button = ui.button(str(node["name"]), _begin_research.bind(str(id)), research_list, 30.0)
		button.tooltip_text = str(node["description"])
		research_buttons[str(id)] = button
	root_control.add_child(resource_stack)
	resource_stack.add_theme_stylebox_override("panel", ui.panel_box())
	var stack := VBoxContainer.new()
	resource_stack_box = stack
	stack.add_theme_constant_override("separation", 4)
	resource_stack.add_child(stack)
	for resource: String in ["wood", "food", "gold", "lumber", "stone"]:
		var row := ui.resource_row(stack, "", RESOURCE_GLYPHS.get(resource, "*"), resource)
		resource_rows[resource] = row["value"]
		resource_bars[resource] = row["bar"]
		income_labels[resource] = _income_label(row["value"].get_parent(), resource)
	root_control.add_child(bottom)
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 16
	bottom.offset_right = -16
	bottom.add_theme_stylebox_override("panel", ui.notice_box())
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dock := VBoxContainer.new()
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.add_theme_constant_override("separation", 10)
	bottom.add_child(dock)
	var notice_wrap := HBoxContainer.new()
	notice_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice_wrap.add_theme_constant_override("separation", 6)
	dock.add_child(notice_wrap)
	var notice_tick := ColorRect.new()
	notice_tick.color = UI.BRASS
	notice_tick.custom_minimum_size = Vector2(3, 0)
	notice_tick.size_flags_vertical = Control.SIZE_EXPAND_FILL
	notice_tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice_wrap.add_child(notice_tick)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.add_theme_stylebox_override("panel", ui.notice_box())
	toast.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_label.clip_text = false
	toast_label.max_lines_visible = 2
	toast_label.custom_minimum_size = Vector2(0, 24)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 12)
	toast_label.add_theme_color_override("font_color", UI.PAPER)
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# The brass tick lives inside the toast so it hides with it (the raven note
	# fades the toast out; a lone tick there read as a stray text cursor).
	var toast_row := HBoxContainer.new()
	toast_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_row.add_theme_constant_override("separation", 8)
	toast.add_child(toast_row)
	notice_tick.get_parent().remove_child(notice_tick)
	toast_row.add_child(notice_tick)
	toast_row.add_child(toast_label)
	notice_wrap.add_child(toast)
	root_control.add_child(banner_panel)
	banner_panel.add_theme_stylebox_override("panel", ui.panel_box())
	banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_panel.add_child(banner_row)
	story_banner = ui.portrait_medallion("", banner_row, 38.0)
	story_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_label = Label.new()
	banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	banner_label.add_theme_font_size_override("font_size", 13)
	banner_label.add_theme_color_override("font_color", UI.PAPER)
	banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_row.add_child(banner_label)
	banner_panel.modulate = Color(1, 1, 1, 0)
	banner_panel.hide()
	combat_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	combat_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	combat_banner.add_theme_font_size_override("font_size", 28)
	combat_banner.add_theme_color_override("font_color", UI.GOLD)
	combat_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combat_banner.hide()
	root_control.add_child(combat_banner)
	nav = HBoxContainer.new()
	nav.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav.add_theme_constant_override("separation", 6)
	nav.alignment = BoxContainer.ALIGNMENT_CENTER
	nav.draw.connect(_draw_nav_plate)
	nav.sort_children.connect(nav.queue_redraw)
	dock.add_child(nav)
	nav_attack = ui.command_button("Horn", _test_raid, nav, 60.0)
	nav_attack.set_meta("nav_icon", "horn")
	_paint_ring(nav_attack, UI.BLOOD)
	nav_attack.tooltip_text = "Sound the horn: call the next raid now"
	var spacer_left := Control.new()
	spacer_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer_left.visible = false
	nav.add_child(spacer_left)
	more_button = ui.command_button("More", _toggle_more, nav, 60.0)
	more_button.set_meta("nav_icon", "more")
	_paint_ring(more_button, UI.SLATE)
	more_button.tooltip_text = "More actions"
	collect_all_button = ui.command_button("Collect", _collect_all, nav, 60.0)
	collect_all_button.set_meta("nav_icon", "collect")
	_paint_ring(collect_all_button, UI.SLATE)
	collect_all_button.tooltip_text = "Collect from every workplace"
	repair_all_button = ui.command_button("Repair", _repair_all, nav, 60.0)
	repair_all_button.set_meta("nav_icon", "repair")
	_paint_ring(repair_all_button, UI.SLATE)
	repair_all_button.tooltip_text = "Repair every damaged structure"
	repair_all_button.mouse_entered.connect(_show_repair_hint)
	repair_all_button.mouse_exited.connect(_hide_repair_hint)
	var spacer_right := Control.new()
	spacer_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer_right.visible = false
	nav.add_child(spacer_right)
	nav_shop = ui.command_button("Build", _shop_pressed, nav, 60.0)
	nav_shop.set_meta("nav_icon", "build")
	_paint_ring(nav_shop, UI.GOLD)
	nav_shop.tooltip_text = "Raise new structures"
	_build_more_sheet(root_control)
	repair_hint.add_theme_stylebox_override("panel", ui.panel_box())
	repair_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	repair_hint.hide()
	repair_hint_label.text = "Nothing to repair"
	repair_hint_label.add_theme_font_size_override("font_size", 12)
	repair_hint_label.add_theme_color_override("font_color", UI.PAPER)
	repair_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	repair_hint.add_child(repair_hint_label)
	root_control.add_child(repair_hint)
	root_control.add_child(sidebar)
	sidebar.add_theme_stylebox_override("panel", ui.sheet_box())
	alarm_pulse.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	alarm_pulse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	alarm_pulse.color = Color(0.5, 0.05, 0.08, 0.0)
	root_control.add_child(alarm_pulse)
	# The sheet's Close lives in a header pinned above the scrolling content, so it is one tap away
	# however far a long menu has been scrolled.
	var sheet_box := VBoxContainer.new()
	sheet_box.add_theme_constant_override("separation", 6)
	sidebar.add_child(sheet_box)
	sheet_header = HBoxContainer.new()
	sheet_header.add_theme_constant_override("separation", 8)
	sheet_box.add_child(sheet_header)
	var grip := Control.new()
	grip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet_header.add_child(grip)
	sheet_close_button = ui.command_button("Close", _close_panel, sheet_header, 44.0)
	sheet_close_button.custom_minimum_size = Vector2(92, 44)
	sheet_close_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	sheet_close_button.icon = UI.icon("close", 14)
	sheet_close_button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sheet_close_button.add_theme_constant_override("icon_max_width", 14)
	sheet_close_button.add_theme_font_size_override("font_size", 14)
	sheet_close_button.tooltip_text = "Close this menu"
	side_scroll = ScrollContainer.new()
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sheet_box.add_child(side_scroll)
	side_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_scroll.add_child(side_content)
	sidebar.hide()
	root_control.add_child(placement_box)
	placement_box.add_theme_stylebox_override("panel", ui.panel_box())
	var placement := VBoxContainer.new()
	placement_box.add_child(placement)
	placement_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	placement.add_child(placement_label)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	placement.add_child(actions)
	confirm_button = ui.gold_button("Confirm Build", _confirm_placement, actions, 44.0)
	confirm_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cancel_button := ui.command_button("Cancel", _cancel_placement, actions, 44.0)
	cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	placement_box.hide()
	var welcome_veil := ui.menu_backdrop(root_control)
	root_control.add_child(welcome)
	welcome.visibility_changed.connect(func() -> void: welcome_veil.visible = welcome.visible)
	welcome_veil.visible = welcome.visible
	message.hide()
	root_control.add_child(message)
	root_control.add_child(reset_dialog)
	reset_dialog.title = "Begin a new manor?"
	reset_dialog.dialog_text = "This starts a new village. A recovery archive of this village is kept separately from rotating autosaves."
	reset_dialog.ok_button_text = "Start New Village"
	reset_dialog.confirmed.connect(_confirm_new_game)
	reset_dialog.canceled.connect(_cancel_new_game)
	welcome.add_theme_stylebox_override("panel", ui.sheet_box())
	var intro := VBoxContainer.new()
	intro.add_theme_constant_override("separation", 8)
	intro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Short screens (a phone on its side) scroll the welcome instead of pushing its buttons off screen.
	welcome_scroll = ScrollContainer.new()
	welcome_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	welcome.add_child(welcome_scroll)
	welcome_scroll.add_child(intro)
	welcome_intro = intro
	ui.heading("THE MANOR STANDS", intro)
	ui.title_rule(intro)
	ui.body("Build your village beneath the moon.\nGather, grow, and hold the walls.", intro)
	welcome_help = ui.body("", intro)
	_refresh_input_copy()
	if sim.elapsed <= 0.0:
		ui.body("First steps: Zone \u2192 Farms, paint a 2x2 field, then Collect what it grows. Homes and farms are zoned and rise free; defences are hand-placed in Build. No raid comes until the Chronicle teaches the horn.", intro, 12)
	ui.body("Your current Chronicle objective stays visible while you play. Builds never spend resources until you confirm.", intro, 12)
	ui.body("Saved on this device. The manor keeps earning for up to 8 hours while you are away.", intro, 12)
	var enter_button := ui.gold_button("Continue Village" if sim.elapsed > 0.0 else "Enter Village", _enter_village, intro, 48.0)
	enter_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mentor_button = ui.command_button("Mentor: On" if mentor_enabled else "Mentor: Off", _toggle_mentor, intro)
	mentor_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var reset_button := ui.command_button("New Game...", _request_new_game, intro)
	reset_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_button.disabled = save_blocked


func _research_cost(node: Dictionary) -> String:
	return "%s + %d Insight" % [_cost_text(node["cost"]), int(node["insight"])]


func _toggle_research() -> void:
	research_list.visible = not research_list.visible
	_layout_ui()


func _input_verb() -> String:
	return "Tap" if touch_mode else "Click"


func _refresh_input_copy() -> void:
	if welcome_help == null or not is_instance_valid(welcome_help):
		return
	if touch_mode:
		welcome_help.text = "One finger: tap to select or drag to pan.\nTwo fingers: pinch to zoom, move to pan, twist to orbit.\nSelect a fighter, then tap open ground to give orders."
	else:
		welcome_help.text = "Left-drag to pan, wheel to zoom, right-drag or Q and E to orbit.\nClick buildings or villagers to select them.\nSelect a fighter, then click open ground to give orders."


func _research_surface_ready() -> bool:
	var quest: Dictionary = sim.quest_current()
	return sim.chronicle.act >= 3 or str(quest.get("id", "")) == "the-stone-line" or not sim.living.discoveries.is_empty() or not sim.living.active.is_empty()


func _objective_summary(compact: bool = false) -> String:
	var core: String = _quest_summary(compact)
	var goal: String = _expansion_goal_text()
	if goal.is_empty():
		return core
	return "%s\n%s" % [core, goal]


# The next expansion goal: a ready plot first, then the plot whose Frontier region is furthest along.
func _expansion_goal_text() -> String:
	var best_id: String = ""
	var best_score: int = -1
	for id: String in Sim.EXPANSION_PLOTS:
		if id in sim.expansions:
			continue
		var region: String = str(Sim.EXPANSION_PLOTS[id]["region"])
		var score: int = sim.chronicle.region_index(region)
		if sim.expansion_reason(id).is_empty():
			score = 1000
		if score > best_score:
			best_score = score
			best_id = id
	if best_id.is_empty():
		return ""
	var plot: Dictionary = Sim.EXPANSION_PLOTS[best_id]
	var label: String = str(plot["label"])
	var reason: String = sim.expansion_reason(best_id)
	if reason.is_empty():
		return "%s ready - tap to claim" % label
	var region: String = str(plot["region"])
	if sim.chronicle.region_state(region) in ["secured", "developed"]:
		return "Expand: %s - %s" % [label, reason]
	var region_name: String = str(sim.chronicle.region_data(region).get("name", region))
	return "Expand: %s - buy it or win %s" % [label, region_name]


# Expansion sync: slabs for claimed plots, ghosts for the rest, base edges hidden where a plot now covers them.
# animate true means the newest claim is playing its growth effect.
func _sync_expansion(animate: bool) -> void:
	var newest: String = str(sim.expansions.back()) if animate and not sim.expansions.is_empty() else ""
	expansion.sync(sim, Sim.EXPANSION_PLOTS, newest, battery_saver, low_power, Callable(self, "_impact_burst"))
	for id: String in EXPANSION_EDGE_PARTS:
		var claimed: bool = id in sim.expansions
		for index: int in EXPANSION_EDGE_PARTS[id]:
			if index < ground_parts.size() and is_instance_valid(ground_parts[index]):
				ground_parts[index].visible = not claimed
	_build_grid()


func _claim_plot(id: String) -> void:
	if sim.expand(id):
		_sync_expansion(true)
		_play_sfx("confirm")
	_refresh_hud()


# Objective copy often ends ": 2" (the target); the progress fraction says it
# once, so strip the duplicate ("Wheat Farms standing: 1 of 2", not "2 - 1/2").
func _objective_step_text(objective: Dictionary) -> String:
	var step: String = str(objective.get("text", objective.get("kind", "Next objective")))
	var colon: int = step.rfind(": ")
	if colon > 0 and step.substr(colon + 2).is_valid_int():
		step = step.substr(0, colon)
	return step


func _quest_summary(compact: bool = false) -> String:
	var quest: Dictionary = sim.quest_current()
	if quest.is_empty():
		return "Chronicle complete"
	for objective: Dictionary in quest.get("objectives", []):
		var value: float = sim._objective_value(objective)
		var target_value: float = sim._objective_target(objective)
		if value < target_value:
			var step: String = _objective_step_text(objective)
			if compact:
				return "%s: %d of %d" % [step, int(minf(value, target_value)), int(target_value)]
			return "%s\n%s: %d of %d" % [str(quest["name"]), step, int(minf(value, target_value)), int(target_value)]
	return str(quest["name"])


func _refresh_progressive_ui() -> void:
	var defense_ready: bool = sim.chronicle.act >= 3 or sim.raid_warning or sim.raid_active
	if nav_attack != null and is_instance_valid(nav_attack):
		nav_attack.visible = defense_ready
	if raid_hud != null and is_instance_valid(raid_hud):
		raid_hud.visible = defense_ready
	if more_pave_button != null and is_instance_valid(more_pave_button):
		more_pave_button.visible = "road_masonry" in sim.living.discoveries
	if more_tech_button != null and is_instance_valid(more_tech_button):
		more_tech_button.visible = _research_surface_ready()
	if more_frontier_button != null and is_instance_valid(more_frontier_button):
		more_frontier_button.visible = true   # the Frontier is open from the start: fight for it or buy
	if more_board_button != null and is_instance_valid(more_board_button):
		more_board_button.visible = sim.chronicle.act >= 5
	if more_doctrine_button != null and is_instance_valid(more_doctrine_button):
		more_doctrine_button.visible = sim.chronicle.act >= 5


func _window_min() -> float:
	# Physical window px drive the branches: with canvas_items/expand the
	# logical rect inflates on phones (e.g. 390x844 -> 1440x3114), so
	# logical-only tests never fire there.
	var win: Vector2i = DisplayServer.window_get_size()
	if win.x <= 0 or win.y <= 0:
		return 1280.0
	return minf(float(win.x), float(win.y))


func _is_small() -> bool:
	var size: Vector2 = get_viewport().get_visible_rect().size
	return _window_min() < 460.0 or size.x < 420.0 or minf(size.x, size.y) < 460.0


# A phone on its side: the compact phone HUD, laid out for a short, wide screen.
func _is_landscape_phone() -> bool:
	var size: Vector2 = get_viewport().get_visible_rect().size
	return _is_small() and size.x > size.y * 1.2


# The UI is authored for a 390x844 portrait phone and scaled to fit the window. A phone held sideways
# would shrink every button and line of text to under half its size to fit 844 tall into ~390, so on
# phone-sized landscape screens the UI is drawn at its natural size (1 UI px = 1 CSS px) instead.
# Desktop windows and portrait phones keep the original scale.
func _apply_ui_scale() -> void:
	var window: Window = get_window()
	if window == null:
		return
	var win: Vector2 = Vector2(DisplayServer.window_get_size())
	if win.x <= 0.0 or win.y <= 0.0:
		return
	var dpr: float = maxf(1.0, DisplayServer.screen_get_scale())
	var css: Vector2 = win / dpr
	var factor: float = 1.0
	if css.x > css.y and minf(css.x, css.y) < 500.0:
		var base: float = minf(win.x / 390.0, win.y / 844.0)
		if base / dpr < 0.85:
			factor = dpr / base
	if absf(window.content_scale_factor - factor) > 0.01:
		window.content_scale_factor = factor


func _is_narrow() -> bool:
	var size: Vector2 = get_viewport().get_visible_rect().size
	# Short landscape screens (1280x720 laptops, 1366x768) have room for the
	# compact desktop clusters; stretching them edge to edge buried the village.
	var win: Vector2i = DisplayServer.window_get_size()
	if win.x >= 1000 and win.y >= 560 and win.x > win.y and size.x >= 760.0:
		return false
	return _window_min() < 800.0 or size.x < 760.0


func _layout_ui() -> void:
	if _laying_out:
		return
	_laying_out = true
	_apply_ui_scale()
	_laying_out = false
	var size: Vector2 = get_viewport().get_visible_rect().size
	var narrow: bool = _is_narrow()
	var small: bool = _is_small()
	var landscape: bool = _is_landscape_phone()
	var safe: float = 16.0 if small else UI.SAFE_MARGIN
	crest_label.text = str(sim.chronicle.act_data(sim.chronicle.act).get("numeral", "I"))
	crest_label.tooltip_text = "Act %s - %s" % [str(sim.chronicle.act_data(sim.chronicle.act).get("numeral", "I")), str(sim.chronicle.act_data(sim.chronicle.act).get("name", "Unwritten"))]
	pop_label.text = "%d/%d souls" % [sim.units.size(), sim.beds()]
	title_label.visible = not small
	for label in [raid_hud, quest_label, research_label]:
		label.add_theme_font_size_override("font_size", 12 if small else 14)
	# Sideways the screen is short: the status card keeps souls, level, the next step and the horn
	# timer, and the morale line and expansion goal wait for the upright view or their menus.
	needs_label.visible = not landscape
	toast_label.add_theme_font_size_override("font_size", 11 if landscape else 12)
	toast_label.custom_minimum_size.y = 18 if landscape else 24
	resource_stack_box.add_theme_constant_override("separation", 1 if landscape else 4)
	for resource: String in resource_rows:
		var value: Label = resource_rows[resource]
		value.add_theme_font_size_override("font_size", 13 if landscape else 15)
		var mark: Control = value.get_parent().get_child(0) as Control
		if mark != null:
			mark.custom_minimum_size = Vector2.ONE * (18.0 if landscape else 22.0)
	# Portrait phones: collapse the left dock to title + HUD + raid so the
	# world dominates; Path/Research stay one tap away in the bottom nav.
	var compact_dock: bool = small
	path_button.visible = not compact_dock
	# The next objective stays visible on phones even when the Chronicle button
	# collapses into More. New players should never have to guess what is next.
	quest_label.visible = true
	quest_label.clip_text = compact_dock
	quest_label.autowrap_mode = TextServer.AUTOWRAP_OFF if compact_dock else TextServer.AUTOWRAP_WORD_SMART
	quest_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if compact_dock else TextServer.OVERRUN_NO_TRIMMING
	research_button.visible = not compact_dock and _research_surface_ready()
	research_label.visible = not compact_dock and _research_surface_ready()
	if compact_dock:
		research_list.hide()
	# Phones share the bar's width between the slots; wider screens give each slot a fixed width.
	if small != nav_compact or landscape != nav_sideways:
		nav_compact = small
		nav_sideways = landscape
		for child in nav.get_children():
			if child is Button:
				_repaint_nav(child)
			else:
				child.visible = false
	var bar_h: float = maxf(UI.BOTTOM_BAR_H, bottom.get_combined_minimum_size().y)
	bottom.offset_left = safe
	bottom.offset_right = -safe
	bottom.offset_top = -bar_h - safe
	bottom.offset_bottom = -safe
	# Corners are structural now (ATTACK left, SHOP right): no reorder needed.
	# The two HUD clusters split whatever is left BETWEEN the safe margins, so
	# the budget has to be measured from safe*2, not a hardcoded 44 (which left
	# a 4px overlap on portrait phones).
	var gutter: float = maxf(0.0, size.x - safe * 2.0)
	var dock_width: float = gutter * 0.52 if narrow else UI.RAIL_WIDTH + 198.0
	var stack_width: float = gutter * 0.48 if narrow else 226.0
	if small:
		# Phone pills show an icon and a number only, so the dock takes the room
		# they free and its objective lines wrap less.
		stack_width = minf(112.0, gutter * 0.4)
		dock_width = maxf(0.0, gutter - stack_width - safe * 0.75)
		if landscape:
			# Sideways the screen is wide but short: keep the dock to a corner so the village shows.
			dock_width = minf(dock_width, 270.0)
	left_dock.size = Vector2(dock_width, 0)
	left_dock.position = Vector2(safe, safe)
	resource_stack.size = Vector2(stack_width, 0)
	resource_stack.position = Vector2(size.x - stack_width - safe, safe)
	# Compact resource pills on phones: values only, bars stay on desktop.
	for resource: String in resource_bars:
		var gauge: ProgressBar = resource_bars[resource]
		if is_instance_valid(gauge):
			gauge.visible = not small
	# The story banner sits above the command bar and below the HUD cluster, so
	# it never covers a control the player needs mid-raid.
	var banner_w: float = minf(size.x - safe * 2.0, 420.0)
	if landscape:
		# Sideways, the story line sits at the top between the two HUD corners.
		var gap: float = resource_stack.position.x - (left_dock.position.x + left_dock.size.x) - safe * 2.0
		banner_w = clampf(gap, 240.0, 420.0)
	banner_panel.size = Vector2(banner_w, banner_panel.get_combined_minimum_size().y)
	banner_panel.position = Vector2((size.x - banner_w) * 0.5, safe if landscape else maxf(8.0, bar_h + safe * 2.0 + 120.0))
	if landscape:
		banner_panel.position.x = clampf(banner_panel.position.x, left_dock.position.x + left_dock.size.x + safe, maxf(safe, resource_stack.position.x - safe - banner_w))
	_fit_welcome()
	if welcome.visible:
		_fit_welcome.call_deferred()   # wrapped text reports its height a frame after a width change
	combat_banner.size = Vector2(minf(390.0, size.x - safe * 2.0), 58.0)
	combat_banner.position = Vector2((size.x - combat_banner.size.x) * 0.5, maxf(96.0, size.y * 0.18))
	_fit_sheet()
	_fit_sheet.call_deferred()
	_camera_update()


func _fit_welcome() -> void:
	var size: Vector2 = get_viewport().get_visible_rect().size
	var small: bool = _is_small()
	var landscape: bool = _is_landscape_phone()
	var safe: float = 16.0 if small else UI.SAFE_MARGIN
	var bar_h: float = maxf(UI.BOTTOM_BAR_H, bottom.get_combined_minimum_size().y)
	# The welcome card scrolls when the screen is too short for it, so its buttons are never pushed off.
	var welcome_w: float = minf(480, size.x - 36)
	var welcome_pad: float = welcome.get_theme_stylebox("panel").get_minimum_size().y if welcome.has_theme_stylebox("panel") else 24.0
	welcome_intro.custom_minimum_size.x = welcome_w - 40.0
	# The card stays above the command bar, scrolling when that leaves too little room.
	var welcome_h: float = minf(welcome_intro.get_combined_minimum_size().y + welcome_pad, size.y - bar_h - safe * 3.0)
	welcome.size = Vector2(welcome_w, welcome_h)
	welcome_scroll.custom_minimum_size.y = welcome_h - welcome_pad
	var welcome_y: float = maxf(110, size.y * 0.28)
	if small and not landscape:
		# On a phone the card sits centred between the HUD and the command bar.
		welcome_y = maxf(safe, (size.y - bar_h - safe - welcome_h) * 0.5 + 40.0)
	welcome.position = Vector2((size.x - welcome.size.x) / 2, maxf(safe, minf(welcome_y, size.y - bar_h - safe * 2.0 - welcome_h)))


func _shrink_dock() -> void:
	_fit_sheet()   # refits the dock to its content, then the sheets to the room it leaves


# Kept for callers from the older layout code: the sheets are placed by _fit_sheet now.
func _fit_sidebar() -> void:
	_fit_sheet()


# Panels about one thing in the world (a building, a villager, a lot): on a phone their sheet stays
# low so the thing itself stays in view. Menus (Build, People, Chronicle, Chart...) may use the screen.
func _sheet_is_context() -> bool:
	return panel in ["building", "unit", "workers", "wall_row_upgrade", "action"] or panel.begins_with("realm_") or panel.begins_with("town_")


# Places the menu sheet (sidebar) and the More sheet. Each is as tall as its content needs, up to the
# room it has: on a phone that is everything between the top HUD and the bottom bar (bottom-anchored,
# within thumb reach); sideways it is the left side above the buttons; on desktop a column on the right
# under the resource counts. Runs now and once more deferred, because wrapped text only settles its height after a sort.
func _fit_sheet() -> void:
	if sidebar == null or more_sheet == null or side_content == null:
		return
	if sidebar.visible:
		_lift_sheet_title()
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var small: bool = _is_small()
	var landscape: bool = _is_landscape_phone()
	var safe: float = 16.0 if small else UI.SAFE_MARGIN
	# Wrapped HUD lines only know their height after a sort; shrink the corner panels back to it.
	left_dock.size = Vector2(left_dock.size.x, 0)
	resource_stack.size = Vector2(resource_stack.size.x, 0)
	var bar_top: float = vp.y - maxf(UI.BOTTOM_BAR_H, bottom.get_combined_minimum_size().y) - safe
	var left_bottom: float = left_dock.position.y + maxf(left_dock.size.y, left_dock.get_combined_minimum_size().y)
	var stack_bottom: float = resource_stack.position.y + maxf(resource_stack.size.y, resource_stack.get_combined_minimum_size().y)
	var hud_bottom: float = maxf(left_bottom, stack_bottom)
	var frame: Rect2
	var bottom_anchored: bool = small
	if landscape:
		# The sheet covers the objective dock (it comes back on Close) and the notice line, but never
		# the resource counts or the buttons that open and close it.
		var buttons_top: float = bar_top
		for row: Node in nav.get_parent().get_children():
			if (row == nav or row.name == "TownBar") and (row as Control).is_visible_in_tree():
				buttons_top = (row as Control).get_global_rect().position.y
		var width: float = clampf(resource_stack.position.x - safe * 2.0, 260.0, 520.0)
		frame = Rect2(safe, safe, width, maxf(120.0, buttons_top - 8.0 - safe))
	elif small:
		var top: float = hud_bottom + 10.0
		frame = Rect2(safe, top, vp.x - safe * 2.0, maxf(160.0, bar_top - 8.0 - top))
	elif _is_narrow():
		var top: float = hud_bottom + 16.0
		frame = Rect2(safe, top, vp.x - 32.0, maxf(130.0, bar_top - 12.0 - top))
	else:
		# Desktop: the sheet hangs on the right under the resource counts, which are much shorter than
		# the objective dock, so long menus get most of the screen's height.
		var top: float = stack_bottom + 16.0
		var width: float = 340.0
		frame = Rect2(vp.x - width - safe, top, width, maxf(130.0, bar_top - 12.0 - top))
	for sheet: PanelContainer in [sidebar, more_sheet]:
		var pad: float = sheet.get_theme_stylebox("panel").get_minimum_size().y if sheet.has_theme_stylebox("panel") else 16.0
		var content: float
		if sheet == sidebar:
			content = pad + sheet_header.get_combined_minimum_size().y + 6.0 + side_content.get_combined_minimum_size().y
		else:
			content = pad + more_box.get_combined_minimum_size().y
		var cap: float = frame.size.y
		if sheet == sidebar and small and not landscape and _sheet_is_context():
			cap = minf(cap, maxf(240.0, vp.y * 0.45))
		var height: float = clampf(content, minf(160.0, cap), cap)
		sheet.size = Vector2(frame.size.x, height)
		sheet.position = Vector2(frame.position.x, frame.end.y - height if bottom_anchored else frame.position.y)
	# The placement card hugs its content and sits just above the command bar, never over it.
	placement_box.size = Vector2(minf(330.0, vp.x - 32.0), 0)
	placement_box.position = Vector2(maxf(16.0, (vp.x - placement_box.size.x) * 0.5), bar_top - 12.0 - placement_box.size.y)
	if landscape:
		# Sideways, centre it in the open strip between the two HUD corners when it fits there.
		var left_edge: float = left_dock.position.x + left_dock.size.x + 8.0
		var right_edge: float = resource_stack.position.x - 8.0
		if right_edge - left_edge >= placement_box.size.x:
			placement_box.position.x = (left_edge + right_edge - placement_box.size.x) * 0.5
	# Sideways the sheet lies over the objective dock; fade the dock out rather than show it through.
	left_dock.modulate.a = 0.0 if landscape and (sidebar.visible or more_sheet.visible) else 1.0
	_fit_story_banner(vp, safe, hud_bottom)
	expansion.place_banners(camera, _banner_clip(), _banner_avoid())   # region labels step out from under the sheets


# The story banner and an open sheet share the screen: on a phone the banner rides just above the sheet,
# and when the sheet is tall the sheet gives up the banner's height while the banner shows. Sideways it
# tucks behind the sheet (the Chronicle keeps the line). Desktop sheets sit in a column clear of it.
func _fit_story_banner(vp: Vector2, safe: float, hud_bottom: float) -> void:
	if not _is_small() or not banner_panel.visible:
		return
	var sheets: Array[PanelContainer] = []
	for sheet: PanelContainer in [sidebar, more_sheet]:
		if sheet.visible:
			sheets.append(sheet)
	if sheets.is_empty():
		return
	if _is_landscape_phone():
		banner_panel.position.x = safe
		return
	var top: float = vp.y
	for sheet: PanelContainer in sheets:
		top = minf(top, sheet.position.y)
	var height: float = banner_panel.size.y
	if height > vp.y * 0.3:
		return   # its text has not been wrapped to its width yet; the next layout pass places it
	if banner_panel.position.y + height + 8.0 <= top:
		return
	# The banner is a transient story plate (it retracts on its own after a few seconds); an open
	# menu is the player's active focus and must keep the room the sheet was fitted to. On a short
	# phone the banner would otherwise shrink a long menu to barely a third of the screen, so the
	# banner steps aside instead of the sheet. The objective stays reachable in the dock and in
	# the Chronicle menu, and the banner's own timer still retires it.
	banner_panel.hide()


func _clear_sidebar() -> void:
	hire_buttons.clear()
	build_cards.clear()
	research_sheet_buttons.clear()
	tech_node_buttons.clear()
	mission_rows.clear()
	contract_views.clear()
	mentor_hint = null
	needs_summary = null
	for child in side_content.get_children():
		side_content.remove_child(child)
		child.queue_free()
	_drop_sheet_title()


# A sheet's title rides in the header beside Close instead of under it, so the first thing
# in the sheet is its name and the content starts one row higher.
func _lift_sheet_title() -> void:
	if sheet_header == null or side_content.get_child_count() == 0:
		return
	var first: Node = side_content.get_child(0)
	if not (first is Label and first.has_meta("heading")):
		return
	side_content.remove_child(first)
	_drop_sheet_title()
	var title := first as Label
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.set_meta("lifted", true)
	title.add_theme_font_size_override("font_size", 18)
	sheet_header.add_child(title)
	sheet_header.move_child(title, 0)
	sheet_header.get_child(1).visible = false   # the spacer


func _drop_sheet_title() -> void:
	if sheet_header == null:
		return
	for child in sheet_header.get_children():
		if child.has_meta("lifted"):
			sheet_header.remove_child(child)
			child.queue_free()
		elif not child is Button:
			child.visible = true


func _open_panel(which: String) -> void:
	if panel == "pause" and which != "pause": paused = false
	if which != "wall_row_upgrade": wall_row_preview.clear()
	if which != "renewal": renew_armed = false
	var switching: bool = which != panel or not sidebar.visible
	panel = which
	more_sheet.hide()
	_paint_more()
	sidebar.show()
	if switching and side_scroll != null:
		side_scroll.scroll_vertical = 0   # a newly opened menu starts at its top
	_clear_sidebar()
	match which:
		"build":
			_build_catalog()
		"people":
			roster_count = sim.units.size()
			_label("PEOPLE & WORKERS", side_content, true)
			ui.rule(side_content)
			_label("%d people · %d beds\nHire a role, then select a villager to assign work or train." % [sim.units.size(), sim.beds()], side_content)
			_label(sim.seasons.label(), side_content)
			_label(sim.seasons.visitor_label(), side_content)
			if not sim.seasons.visitor.is_empty():
				var greet_button: Button = _button(str(sim.seasons.WANDERERS[sim.seasons.visitor]["button"]), _greet_wanderer, side_content)
				greet_button.disabled = not sim.seasons.greet_reason(sim).is_empty()
				greet_button.tooltip_text = sim.seasons.greet_reason(sim)
			if not sim.seasons.chronicle_entries.is_empty():
				_label("Village chronicle", side_content, true)
				for entry: String in sim.seasons.chronicle_entries.slice(maxi(0, sim.seasons.chronicle_entries.size() - 3)):
					_label("· " + entry, side_content)
			for role in sim.playable_roles():
				var reason: String = sim.recruit_reason(role)
				var button: Button = _button("Hire " + str(sim.troop_specs[role]["name"]) + "  ·  " + _cost_text(sim.troop_specs[role]["recruitCost"]) + _gear_text(role), _hire.bind(role), side_content)
				button.disabled = not reason.is_empty()
				button.tooltip_text = reason
				hire_buttons[role] = button
			_label("Your villagers", side_content, true)
			for u: Dictionary in sim.units:
				var post: Dictionary = sim.get_building(int(u["workplace"]))
				var suffix: String = sim.building_specs[post["type"]]["name"] if not post.is_empty() else "Jobless, select to assign"
				if sim.troop_specs[u["type"]]["role"] == "combat":
					suffix = "Defender"
				_button("%s the %s Lv%d · %s" % [str(u.get("name", "Villager")), str(u["type"]), u["level"], suffix], _select_unit.bind(int(u["id"])), side_content)
		"quests":
			_build_missions()
		"tech":
			_build_tech_tree()
		"frontier":
			_build_frontier()
		"board":
			_build_board()
		"doctrine":
			_build_doctrines()
		"council":
			_build_council()
		"building":
			_build_inspector()
		"wall_row_upgrade":
			ui.heading("UPGRADE WALL ROW", side_content)
			ui.rule(side_content)
			wall_row_details = ui.body("%d matching walls · Level %d to %d\nTotal: %s\n\nOnly connected walls of the same type and level are included. Every highlighted wall upgrades together, or none do." % [wall_row_preview["ids"].size(), wall_row_preview["tier"], int(wall_row_preview["tier"]) + 1, _cost_text(wall_row_preview["cost"])], side_content)
			ui.body("Village paused while you decide.", side_content, 12)
			wall_row_confirm_button = ui.gold_button("Confirm Row Upgrade", _confirm_wall_row_upgrade, side_content, 44.0)
			wall_row_cancel_button = ui.command_button("Cancel", _open_panel.bind("building"), side_content, 44.0)
		"research":
			_open_panel("tech")
		"workers":
			_build_inspector()
		"unit":
			_unit_inspector()
		"pause":
			_pause_panel()
		"mentor":
			ui.heading("THE OLD BELL", side_content)
			ui.body("A quiet guide, not a compulsory tutorial. You can turn advice off at any time.", side_content)
			mentor_hint = ui.body(_mentor_advice(), side_content)
			ui.command_button("Turn Mentor Off" if mentor_enabled else "Turn Mentor On", _toggle_mentor, side_content)
			ui.gold_button("Open Chronicle", _open_panel.bind("quests"), side_content)
		"needs":
			ui.heading("WARM BEDS, FULL BELLIES", side_content)
			needs_summary = ui.body(sim.needs.summary(sim), side_content)
			ui.body("Every three active minutes, each villager eats five Food. Shortages and missing beds lower morale and productivity, but never secretly kill villagers. Closed or paused time has no penalties.", side_content)
			ui.gold_button("Collect Food", _collect_all, side_content)
			ui.command_button("Raise a Farm", _choose_build.bind("farm"), side_content)
			ui.command_button("Raise a Cottage", _choose_build.bind("cottage"), side_content)
		"expedition":
			_build_expedition()
		"raid_report":
			_build_raid_report()
		"stewards":
			_build_stewards()
		"daily":
			_build_daily()
		"drill":
			_build_drill()
		"vale":
			if has_method("_build_vale"):
				call("_build_vale")
		"renewal":
			_build_renewal()
	_layout_ui()
	_update_marker()


# Stewards: earned helpers, each with an on/off switch once earned (village_stewards.gd).
func _build_stewards() -> void:
	ui.heading("STEWARDS", side_content)
	ui.body("Helpers the manor earns as it grows. They are never bought.", side_content, 12)
	for id: String in Sim.Stewards.ORDER:
		var info: Dictionary = Sim.Stewards.INFO[id]
		ui.rule(side_content)
		_label(str(info["name"]), side_content, true)
		ui.body(str(info["does"]), side_content)
		if sim.stewards.has(id):
			var on: bool = sim.stewards.working(id)
			var button: Button = ui.command_button("At work: On" if on else "At work: Off", _toggle_steward.bind(id), side_content, 40.0)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			ui.body(str(info["earn"]), side_content, 12)


# Daily return (village_daily.gd): the game owns the clock and tells the sim which day it is.
func _visit_today() -> void:
	if save_blocked:
		return
	var today: int = Sim.Daily.day_number(Time.get_unix_time_from_system(), int(Time.get_time_zone_from_system().get("bias", 0)))
	sim.daily.visit(sim, today)
	if sim.daily.just_turned:
		var info: Dictionary = sim.daily.omen_info()
		sim.chronicle.queue_banner("Old Bell", "A new day, day %d of your streak. Omen: %s. %s" % [sim.daily.streak, str(info.get("name", "")), str(info.get("text", ""))])


func _build_daily() -> void:
	ui.heading("TODAY AT THE MANOR", side_content)
	var info: Dictionary = sim.daily.omen_info()
	if info.is_empty():
		ui.body("Open the village to draw today's omen.", side_content)
		return
	_label("Omen: %s" % str(info["name"]), side_content, true)
	ui.body(str(info["text"]), side_content)
	ui.rule(side_content)
	var contract: Dictionary = sim.daily.contract
	var resource: String = str(contract.get("resource", "wood")).capitalize()
	_label("Daily contract", side_content, true)
	ui.body("Gather %s %s today. %s / %s so far." % [UI.big_number(float(contract.get("target", 0))), resource, UI.big_number(sim.daily.progress(sim)), UI.big_number(float(contract.get("target", 0)))], side_content)
	ui.body("Chest: %s" % _cost_text(sim.daily.chest(sim)), side_content, 12)
	if bool(contract.get("claimed", false)):
		ui.body("Claimed. A new contract comes tomorrow.", side_content, 12)
	else:
		var claim: Button = ui.gold_button("Open the Chest", _claim_daily, side_content, 44.0)
		claim.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		claim.disabled = not sim.daily.is_ready(sim)
	ui.rule(side_content)
	_label("Streak: %d day%s" % [sim.daily.streak, "" if sim.daily.streak == 1 else "s"], side_content, true)
	ui.body("Each day in a row adds 10%% to the chest, up to +%d%%. Miss a day and the streak starts again." % int(Sim.Daily.STREAK_STEP * 100.0 * (Sim.Daily.STREAK_CAP - 1)), side_content, 12)


# Weapon Drill (village_drill.gd): a war upgrade with no top, for the big numbers to go into.
func _build_drill() -> void:
	ui.heading("WEAPON DRILL", side_content)
	ui.body("Drill the garrison and every tower, ballista and trap hits harder, for good. Each level costs more than the last. Raids grow with your defences, so the stakes rise too.", side_content)
	ui.rule(side_content)
	_label("Drill level %d · +%d%% weapon damage" % [sim.drill.level, int(roundf((sim.drill.multiplier() - 1.0) * 100.0))], side_content, true)
	var why: String = sim.drill.reason(sim)
	if sim.drill.level < Sim.Drill.MAX_LEVEL:
		ui.body("Next level: %s" % _cost_text(sim.drill.cost()), side_content)
		var train: Button = ui.gold_button("Drill to level %d" % (sim.drill.level + 1), _train_drill, side_content, 44.0)
		train.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		train.disabled = not why.is_empty()
		train.tooltip_text = why
	if not why.is_empty():
		ui.body(why, side_content, 12)


func _train_drill() -> void:
	if sim.drill.train(sim) and sound:
		_play_sfx("upgrade")
	elif sound:
		_play_sfx("deny")
	_open_panel("drill")
	_refresh_hud()


# Manor Renewal (manor_legacy.gd): an optional prestige reset that keeps Moon Seals.
func _build_renewal() -> void:
	ui.heading("MANOR RENEWAL", side_content)
	ui.body("Hand this village to its heirs and raise the manor anew. The village, its stores and its people start fresh; Moon Seals are kept for good, and each one adds %d%% to every workplace's output in every village after." % int(Legacy.SEAL_BONUS * 100.0), side_content)
	ui.rule(side_content)
	_label("Moon Seals held: %d · +%d%% output" % [legacy.seals, int(roundf((legacy.multiplier() - 1.0) * 100.0))], side_content, true)
	ui.body("Renewals so far: %d" % legacy.renewals, side_content, 12)
	var why: String = legacy.reason(sim)
	ui.body("Renewing now pays %d Moon Seals." % legacy.seals_for(sim), side_content)
	if save_blocked:
		why = "Renewal is blocked to protect the original save."
	var button: Button = ui.gold_button("Tap again to renew: this cannot be undone" if renew_armed else "Renew the Manor", _renew_manor, side_content, 44.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.disabled = not why.is_empty()
	button.tooltip_text = why
	ui.body(why if not why.is_empty() else "A recovery copy of this village is kept, as with New Game. The realm stays as it is.", side_content, 12)


func _renew_manor() -> void:
	if not legacy.reason(sim).is_empty() or save_blocked:
		return
	if not renew_armed:
		renew_armed = true
		_open_panel("renewal")
		return
	renew_armed = false
	var old = sim
	var paid: int = legacy.seals_for(old)
	_confirm_new_game()
	if sim == old:
		return   # New Game refused (it says why); nothing is paid
	legacy.record(old)
	if not no_save:
		legacy.save_to()
	sim.legacy_bonus = legacy.multiplier()
	sim.chronicle.queue_banner("Old Bell", "The manor is renewed. %d Moon Seals pass to the new village: every workplace yields %d%% more." % [paid, int(roundf((legacy.multiplier() - 1.0) * 100.0))])
	sim.notice = "Manor renewed / +%d Moon Seals." % paid


func _claim_daily() -> void:
	var banked: Dictionary = sim.daily.claim(sim)
	if banked.is_empty():
		sim.notice = "The chest stays shut until the contract is done." if not sim.daily.is_ready(sim) else "The stores are full."
	else:
		sim.notice = "Daily chest: %s." % _cost_text(banked)
		if sound:
			_play_sfx("upgrade")
	_open_panel("daily")
	_refresh_hud()


func _toggle_steward(id: String) -> void:
	if sim.stewards.toggle(id):
		sim.notice = "%s %s." % [str(Sim.Stewards.INFO[id]["name"]), "is at work" if sim.stewards.working(id) else "rests"]
		_open_panel("stewards")


func _raid_stars(score: int) -> String:
	return "★".repeat(clampi(score, 0, 3)) + "☆".repeat(3 - clampi(score, 0, 3))


func _build_raid_report() -> void:
	var report: Dictionary = sim.home_raid.last
	if report.is_empty():
		_label("NO DEFENSE REPORT YET", side_content, true)
		_label("Hold the Manor when the next horn sounds.", side_content)
		return
	_label("DEFENSE HELD" if report["defense_won"] else "DEFENSE BREACHED", side_content, true)
	_label("Attackers: %s (%d/3)" % [_raid_stars(int(report["stars"])), report["stars"]], side_content, true)
	ui.rule(side_content)
	var loot: Dictionary = report["loot"]
	raid_report_details = _label("Wave %d · %.0fs\n%d%% destruction · %d of %d buildings\nManor Hall: %s\n\nResources stolen\n%d Wood\n%d Food\n%d Gold" % [report["wave"], report["seconds"], report["destruction"], report["destroyed"], report["total"], "fell" if report["hall_lost"] else "standing", loot["wood"], loot["food"], loot["gold"]], side_content)
	_label("One star for the Hall, one for 50% destruction, one for 100%. Walls and traps do not count. Theft is capped at 20% of stocks held when the raid began.", side_content)
	ui.gold_button("Return to Village", _close_panel, side_content)


# The forged gear a veteran role needs, on its own line so the people sheet stays narrow.
func _gear_text(role: String) -> String:
	var gear: Dictionary = sim.gear.config.get("hire", {}).get(role, {})
	return "" if gear.is_empty() else "\n+ " + _cost_text(gear)


func _cost_text(cost: Dictionary, multiline: bool = false) -> String:
	var pieces := PackedStringArray()
	for resource in cost:
		pieces.append("%s %s" % [UI.big_number(float(cost[resource])), str(resource).capitalize()])
	if multiline:
		var lines := PackedStringArray()
		for index in range(0, pieces.size(), 2):
			lines.append(pieces[index] + (" / " + pieces[index + 1] if index + 1 < pieces.size() else ""))
		return "\n".join(lines) if not lines.is_empty() else "Free"
	return " + ".join(pieces) if not pieces.is_empty() else "Free"


# --- Mission panel -----------------------------------------------------------
# Portrait + parchment message + live objectives + optional challenges.

func _build_missions() -> void:
	var quest: Dictionary = sim.quest_current()
	shown_mission = str(quest.get("id", ""))
	var current_act: int = sim.chronicle.act
	ui.heading("THE CHRONICLE", side_content)
	ui.rule(side_content)
	var plate := ui.manor_panel(side_content, true)
	var plate_col := VBoxContainer.new()
	plate_col.add_theme_constant_override("separation", 2)
	plate.add_child(plate_col)
	ui.parchment_text("ACT %s - %s" % [str(sim.chronicle.act_data(current_act).get("numeral", "?")), str(sim.chronicle.act_data(current_act).get("name", "Unwritten"))], plate_col, 15)
	ui.parchment_text(str(sim.chronicle.act_data(current_act).get("summary", "")), plate_col, 13)
	if quest.is_empty():
		ui.parchment_text("Every mission in this act is written. The next page opens when the campaign turns.", plate_col)
		ui.command_button("Frontier", _open_panel.bind("frontier"), side_content, 40.0)
		return
	ui.mission_banner(str(quest.get("giver", "")), str(quest["text"]), side_content)
	var prize := PackedStringArray()
	if int(quest.get("xp", 0)) > 0:
		prize.append("%d XP" % int(quest.get("xp", 0)))
	if int(quest.get("insight", 0)) > 0:
		prize.append("%d Insight" % int(quest.get("insight", 0)))
	if int(quest.get("reputation", 0)) > 0:
		prize.append("%d Rep" % int(quest.get("reputation", 0)))
	var goods := _cost_text(quest.get("rewards", {}))
	if goods != "Free":
		prize.append(goods)
	if not prize.is_empty():
		ui.body("Reward: " + " · ".join(prize), side_content, 12)
	var record: Dictionary = sim.quest_progress.get(str(quest["id"]), {})
	for objective: Dictionary in quest["objectives"]:
		var value: float = sim._objective_value(objective)
		var target: float = sim._objective_target(objective)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		side_content.add_child(row)
		var mark: Label = ui.crest("OK" if value >= target else "-", row, "positive" if value >= target else "iron", 12)
		mark.custom_minimum_size.x = 26
		var text := Label.new()
		text.text = "%s: %d of %d" % [_objective_step_text(objective), int(minf(value, target)), int(target)]
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_theme_font_size_override("font_size", 14)
		text.add_theme_color_override("font_color", UI.PAPER if value >= target else UI.EDGE)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		mission_rows.append({"objective": objective, "text": text, "mark": mark})
		# Quest-called structures (grove, chapel, watchfire…) have no
		# permanent shop card, so the mission itself offers placement.
		if str(objective.get("kind", "")) in ["build", "construct_great_work"] and value < target:
			var need: String = _missing_type(objective["types"])
			if objective["kind"] == "construct_great_work": need = str(sim.chronicle.great_work_data(str(objective.get("id", ""))).get("building", ""))
			var gate: String = sim.unlock_reason(need)
			var raise_button := ui.command_button("Raise", _choose_build.bind(need), row, 44.0)
			raise_button.disabled = not gate.is_empty()
			var need_name: String = str(sim.building_specs.get(need, {}).get("name", need))
			# Zoning may place a different building first: show what is
			# actually queued or rising so the mission never silently stalls.
			var rising: int = 0
			for b: Dictionary in sim.buildings:
				if str(b["type"]) == need and float(b.get("remaining", 0.0)) > 0.0 and float(b.get("hp", 0.0)) > 0.0:
					rising += 1
			var zone_note: String = _zone_progress(need)
			if rising > 0:
				text.text += " · %d rising" % rising
			if not zone_note.is_empty():
				text.text += " · " + zone_note
			raise_button.tooltip_text = gate if not gate.is_empty() else ("Zone ground for %s" % need_name if _zone_grown(need) else "Place %s" % need_name)
			mission_rows.back()["action"] = raise_button
		elif objective["kind"] == "recruit" and not objective["types"].is_empty() and value < target:
			var role: String = str(objective["types"][0])
			var hire := ui.command_button("Hire", _hire.bind(role), row)
			hire.disabled = not sim.recruit_reason(role).is_empty()
			hire.tooltip_text = sim.recruit_reason(role)
			mission_rows.back()["action"] = hire
		elif objective["kind"] == "upgrade" and not objective["types"].is_empty() and value < target:
			mission_rows.back()["action"] = ui.command_button("Inspect", _inspect_subject.bind(str(objective["types"][0])), row)
		elif objective["kind"] == "deliver_resources" and value < target:
			mission_rows.back()["action"] = ui.command_button("Deliver", _deliver_objective.bind(objective), row)
		elif objective["kind"] in ["scout_region", "secure_region", "complete_expedition"] and value < target:
			mission_rows.back()["action"] = ui.command_button("Frontier", _open_panel.bind("frontier"), row)
		elif objective["kind"] == "prestige_unit" and value < target:
			mission_rows.back()["action"] = ui.command_button("Veterans", _open_panel.bind("people"), row)
	var optional: Array = quest.get("optional", [])
	if not optional.is_empty():
		ui.heading("OPTIONAL CHALLENGES", side_content)
		for entry: Dictionary in optional:
			var won: bool = bool(record.get("optional", {}).get(str(entry["id"]), false))
			var orow := HBoxContainer.new()
			orow.add_theme_constant_override("separation", 6)
			side_content.add_child(orow)
			ui.crest("SEAL" if won else "OPEN", orow, "gold" if won else "iron", 11)
			var otext := Label.new()
			otext.text = "%s  (%s)" % [str(entry["text"]), _cost_text(entry.get("reward", {}))]
			otext.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			otext.add_theme_font_size_override("font_size", 12)
			otext.add_theme_color_override("font_color", UI.BRASS if won else UI.EDGE)
			otext.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			orow.add_child(otext)
	# Compact act progress: the current act already has its summary above, so the
	# index only needs numerals, state color and mission counts.
	ui.heading("ACTS", side_content)
	var acts := GridContainer.new()
	acts.columns = 5
	acts.add_theme_constant_override("h_separation", 6)
	acts.add_theme_constant_override("v_separation", 6)
	side_content.add_child(acts)
	for entry: Dictionary in sim.chronicle.acts():
		var number: int = int(str(entry["id"]).replace("act", ""))
		var total: int = 0
		var done_count: int = 0
		for quest_entry: Dictionary in sim.quests:
			if int(quest_entry["act"]) == number:
				total += 1
				if str(quest_entry["id"]) in sim.completed_quests:
					done_count += 1
		var tone := "gold" if number == sim.chronicle.act else ("positive" if number < sim.chronicle.act else "iron")
		var badge := ui.crest(str(entry["numeral"]), acts, tone, 13)
		badge.tooltip_text = "%s — %s\n%d/%d missions" % [str(entry["numeral"]), str(entry["name"]), done_count, total]


# --- Tech tree ---------------------------------------------------------------
# An illuminated chart: six branch tabs, prerequisite lines, cost, duration,
# unlock summary and the reason a node is still sealed.

func _build_tech_tree() -> void:
	var chronicle = sim.chronicle
	if tech_branch.is_empty() or not chronicle.branches().has(tech_branch):
		tech_branch = str(chronicle.branches()[0]) if not chronicle.branches().is_empty() else ""
	ui.heading("THE MANOR CHART", side_content)
	ui.rule(side_content)
	tech_summary = ui.body("Insight %d / %d · tier %d. Research pauses during an alarm." % [int(sim.living.insight), int(sim.living.config["research"]["insight_cap"]), chronicle.current_tier()], side_content)
	var tabs := GridContainer.new()
	tabs.columns = 2
	tabs.add_theme_constant_override("h_separation", 6)
	tabs.add_theme_constant_override("v_separation", 6)
	side_content.add_child(tabs)
	for branch: Variant in chronicle.branches():
		var key := str(branch)
		var branch_ids: Array = chronicle.branch_nodes(key)
		var found: int = 0
		for node_id: Variant in branch_ids:
			if str(node_id) in sim.living.discoveries:
				found += 1
		var tab := ui.command_button(key.to_upper(), _select_tech_branch.bind(key), tabs, 40.0)
		tab.text = "%s\n%d/%d" % [key.to_upper(), found, branch_ids.size()]
		tab.tooltip_text = "%s branch — %d of %d technologies stamped" % [key, found, branch_ids.size()]
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if key == tech_branch:
			ui.paint_command(tab, "gold")
	tech_node_buttons.clear()
	var chart := ui.manor_panel(side_content, true)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	chart.add_child(column)
	var ids: Array = chronicle.branch_nodes(tech_branch)
	for tier in range(1, chronicle.max_tier() + 1):
		var rows: Array[String] = []
		for id: Variant in ids:
			if chronicle.tier_of(str(id)) == tier:
				rows.append(str(id))
		if rows.is_empty():
			continue
		var heading := Label.new()
		var gate: Dictionary = chronicle.tier_data(tier)
		var tier_open: bool = tier <= chronicle.current_tier()
		var tier_done: bool = tier < chronicle.current_tier()
		heading.text = "TIER %d · %s · %s" % [tier, str(gate.get("name", "")).to_upper(), "OPEN" if tier_open else ("ACT %s" % str(gate.get("minAct", "?")))]
		heading.add_theme_font_size_override("font_size", 12)
		heading.add_theme_color_override("font_color", UI.BRASS_SOFT if tier_open and not tier_done else (UI.POSITIVE if tier_done else UI.EDGE))
		column.add_child(heading)
		for id in rows:
			_tech_node_row(id, column)


func _tech_node_row(id: String, chart: VBoxContainer) -> Control:
	var chronicle = sim.chronicle
	var node: Dictionary = chronicle.node(id)
	var row := ui.inset_row(chart, true)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 1)
	row.add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	column.add_child(head)
	var state := "SEALED"
	var tone := "iron"
	if id in sim.living.discoveries:
		state = "STAMPED"
		tone = "gold"
	elif sim.living.active == id:
		state = "%.0fs" % sim.living.remaining
		tone = "ready"
	var reason: String = sim.living.research_reason(sim, id)
	if state == "SEALED" and reason.is_empty():
		state = "READY"
		tone = "ready"
	var stamp: Label = ui.crest(state, head, "parchment" if tone == "iron" else tone, 11)
	var title := Label.new()
	title.text = str(node.get("name", id))
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", UI.PARCHMENT_INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var line := Label.new()
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_font_size_override("font_size", 12)
	line.add_theme_color_override("font_color", UI.PARCHMENT_INK)
	var prereqs: Array = node.get("requires", [])
	var unlocks := PackedStringArray()
	for raw: Variant in node.get("unlocks", []):
		unlocks.append(str(raw).replace("command:", "").replace("doctrine:", "").replace("aura:", "").replace("recipe:", "").replace("variant:", "").replace("greatwork:", "").replace("-", " ").replace("_", " "))
	var unlock_text := ("Unlocks %s\n" % [", ".join(unlocks)]) if not unlocks.is_empty() else ""
	if not prereqs.is_empty():
		var names := PackedStringArray()
		for need: Variant in prereqs:
			names.append(str(chronicle.node(str(need)).get("name", need)))
		line.text = "%safter %s\n%s\n%s · %d Insight · %ds" % [unlock_text, " + ".join(names), str(node.get("behavior", "")), _cost_text(node.get("cost", {})), int(node.get("insight", 0)), int(node.get("seconds", 0))]
	else:
		line.text = "%s%s\n%s · %d Insight · %ds" % [unlock_text, str(node.get("behavior", "")), _cost_text(node.get("cost", {})), int(node.get("insight", 0)), int(node.get("seconds", 0))]
	column.add_child(line)
	var locked := Label.new()
	locked.text = reason
	locked.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	locked.add_theme_font_size_override("font_size", 12)
	locked.add_theme_color_override("font_color", Color("7a3b32"))
	locked.visible = not reason.is_empty()
	column.add_child(locked)
	var action := ui.command_button("Begin %ds" % int(node.get("seconds", 0)), _begin_research.bind(id), column, 44.0)
	action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action.disabled = not reason.is_empty()
	action.visible = id not in sim.living.discoveries and sim.living.active != id
	tech_node_buttons[id] = {"stamp": stamp, "reason": locked, "action": action}
	return row


func _select_tech_branch(branch: String) -> void:
	tech_branch = branch
	if panel == "tech":
		_open_panel("tech")


# --- Frontier / campaign table ----------------------------------------------

func _build_frontier() -> void:
	var chronicle = sim.chronicle
	ui.heading("THE FRONTIER", side_content)
	ui.rule(side_content)
	ui.body("Regions move UNSEEN > SCOUTED > CONTESTED > SECURED > DEVELOPED. Developed regions pay for the manor.", side_content)
	for region_id: String in chronicle.region_order():
		var data: Dictionary = chronicle.region_data(region_id)
		if data.is_empty():
			continue
		var row := ui.inset_row(side_content)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 2)
		row.add_child(column)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 6)
		column.add_child(head)
		ui.crest(chronicle.region_state(region_id).to_upper(), head, "gold" if chronicle.region_state(region_id) == "developed" else "iron", 11)
		var title := Label.new()
		title.text = str(data.get("name", region_id))
		title.add_theme_font_size_override("font_size", 15)
		title.add_theme_color_override("font_color", UI.BRASS)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title)
		var benefit := Label.new()
		benefit.text = str(data.get("benefit", ""))
		benefit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		benefit.add_theme_font_size_override("font_size", 12)
		benefit.add_theme_color_override("font_color", UI.PAPER)
		column.add_child(benefit)
		if chronicle.region_state(region_id) == "developed":
			var gained := Label.new()
			gained.text = str(data.get("developsTo", ""))
			gained.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			gained.add_theme_font_size_override("font_size", 12)
			gained.add_theme_color_override("font_color", UI.POSITIVE)
			column.add_child(gained)
			ui.command_button("Patrol Region", _prepare_expedition.bind(region_id), column)
			continue
		var states: Array = chronicle.region_states()
		var next: String = str(states[mini(chronicle.region_index(region_id) + 1, states.size() - 1)])
		var action := ui.command_button("Prepare Expedition" if next != "developed" else "Patrol Region", _prepare_expedition.bind(region_id), column, 44.0)
		action.disabled = not chronicle.region_reason(region_id, next).is_empty()
		action.tooltip_text = chronicle.region_reason(region_id, next)
		action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if chronicle.region_state(region_id) == "secured":
			ui.command_button("Develop  ·  120 Wood + 40 Stone", _advance_region.bind(region_id, "developed"), column)
	ui.heading("FACTIONS", side_content)
	for entry: Dictionary in sim.world_specs.get("enemyFactions", []):
		var known: bool = sim.wave >= int(entry.get("minWave", 1))
		var frow := HBoxContainer.new()
		frow.add_theme_constant_override("separation", 6)
		side_content.add_child(frow)
		ui.crest(str(entry.get("id", "").substr(0, 2).to_upper()), frow, "danger" if known else "iron", 11)
		var flabel := Label.new()
		flabel.text = "%s · wave %d · %s" % [str(entry.get("name", "")), int(entry.get("minWave", 1)), str(entry.get("lore", ""))]
		flabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		flabel.add_theme_font_size_override("font_size", 12)
		flabel.add_theme_color_override("font_color", UI.PAPER if known else UI.EDGE)
		flabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		frow.add_child(flabel)


func _advance_region(region_id: String, target: String) -> void:
	if target == "developed" and sim.develop_region(region_id):
		_open_panel("frontier")
	_refresh_hud()


# --- Manor Board -------------------------------------------------------------
# Repeatable side work. Never holds essential campaign unlocks.

func _build_board() -> void:
	var chronicle = sim.chronicle
	shown_board_seed = chronicle.board_seed
	ui.heading("THE MANOR BOARD", side_content)
	ui.rule(side_content)
	ui.body("Standing contracts. Reputation %d." % chronicle.reputation, side_content)
	for offer: Dictionary in chronicle.board_offer():
		if offer.is_empty():
			continue
		var template: Dictionary = offer["template"]
		var id: String = str(offer["id"])
		var contract: Dictionary = chronicle.board_contract(id)
		var row := ui.inset_row(side_content)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 2)
		row.add_child(column)
		var head := HBoxContainer.new()
		column.add_child(head)
		ui.crest(str(offer["slot"]).to_upper(), head, "iron", 11)
		var title := Label.new()
		title.text = str(template["name"])
		title.add_theme_font_size_override("font_size", 15)
		title.add_theme_color_override("font_color", UI.BRASS)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title)
		ui.body(str(template.get("text", "")), column, 12)
		var objective: Dictionary = template.get("objective", {})
		var progress := Label.new()
		var reward: Dictionary = chronicle.board_reward(id)
		if contract.is_empty():
			progress.text = "%s · reward %s + %d Insight" % [str(objective.get("kind", "")), _cost_text(reward.get("resources", {})), int(reward.get("insight", 0))]
		else:
			progress.text = "On the board · %d of %d" % [int(contract["progress"]), int(chronicle.board_target(id))]
		progress.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		progress.add_theme_font_size_override("font_size", 12)
		progress.add_theme_color_override("font_color", UI.PAPER)
		column.add_child(progress)
		var action := ui.command_button("Accept", _contract_action.bind(id), column)
		action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		contract_views[id] = {"progress": progress, "action": action}
		if objective["kind"] == "deliver_resources":
			ui.command_button("Deliver Supplies", _deliver_objective.bind(sim._normalise_objectives([objective])[0], id), column)
	_refresh_progression_panels()


func _accept_contract(id: String) -> void:
	if sim.accept_contract(id):
		_open_panel("board")
	_refresh_hud()


func _contract_action(id: String) -> void:
	if sim.chronicle.board_contract(id).is_empty():
		_accept_contract(id)
	else:
		_claim_contract(id)


func _claim_contract(id: String) -> void:
	if not sim.chronicle.board_complete(id):
		sim.notice = "Not finished yet."
		return
	var reward: Dictionary = sim.chronicle.board_reward(id)
	sim._reward(reward.get("resources", {}))
	sim.living.insight = minf(float(sim.living.config["research"]["insight_cap"]), sim.living.insight + float(reward.get("insight", 0)))
	sim.chronicle.reputation += int(reward.get("reputation", 0))
	sim.notice = "Contract paid."
	_open_panel("board")


# --- Doctrines ---------------------------------------------------------------

func _build_doctrines() -> void:
	var chronicle = sim.chronicle
	ui.heading("DOCTRINE", side_content)
	ui.rule(side_content)
	var switching: bool = sim.raid_active or sim.raid_warning
	ui.body("%d of %d slots held. %s" % [chronicle.doctrines.size(), chronicle.doctrine_slots(), "Locked during an alarm." if switching else "Swappable in peace."], side_content)
	for entry: Dictionary in chronicle.doctrines_config():
		var id := str(entry["id"])
		var held: bool = chronicle.has_doctrine(id)
		var row := ui.inset_row(side_content)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 2)
		row.add_child(column)
		var head := HBoxContainer.new()
		column.add_child(head)
		ui.crest("HELD" if held else "OPEN", head, "gold" if held else "iron", 11)
		var title := Label.new()
		title.text = str(entry["name"])
		title.add_theme_font_size_override("font_size", 15)
		title.add_theme_color_override("font_color", UI.BRASS)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title)
		ui.body(str(entry.get("text", "")), column, 12)
		var action: Button
		if switching:
			action = ui.command_button("Held" if held else "Locked during raid", Callable(), column, 34.0)
			action.disabled = true
		else:
			action = ui.gold_button("Release" if held else "Swear", _toggle_doctrine.bind(id), column, 34.0)
		action.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _toggle_doctrine(id: String) -> void:
	var reason: String = sim.chronicle.toggle_doctrine(id, sim.living.discoveries)
	sim.notice = reason if not reason.is_empty() else "Doctrine %s." % ("released" if not sim.chronicle.has_doctrine(id) else "sworn")
	if reason.is_empty():
		_open_panel("doctrine")


# The council: offices and two decrees, paid from Insight. Every control is a 44px hit.
func _build_council() -> void:
	ui.heading("THE LONG TABLE", side_content)
	ui.body("Give your neighbours offices and pass two decrees. loyalty, trade and the Long Night all read from the same numbers.", side_content, 12)
	var r = get("realm")
	if r == null:
		return
	var readout: Dictionary = r.benefit_readout()
	var offices: Dictionary = r.allegiance.get("offices", {})
	for office: Variant in SeasonRules.council_offices():
		var key: String = str(office)
		var holder: String = str(offices.get(key, ""))
		var label: String = r.settlement(holder).get("name", "Empty") if holder != "" else "Empty"
		ui.command_button("%s: %s" % [key.capitalize(), label], _cycle_office.bind(key), side_content, 44.0)
	ui.rule(side_content)
	var decrees: Array = r.allegiance.get("decrees", [])
	for decree: Variant in SeasonRules.decree_ids():
		var id: String = str(decree)
		var active: bool = decrees.has(id)
		var choice := CheckButton.new()
		choice.text = "%s · %d Insight" % [id.capitalize(), int(SeasonRules.council_config().get("decree_cost_insight", 20))]
		choice.custom_minimum_size.y = 44.0
		choice.button_pressed = active
		choice.toggled.connect(_toggle_council_decree.bind(id))
		side_content.add_child(choice)
	ui.rule(side_content)
	_label("Season: %s · cycle %d · %d vassals · %.0f trades/h" % [str(readout["season"]), int(readout["cycle"]), int(readout["vassals"]), float(readout["trades_per_hour"])], side_content, true)
	ui.body("Insight: %.0f" % float(sim.living.insight), side_content, 12)


func _cycle_office(office: String) -> void:
	var r = get("realm")
	if r == null:
		return
	var candidates: Array[String] = [""]
	for site: Dictionary in r.settlements:
		candidates.append(str(site["id"]))
	var offices: Dictionary = r.allegiance.get("offices", {})
	var current: String = str(offices.get(office, ""))
	var next: String = candidates[(candidates.find(current) + 1) % candidates.size()]
	if not r.assign_office(office, next):
		sim.notice = "That neighbour already holds an office."
	_open_panel("council")


func _toggle_council_decree(pressed: bool, id: String) -> void:
	var r = get("realm")
	if r == null:
		return
	if not pressed:
		r.clear_decree(id)
		_open_panel("council")
		return
	var cost: int = int(SeasonRules.council_config().get("decree_cost_insight", 20))
	if float(sim.living.insight) < float(cost):
		sim.notice = "Not enough Insight for that decree."
		_open_panel("council")
		return
	if not r.set_decree(id):
		sim.notice = "That decree is still cooling down or the two slots are full."
		_open_panel("council")
		return
	sim.living.insight = maxf(0.0, float(sim.living.insight) - float(cost))
	sim.notice = "The council passes %s." % id
	_open_panel("council")


# Playable neighbour raid: the game layer pauses the village exactly as it does for
# a Frontier expedition and restores the same way on return.
func _show_neighbour_raid(id: String, fighters: int, strength: int, battle: Dictionary) -> void:
	if neighbour_raid_view != null and is_instance_valid(neighbour_raid_view):
		return
	_cancel_placement()
	touches.clear()
	left_pressed = false
	left_dragged = false
	panning = false
	dragging = false
	pinch_active = false
	pinch_has_mid = false
	var r = get("realm")
	neighbour_raid_view = NeighbourRaid.new()
	neighbour_raid_view.configure(sim, r, _model_factory, id, battle)
	neighbour_raid_view.return_requested.connect(_return_from_neighbour_raid)
	neighbour_raid_view.save_requested.connect(_save_now)
	neighbour_raid_view.pause_changed.connect(music.set_calm)
	hide()
	hud_root.hide()
	sim.paused = true
	tick_accumulator = 0.0
	get_tree().root.add_child(neighbour_raid_view)
	music.set_mood("danger")
	music.set_calm(false)


# Overridden by the realm layer (village_realm.gd); the base game has no realm to save.
func realm_save() -> bool:
	return false


func _save_neighbour_raid() -> void:
	var r = get("realm")
	if r == null or neighbour_raid_view == null or not is_instance_valid(neighbour_raid_view):
		return
	var mission: Dictionary = r.raid_mission.duplicate(true)
	mission["battle"] = neighbour_raid_view.battle_state()
	r.raid_mission = mission
	realm_save()


func _return_from_neighbour_raid(status: String) -> void:
	var r = get("realm")
	if neighbour_raid_view == null or not is_instance_valid(neighbour_raid_view):
		return
	_save_neighbour_raid()
	var result: Dictionary = r.resolve_playable_raid(status)
	if not result.is_empty():
		sim.notice = "Raid %s: %s." % [str(result["site"]), "victory" if bool(result["won"]) else ("withdrawal" if bool(result["withdrawn"]) else "defeat")]
	neighbour_raid_view.queue_free()
	neighbour_raid_view = null
	show()
	hud_root.show()
	camera.make_current()
	sim.paused = paused or not focused
	_refresh_hud()
	_save_now()


# True for buildings that rise on their own on zoned ground instead of being bought (the zoning
# layer answers); the Build menu leaves them out and their upgrades come on their own.
func _zone_grown(_type_name: String) -> bool:
	return false


# Zoning progress for a mission's wanted type (overridden by the zoning layer).
func _zone_progress(_type_name: String) -> String:
	return ""


# A note at the top of the Build menu (the zoning layer points at its zones here).
func _build_catalog_note() -> void:
	pass


# Categorised build cards, each showing the real exported model as a cached thumbnail.
func _build_catalog() -> void:
	_label("RAISE THE VILLAGE", side_content, true)
	ui.rule(side_content)
	_build_catalog_note()
	_label("Choose a structure, %s a tile, then confirm. Nothing is spent until you confirm." % _input_verb().to_lower(), side_content)
	build_cards.clear()
	build_category_order.clear()
	for category: String in UI.CATEGORIES:
		var types: Array = UI.CATEGORY_TYPES[category].filter(func(type_name: String) -> bool: return not _zone_grown(type_name))
		if not (UI.CATEGORY_TYPES[category] as Array).is_empty() and types.is_empty():
			continue
		if types.is_empty():
			if category == "Roads":
				build_category_order.append(category)
				_label("ROADS", side_content, true)
				_button("Pave established dirt  ·  8 Stone", _toggle_pave, side_content)
			continue
		build_category_order.append(category)
		_label(category.to_upper(), side_content, true)
		for type_name: String in types:
			if not (type_name in Sim.BUILD_TYPES) or not sim.building_specs.has(type_name):
				continue
			var spec: Dictionary = sim.building_specs[type_name]
			var owned: int = 0
			for b: Dictionary in sim.buildings:
				if str(b.get("type", "")) == type_name and float(b.get("hp", 0.0)) > 0.0:
					owned += 1
			var lock: String = sim.unlock_reason(type_name)
			var cap_raw: Variant = spec.get("maxCount", 999)
			var cap: int = 999 if cap_raw is Array else int(cap_raw)
			if not lock.is_empty():
				pass   # research/story lock already named by unlock_reason
			elif type_name == "stone_quarry" and "stoneworking" not in sim.living.discoveries:
				lock = "Research Stoneworking first."
			elif type_name == "bathhouse" and "village_medicine" not in sim.living.discoveries:
				lock = "Research Village Medicine first."
			elif owned >= cap:
				lock = "Village limit reached."
			var state: int = ui.card_state_of(not lock.is_empty(), 1.0 if owned > 0 else 0.0)
			var caption := "%s\n%s · %d owned" % [str(spec["name"]), _cost_text(sim.building_cost(type_name)), owned]
			if state == UI.CardState.LOCKED:
				caption += " · Locked"
			var card: Button = ui.button(caption, _choose_build.bind(type_name), side_content, 52.0)
			card.icon = ui.texture(thumbnail_asset(type_name), _model_factory)
			card.expand_icon = true
			card.add_theme_constant_override("icon_max_width", 72)
			card.alignment = HORIZONTAL_ALIGNMENT_LEFT
			card.add_theme_font_size_override("font_size", 13)
			if state == UI.CardState.LOCKED:
				card.disabled = true
				card.tooltip_text = lock
				card.self_modulate = Color(1, 1, 1, 0.72)
			elif state == UI.CardState.UPGRADEABLE:
				card.add_theme_stylebox_override("normal", ui.style(UI.SLATE, UI.GOLD))
			build_cards[type_name] = card
	_label("GREAT WORKS", side_content, true)
	for id: String in sim.chronicle.great_works_config():
		var work: Dictionary = sim.chronicle.great_work_data(id)
		var type_name: String = work["building"]
		var reason: String = sim.unlock_reason(type_name)
		var card := ui.command_button("%s\n%s" % [work["name"], _cost_text(sim.building_cost(type_name), true)], _choose_build.bind(type_name), side_content, 52.0)
		card.add_theme_font_size_override("font_size", 13)
		card.icon = ui.texture(thumbnail_asset(type_name), _model_factory)
		card.expand_icon = true
		card.add_theme_constant_override("icon_max_width", 64)
		card.disabled = not reason.is_empty()
		card.tooltip_text = reason
		build_cards[type_name] = card
	_label("VILLAGE TRADES", side_content, true)
	for type_name: String in sim.playable_building_types():
		if type_name == "hall" or build_cards.has(type_name) or not sim.chronicle.is_unlocked(type_name) or _zone_grown(type_name): continue
		var spec: Dictionary = sim.building_specs[type_name]
		var card := ui.command_button("%s\n%s" % [spec["name"], _cost_text(sim.building_cost(type_name), true)], _choose_build.bind(type_name), side_content, 52.0)
		card.add_theme_font_size_override("font_size", 13)
		card.icon = ui.texture(thumbnail_asset(type_name), _model_factory)
		card.expand_icon = true
		card.add_theme_constant_override("icon_max_width", 64)
		build_cards[type_name] = card


# Extra rows on a building's card from later layers (village_zoning.gd adds farm estates).
func _inspector_extra(_b: Dictionary) -> void:
	pass


func _begin_research(id: String) -> void:
	sim.living.research(sim, id)
	if panel == "tech":
		_open_panel("tech")
	_refresh_hud()


func _open_workers() -> void:
	_open_panel("people" if sim.get_building(selected_building).is_empty() else "workers")


func _build_inspector() -> void:
	var b: Dictionary = sim.get_building(selected_building)
	if b.is_empty():
		return
	# Compact Manor sheet: title crest, then recessed rows. No giant cards.
	var head := ui.inset_row(side_content)
	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override("separation", 8)
	head.add_child(head_row)
	ui.crest("LV%d" % int(b["tier"]), head_row, "gold", 13)
	var title := Label.new()
	title.text = str(sim.building_specs[b["type"]]["name"])
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", UI.BRASS)
	head_row.add_child(title)
	inspect_hp = ui.bar(0, 1, side_content)
	inspect_text = _label("", side_content)
	inspect_text.add_theme_color_override("font_color", UI.PAPER)
	var output := ui.inset_row(side_content)
	var ocol := VBoxContainer.new()
	ocol.add_theme_constant_override("separation", 1)
	output.add_child(ocol)
	ui.body("ON-SITE RESERVE", ocol, 12)
	var produced: Variant = sim.building_specs[b["type"]].get("production")
	ui.body(str(sim.building_specs[b["type"]].get("name", "")) + (" · no output" if produced == null else " · %s" % str(produced).capitalize()), ocol, 13)
	inspect_reserve = ui.bar(0, 1, ocol)
	if produced != null and sim.crew_of(b) == 0 and float(b["remaining"]) <= 0.0:
		ui.body("No workers yet · a crew adds 25% output", ocol, 12)
	var regen: Dictionary = sim.regen_state(b)
	if str(regen["state"]) != "none":
		ui.body(str(regen["label"]), ocol, 12)
	var soil: Dictionary = sim.soil_state(b)
	if str(soil["state"]) != "none":
		ui.body(str(soil["label"]), ocol, 12)
		var fallow_button: Button = ui.command_button("Work field again" if bool(b.get("fallow", false)) else "Rest field (fallow)", _toggle_fallow, ocol, 36.0)
		fallow_button.tooltip_text = "A fallow field yields nothing while its soil recovers three times as fast" if not bool(b.get("fallow", false)) else "Put this field back to work"
	var perk: String = sim.perks.describe(sim, b)
	if not perk.is_empty():
		ui.body(perk, ocol, 12)
	var gear_line: String = sim.gear.describe(sim, b)
	if not gear_line.is_empty():
		ui.body(gear_line, ocol, 12)
	var crew := ui.inset_row(side_content)
	var crew_row := HBoxContainer.new()
	crew_row.add_theme_constant_override("separation", 6)
	crew.add_child(crew_row)
	ui.crest("CREW", crew_row, "iron", 12)
	var workplace: String = str(sim.building_specs[b["type"]].get("workplace", ""))
	var posted: int = 0
	for u: Dictionary in sim.units:
		if workplace != "" and str(u["type"]) == workplace and int(u["workplace"]) == selected_building:
			posted += 1
			ui.portrait_medallion(str(u["type"]), crew_row, 26.0)
	ui.crest("%d/%d" % [posted, sim.crew_cap(b)], crew_row, "ready" if posted > 0 else "iron", 12)
	_inspector_extra(b)
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 8)
	side_content.add_child(act_row)
	inspect_collect = ui.command_button("Collect", _collect_selected, act_row, 40.0)
	inspect_collect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspect_upgrade = ui.command_button("Upgrade", _upgrade_selected, act_row, 40.0)
	inspect_upgrade.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if sim.upgrade_reason(selected_building).is_empty() and not _zone_grown(str(b["type"])):
		ui.paint_command(inspect_upgrade, "gold")
	ui.body("Move and Repair are under More.", side_content)
	if _zone_grown(str(b["type"])):
		_label("Grows a tier on its own as the village grows.", side_content)
	else:
		_label("Upgrade: %s." % _cost_text(sim.building_cost(b["type"], int(b["tier"]) + 1)), side_content)
	_label("Matching workers", side_content, true)
	for u: Dictionary in sim.units:
		if workplace != "" and str(u["type"]) == workplace:
			var text: String = "Release " if int(u["workplace"]) == selected_building else "Assign "
			_command_button_with(text, str(u["type"]).capitalize(), _assign.bind(int(u["id"]), -1 if int(u["workplace"]) == selected_building else selected_building), side_content, 34.0)
	_refresh_inspector()


func _command_button_with(prefix: String, name: String, action: Callable, parent: Node, minimum: float) -> Button:
	var made: Button = ui.command_button(prefix + name, action, parent, minimum)
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	made.add_theme_font_size_override("font_size", 13)
	return made


func _unit_inspector() -> void:
	var u: Dictionary = sim.get_unit(selected_unit)
	if u.is_empty():
		return
	_label("%s the %s · Level %d" % [str(u.get("name", "Villager")), str(u["type"]), u["level"]], side_content, true)
	_label("Trait: " + sim.seasons.trait_line(str(u.get("trait", ""))), side_content)
	ui.rule(side_content)
	inspect_text = _label("", side_content)
	_label("%s open ground to move. Orders keep carried goods and assignments." % _input_verb(), side_content)
	_button("Hold position", _hold_selected, side_content)
	_button("Resume duties", _resume_selected, side_content)
	var training_cost: Dictionary = sim.troop_specs[u["type"]]["levelCost"].duplicate()
	for resource in training_cost:
		training_cost[resource] = float(training_cost[resource]) * int(u["level"])
	var train_button: Button = _button("Train  ·  " + _cost_text(training_cost), _train_selected, side_content)
	train_button.disabled = int(u["level"]) >= 25
	train_button.tooltip_text = "Already at the level cap" if train_button.disabled else "Train to the next level"
	var prestige_button: Button = ui.command_button("Prestige: reset to Lv 1, keep honors", _prestige_selected, side_content)
	prestige_button.disabled = int(u["level"]) < 25
	prestige_button.tooltip_text = "Reach level 25 to prestige" if prestige_button.disabled else "Reset to level 1 and keep honors"
	for b: Dictionary in sim.buildings:
		if str(sim.building_specs[b["type"]].get("workplace", "")) == str(u["type"]) and b["hp"] > 0 and b["remaining"] <= 0:
			_button("Assign to %s #%d" % [sim.building_specs[b["type"]]["name"], b["id"]], _assign.bind(selected_unit, int(b["id"])), side_content)
	if int(u["workplace"]) >= 0:
		_button("Release workplace", _assign.bind(selected_unit, -1), side_content)
	_refresh_inspector()


func _refresh_inspector() -> void:
	if panel == "building" and inspect_text != null:
		var shown: Dictionary = sim.get_building(selected_building)
		if not shown.is_empty():
			inspect_text.text = "Tier %d · HP %d of %d\nOn-site reserve %d / %d\nCollect whenever you need it." % [shown["tier"], shown["hp"], shown["max_hp"], shown["reserve"], sim.reserve_cap(shown)]
			if sim.rebuild.is_ruin(shown) and sim.rebuild.priority(sim, shown) >= 0:
				var rising: String = "Builders are rebuilding it: %d%% done." % int(float(shown.get("rebuild", 0.0)) * 100.0)
				if not sim.rebuild.can_work(sim, shown):
					rising = "Builders will rebuild it when the stores hold %s." % _cost_text(sim.rebuild.step_cost(sim, shown))
				inspect_text.text = "Ruined · %s" % rising
				if sim.rebuild.trickle_rate(sim, shown) > 0.0:
					inspect_text.text += "\nIt still yields a little until then."
			if inspect_collect != null and is_instance_valid(inspect_collect):
				inspect_collect.disabled = float(shown.get("reserve", 0.0)) < 1 or float(shown.get("hp", 0.0)) <= 0 or float(shown.get("remaining", 0.0)) > 0
				inspect_collect.tooltip_text = "Nothing to collect yet" if inspect_collect.disabled else "Bank the on-site reserve of %s" % str(sim.building_specs[shown["type"]]["name"])
			if inspect_upgrade != null and is_instance_valid(inspect_upgrade):
				var upgrade_reason: String = sim.upgrade_reason(selected_building)
				if _zone_grown(str(shown["type"])):
					upgrade_reason = "Grows a tier on its own as the village grows."
				inspect_upgrade.disabled = not upgrade_reason.is_empty()
				inspect_upgrade.tooltip_text = upgrade_reason if not upgrade_reason.is_empty() else "Upgrade to tier %d" % (int(shown["tier"]) + 1)
			if inspect_hp != null and is_instance_valid(inspect_hp):
				inspect_hp.max_value = maxf(1.0, float(shown["max_hp"]))
				inspect_hp.value = clampf(float(shown["hp"]), 0.0, maxf(1.0, float(shown["max_hp"])))
			if inspect_reserve != null and is_instance_valid(inspect_reserve):
				inspect_reserve.max_value = maxf(1.0, float(sim.reserve_cap(shown)))
				inspect_reserve.value = clampf(float(shown["reserve"]), 0.0, maxf(1.0, float(sim.reserve_cap(shown))))
	elif panel == "unit" and inspect_text != null:
		var unit: Dictionary = sim.get_unit(selected_unit)
		if not unit.is_empty():
			inspect_text.text = "HP %d / %d\nDuty: %s\nCarrying: %d %s" % [unit["hp"], unit["max_hp"], unit["phase"], unit["carry"], str(unit["carry_resource"]).capitalize()]
	_refresh_actions()


# The bottom action bar always mirrors the live selection, whatever panel is open.
func _refresh_actions() -> void:
	if collect_button == null:
		return
	var b: Dictionary = sim.get_building(selected_building)
	if b.is_empty():
		collect_button.disabled = sim.buildings.is_empty()
		collect_button.tooltip_text = "Collect from every workplace"
	else:
		collect_button.disabled = float(b.get("reserve", 0.0)) < 1 or float(b.get("hp", 0.0)) <= 0 or float(b.get("remaining", 0.0)) > 0
		collect_button.tooltip_text = "Bank the on-site reserve of %s" % str(sim.building_specs[b["type"]]["name"])
	upgrade_button.visible = not b.is_empty()
	upgrade_button.disabled = b.is_empty() or not sim.upgrade_reason(selected_building).is_empty()
	upgrade_button.tooltip_text = sim.upgrade_reason(selected_building) if not b.is_empty() else "Select a building"
	if row_upgrade_button != null and is_instance_valid(row_upgrade_button):
		var row_ids: Array[int] = sim.wall_row(selected_building)
		row_upgrade_button.visible = row_ids.size() > 1
		var row_reason: String = sim.upgrade_wall_row_reason(selected_building)
		row_upgrade_button.disabled = row_ids.size() <= 1 or not row_reason.is_empty()
		row_upgrade_button.text = "Upgrade Row ×%d" % row_ids.size() if row_ids.size() > 1 else "Upgrade Row"
		row_upgrade_button.tooltip_text = row_reason if not row_reason.is_empty() else "Upgrade this connected wall row together"
		if row_ids.size() > 1 and row_reason.is_empty():
			row_upgrade_button.tooltip_text += " / " + _cost_text(_cost_times(sim.building_cost(str(b["type"]), int(b["tier"]) + 1), row_ids.size()))
	repair_button.visible = not b.is_empty()
	repair_button.disabled = b.is_empty() or float(b["hp"]) >= float(b["max_hp"]) or float(b["remaining"]) > 0
	repair_button.tooltip_text = "Select a building" if b.is_empty() else ("Still under construction" if float(b["remaining"]) > 0 else ("Already at full health" if float(b["hp"]) >= float(b["max_hp"]) else "Repair spends 15 HP per Wood"))
	move_button.visible = not b.is_empty()
	move_button.disabled = b.is_empty() or sim.raid_active or sim.raid_warning or float(b.get("remaining", 0.0)) > 0
	move_button.tooltip_text = "Select a building" if b.is_empty() else ("Cannot move during a raid" if sim.raid_active or sim.raid_warning else ("Still under construction" if float(b.get("remaining", 0.0)) > 0 else "Relocate the site"))
	if workers_button != null:
		workers_button.disabled = sim.units.is_empty()


func _close_panel() -> void:
	if panel == "pause":
		paused = false
	# Closing a building/unit sheet ends the selection, so the bottom bar
	# returns to Build instead of staying on a greyed Upgrade.
	if panel in ["building", "unit", "wall_row_upgrade"]:
		selected_building = -1
		selected_unit = -1
	panel = ""
	wall_row_preview.clear()
	_update_marker()
	_refresh_shop()
	sidebar.hide()
	_layout_ui()   # the HUD and story banner take back the sheet's room


func _pause_panel() -> void:
	_label("QUIET HOURS", side_content, true)
	ui.rule(side_content)
	_label("Simulation is paused. Your village saves locally. While the game is closed, workplaces and the town keep earning for up to 8 hours; nothing else happens.", side_content)
	var resume_button := ui.gold_button("Resume", _close_panel, side_content, 44.0)
	resume_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var save_button := ui.command_button("Save now", _save_now, side_content, 40.0)
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var update_btn: Button = ui.command_button("Update Game", _update_game, side_content, 40.0)
	update_btn.tooltip_text = "Save the village and reload the latest build."
	update_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for setting: Array in [["Sound On / Off", _toggle_sound]]:
		var setting_button := ui.command_button(str(setting[0]), setting[1], side_content, 40.0)
		setting_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_button = ui.command_button("Grid: On" if show_grid else "Grid: Off", _toggle_grid, side_content, 40.0)
	grid_button.tooltip_text = "Show or hide the 20x16 tile grid."
	grid_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	power_button = ui.command_button("Battery saver: On" if battery_saver else "Battery saver: Off", _toggle_power, side_content, 40.0)
	power_button.tooltip_text = "Cap at 30 fps to save battery."
	power_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shadow_button = ui.command_button("Shadows: On" if shadows_on else "Shadows: Off", _toggle_shadows, side_content, 40.0)
	shadow_button.tooltip_text = "Toggle sun shadows (biggest phone speedup)."
	shadow_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quality_button = ui.command_button(_quality_text(), _cycle_quality, side_content, 40.0)
	quality_button.tooltip_text = "Low, Medium or High graphics. Auto picks Medium on phones."
	quality_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fps_label = ui.body("Frame rate: measuring...", side_content, 12)
	fps_clock = 0.0
	var recenter_button := ui.command_button("Recenter camera", _recenter, side_content, 40.0)
	recenter_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label("Chronicle, research, defenses, doctrines, regions and Great Works are live. Closed time does not advance the village.", side_content)
	ui.command_button("Mentor: On" if mentor_enabled else "Mentor: Off", _toggle_mentor, side_content)
	ui.command_button("New Game...", _request_new_game, side_content).disabled = save_blocked


func _enter_village() -> void:
	started = true
	sim.paused = paused or not focused
	welcome.hide()
	if not save_blocked:
		sim.notice = _mentor_advice() if mentor_enabled else "Next / " + _objective_summary(true)
	music.enter("night" if night else "day")
	music.set_calm(sim.paused)
	music.set_enabled(sound)
	_refresh_hud()
	if not sim.frontier.active.is_empty() and not is_instance_valid(battle_view):
		_show_frontier_battle()
	var r = get("realm")
	if r != null and not r.raid_mission.is_empty() and str(r.raid_mission.get("stage", "")) == "battle":
		var mission: Dictionary = r.raid_mission
		var saved_battle: Variant = mission.get("battle", {})
		if saved_battle is Dictionary and not (saved_battle as Dictionary).is_empty() \
				and str((saved_battle as Dictionary).get("status", "running")) == "running":
			_show_neighbour_raid(str(mission["site"]), int(mission.get("fighters", 2)),
				int(mission.get("strength", 2)), saved_battle as Dictionary)
	sim.legacy_bonus = legacy.multiplier()
	_offer_offline(sim.away_seconds)
	sim.away_seconds = 0.0
	_visit_today()


func _mentor_advice() -> String:
	if not mentor_enabled:
		return "Advice is off. The Chronicle and building details remain available."
	if sim.raid_warning or sim.raid_active:
		return "The horn sounds. Repair the walls and let your defenders hold the Manor."
	var quest: Dictionary = sim.quest_current()
	if quest.is_empty():
		return "Your Chronicle is written. Tend the village and explore the frontier."
	for objective: Dictionary in quest["objectives"]:
		if sim._objective_value(objective) < sim._objective_target(objective):
			return "%s: %s%s" % [str(quest["name"]), str(objective.get("text", quest["text"])), _mentor_how(objective)]
	return "The next page of the Chronicle is ready."


# One honest next tap for the current objective, so early advice teaches the
# verb instead of repeating the goal. Zone-grown buildings are painted, not bought.
func _mentor_how(objective: Dictionary) -> String:
	var kind: String = str(objective.get("kind", ""))
	var types: Array = objective.get("types", [])
	var first: String = str(types[0]) if not types.is_empty() else ""
	if kind == "build" and not first.is_empty():
		if _zone_grown(first):
			return " \u2014 %s Zone, paint its ground (2x2 for a farm); it rises free." % _input_verb()
		return " \u2014 %s Build and place it by hand; nothing is spent until you confirm." % _input_verb()
	if kind == "recruit":
		return " \u2014 open People to hire, or wait for a newcomer to take the job."
	if kind in ["gather", "deliver_resources"]:
		return " \u2014 %s Collect to bank what your workplaces have made." % _input_verb()
	if kind == "survive_raid":
		return " \u2014 defences are hand-placed in Build; the horn warns before raiders arrive."
	return ""


func _prepare_expedition(region: String) -> void:
	expedition_region = region
	expedition_crew.clear()
	for unit: Dictionary in sim.units:
		if unit["hp"] > 0.0 and sim.troop_specs[unit["type"]]["role"] == "combat" and expedition_crew.size() < 8:
			expedition_crew.append(int(unit["id"]))
	_open_panel("expedition")


func _build_expedition() -> void:
	ui.heading(str(sim.chronicle.region_data(expedition_region).get("name", "Expedition")), side_content)
	ui.body("Choose up to eight defenders. Costs 20 Food and 10 Gold. Your village pauses while you are away; fallen defenders return recovering.", side_content)
	for unit: Dictionary in sim.units:
		if unit["hp"] <= 0.0 or sim.troop_specs[unit["type"]]["role"] != "combat": continue
		var choice := CheckButton.new()
		choice.text = "%s Lv%d · %.0f HP" % [str(unit["type"]).capitalize(), unit["level"], unit["hp"]]
		choice.custom_minimum_size.y = 44.0
		choice.button_pressed = int(unit["id"]) in expedition_crew
		choice.toggled.connect(_choose_crew.bind(int(unit["id"])))
		side_content.add_child(choice)
	expedition_launch = ui.gold_button("Enter Battle Map", _start_expedition, side_content)
	expedition_feedback = ui.body(sim.frontier.reason(sim, expedition_region, expedition_crew), side_content, 12)
	_refresh_progression_panels()


func _choose_crew(chosen: bool, id: int) -> void:
	if chosen and id not in expedition_crew:
		expedition_crew.append(id)
	elif not chosen:
		expedition_crew.erase(id)


func _start_expedition() -> void:
	if sim.frontier.begin(sim, expedition_region, expedition_crew):
		_close_panel()
		_show_frontier_battle()
	else:
		_refresh_hud()


func _show_frontier_battle() -> void:
	_cancel_placement()
	touches.clear()
	left_pressed = false
	left_dragged = false
	panning = false
	dragging = false
	pinch_active = false
	pinch_has_mid = false
	var scene: PackedScene = load("res://scenes/frontier_battle.tscn")
	battle_view = scene.instantiate()
	battle_view.sim = sim
	battle_view.model_factory = _model_factory
	battle_view.return_requested.connect(_return_from_frontier)
	battle_view.save_requested.connect(_save_now)
	battle_view.pause_changed.connect(music.set_calm)
	hide()
	hud_root.hide()
	sim.paused = true
	tick_accumulator = 0.0
	get_tree().root.add_child(battle_view)
	music.set_mood("danger")
	music.set_calm(false)


func _return_from_frontier() -> void:
	if not sim.frontier.settle(sim): return
	battle_view.queue_free()
	battle_view = null
	show()
	hud_root.show()
	camera.make_current()
	sim.paused = paused or not focused
	_refresh_hud()
	_save_now()


func _toggle_mentor() -> void:
	mentor_enabled = not mentor_enabled
	mentor_button.text = "Mentor: On" if mentor_enabled else "Mentor: Off"
	_save_settings()
	if panel in ["mentor", "pause"]:
		_open_panel(panel)
	sim.notice = _mentor_advice()
	_refresh_hud()


func _request_new_game() -> void:
	if save_blocked:
		sim.notice = "New Game is blocked to protect the original save."
		_refresh_hud()
		return
	reset_was_paused = paused
	paused = true
	reset_dialog.popup_centered(Vector2i(320, 180))


func _cancel_new_game() -> void:
	reset_dialog.hide()
	paused = reset_was_paused


func _confirm_new_game() -> void:
	var fresh = Sim.new()
	if save_blocked or not sim.frontier.active.is_empty() or (not no_save and (not sim.save_game(save_path + ".previous") or not fresh.save_game(save_path))):
		_cancel_new_game()
		sim.notice = "New Game cancelled. The current village and last save are unchanged."
		_refresh_hud()
		return
	reset_dialog.hide()
	_close_panel()
	_cancel_placement()
	for tween: Tween in effect_tweens:
		tween.kill()
	effect_tweens.clear()
	for effect: Node in effect_nodes:
		if is_instance_valid(effect): effect.queue_free()
	effect_nodes.clear()
	burst_pool.reset()
	sim = fresh
	_sync_expansion(false)
	selected_building = -1
	selected_unit = -1
	building_views.clear()
	view_revision = -1
	road_revision = -2
	tick_accumulator = 0.0
	save_accumulator = 0.0
	banner_left = 0.0
	banner_panel.hide()
	alarm_latched = false
	seen_raid_report = 0
	for actor in actor_layer.get_children():
		actor_layer.remove_child(actor)
		actor.queue_free()
	actors.clear()
	_rebuild_buildings()
	_update_actors(0.0)
	_update_roads()
	_recenter()
	paused = false
	_enter_village()


func _open_pause() -> void:
	paused = true
	_open_panel("pause")


func _choose_build(type_name: String) -> void:
	_play_sfx("click")
	build_type = type_name
	moving_id = -1
	paving = false
	selected_building = -1
	selected_unit = -1
	preview_tile = NO_TILE
	placement_anchor = NO_TILE
	placement_row.clear()
	more_sheet.hide()
	_close_panel()
	placement_box.show()
	_fit_sheet.call_deferred()   # size the card to its text, above the command bar
	placement_label.text = "Place %s · %s the map" % [str(sim.building_specs[type_name]["name"]), _input_verb().to_lower()]
	confirm_button.disabled = true
	confirm_button.text = "Confirm Build"


# Paving mode: live reasons come from the living system, and nothing is spent until confirm.
func _toggle_pave() -> void:
	if paving:
		_cancel_placement()
		return
	_play_sfx("click")
	paving = true
	build_type = ""
	moving_id = -1
	selected_building = -1
	selected_unit = -1
	preview_tile = NO_TILE
	placement_anchor = NO_TILE
	placement_row.clear()
	more_sheet.hide()
	_close_panel()
	placement_box.show()
	_fit_sheet.call_deferred()   # size the card to its text, above the command bar
	placement_label.text = "Pave stone road · %s a worn dirt trail" % _input_verb().to_lower()
	confirm_button.disabled = true
	confirm_button.text = "Confirm Pave"


func _placement_active() -> bool:
	return paving or not build_type.is_empty()


func _is_wall_row_mode() -> bool:
	return moving_id < 0 and build_type in ["wall", "stonewall"]


func _wall_row_tiles(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if a == NO_TILE or b == NO_TILE:
		return out
	var dx: int = b.x - a.x
	var dy: int = b.y - a.y
	if absi(dx) >= absi(dy):
		var step_x: int = 1 if dx >= 0 else -1
		for x in range(a.x, b.x + step_x, step_x):
			out.append(Vector2i(x, a.y))
	else:
		var step_y: int = 1 if dy >= 0 else -1
		for y in range(a.y, b.y + step_y, step_y):
			out.append(Vector2i(a.x, y))
	return out


func _cost_times(cost: Dictionary, count: int) -> Dictionary:
	var total: Dictionary = {}
	for resource: Variant in cost:
		total[resource] = int(cost[resource]) * count
	return total


func _placement_tiles() -> Array[Vector2i]:
	if _is_wall_row_mode() and not placement_row.is_empty():
		return placement_row
	var out: Array[Vector2i] = []
	if preview_tile != NO_TILE:
		out.append(preview_tile)
	return out


func _placement_reason() -> String:
	if preview_tile == NO_TILE:
		return "%s a tile on the map" % _input_verb()
	if paving:
		return sim.living.pave_reason(sim, preview_tile)
	if _is_wall_row_mode() and placement_row.size() > 1:
		return sim.build_row_reason(build_type, placement_row)
	return sim.build_reason(build_type, preview_tile.x, preview_tile.y, moving_id)


func _ghost_tile(tile: Vector2i, size: int, valid: bool, tint: Color) -> void:
	var centre := Vector2(tile) + Vector2.ONE * size * 0.5
	var edge: Color = tint if valid else Color("d26c62")
	var ghost: MeshInstance3D = _box(Vector3(size * TILE - 0.1, 0.14, size * TILE - 0.1), world_position(centre, 0.12), edge, ghost_layer)
	var material: StandardMaterial3D = ghost.material_override
	material.albedo_color.a = 0.35
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# Footprint outline: four edge bars, valid green / invalid red.
	var half: float = size * TILE * 0.5
	var centre3: Vector3 = world_position(centre, 0.16)
	for offset in [Vector3(0, 0, -half), Vector3(0, 0, half)]:
		var bar: MeshInstance3D = _box(Vector3(size * TILE, 0.1, 0.12), centre3 + offset, edge, ghost_layer)
		(bar.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for offset in [Vector3(-half, 0, 0), Vector3(half, 0, 0)]:
		var bar: MeshInstance3D = _box(Vector3(0.12, 0.1, size * TILE), centre3 + offset, edge, ghost_layer)
		(bar.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# Real-model ghost at alpha 0.45 (single placement only, not wall rows).
	if not paving and moving_id < 0 and not build_type.is_empty() and not _is_wall_row_mode():
		var key: String = model_asset(build_type, 1)
		var model: Node3D = _model(key)
		var dims: Array = catalog[key]["dimensions_m"] if catalog.has(key) else [2.0, 2.0, 2.0]
		var factor: float = minf(1.6, (float(size) * TILE - 0.15) / maxf(float(dims[0]), float(dims[2])))
		var tall: float = 1.0 if build_type in FLAT_BUILDINGS else BUILDING_HEIGHT_SCALE
		model.scale = Vector3(factor, factor * tall, factor)
		model.position = world_position(centre, 0.06)
		ghost_layer.add_child(model)
		var stack: Array[Node] = [model]
		while not stack.is_empty():
			var node: Node = stack.pop_back()
			if node is MeshInstance3D:
				var mesh_node := node as MeshInstance3D
				mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var ghost_mat := StandardMaterial3D.new()
				ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				ghost_mat.albedo_color = Color(edge, 0.45)
				ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mesh_node.material_override = ghost_mat
			for child in node.get_children():
				stack.append(child)


# Edge-pan while placing: pointer within 36 px of a screen edge pans 14 m/s.
func _placement_edge_pan(delta: float) -> void:
	if not _placement_active() or touch_mode or delta <= 0.0:
		return
	var mouse: Vector2 = get_viewport().get_mouse_position()
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var dir := Vector2.ZERO
	if mouse.x < 36.0: dir.x -= 1.0
	elif mouse.x > vp.x - 36.0: dir.x += 1.0
	if mouse.y < 36.0: dir.y -= 1.0
	elif mouse.y > vp.y - 36.0: dir.y += 1.0
	if dir == Vector2.ZERO:
		return
	dir = dir.normalized()
	var right := Vector3(cos(desired_yaw), 0, -sin(desired_yaw))
	var down := Vector3(sin(desired_yaw), 0, cos(desired_yaw))
	desired_target += (right * dir.x + down * dir.y) * 14.0 * delta
	# Long-press while placing arms place-and-stay for the next confirm.
	if left_pressed and not left_dragged and press_clock > 0.0 \
			and Time.get_ticks_msec() / 1000.0 - press_clock > 0.45 and not placement_stay_next:
		placement_stay_next = true
		sim.notice = "Place-and-stay armed for the next build."


func _preview() -> void:
	if not _placement_active():
		return
	var reason: String = _placement_reason()
	confirm_button.disabled = false   # invalid taps shake + deny instead of silent disable
	var tiles: Array[Vector2i] = _placement_tiles()
	var row_count: int = tiles.size()
	var headline: String = "Stone road" if paving else str(sim.building_specs[build_type]["name"])
	var detail: String = _cost_text({"stone": int(sim.living.config["stone"]["pave_cost"])})
	if not paving:
		if moving_id >= 0:
			detail = "Move here, no cost"
		elif _is_wall_row_mode() and row_count > 1:
			headline += " row ×%d" % row_count
			detail = _cost_text(_cost_times(sim.building_cost(build_type), row_count))
		else:
			detail = _cost_text(sim.building_cost(build_type))
	placement_label.text = "%s\n%s" % [headline, reason if not reason.is_empty() else detail]
	confirm_button.text = "Confirm Pave · −%s" % detail if paving else ("Confirm Move" if moving_id >= 0 else "Confirm · −%s" % detail)
	var signature: String = "%s/%s/%s/%s" % ["pave" if paving else build_type, str(tiles), preview_tile, reason]
	if signature == ghost_signature:
		return
	ghost_signature = signature
	for child in ghost_layer.get_children():
		ghost_layer.remove_child(child)
		child.queue_free()
	if preview_tile == NO_TILE:
		return
	if _is_wall_row_mode() and row_count > 1:
		for tile: Vector2i in tiles:
			_ghost_tile(tile, 1, reason.is_empty(), Color("93d78a"))
		return
	var size: int = 1 if paving else int(sim.building_specs[build_type]["size"])
	_ghost_tile(preview_tile, size, reason.is_empty(), Color("b9bcc0") if paving else Color("93d78a"))


func _confirm_placement() -> void:
	if not _placement_reason().is_empty():
		_play_sfx("deny")
		var base_x: float = placement_box.position.x
		var shake := create_tween()
		shake.tween_property(placement_box, "position:x", base_x + 4.0, 0.05)
		shake.tween_property(placement_box, "position:x", base_x - 4.0, 0.05)
		shake.tween_property(placement_box, "position:x", base_x, 0.05)
		return
	var stay: bool = placement_stay_next or Input.is_physical_key_pressed(KEY_SHIFT)
	placement_stay_next = false
	if paving:
		if sim.living.pave(sim, preview_tile):
			_update_roads()
			_refresh_hud()
			_preview()
		return
	var success: bool = false
	if _is_wall_row_mode() and placement_row.size() > 1:
		success = sim.build_row(build_type, placement_row)
	elif moving_id >= 0:
		success = sim.move_building(moving_id, preview_tile.x, preview_tile.y)
	else:
		success = sim.build(build_type, preview_tile.x, preview_tile.y)
	if success:
		if (stay or build_type in ["wall", "stonewall", "gate"]) and moving_id < 0:
			preview_tile = NO_TILE
			placement_anchor = NO_TILE
			placement_row.clear()
			ghost_signature = ""
			confirm_button.disabled = true
		else:
			_cancel_placement()
		_rebuild_buildings()
	elif moving_id < 0:
		_play_sfx("deny")
	_preview()
	_refresh_hud()


func _cancel_placement() -> void:
	build_type = ""
	paving = false
	moving_id = -1
	preview_tile = NO_TILE
	placement_anchor = NO_TILE
	placement_row.clear()
	ghost_signature = ""
	confirm_button.text = "Confirm Build"
	placement_box.hide()
	for child in ghost_layer.get_children():
		child.queue_free()


func _toggle_fallow() -> void:
	var b: Dictionary = sim.get_building(selected_building)
	if not b.is_empty() and sim.set_fallow(selected_building, not bool(b.get("fallow", false))):
		_open_panel("building")
		_refresh_hud()


func _collect_selected() -> void:
	# With nothing selected the bar collects everywhere, which keeps the compact button useful.
	if sim.get_building(selected_building).is_empty():
		sim.collect_all()
	else:
		sim.collect(selected_building)
		_open_panel("building")
	_refresh_hud()


func _collect_all() -> void:
	sim.collect_all()
	_refresh_hud()


func _repair_all() -> void:
	# Ruins (hp 0) count: after a lost raid they are exactly what must be rebuilt.
	for b: Dictionary in sim.buildings:
		if float(b.get("hp", 0.0)) < float(b.get("max_hp", 0.0)) and float(b.get("remaining", 0.0)) <= 0.0:
			if float(sim.resources.get("wood", 0.0)) <= 0.0:
				break
			sim.repair(int(b["id"]))
	_refresh_hud()


# The bottom Build button turns into Upgrade while a building is selected, so a
# tap on the village always offers the next thing to do with what was tapped.
func _shop_pressed() -> void:
	if sim.get_building(selected_building).is_empty():
		_open_panel("build")
	else:
		_upgrade_selected()


func _refresh_shop() -> void:
	if nav_shop == null or not is_instance_valid(nav_shop):
		return
	var b: Dictionary = sim.get_building(selected_building)
	if b.is_empty():
		nav_shop.text = "Build"
		_nav_glyph(nav_shop, "build")
		nav_shop.disabled = false
		nav_shop.tooltip_text = "Raise new structures"
		return
	nav_shop.text = "Upgrade"
	_nav_glyph(nav_shop, "upgrade")
	var reason: String = sim.upgrade_reason(selected_building)
	if _zone_grown(str(b["type"])):
		reason = "Grows a tier on its own as the village grows."
	nav_shop.disabled = not reason.is_empty()
	nav_shop.tooltip_text = reason if not reason.is_empty() else "Upgrade to tier %d" % (int(b["tier"]) + 1)


func _upgrade_selected() -> void:
	var picked: Dictionary = sim.get_building(selected_building)
	if not picked.is_empty() and _zone_grown(str(picked["type"])):
		sim.notice = "This grows a tier on its own as the village grows."
		_play_sfx("deny")
		return
	if sim.upgrade(selected_building):
		_play_sfx("upgrade")
		_poof(_tile_of_selected(), Color(0.95, 0.8, 0.4))
		_rebuild_buildings()
		_open_panel("building")
		_refresh_hud()
	else:
		_play_sfx("deny")


func _upgrade_wall_row() -> void:
	var reason: String = sim.upgrade_wall_row_reason(selected_building)
	if not reason.is_empty():
		sim.notice = reason
		_play_sfx("deny")
		_refresh_hud()
		return
	var b: Dictionary = sim.get_building(selected_building)
	var ids: Array[int] = sim.wall_row(selected_building)
	wall_row_preview = {"id": selected_building, "ids": ids, "tier": int(b["tier"]), "cost": _cost_times(sim.building_cost(str(b["type"]), int(b["tier"]) + 1), ids.size())}
	wall_row_marker.multimesh.instance_count = ids.size()
	for index: int in ids.size():
		wall_row_marker.multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY, world_position(sim.center(sim.get_building(ids[index])), 0.035)))
	_open_panel("wall_row_upgrade")
	wall_row_cancel_button.grab_focus()


func _confirm_wall_row_upgrade() -> void:
	if panel != "wall_row_upgrade" or wall_row_preview.is_empty():
		return
	var id: int = int(wall_row_preview["id"])
	var ids: Array[int] = sim.wall_row(id)
	var b: Dictionary = sim.get_building(id)
	# Never substitute a shorter row or a different price for the shown preview.
	var unchanged: bool = ids == wall_row_preview["ids"] and int(b.get("tier", -1)) == int(wall_row_preview["tier"])
	if unchanged:
		unchanged = _cost_times(sim.building_cost(str(b["type"]), int(b["tier"]) + 1), ids.size()) == wall_row_preview["cost"]
	if unchanged and sim.upgrade_wall_row(id):
		_play_sfx("upgrade")
		_rebuild_buildings()
	else:
		if not unchanged: sim.notice = "Wall row changed. Preview the row again before upgrading."
		_play_sfx("deny")
	_open_panel("building")
	_refresh_hud()


func _repair_selected() -> void:
	if sim.repair(selected_building):
		_play_sfx("repair")
		_poof(_tile_of_selected(), Color(0.5, 0.85, 0.5))
		_rebuild_buildings()
		_open_panel("building")
	else:
		_play_sfx("deny")


func _tile_of_selected() -> Vector2i:
	var b: Dictionary = sim.get_building(selected_building)
	if b.is_empty():
		return preview_tile
	return Vector2i(int(b["x"]), int(b["y"]))


func _move_selected() -> void:
	var b: Dictionary = sim.get_building(selected_building)
	if b.is_empty():
		return
	_choose_build(str(b["type"]))
	moving_id = int(b["id"])
	confirm_button.text = "Confirm Move"


func _select_unit(id: int) -> void:
	selected_unit = id
	selected_building = -1
	_open_panel("unit")
	_update_marker()


func _assign(unit_id: int, building_id: int) -> void:
	sim.assign(unit_id, building_id)
	_open_panel(panel)
	_refresh_hud()


func _hire(role: String) -> void:
	sim.recruit(role)
	_open_panel("people")
	_refresh_hud()


func _greet_wanderer() -> void:
	sim.seasons.greet(sim)
	_open_panel("people")
	_refresh_hud()


func _hold_selected() -> void:
	var u: Dictionary = sim.get_unit(selected_unit)
	if not u.is_empty():
		sim.order_unit(selected_unit, float(u["x"]), float(u["y"]), true)


func _resume_selected() -> void:
	var u: Dictionary = sim.get_unit(selected_unit)
	if not u.is_empty():
		u["order"] = []
		u["hold"] = false
		sim.notice = "Duty resumed."


func _train_selected() -> void:
	sim.train(selected_unit)
	_open_panel("unit")


func _prestige_selected() -> void:
	sim.prestige(selected_unit)
	_open_panel("unit")
	_refresh_hud()


func _inspect_subject(type_name: String) -> void:
	for building: Dictionary in sim.buildings:
		if building["type"] == type_name:
			selected_building = int(building["id"])
			_open_panel("building")
			return
	_choose_build(type_name)


# The first type a build objective still lacks (a multi-trade objective names several).
## A type the mission still needs that can actually rise: zero standing,
## unlocked. Zoning may not place every type a quest names, so prefer one
## that is raisable instead of blindly taking the first.
func _missing_type(types: Array) -> String:
	var fallback: String = ""
	for type_name: Variant in types:
		var name: String = str(type_name)
		if fallback.is_empty():
			fallback = name
		if sim._buildings_of([name]) > 0:
			continue
		if not sim.unlock_reason(name).is_empty():
			continue
		return name
	return fallback


func _deliver_objective(objective: Dictionary, contract_id: String = "") -> void:
	var resource: String = objective["resource"]
	var progress: float = sim._objective_value(objective) if contract_id.is_empty() else float(sim.chronicle.board_contract(contract_id).get("progress", 0.0))
	var owed: int = int(sim._objective_target(objective) - progress)
	if sim.deliver(resource, mini(owed, int(sim.resources.get(resource, 0.0)))):
		sim._quest_tick()
	_refresh_hud()


func _test_raid() -> void:
	sim.start_raid()
	_close_panel()
	_refresh_hud()


func _save_now() -> void:
	if save_blocked:
		sim.notice = "Saving is blocked to protect the original save."
	elif no_save:
		sim.notice = "Saving is disabled in this preview."
	elif sim.save_game(save_path):
		sim.notice = "Village saved."
	else:
		sim.notice = "Save failed. Your last saved village is unchanged."
	if is_instance_valid(battle_view):
		battle_view.save_status.text = sim.notice
		return
	_refresh_hud()


func _update_game() -> void:
	# Live update: save the village, then reload so the newest
	# deployed build boots. Web saves live in user:// (IndexedDB),
	# so progress survives the refresh. Never reload on a failed save.
	if not no_save and not save_blocked:
		if sim.save_game(save_path):
			sim.notice = "Village saved. Loading the latest build…"
		else:
			sim.notice = "Save failed. Update cancelled — your village is untouched."
			_refresh_hud()
			return
	else:
		sim.notice = "Saving is blocked. Update cancelled."
		_refresh_hud()
		return
	_refresh_hud()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("location.reload()")
	else:
		get_tree().reload_current_scene()


func _toggle_day() -> void:
	# Debug/test hook only; the sky is automatic and no button calls this.
	night = not night
	var target: float = 0.775 if not night else 0.2
	cycle_offset = target * DAY_LENGTH - sim.elapsed
	day_blend = target
	last_blend = target
	music.set_mood("night" if night else "day")
	_apply_lighting()


func _toggle_sound() -> void:
	sound = not sound
	sim.notice = "Sound on" if sound else "Sound off"
	music.set_enabled(sound)
	if wind.stream != null:
		if sound and not wind.playing:
			wind.play()
		elif not sound:
			wind.stop()
	_save_settings()


func _recenter() -> void:
	cam_velocity = Vector3.ZERO
	if cam_tween != null and cam_tween.is_valid():
		cam_tween.kill()
	var from_target: Vector3 = desired_target
	var from_yaw: float = desired_yaw
	var from_tilt: float = desired_tilt
	var from_zoom: float = desired_zoom
	cam_tween = create_tween()
	cam_tween.tween_method(func(t: float) -> void:
		desired_target = from_target.lerp(Vector3.ZERO, t)
		desired_yaw = lerp_angle(from_yaw, 0.66, t)
		desired_tilt = lerpf(from_tilt, 0.75, t)
		desired_zoom = lerpf(from_zoom, 31.0, t), 0.0, 1.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _orbit_step(direction: float) -> void:
	if cam_tween != null and cam_tween.is_valid():
		cam_tween.kill()
	var from_yaw: float = desired_yaw
	var to_yaw: float = from_yaw + direction * PI / 8.0
	cam_tween = create_tween()
	cam_tween.tween_method(func(t: float) -> void:
		desired_yaw = lerpf(from_yaw, to_yaw, t), 0.0, 1.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _orbit_left() -> void:
	_orbit_step(-1.0)


func _orbit_right() -> void:
	_orbit_step(1.0)


# INCOME A MINUTE: a small "+42/min" beside each resource on the top bar. It is today's pace
# (workplaces, mills and the town's lots), not what was banked, so it rises the moment a new
# workplace opens and drops when one stalls full. Tap the resource (or hover the number) to see
# where it comes from.
func _income_label(line: Node, resource: String) -> Label:
	var made := Label.new()
	made.add_theme_font_override("font", UI.font("strong"))
	made.add_theme_font_size_override("font_size", 12)
	made.add_theme_color_override("font_color", INCOME_COLOR)
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(made)
	# The whole resource row is the tap target, so a thumb finds it on a phone.
	var row: Control = line.get_parent() as Control
	if row != null:
		row.tooltip_text = "%s - tap for where it comes from" % resource.capitalize()
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.gui_input.connect(_on_income_input.bind(resource))
	return made


func _income_per_minute() -> Dictionary:
	var income: Dictionary = sim.income_per_minute()
	var town_income: Dictionary = _town_income_per_minute()
	for resource: String in town_income:
		var sources: Dictionary = income.get(resource, {})
		sources["Town lots"] = float(sources.get("Town lots", 0.0)) + float(town_income[resource])
		income[resource] = sources
	return income


# What the town outside the walls sends a minute, per resource. The zoning layer fills it in.
func _town_income_per_minute() -> Dictionary:
	return {}


func _income_total(resource: String) -> float:
	var total: float = 0.0
	var sources: Dictionary = income_now.get(resource, {})
	for source: String in sources:
		total += float(sources[source])
	return total


static func _short_number(value: float) -> String:
	if value >= 1000000.0:
		return "%.1fM" % (value / 1000000.0)
	if value >= 10000.0:
		return "%dK" % int(value / 1000.0)
	if value >= 1000.0:
		return "%.1fK" % (value / 1000.0)
	return "%d" % int(round(value))


func _income_breakdown(resource: String) -> String:
	var total: float = _income_total(resource)
	if total < 0.5:
		return "%s: nothing coming in right now. Open a workplace, collect from full ones, or zone more land." % resource.capitalize()
	var parts: Array[String] = []
	var sources: Dictionary = income_now.get(resource, {})
	for source: String in ["Workplaces", "Mills", "Town lots", "Ruins"]:
		if float(sources.get(source, 0.0)) >= 0.5:
			parts.append("%s +%s" % [source.to_lower(), _short_number(float(sources[source]))])
	return "%s +%s a minute: %s." % [resource.capitalize(), _short_number(total), ", ".join(PackedStringArray(parts))]


func _on_income_input(event: InputEvent, resource: String) -> void:
	var tapped: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventScreenTouch and event.pressed)
	if tapped:
		sim.notice = _income_breakdown(resource)
		get_viewport().set_input_as_handled()
		_refresh_hud()


func _refresh_income() -> void:
	var now: int = Time.get_ticks_msec()
	if now - income_clock_msec >= INCOME_REFRESH_MSEC:
		income_clock_msec = now
		income_now = _income_per_minute()
	for resource: String in income_labels:
		var label: Label = income_labels[resource]
		if not is_instance_valid(label):
			continue
		var total: int = int(round(_income_total(resource)))
		label.visible = total > 0
		label.text = "+%s/min" % _short_number(float(total))
		label.tooltip_text = _income_breakdown(resource)
		var before: int = int(income_shown.get(resource, -1))
		income_shown[resource] = total
		if before >= 0 and total > before and started:
			# The pace went up: the number flashes bright and settles back.
			label.add_theme_color_override("font_color", INCOME_RISE_COLOR)
			label.pivot_offset = label.size * 0.5
			label.scale = Vector2.ONE * 1.25
			var pulse := create_tween()
			pulse.tween_property(label, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			pulse.parallel().tween_method(_tint_income.bind(label), INCOME_RISE_COLOR, INCOME_COLOR, 0.8)


func _tint_income(tint: Color, label: Label) -> void:
	if is_instance_valid(label):
		label.add_theme_color_override("font_color", tint)


# OFFLINE EARNINGS: coming back after at least a few minutes away (closed, or in the
# background) shows what the manor earned meanwhile, banked when the player taps Collect.
# The village waits, paused, while the card is open.
func _offer_offline(seconds: float) -> void:
	if save_blocked or not is_finite(seconds) or seconds < Sim.OFFLINE_MIN_SECONDS:
		return
	var earned: Dictionary = sim.offline_earnings(seconds, _town_income_per_minute())
	if earned.is_empty():
		return
	for resource: String in earned:
		offline_earned[resource] = float(offline_earned.get(resource, 0.0)) + float(earned[resource])
	offline_seconds += seconds
	_show_offline_card()


func _offline_open() -> bool:
	return offline_card != null and is_instance_valid(offline_card) and offline_card.visible


static func _away_text(seconds: float) -> String:
	var minutes: int = int(seconds / 60.0)
	if minutes >= 60 * 24:
		var days: int = minutes / (60 * 24)
		return "%d day%s" % [days, "" if days == 1 else "s"]
	if minutes >= 60:
		return "%d h %d min" % [minutes / 60, minutes % 60] if minutes % 60 > 0 else "%d h" % (minutes / 60)
	return "%d min" % maxi(1, minutes)


func _show_offline_card() -> void:
	if offline_card == null or not is_instance_valid(offline_card):
		offline_veil = ui.menu_backdrop(hud_root)
		offline_card = PanelContainer.new()
		offline_card.add_theme_stylebox_override("panel", ui.sheet_box())
		hud_root.add_child(offline_card)
		get_viewport().size_changed.connect(_fit_offline)
	for child in offline_card.get_children():
		child.queue_free()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	offline_card.add_child(column)
	ui.kicker("WHILE YOU WERE AWAY", column)
	ui.heading("The manor kept working", column)
	ui.title_rule(column)
	var capped: bool = offline_seconds > Sim.OFFLINE_CAP_SECONDS
	ui.body("You were gone %s.%s" % [_away_text(offline_seconds),
		" The workplaces stop after 8 hours, so 8 hours were counted." if capped else ""], column)
	var full: Array[String] = []
	for resource: String in ["wood", "food", "gold", "lumber", "stone"]:
		if not offline_earned.has(resource):
			continue
		var amount: float = float(offline_earned[resource])
		var room: float = maxf(0.0, sim.storage_cap(resource) - float(sim.resources.get(resource, 0.0)))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		column.add_child(row)
		row.add_child(UI.ResourceIcon.make(resource, 26.0))
		var line := Label.new()
		line.text = "+%s %s" % [_short_number(minf(amount, room)), resource.capitalize()]
		line.add_theme_font_override("font", UI.font("strong"))
		line.add_theme_font_size_override("font_size", 18)
		line.add_theme_color_override("font_color", INCOME_COLOR if room >= 1.0 else UI.MUTED)
		row.add_child(line)
		if room < amount:
			full.append(resource.capitalize())
	if not full.is_empty():
		ui.body("Stores full: %s. Build more storage to keep more next time." % ", ".join(PackedStringArray(full)), column, 12)
	var collect := ui.gold_button("Collect", _collect_offline, column, 48.0)
	collect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	offline_card.show()
	offline_veil.show()
	_fit_offline()
	_fit_offline.call_deferred()   # wrapped lines settle their height after the first layout
	_refresh_hud()


func _fit_offline() -> void:
	if not _offline_open():
		return
	var size: Vector2 = get_viewport().get_visible_rect().size
	var width: float = minf(420.0, size.x - 36.0)
	var pad: float = offline_card.get_theme_stylebox("panel").get_minimum_size().x if offline_card.has_theme_stylebox("panel") else 40.0
	for child in offline_card.get_children():
		if child is Control and not child.is_queued_for_deletion():
			(child as Control).custom_minimum_size.x = width - pad
			(child as Control).size = Vector2(width - pad, 0.0)
	offline_card.size = Vector2(width, 0.0)
	offline_card.size = Vector2(width, offline_card.get_combined_minimum_size().y)
	offline_card.position = ((size - offline_card.size) * 0.5).floor()


func _collect_offline() -> void:
	var banked: Dictionary = sim.bank_offline(offline_earned)
	offline_earned.clear()
	offline_seconds = 0.0
	if is_instance_valid(offline_card):
		offline_card.hide()
	if is_instance_valid(offline_veil):
		offline_veil.hide()
	if banked.is_empty():
		sim.notice = "Welcome back. The stores were already full."
		_refresh_hud()
		return
	var parts: Array[String] = []
	var batch: Array[Dictionary] = []
	var from: Vector2 = Vector2.ZERO
	for b: Dictionary in sim.buildings:
		if str(b["type"]) == "hall":
			from = sim.center(b)
			break
	for resource: String in banked:
		parts.append("+%s %s" % [_short_number(float(banked[resource])), resource.capitalize()])
		batch.append({"kind": "collect", "resource": resource, "amount": int(banked[resource]), "x": from.x, "y": from.y})
	sim.notice = "Welcome back: %s." % ", ".join(PackedStringArray(parts))
	# The collect flight and chime from the juice layer, when it is there.
	if has_method("_launch_feedback"):
		call("_launch_feedback", batch)
	if has_method("_chime"):
		call("_chime", "collect")
	if not no_save and not save_blocked:
		sim.save_game(save_path)
	_refresh_hud()


func _refresh_hud() -> void:
	_pump_banner()
	expansion.refresh(sim, Sim.EXPANSION_PLOTS)
	if build_cards.has("stone_quarry") and is_instance_valid(build_cards["stone_quarry"]):
		build_cards["stone_quarry"].disabled = "stoneworking" not in sim.living.discoveries
	if build_cards.has("bathhouse") and is_instance_valid(build_cards["bathhouse"]):
		build_cards["bathhouse"].disabled = "village_medicine" not in sim.living.discoveries
	if panel == "people" and roster_count != sim.units.size():
		_open_panel("people")
	for role in hire_buttons:
		var reason: String = sim.recruit_reason(role)
		hire_buttons[role].disabled = not reason.is_empty()
		hire_buttons[role].tooltip_text = reason
	for resource: String in resource_rows:
		var cap: int = int(sim.storage_cap(resource))
		var held: int = int(sim.resources.get(resource, 0))
		if _is_small():
			resource_rows[resource].text = UI.big_number(held)
		else:
			resource_rows[resource].text = "%s  %s / %s" % [resource.capitalize(), UI.big_number(held), UI.big_number(cap)]
		var gauge: ProgressBar = resource_bars[resource]
		gauge.max_value = maxf(1.0, float(cap))
		gauge.value = float(held)
		resource_rows[resource].add_theme_color_override("font_color", UI.READY if held >= cap else UI.PAPER)
	_refresh_income()
	# Collect stays compact but glows amber when there is something to bank.
	var bankable: bool = false
	for b: Dictionary in sim.buildings:
		if float(b.get("reserve", 0.0)) >= 1 and float(b.get("hp", 0.0)) > 0.0 and float(b.get("remaining", 0.0)) <= 0.0:
			bankable = true
			break
	if collect_button != null and is_instance_valid(collect_button):
		ui.paint_command(collect_button, "ready" if bankable else "normal")
	if collect_all_button != null and is_instance_valid(collect_all_button):
		collect_all_button.disabled = not bankable
		collect_all_button.tooltip_text = "Collect from every workplace" if bankable else "Nothing to collect yet"
		if bankable != collect_glow:
			collect_glow = bankable
			# Repaint at the current nav size so the phone disc and label match their neighbours.
			_paint_ring(collect_all_button, UI.READY if bankable else UI.SLATE, 44.0 if nav_compact else 56.0)
	var repair_wood: int = 0
	for b: Dictionary in sim.buildings:
		if float(b.get("hp", 0.0)) < float(b.get("max_hp", 0.0)) and float(b.get("remaining", 0.0)) <= 0.0:
			repair_wood += ceili((float(b["max_hp"]) - float(b["hp"])) / 15.0)
	var repairable: bool = repair_wood > 0 and float(sim.resources.get("wood", 0.0)) > 0.0
	if repair_all_button != null and is_instance_valid(repair_all_button):
		repair_all_button.disabled = not repairable
		repair_all_button.tooltip_text = "Repair every damaged structure (%d wood)" % repair_wood if repairable else ""
		repair_all_button.modulate = Color.WHITE if repairable else Color(1, 1, 1, 0.5)
		if repairable:
			_hide_repair_hint()
		if repairable != repair_glow:
			repair_glow = repairable
			_paint_ring(repair_all_button, UI.READY if repairable else UI.SLATE, 56.0)
	# Short enough to survive the phone's clipped souls row; the bar is the
	# XP-to-next-level gauge, so the caption says which level and how near.
	var level_lower := 0
	var level_upper := 1
	for need: Variant in Sim.XP_LEVELS:
		if sim.xp >= int(need):
			level_lower = int(need)
		else:
			level_upper = int(need)
			break
	var level_span: int = maxi(1, level_upper - level_lower)
	var level_percent: int = int(roundf(100.0 * clampf(float(sim.xp - level_lower), 0.0, float(level_span)) / float(level_span)))
	hud.text = "Lv %d · %d%%" % [sim.village_level(), level_percent]
	hud.tooltip_text = "Level %d · %d/%d XP to level %d" % [sim.village_level(), sim.xp - level_lower, level_span, sim.village_level() + 1]
	needs_label.text = sim.needs.summary(sim) + "\n" + sim.seasons.short_label()
	needs_label.add_theme_color_override("font_color", UI.PAPER if sim.needs.hunger == 0.0 else UI.READY)
	var lower := 0
	var upper := 1
	for need: Variant in Sim.XP_LEVELS:
		if sim.xp >= int(need):
			lower = int(need)
		else:
			upper = int(need)
			break
	if upper <= lower:
		upper = lower + 1
	if level_bar != null and is_instance_valid(level_bar):
		level_bar.max_value = maxf(1.0, float(upper - lower))
		level_bar.value = clampf(float(sim.xp - lower), 0.0, maxf(1.0, float(upper - lower)))
	var quest: Dictionary = sim.quest_current()
	quest_label.text = _objective_summary()
	if sim.raid_active:
		var score: Dictionary = sim.home_raid.summary()
		raid_hud.text = "Raid %d · %d/3 stars · %d%% · %s · %d raiders" % [sim.wave, score.get("stars", 0), score.get("destruction", 0), sim.raid_faction_name(), sim.enemies.size()]
		raid_hud.tooltip_text = "Attackers: %s · %s\nLoot taken: %s" % [_raid_stars(int(score.get("stars", 0))), sim.raid_direction(), _cost_text(score.get("loot", {}))]
		music.set_mood("danger")
	elif sim.raid_warning:
		raid_hud.text = "Horns · %s · %.0fs" % [sim.raid_direction(), maxf(0.0, sim.next_raid_at - sim.elapsed)]
		music.set_mood("tension")
	else:
		raid_hud.text = "Threat %d%% · the horns sound when it is full" % int(Threat.meter(sim) * 100.0)
		raid_hud.tooltip_text = "Threat builds between raids and holds while the Hall lies in ruins. Raids grow with your defences. Sound the Horn to call the next one early for +25% spoils."
		music.set_mood("night" if night else "day")
	# One horn tick on the rising edge of an alarm; the music mood already
	# carries the sustained danger, so this never repeats while held.
	var alarm: bool = sim.raid_active or sim.raid_warning
	if alarm and not alarm_latched and started and sound:
		_play_sfx("horn")
	if alarm and not alarm_latched and started:
		if has_method("_swing_bell"):
			call("_swing_bell")
		alarm_pulse.color = Color(0.55, 0.06, 0.09, 0.34) if sim.raid_active else Color(0.6, 0.38, 0.1, 0.3)
		var pulse := create_tween()
		pulse.tween_property(alarm_pulse, "color:a", 0.0, 1.8)
	alarm_latched = alarm
	music.set_calm(sim.paused)
	if _is_small():
		hud.text = "Lv %d" % sim.village_level()
		# Phones fold the mission to one line; the full objective and expansion goal stay in the tooltip and Chronicle.
		quest_label.text = _quest_summary(true)
		quest_label.tooltip_text = _objective_summary()
		if not sim.raid_active and not sim.raid_warning:
			raid_hud.text = "Threat %d%%" % int(Threat.meter(sim) * 100.0)
	_refresh_research()
	_refresh_progression_panels()
	if sim.raid_active or sim.raid_warning:
		research_label.text = "Research waits until the alarm passes."
	elif not sim.living.active.is_empty():
		research_label.text = "Working · %s  %.0fs" % [str(sim.living.config["research"]["nodes"][sim.living.active]["name"]), sim.living.remaining]
	else:
		research_label.text = "Insight %d / %d" % [int(sim.living.insight), int(sim.living.config["research"]["insight_cap"])]
	message.text = ("PAUSED · " if sim.paused else "") + UI.tidy(sim.notice)
	toast_label.text = ("Paused · " if sim.paused else "") + UI.tidy(sim.notice)
	toast_label.tooltip_text = sim.notice
	repair_all_button.visible = repairable or sim.chronicle.act >= 3
	_refresh_progressive_ui()
	_refresh_shop()
	_refresh_inspector()
	_layout_ui()
	if started and not is_instance_valid(battle_view) and not sim.home_raid.last.is_empty() and int(sim.home_raid.last["wave"]) > seen_raid_report:
		seen_raid_report = int(sim.home_raid.last["wave"])
		_open_panel("raid_report")


func _refresh_research() -> void:
	for id: Variant in research_buttons:
		var key := str(id)
		var node: Dictionary = sim.living.config["research"]["nodes"].get(key, {})
		var button: Button = research_buttons[key]
		if node.is_empty():
			button.disabled = true
			continue
		var state := "READY"
		if key in sim.living.discoveries:
			state = "DONE"
		elif sim.living.active == key:
			state = "%.0fs LEFT" % sim.living.remaining
		var reason: String = sim.living.research_reason(sim, key)
		if state == "READY" and not reason.is_empty(): state = "LOCKED"
		button.text = "%s\n%s · %d Insight" % [str(node["name"]), state, int(node["insight"])]
		button.disabled = state != "READY" or not reason.is_empty()
		button.tooltip_text = _research_cost(node) + "\n" + str(node["description"]) + ("\n" + reason if not reason.is_empty() else "")
	for id: Variant in research_sheet_buttons:
		var key := str(id)
		var button: Button = research_sheet_buttons[key]
		if not is_instance_valid(button):
			continue
		var node: Dictionary = sim.living.config["research"]["nodes"].get(key, {})
		if node.is_empty():
			continue
		var state := "READY"
		if key in sim.living.discoveries:
			state = "DONE"
		elif sim.living.active == key:
			state = "%.0fs LEFT" % sim.living.remaining
		var reason: String = sim.living.research_reason(sim, key)
		if state == "READY" and not reason.is_empty():
			state = "LOCKED"
		button.text = "%s\n%s · %d Insight" % [str(node["name"]), state, int(node["insight"])]
		button.disabled = state != "READY"
		button.tooltip_text = str(node["description"]) if reason.is_empty() else reason


func _refresh_progression_panels() -> void:
	if panel == "expedition" and is_instance_valid(expedition_launch):
		var reason: String = sim.frontier.reason(sim, expedition_region, expedition_crew)
		expedition_launch.disabled = not reason.is_empty()
		expedition_feedback.text = reason
	if panel == "board":
		if shown_board_seed != sim.chronicle.board_seed:
			_open_panel("board")
		for id: String in contract_views:
			var view: Dictionary = contract_views[id]
			var contract: Dictionary = sim.chronicle.board_contract(id)
			if contract.is_empty(): continue
			var ready: bool = float(contract["progress"]) >= sim.chronicle.board_target(id)
			view["progress"].text = "On the board · %d of %d" % [int(contract["progress"]), int(sim.chronicle.board_target(id))]
			view["action"].text = "Claim" if ready else "In hand"
			view["action"].disabled = not ready
			ui.paint_command(view["action"], "gold" if ready else "normal")
	if panel == "needs" and is_instance_valid(needs_summary):
		needs_summary.text = sim.needs.summary(sim) + "\nProductivity %d%% · hunger %d%%\n%s" % [int(sim.needs.production_multiplier() * 100.0), int(sim.needs.hunger), sim.jobs_summary()]
	if panel == "mentor" and is_instance_valid(mentor_hint):
		mentor_hint.text = _mentor_advice()
	if panel == "quests":
		if str(sim.quest_current().get("id", "")) != shown_mission:
			_open_panel("quests")
		for row: Dictionary in mission_rows:
			var objective: Dictionary = row["objective"]
			var value: float = sim._objective_value(objective)
			var goal: float = sim._objective_target(objective)
			row["text"].text = "%s - %d/%d" % [str(objective.get("text", objective["kind"])), int(minf(value, goal)), int(goal)]
			row["text"].add_theme_color_override("font_color", UI.PAPER if value >= goal else UI.EDGE)
			row["mark"].text = "OK" if value >= goal else "-"
			if row.has("action"):
				row["action"].visible = value < goal
				if objective["kind"] == "recruit": row["action"].disabled = not sim.recruit_reason(str(objective["types"][0])).is_empty()
	if panel != "tech":
		return
	tech_summary.text = "Insight %d / %d · tier %d. Research pauses during an alarm." % [int(sim.living.insight), int(sim.living.config["research"]["insight_cap"]), sim.chronicle.current_tier()]
	for id: String in tech_node_buttons:
		var row: Dictionary = tech_node_buttons[id]
		var reason: String = sim.living.research_reason(sim, id)
		var done: bool = id in sim.living.discoveries
		var active: bool = sim.living.active == id
		row["stamp"].text = "STAMPED" if done else ("%.0fs" % sim.living.remaining if active else ("READY" if reason.is_empty() else "SEALED"))
		row["stamp"].add_theme_color_override("font_color", ui.crest_color("gold" if done else ("ready" if active or reason.is_empty() else "parchment")))
		row["reason"].text = reason
		row["reason"].visible = not reason.is_empty() and not done and not active
		row["action"].visible = not done and not active
		row["action"].disabled = not reason.is_empty()
		row["action"].tooltip_text = reason


var BANNER_HOLD: float = 7.0
var BANNER_FADE: float = 0.45

# Story presentation: portrait + parchment plate, retracts on its own, never
# blocks a control, and the objective always stays reachable in the mission UI.
func _pump_banner() -> void:
	if banner_left > 0.0:
		banner_left -= 0.25
		var alpha: float = clampf(banner_left / BANNER_FADE, 0.0, 1.0) if banner_left < BANNER_FADE else 1.0
		banner_panel.modulate = Color(1, 1, 1, alpha)
		if banner_left <= 0.0:
			banner_panel.hide()
			_layout_ui()   # an open sheet takes back the banner's room
		return
	if sim.chronicle.banner_count() == 0 or not started:
		return
	var entry: Dictionary = sim.chronicle.take_banner()
	if entry.is_empty():
		return
	banner_label.text = str(entry.get("line", ""))
	banner_tooltip(str(entry.get("character", "")))
	banner_panel.show()
	banner_panel.modulate = Color(1, 1, 1, 0)
	banner_left = BANNER_HOLD
	_layout_ui()   # make room for it beside an open sheet


func banner_tooltip(character: String) -> void:
	var initials: Label = null
	for child in story_banner.get_children():
		if child is Label:
			initials = child
	if initials != null and not character.is_empty():
		initials.text = _initials_for(character)
		story_banner.tooltip_text = character


func _initials_for(character: String) -> String:
	var letters: String = ""
	for word in character.split(" "):
		if not word.is_empty():
			letters += word.substr(0, 1)
		if letters.length() >= 2:
			break
	return letters.to_upper() if not letters.is_empty() else "M"


func _exit_tree() -> void:
	# Base of the layer chain, so there is no parent _exit_tree to call.
	# Release generated audio: stop every player and drop the streams they hold,
	# plus the caches that keep rendered sample data alive.
	var players: Array = [sfx, wind]
	players.append_array(sfx_pool)
	for player: AudioStreamPlayer in players:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	sfx_cache.clear()
	if is_instance_valid(music):
		music.stop()
		for player: AudioStreamPlayer in music.players:
			if is_instance_valid(player):
				player.stop()
				player.stream = null
		music.cache.clear()
		music.pending.clear()
		music.prewarm.clear()


func _setup_audio() -> void:
	# Root fix: sfx lived outside the tree, so every effect errored silently.
	var bus: int = AudioServer.bus_count
	for i in AudioServer.bus_count:
		if AudioServer.get_bus_name(i) == "SFX":
			bus = i
	if bus == AudioServer.bus_count:
		AudioServer.add_bus(AudioServer.bus_count)
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "SFX")
		bus = AudioServer.bus_count - 1
	sfx.bus = "SFX"
	add_child(sfx)
	for i in 3:
		var player := AudioStreamPlayer.new()
		player.bus = "SFX"
		add_child(player)
		sfx_pool.append(player)
	# Looping wind bed, mixed low under everything.
	var noise := PackedByteArray()
	noise.resize(66150 * 2)
	var brown: float = 0.0
	for i in 66150:
		brown = (brown + 0.02 * (randf() * 2.0 - 1.0)) / 1.02
		noise.encode_s16(i * 2, int(clampf(brown * 2.4, -1.0, 1.0) * 32767.0))
	var bed := AudioStreamWAV.new()
	bed.format = AudioStreamWAV.FORMAT_16_BITS
	bed.mix_rate = 22050
	bed.data = noise
	bed.loop_mode = AudioStreamWAV.LOOP_FORWARD
	bed.loop_end = 66150
	wind.stream = bed
	wind.bus = "SFX"
	wind.volume_db = -30.0
	add_child(wind)
	if sound:
		wind.play()


# One renderer for the whole kit: notes mix sine sweeps (f0->f1 Hz) or
# filtered noise hits, each with fast attack + exp decay. Cached by kind.
func _sfx_render(kind: String) -> AudioStreamWAV:
	if sfx_cache.has(kind):
		return sfx_cache[kind]
	var kit: Dictionary = {
		"click": [{"f0": 1250.0, "f1": 900.0, "dur": 0.07, "vol": 0.35}],
		"confirm": [{"f0": 660.0, "f1": 660.0, "dur": 0.09, "vol": 0.4}, {"f0": 880.0, "f1": 880.0, "dur": 0.14, "vol": 0.4, "at": 0.08}],
		"collect": [{"f0": 880.0, "f1": 880.0, "dur": 0.08, "vol": 0.35}, {"f0": 1318.0, "f1": 1318.0, "dur": 0.16, "vol": 0.35, "at": 0.07}],
		"upgrade": [{"f0": 440.0, "f1": 880.0, "dur": 0.22, "vol": 0.4}],
		"repair": [{"f0": 190.0, "f1": 120.0, "dur": 0.13, "vol": 0.5}, {"dur": 0.06, "vol": 0.25, "noise": true}],
		"horn": [{"f0": 98.0, "f1": 98.0, "dur": 0.85, "vol": 0.55, "slow": true}, {"f0": 147.0, "f1": 147.0, "dur": 0.85, "vol": 0.35, "slow": true, "at": 0.03}],
		"deny": [{"f0": 170.0, "f1": 110.0, "dur": 0.16, "vol": 0.4, "square": true}],
		"chirp": [{"f0": 4200.0, "f1": 4600.0, "dur": 0.05, "vol": 0.12}, {"f0": 4200.0, "f1": 4400.0, "dur": 0.05, "vol": 0.1, "at": 0.08}, {"f0": 4400.0, "f1": 4200.0, "dur": 0.06, "vol": 0.1, "at": 0.16}],
	}
	var notes: Array = kit.get(kind, kit["click"])
	var total: float = 0.0
	for note in notes:
		total = maxf(total, float(note.get("at", 0.0)) + float(note["dur"]))
	var count: int = maxi(1, int(total * 22050.0))
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for note in notes:
		var start: int = int(float(note.get("at", 0.0)) * 22050.0)
		var attack: float = 0.25 if bool(note.get("slow", false)) else 0.012
		var phase: float = 0.0
		for i in int(float(note["dur"]) * 22050.0):
			var t: float = float(i) / 22050.0
			var sample: float
			if bool(note.get("noise", false)):
				sample = randf() * 2.0 - 1.0
			else:
				var freq: float = lerpf(float(note["f0"]), float(note["f1"]), t / maxf(float(note["dur"]), 0.001))
				phase += TAU * freq / 22050.0
				sample = sin(phase)
				if bool(note.get("square", false)):
					sample = signf(sample) * 0.6
			var env: float = float(note["vol"]) * minf(t / attack, 1.0) * exp(-t / maxf(float(note["dur"]) * (0.9 if bool(note.get("slow", false)) else 0.35), 0.02))
			var slot: int = (start + i) * 2
			if slot + 1 < bytes.size():
				bytes.encode_s16(slot, clampi(int(bytes.decode_s16(slot) + sample * env * 32767.0), -32768, 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	stream.data = bytes
	sfx_cache[kind] = stream
	return stream


func _play_sfx(kind: String) -> void:
	if not sound or sfx_pool.is_empty():
		return
	var player: AudioStreamPlayer = sfx_pool[sfx_index % sfx_pool.size()]
	sfx_index += 1
	player.stream = _sfx_render(kind)
	player.volume_db = -13.0 if kind != "horn" else -8.0
	player.pitch_scale = randf_range(0.97, 1.03) if kind in ["click", "collect"] else 1.0
	player.play()


func _poof(tile: Vector2i, color: Color) -> void:
	# Juice for raise/upgrade/repair: a dust box that swells and clears.
	# Capped with the other transient effects; decoration only.
	if effect_nodes.size() + burst_pool.active_count() >= EFFECT_LIMIT or tile == NO_TILE:
		return
	var puff: MeshInstance3D = _box(Vector3(TILE * 0.9, 0.5, TILE * 0.9), world_position(Vector2(tile) + Vector2.ONE * 0.5, 0.35), color)
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material: StandardMaterial3D = puff.material_override
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color.a = 0.7
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	effect_nodes.append(puff)
	var tween: Tween = _effect_tween()
	tween.set_parallel(true)
	tween.tween_property(puff, "scale", Vector3(1.7, 2.2, 1.7), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.45)
	tween.chain().tween_callback(puff.queue_free)


# Collect pops. A same-resource pop within POP_MERGE_WINDOW joins the one on screen ("+20 Gold") instead of
# piling a second label on top. Simultaneous pops step up by POP_STAGGER_PX so they never share a spot.
# At most POP_CAP are live; the oldest is dropped first. Pops are plain Label3D nodes tracked in collect_pops.
func _spawn_collect_pop(event: Dictionary) -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	var resource: String = str(event["resource"])
	var amount: int = int(event["amount"])
	for index in range(collect_pops.size() - 1, -1, -1):
		if not is_instance_valid(collect_pops[index]["label"]):
			collect_pops.remove_at(index)
	var stack: int = 0
	for pop: Dictionary in collect_pops:
		if now - float(pop["born"]) > POP_MERGE_WINDOW:
			continue
		if str(pop["resource"]) == resource:
			pop["amount"] = int(pop["amount"]) + amount
			(pop["label"] as Label3D).text = "+%d %s" % [int(pop["amount"]), resource.capitalize()]
			return
		stack += 1
	while collect_pops.size() >= POP_CAP:
		var oldest: Dictionary = collect_pops.pop_front()
		var old_tween: Tween = oldest["tween"]
		if old_tween.is_valid():
			old_tween.kill()
		var old_label: Label3D = oldest["label"]
		effect_nodes.erase(old_label)
		old_label.queue_free()
	# One screen-pixel step in world units: the camera size is the view height in world units.
	var step: float = POP_STAGGER_PX * maxf(camera.size, 0.01) / maxf(get_viewport().get_visible_rect().size.y, 1.0)
	var label := Label3D.new()
	label.text = "+%d %s" % [amount, resource.capitalize()]
	label.modulate = GOLD
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font = UI.font("strong")
	label.font_size = 42
	label.pixel_size = 0.014
	label.outline_size = 10
	label.outline_modulate = WORLD_TEXT_OUTLINE
	label.position = world_position(Vector2(float(event["x"]), float(event["y"])), 3.5 + float(stack) * step)
	label.scale = Vector3.ONE * 0.55
	add_child(label)
	effect_nodes.append(label)
	var tween: Tween = _effect_tween()
	tween.tween_property(label, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "position:y", label.position.y + 2, 1.5)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 1.5)
	tween.tween_callback(label.queue_free)
	collect_pops.append({"resource": resource, "amount": amount, "label": label, "tween": tween, "born": now})


# Every-frame actor interpolation between sim steps (battery saver already
# caps the engine at 30 fps, which is the 30 Hz interpolation rate).
func _interpolate_actors(delta: float) -> void:
	for id in actors.keys():
		var record: Dictionary = actors[id]
		var model: Node3D = record.get("model")
		if not is_instance_valid(model) or not record.has("curr_pos"):
			continue
		var t: float = clampf(float(record.get("interp_t", 1.0)) + delta / maxf(float(record.get("interp_step", 0.05)), 0.001), 0.0, 1.0)
		record["interp_t"] = t
		model.position = (record["prev_pos"] as Vector3).lerp(record["curr_pos"], t)


func _hp_pip(key: String) -> Dictionary:
	if hp_pips.has(key) and is_instance_valid(hp_pips[key]["node"]):
		return hp_pips[key]
	var node := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.9, 0.12)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.no_depth_test = true
	mat.albedo_color = Color("8fd694")
	quad.material = mat
	node.mesh = quad
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	var entry: Dictionary = {"node": node, "mat": mat, "last_hp": -1.0, "until": 0.0}
	hp_pips[key] = entry
	return entry


# HP pips over damaged units during raids (fade 2 s after last damage) and
# bars over buildings below 60% while a raid runs. Pooled quads, no churn.
func _update_hp_pips() -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	var seen: Dictionary = {}
	if sim.raid_active or sim.raid_warning:
		for group in [sim.units, sim.enemies]:
			for u: Dictionary in group:
				var hp: float = float(u["hp"])
				var max_hp: float = maxf(float(u["max_hp"]), 1.0)
				if hp <= 0.0 or hp >= max_hp:
					continue
				var key: String = "u%d" % int(u["id"])
				seen[key] = true
				var pip: Dictionary = _hp_pip(key)
				if float(pip["last_hp"]) != hp:
					pip["last_hp"] = hp
					pip["until"] = now + 2.0
				var node: MeshInstance3D = pip["node"]
				node.visible = now < float(pip["until"])
				node.position = world_position(sim.position_of(u), 2.3)
				var frac: float = clampf(hp / max_hp, 0.0, 1.0)
				node.scale = Vector3(maxf(frac, 0.05), 1, 1)
				(pip["mat"] as StandardMaterial3D).albedo_color = Color("e86a55").lerp(Color("8fd694"), frac)
		for b: Dictionary in sim.buildings:
			var hp: float = float(b["hp"])
			var max_hp: float = maxf(float(b["max_hp"]), 1.0)
			if hp <= 0.0 or hp >= max_hp * 0.6:
				continue
			var key: String = "b%d" % int(b["id"])
			seen[key] = true
			var pip: Dictionary = _hp_pip(key)
			var node: MeshInstance3D = pip["node"]
			node.visible = true
			node.position = world_position(sim.center(b), 3.2)
			var frac: float = clampf(hp / max_hp, 0.0, 1.0)
			node.scale = Vector3(maxf(frac, 0.05) * 2.0, 1.4, 1)
			(pip["mat"] as StandardMaterial3D).albedo_color = Color("e86a55").lerp(Color("f6d58a"), frac)
	for key in hp_pips.keys():
		if not seen.has(key) and is_instance_valid(hp_pips[key]["node"]):
			(hp_pips[key]["node"] as MeshInstance3D).visible = false


# Pulsing edge markers at raid spawn sides during the warning, clamped to
# the screen so off-screen spawns are telegraphed on a phone.
func _update_raid_arrows() -> void:
	if hud_root == null or not is_instance_valid(hud_root):
		return
	while raid_arrows.size() < 4:
		var arrow := Label.new()
		arrow.text = "!"
		arrow.add_theme_font_size_override("font_size", 30)
		arrow.add_theme_color_override("font_color", Color("ff6a55"))
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		arrow.hide()
		hud_root.add_child(arrow)
		raid_arrows.append(arrow)
	var show: bool = sim.raid_warning
	var sides: Array[int] = []
	if show:
		sides = sim.raid_sides(sim.wave + 1)
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var bounds: Rect2i = sim.world_bounds()
	var pulse: float = 0.65 + 0.35 * sin(Time.get_ticks_msec() / 160.0)
	for i in raid_arrows.size():
		var arrow: Label = raid_arrows[i]
		if i >= sides.size():
			arrow.hide()
			continue
		var tile := Vector2(bounds.position.x, bounds.get_center().y)
		match sides[i]:
			1: tile = Vector2(bounds.end.x, bounds.get_center().y)
			2: tile = Vector2(bounds.get_center().x, bounds.position.y)
			3: tile = Vector2(bounds.get_center().x, bounds.end.y)
		var screen: Vector2 = camera.unproject_position(world_position(tile, 1.0))
		arrow.position = Vector2(clampf(screen.x, 24.0, vp.x - 40.0), clampf(screen.y, 70.0, vp.y - 120.0))
		arrow.modulate.a = pulse
		arrow.show()


# Destination ring (0.5 s) + dotted path for the selected fighter's order.
func _show_order_feedback(at: Vector2) -> void:
	if order_ring == null or not is_instance_valid(order_ring):
		order_ring = MeshInstance3D.new()
		order_ring.mesh = selection_marker.mesh
		order_ring.material_override = selection_marker.material_override
		order_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(order_ring)
	order_ring.position = world_position(at, 0.04)
	order_ring.scale = Vector3(0.6, 1, 0.6)
	order_ring.visible = true
	order_ring_until = Time.get_ticks_msec() / 1000.0 + 0.5
	var tween := create_tween()
	tween.tween_property(order_ring, "scale", Vector3(1.1, 1, 1.1), 0.5)
	tween.tween_callback(order_ring.hide)


func _update_order_path() -> void:
	var u: Dictionary = sim.get_unit(selected_unit)
	var points: Array[Vector2] = []
	if not u.is_empty() and not (u["order"] as Array).is_empty():
		var cached: Dictionary = sim.paths.get(selected_unit, {})
		for step in cached.get("steps", []):
			points.append(Vector2(step) + Vector2.ONE * 0.5)
		points.append(Vector2(float(u["order"][0]), float(u["order"][1])))
	while order_dots.size() < points.size():
		var dot := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.28, 0.28)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.84, 0.48, 0.75)
		quad.material = mat
		dot.mesh = quad
		dot.rotation_degrees = Vector3(-90, 0, 0)
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(dot)
		order_dots.append(dot)
	for i in order_dots.size():
		order_dots[i].visible = i < points.size()
		if i < points.size():
			order_dots[i].position = world_position(points[i], 0.05)


func _consume_events() -> void:
	for index in range(effect_tweens.size() - 1, -1, -1):
		if not effect_tweens[index].is_valid(): effect_tweens.remove_at(index)
	for index in range(effect_nodes.size() - 1, -1, -1):
		if not is_instance_valid(effect_nodes[index]):
			effect_nodes.remove_at(index)
	for event: Dictionary in sim.events:
		# Combat budget 40; DOWN/defeat/destroyed/raid_result are never dropped.
		var priority: bool = str(event.get("kind", "")) in ["defeat", "fall", "destroyed", "raid_result", "warlord"]
		if not priority and effect_nodes.size() + burst_pool.active_count() >= EFFECT_LIMIT:
			continue
		if event.get("kind") == "collect":
			_spawn_collect_pop(event)
			if sound:
				_play_sfx("collect")
		elif event.get("kind") == "shot":
			var from_point: Vector3 = world_position(Vector2(float(event["from_x"]), float(event["from_y"])), 1.8)
			var to_point: Vector3 = world_position(Vector2(float(event["x"]), float(event["y"])), 1)
			var projectile: MeshInstance3D = _box(Vector3(0.09, 0.09, 0.35), from_point, GOLD)
			effect_nodes.append(projectile)
			var tween: Tween = _effect_tween()
			tween.tween_property(projectile, "position", to_point, maxf(0.03, from_point.distance_to(to_point) / (14.0 * TILE)))
			tween.tween_callback(projectile.queue_free)
			tween.tween_callback(_impact_burst.bind(to_point))
		elif event.get("kind") == "hit":
			if event.has("amount"):
				# Merge hit labels per target within 0.3 s (sum amounts).
				var merge_key: String = "%.1f,%.1f,%s" % [float(event["x"]), float(event["y"]), str(bool(event.get("friendly", false)))]
				var now_s: float = Time.get_ticks_msec() / 1000.0
				var prior: Dictionary = hit_merges.get(merge_key, {})
				if not prior.is_empty() and now_s - float(prior["born"]) < 0.3 and is_instance_valid(prior["label"]):
					prior["amount"] = float(prior["amount"]) + float(event.get("amount", 0))
					(prior["label"] as Label3D).text = "-%d" % int(prior["amount"])
					continue
				var hit_label := Label3D.new()
				hit_merges[merge_key] = {"label": hit_label, "amount": float(event.get("amount", 0)), "born": now_s}
				hit_label.text = "-%d" % int(event.get("amount", 0))
				hit_label.modulate = Color("ff8b78") if bool(event.get("friendly", false)) else Color("f6d58a")
				hit_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				hit_label.font = UI.font("strong")
				hit_label.font_size = 28
				hit_label.pixel_size = 0.012
				hit_label.outline_size = 8
				hit_label.outline_modulate = WORLD_TEXT_OUTLINE
				hit_label.no_depth_test = true
				hit_label.position = world_position(Vector2(float(event["x"]), float(event["y"])), 2.0)
				add_child(hit_label)
				effect_nodes.append(hit_label)
				var hit_tween: Tween = _effect_tween()
				hit_tween.tween_property(hit_label, "position:y", hit_label.position.y + 0.9, 0.55)
				hit_tween.parallel().tween_property(hit_label, "modulate:a", 0.0, 0.55)
				hit_tween.tween_callback(hit_label.queue_free)
			else:
				var at: Vector3 = world_position(Vector2(float(event["x"]), float(event["y"])), 1.2)
				_impact_burst(at, GOLD if str(event.get("side", "home")) == "home" else UI.BLOOD, 6, 0.8)
		elif event.get("kind") == "defeat":
			var down_label := Label3D.new()
			down_label.text = "DOWN"
			down_label.modulate = Color("ff8b78") if bool(event.get("friendly", false)) else Color("f6d58a")
			down_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			down_label.font = UI.font("caps")
			down_label.font_size = 34
			down_label.pixel_size = 0.012
			down_label.outline_size = 9
			down_label.outline_modulate = WORLD_TEXT_OUTLINE
			down_label.no_depth_test = true
			down_label.position = world_position(Vector2(float(event["x"]), float(event["y"])), 2.0)
			add_child(down_label)
			effect_nodes.append(down_label)
			var down_tween: Tween = _effect_tween()
			down_tween.tween_property(down_label, "position:y", down_label.position.y + 0.9, 0.55)
			down_tween.parallel().tween_property(down_label, "modulate:a", 0.0, 0.55)
			down_tween.tween_callback(down_label.queue_free)
		elif event.get("kind") == "fall":
			var rest: Vector3 = world_position(Vector2(float(event["x"]), float(event["y"])), 0.6)
			_impact_burst(rest, UI.PAPER, 12, 1.0, true)
		elif event.get("kind") == "destroyed":
			var rubble: Vector3 = world_position(Vector2(float(event["x"]), float(event["y"])), 1.0)
			_impact_burst(rubble, Color("9aa0ad"), 16, 1.6)
			_impact_burst(rubble, GOLD, 6, 1.0)
		elif event.get("kind") == "rebuilt":
			var risen: Vector3 = world_position(Vector2(float(event["x"]), float(event["y"])), 1.4)
			_impact_burst(risen, GOLD, 16, 1.2, true)
			if has_method("_float_label"):
				call("_float_label", risen + Vector3(0, 1.6, 0), "Rebuilt", GOLD, 40, 1.0, 2.2)
		elif event.get("kind") == "raid_result":
			_show_combat_banner("THE MANOR STANDS" if bool(event.get("victory", false)) else "THE MANOR FELL", bool(event.get("victory", false)))
	sim.events.clear()
	_pause_effects(sim.paused)


func _impact_burst(at: Vector3, tint: Color = GOLD, count: int = 8, size: float = 1.0, rise: bool = false) -> void:
	if effect_nodes.size() + burst_pool.active_count() >= EFFECT_LIMIT or not started:
		return
	burst_pool.spawn(at, tint, count, size, rise)


func _effect_tween() -> Tween:
	var tween := create_tween()
	var id: int = tween.get_instance_id()
	effect_tweens.append(tween)
	# Capture only the ID so cancelling cannot leave a tween/callback reference cycle.
	tween.finished.connect(func(): effect_tweens.erase(instance_from_id(id)), CONNECT_ONE_SHOT)
	if sim.paused: tween.pause()
	return tween


func _pause_effects(value: bool) -> void:
	if burst_pool.paused == value: return
	burst_pool.paused = value
	for tween: Tween in effect_tweens:
		if not tween.is_valid(): continue
		if value: tween.pause()
		elif not tween.is_running(): tween.play()


# A disabled Repair explains itself in a hint above the bottom bar, not in a native tooltip that lands on the button.
func _show_repair_hint() -> void:
	if repair_all_button == null or not repair_all_button.disabled:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var safe: float = 16.0 if _is_small() else UI.SAFE_MARGIN
	var bar_top: float = vp.y - maxf(UI.BOTTOM_BAR_H, bottom.get_combined_minimum_size().y) - safe
	var hint_size: Vector2 = repair_hint.get_combined_minimum_size()
	repair_hint.size = hint_size
	repair_hint.position = Vector2((vp.x - hint_size.x) * 0.5, bar_top - hint_size.y - 8.0)
	repair_hint.show()


func _hide_repair_hint() -> void:
	repair_hint.hide()


func _show_combat_banner(text: String, positive: bool) -> void:
	combat_banner.text = text
	combat_banner.add_theme_color_override("font_color", UI.READY if positive else UI.BLOOD)
	combat_banner.modulate = Color(1, 1, 1, 1)
	combat_banner.show()
	var tween := create_tween()
	tween.tween_interval(1.1)
	tween.tween_property(combat_banner, "modulate:a", 0.0, 0.55)
	tween.tween_callback(combat_banner.hide)


func _process(delta: float) -> void:
	if is_instance_valid(battle_view):
		_pause_effects(true)
		sim.paused = true
		return
	_smooth_camera(delta)
	_placement_edge_pan(delta)
	_update_weather(delta)
	_refresh_fps(delta)
	sim.paused = not started or paused or panel == "wall_row_upgrade" or _offline_open() or (not focused and capture_path.is_empty())
	_pause_effects(sim.paused)
	# The sky runs itself: an 8-minute cycle (long night, short day) with
	# dawn/dusk blends. No in-game control changes it any more.
	if started:
		day_blend = _day_blend()
		if absf(day_blend - last_blend) > 0.01:
			last_blend = day_blend
			night = day_blend < 0.5
			_apply_lighting()
	if not sim.paused:
		tick_accumulator += minf(delta, 0.25)
		while tick_accumulator >= 0.05:
			var spike_start: int = Time.get_ticks_usec() if spike_active else 0
			sim.tick(0.05)
			if spike_active:
				spike_worst_tick = maxf(spike_worst_tick, float(Time.get_ticks_usec() - spike_start) / 1000.0)
			tick_accumulator -= 0.05
		save_accumulator += delta
		if save_accumulator >= 5 and not no_save and not save_blocked:
			if not sim.save_game(save_path):
				sim.notice = "Autosave failed (%s). Open Pause / Save to retry." % (sim.last_save_error if sim.last_save_error != "" else "unknown error")
			save_accumulator = 0
	else:
		tick_accumulator = 0
	if view_revision != sim.revision:
		_rebuild_buildings()
	_update_roads()
	lamp_accumulator += delta
	if night and lamp_accumulator >= (0.20 if battery_saver else 0.10):
		_flicker_lamps()
		lamp_accumulator = 0.0
	else:
		for shade in clouds:
			if is_instance_valid(shade):
				shade.position.x += delta * 0.7
				if shade.position.x > 44.0:
					shade.position.x = -44.0
	if started and not sim.paused:
		cricket_in -= delta
		if cricket_in <= 0.0:
			cricket_in = randf_range(3.0, 8.0)
			if night:
				_play_sfx("chirp")
	actor_accumulator += delta
	var actor_step: float = 0.08 if battery_saver else 0.05
	if actor_accumulator >= actor_step:
		var spike_actors_start: int = Time.get_ticks_usec() if spike_active else 0
		_update_actors(actor_accumulator)
		if spike_active:
			spike_worst_actors = maxf(spike_worst_actors, float(Time.get_ticks_usec() - spike_actors_start) / 1000.0)
		actor_accumulator = 0.0
	_interpolate_actors(delta)
	_update_raid_arrows()
	_update_order_path()
	if spike_active:
		spike_next -= delta
		if spike_next <= 0.0:
			spike_next = 1.0
			spike_lines.append("t=%.0f fps=%d worst_tick_ms=%.2f worst_actors_ms=%.2f enemies=%d actors=%d raid=%s" % [
				Time.get_ticks_msec() / 1000.0, Engine.get_frames_per_second(),
				spike_worst_tick, spike_worst_actors, sim.enemies.size(), actors.size(),
				"active" if sim.raid_active else ("warn" if sim.raid_warning else "quiet")])
			spike_worst_tick = 0.0
			spike_worst_actors = 0.0
			if spike_lines.size() >= 5:
				var f: FileAccess
				if FileAccess.file_exists("res://raid_start.log"):
					f = FileAccess.open("res://raid_start.log", FileAccess.READ_WRITE)
					if f != null:
						f.seek_end()
				else:
					f = FileAccess.open("res://raid_start.log", FileAccess.WRITE)
				if f != null:
					f.store_string("\n".join(spike_lines) + "\n")
				spike_lines.clear()
	detail_accumulator += delta
	if detail_accumulator >= (0.10 if battery_saver else 0.05):
		details.update(self, detail_accumulator)
		detail_accumulator = 0.0
	_consume_events()
	ui_accumulator += delta
	if ui_accumulator >= 0.25:
		ui_accumulator = 0
		_refresh_hud()
		_preview()
	if started and not paused:
		var orbit: float = float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
		var pan := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
		var elevation: float = float(Input.is_physical_key_pressed(KEY_R)) - float(Input.is_physical_key_pressed(KEY_F))
		# Q/E ease in/out at 0.9 rad/s; WASD speed follows zoom, diagonals normalised.
		var orbit_goal: float = orbit * 0.9
		orbit_key_speed = move_toward(orbit_key_speed, orbit_goal, delta * 0.9 / 0.15)
		if orbit_key_speed != 0.0:
			desired_yaw += orbit_key_speed * delta
		if elevation != 0:
			desired_tilt = clampf(desired_tilt + elevation * delta * 0.4, 0.42, 1.25)
		if pan != Vector2.ZERO:
			var pan_dir: Vector2 = pan.normalized()
			var pan_speed: float = clampf(desired_zoom * 0.55, 8.0, 55.0)
			desired_target += Vector3(cos(desired_yaw) * pan_dir.x + sin(desired_yaw) * pan_dir.y, 0, -sin(desired_yaw) * pan_dir.x + cos(desired_yaw) * pan_dir.y) * delta * pan_speed


# Realm layers override this with drawn-terrain height; village ground is y=0.
func _surface_y(_x: float, _z: float) -> float:
	return 0.0


func pick_ground(screen: Vector2) -> Vector2:
	# Picking uses the rendered camera (target/yaw/tilt/zoom), never desired_*.
	var origin: Vector3 = camera.project_ray_origin(screen)
	var direction: Vector3 = camera.project_ray_normal(screen)
	if absf(direction.y) < 0.00001:
		return Vector2(-1, -1)
	var t: float = -origin.y / direction.y
	if t < 0:
		return Vector2(-1, -1)
	var point: Vector3 = origin + direction * t
	# Outside the village slab, hills rise metres above y=0: ray-march against
	# the drawn terrain (8 steps + bisection) so hillside taps land where seen.
	if absf(point.x) > 24.0 or absf(point.z) > 20.0:
		var lo: float = maxf(t - 40.0, 0.0)
		var hi: float = t + 10.0
		var prev_t: float = lo
		var prev_gap: float = (origin + direction * lo).y - _surface_y((origin + direction * lo).x, (origin + direction * lo).z)
		for i in range(1, 9):
			var step_t: float = lo + (hi - lo) * float(i) / 8.0
			var at: Vector3 = origin + direction * step_t
			var gap: float = at.y - _surface_y(at.x, at.z)
			if prev_gap > 0.0 and gap <= 0.0:
				var a_t: float = prev_t
				var b_t: float = step_t
				for _bisect in 10:
					var mid_t: float = (a_t + b_t) * 0.5
					var mid_at: Vector3 = origin + direction * mid_t
					if mid_at.y - _surface_y(mid_at.x, mid_at.z) > 0.0:
						a_t = mid_t
					else:
						b_t = mid_t
				point = origin + direction * ((a_t + b_t) * 0.5)
				break
			prev_t = step_t
			prev_gap = gap
	point -= MAP_ORIGIN
	return Vector2(point.x, point.z) / TILE


func _point_hits_ui(point: Vector2) -> bool:
	for control: Control in [welcome, sidebar, more_sheet, bottom, left_dock, resource_stack, placement_box]:
		if is_instance_valid(control) and control.visible and control.get_global_rect().has_point(point):
			return true
	return false


func _touch_pair() -> Array[Vector2]:
	var keys: Array = touches.keys()
	keys.sort()
	var pair: Array[Vector2] = []
	for key: Variant in keys:
		pair.append(touches[key])
		if pair.size() == 2:
			break
	return pair


func _map_click(screen: Vector2) -> void:
	var point: Vector2 = pick_ground(screen)
	var tile := Vector2i(floori(point.x), floori(point.y))
	if not _placement_active():
		var nearest: int = -1
		var distance: float = 30.0 if _is_small() else 18.0
		for unit: Dictionary in sim.units:
			var body: Vector2 = camera.unproject_position(world_position(sim.position_of(unit), 0.8))
			var gap: float = body.distance_to(screen)
			if gap < distance:
				nearest = int(unit["id"])
				distance = gap
		if nearest >= 0:
			_select_unit(nearest)
			return
		# A locked expansion plot (ghost land) claims on tap. Buildings never sit on it.
		var plot_id: String = expansion.plot_at(point, Sim.EXPANSION_PLOTS, sim.expansions)
		if not plot_id.is_empty():
			_claim_plot(plot_id)
			return
	if not sim.in_world(tile):
		return
	if _placement_active():
		preview_tile = tile
		if _is_wall_row_mode():
			placement_anchor = tile
			placement_row.assign([tile])
		_preview()
		return
	var chosen_id: int = -1
	var chosen_distance: float = INF
	var radius: float = _selection_radius()
	for u: Dictionary in sim.units:
		var p: Vector2 = camera.unproject_position(world_position(sim.position_of(u), 0.8))
		var distance: float = p.distance_to(screen)
		if distance < radius and distance < chosen_distance:
			chosen_distance = distance
			chosen_id = int(u["id"])
	if chosen_id >= 0:
		_select_unit(chosen_id)
		return
	for b: Dictionary in sim.buildings:
		var bounds := Rect2(Vector2(float(b["x"]), float(b["y"])), Vector2.ONE * int(b["size"]))
		if bounds.has_point(point):
			selected_building = int(b["id"])
			selected_unit = -1
			_update_marker()
			_open_panel("building")
			return
	if selected_unit >= 0:
		if sim.order_unit(selected_unit, point.x, point.y):
			_show_order_feedback(point)
		sim.notice = "Marching orders sent."
	else:
		selected_building = -1
		_update_marker()
		_close_panel()


func _input(event: InputEvent) -> void:
	if is_instance_valid(battle_view):
		return
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			dragging = false
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			panning = false
		if event.button_index == MOUSE_BUTTON_LEFT and left_pressed:
			if not left_dragged and get_viewport().gui_get_hovered_control() == null:
				_map_click(event.position)
			elif left_dragged and not _placement_active():
				cam_velocity = cam_drag_velocity
			left_pressed = false
			cam_drag_velocity = Vector3.ZERO
	if event is InputEventScreenTouch:
		if not touch_mode:
			touch_mode = true
			_refresh_input_copy()
		if event.pressed:
			cam_velocity = Vector3.ZERO
			if _point_hits_ui(event.position):
				return
			touches[event.index] = event.position
			if touches.size() >= 2:
				_pinch_begin()
			elif touches.size() == 1:
				left_pressed = true
				left_dragged = false
				press_point = event.position
				last_pointer = event.position
				press_clock = Time.get_ticks_msec() / 1000.0
		else:
			var was_world: bool = touches.has(event.index)
			if not was_world:
				return
			touches.erase(event.index)
			if touches.size() >= 2:
				_pinch_begin()
			else:
				pinch_has_mid = false
				pinch_dist = 0.0
				pinch_active = false
			if touches.is_empty():
				if left_pressed and not left_dragged and not _point_hits_ui(event.position):
					_map_click(event.position)
				elif left_pressed and left_dragged and not _placement_active():
					cam_velocity = cam_drag_velocity
				left_pressed = false
				left_dragged = false
				cam_drag_velocity = Vector3.ZERO
			elif touches.size() == 1:
				_pinch_rebase_single()
		return
	if event is InputEventScreenDrag:
		if not touches.has(event.index):
			return
		touches[event.index] = event.position
		if touches.size() >= 2 and pinch_active:
			_pinch_update()
		elif touches.size() == 1 and left_pressed:
			_drag_map(event.position)
		return


func _pinch_begin() -> void:
	var pts: Array[Vector2] = _touch_pair()
	if pts.size() < 2:
		return
	var a: Vector2 = pts[0]
	var b: Vector2 = pts[1]
	pinch_dist = maxf(a.distance_to(b), 1.0)
	pinch_zoom = desired_zoom
	pinch_mid = (a + b) * 0.5
	pinch_angle = atan2(b.y - a.y, b.x - a.x)
	pinch_yaw = desired_yaw
	pinch_has_mid = false
	pinch_active = true
	pinch_start_mid = pinch_mid
	pinch_last_mid = pinch_mid
	pinch_start_dist = pinch_dist
	pinch_start_clock = Time.get_ticks_msec() / 1000.0
	pinch_tilt_mode = false
	cam_velocity = Vector3.ZERO
	left_pressed = false
	left_dragged = true


func _pinch_update() -> void:
	var pts: Array[Vector2] = _touch_pair()
	if pts.size() < 2 or pinch_zoom <= 0.0:
		return
	var a: Vector2 = pts[0]
	var b: Vector2 = pts[1]
	var cur_dist: float = maxf(a.distance_to(b), 1.0)
	var mid: Vector2 = (a + b) * 0.5
	# Two-finger vertical drag tilts when the pinch distance barely changes
	# in the first 0.2 s (phone players have no R/F keys).
	if not pinch_tilt_mode and Time.get_ticks_msec() / 1000.0 - pinch_start_clock <= 0.2 \
			and absf(cur_dist - pinch_start_dist) < 8.0 and absf(mid.y - pinch_start_mid.y) > 14.0 \
			and absf(mid.y - pinch_start_mid.y) > absf(mid.x - pinch_start_mid.x) * 1.5:
		pinch_tilt_mode = true
	if pinch_tilt_mode:
		desired_tilt = clampf(desired_tilt + (mid.y - pinch_last_mid.y) * 0.0035, 0.42, 1.25)
	else:
		desired_zoom = clampf(pinch_zoom * pinch_dist / cur_dist, 12, zoom_max)
		var cur_angle: float = atan2(b.y - a.y, b.x - a.x)
		desired_yaw = pinch_yaw - wrapf(cur_angle - pinch_angle, -PI, PI)
		if pinch_has_mid:
			var movement: Vector2 = pick_ground(pinch_mid) - pick_ground(mid)
			var shift := Vector3(movement.x * TILE, 0, movement.y * TILE)
			target += shift
			desired_target += shift
	pinch_mid = mid
	pinch_last_mid = mid
	pinch_has_mid = true
	_camera_update()
	last_pointer = mid


func _pinch_rebase_single() -> void:
	for key in touches.keys():
		last_pointer = touches[key]
		press_point = touches[key]
	left_pressed = true
	left_dragged = true


func _drag_map(pointer: Vector2) -> void:
	if not left_pressed:
		return
	if _placement_active():
		var point: Vector2 = pick_ground(pointer)
		var tile := Vector2i(floori(point.x), floori(point.y))
		preview_tile = tile
		if _is_wall_row_mode():
			if placement_anchor == NO_TILE:
				var start_point: Vector2 = pick_ground(press_point)
				placement_anchor = Vector2i(floori(start_point.x), floori(start_point.y))
			placement_row = _wall_row_tiles(placement_anchor, tile)
			if pointer.distance_to(press_point) > _touch_slop():
				left_dragged = true
		_preview()
	elif pointer.distance_to(press_point) > _touch_slop() or left_dragged:
		left_dragged = true
		var movement: Vector2 = pick_ground(last_pointer) - pick_ground(pointer)
		var shift := Vector3(movement.x * TILE, 0, movement.y * TILE)
		target += shift
		desired_target += shift
		var now: float = Time.get_ticks_msec() / 1000.0
		var dt: float = now - cam_drag_clock
		if dt > 0.001 and dt < 0.25:
			cam_drag_velocity = cam_drag_velocity.lerp(shift / dt, 0.55)
		cam_drag_clock = now
		_camera_update()
	last_pointer = pointer


func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(battle_view):
		return
	if not started:
		return
	if event is InputEventKey and event.pressed:
		if event.physical_keycode == KEY_ESCAPE:
			if _placement_active():
				_cancel_placement()
			elif sidebar.visible:
				_close_panel()
			else:
				_open_pause()
		if event.physical_keycode == KEY_0:
			_recenter()
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			dragging = event.pressed
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			panning = event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			# Cursor-anchored: keep the ground under the cursor under the cursor.
			var before: Vector2 = pick_ground(event.position)
			desired_zoom = clampf(desired_zoom * (0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.14), 12, zoom_max)
			var ratio: float = desired_zoom / maxf(zoom, 0.001)
			var anchor := Vector3(before.x * TILE + MAP_ORIGIN.x, 0, before.y * TILE + MAP_ORIGIN.z)
			desired_target = anchor + (desired_target - anchor) * ratio
			cam_velocity = Vector3.ZERO
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			cam_velocity = Vector3.ZERO
			cam_drag_velocity = Vector3.ZERO
			cam_drag_clock = Time.get_ticks_msec() / 1000.0
			left_pressed = true
			left_dragged = false
			press_point = event.position
			last_pointer = event.position
			press_clock = Time.get_ticks_msec() / 1000.0
			if _placement_active():
				_map_click(event.position)
	if event is InputEventMouseMotion:
		if _placement_active() and not left_pressed and not touch_mode:
			var hover_point: Vector2 = pick_ground(event.position)
			preview_tile = Vector2i(floori(hover_point.x), floori(hover_point.y))
			_preview()
		_drag_map(event.position)
		if dragging:
			desired_yaw -= event.relative.x * 0.007
			desired_tilt = clampf(desired_tilt + event.relative.y * 0.004, 0.42, 1.25)
		if panning:
			# Middle-drag tracks the ground like left-drag (zoom/yaw aware).
			var movement: Vector2 = pick_ground(event.position - event.relative) - pick_ground(event.position)
			var shift := Vector3(movement.x * TILE, 0, movement.y * TILE)
			target += shift
			desired_target += shift
			_camera_update()
	if event is InputEventPanGesture:
		var pan_move: Vector2 = pick_ground(Vector2.ZERO) - pick_ground(event.delta)
		var pan_shift := Vector3(pan_move.x * TILE, 0, pan_move.y * TILE)
		target += pan_shift
		desired_target += pan_shift
		_camera_update()
	if event is InputEventMagnifyGesture:
		desired_zoom = clampf(desired_zoom / event.factor, 12, zoom_max)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		focused = false
		touches.clear()
		left_pressed = false
		left_dragged = false
		pinch_active = false
		pinch_dist = 0.0
		pinch_has_mid = false
		if started and not no_save and not save_blocked:
			sim.save_game(save_path)
		focus_lost_unix = Time.get_unix_time_from_system()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		focused = true
		# Time in the background counts as time away: the village was paused meanwhile.
		if started and focus_lost_unix > 0.0:
			_offer_offline(Time.get_unix_time_from_system() - focus_lost_unix)
		focus_lost_unix = 0.0
		if started:
			_visit_today()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		if started and not no_save and not save_blocked:
			sim.save_game(save_path)
		get_tree().quit()


func _capture() -> void:
	if DisplayServer.get_name() == "headless" or not capture_path.is_absolute_path():
		get_tree().quit(1)
		return
	await get_tree().create_timer(2.5 if capture_catalog else 1.4).timeout
	await RenderingServer.frame_post_draw
	var result: Error = get_viewport().get_texture().get_image().save_png(capture_path)
	print("GAME_CAPTURE ", result)
	get_tree().quit(0 if result == OK else 1)


func _showcase() -> void:
	# Explicit capture-only QA fixture; never run for a player's saved village.
	if capture_path.is_empty(): return
	sim.resources["stone"] = 160
	sim.living.discoveries.assign(["stoneworking", "road_masonry"])
	for x in range(3, 14):
		sim.living.cells["%d,11" % x] = {"wear": 1.0, "last": sim.elapsed, "stone": x >= 8}
	sim.living.revision += 1
	sim.living.navigation_revision += 1
	sim.buildings.append(sim._new_building("stone_quarry", 14, 10, false))
	sim.buildings.append(sim._new_building("gate", 5, 11, false))
	sim.buildings.append(sim._new_building("wall", 5, 12, false))
	sim.buildings.append(sim._new_building("cottage", 14, 6, true))
	sim.revision += 1
	_rebuild_buildings()
	_update_roads()
	sim.notice = "QA preview / accelerated roads and research / player save untouched."
