extends RefCounted

const Chronicle = preload("res://scripts/game/chronicle.gd")
# Content available without a story introduction. Everything else in
# buildings.json / troops.json is gated by the Chronicle unlock registry.
const BUILD_TYPES: Array[String] = ["farm", "lumber", "timber_yard", "mine", "cottage", "pond", "pasture", "barracks", "tower", "archer_tower", "wall", "stonewall", "gate", "trap", "storehouse", "sawmill", "stone_quarry", "bathhouse", "grove"]
const Living = preload("res://scripts/game/living_village.gd")
const Needs = preload("res://scripts/game/village_needs.gd")
const Frontier = preload("res://scripts/game/frontier_combat.gd")
const HomeRaid = preload("res://scripts/game/home_raid.gd")
const MoonRules = preload("res://scripts/game/village_moon_rules.gd")
const Perks = preload("res://scripts/game/village_perks.gd")
const Materials = preload("res://scripts/game/village_materials.gd")
const Aftermath = preload("res://scripts/game/village_aftermath.gd")
const Rebuild = preload("res://scripts/game/village_rebuild.gd")
const Threat = preload("res://scripts/game/village_threat.gd")
const Stewards = preload("res://scripts/game/village_stewards.gd")
const Daily = preload("res://scripts/game/village_daily.gd")
const Drill = preload("res://scripts/game/village_drill.gd")
const Gear = preload("res://scripts/game/village_gear.gd")
const WarRules = preload("res://scripts/game/war_rules.gd")
const Seasons = preload("res://scripts/game/village_seasons.gd")
var living = Living.new()
var needs = Needs.new()
var frontier = Frontier.new()
var home_raid = HomeRaid.new()
var chronicle = Chronicle.new()
var perks = Perks.new()
var materials = Materials.new()
var aftermath = Aftermath.new()
var rebuild = Rebuild.new()
var stewards = Stewards.new()
var daily = Daily.new()
var drill = Drill.new()
var gear = Gear.new()
var seasons = Seasons.new()
var war_log: Dictionary = WarRules.new_log()   # the current or last raid, for the after-battle report (not saved)
var rally_time: float = 0.0       # seconds left on the rally horn (not saved)
var rally_ready_at: float = 0.0   # when the rally horn can sound again (not saved)
var horn_called: bool = false     # the player sounded the horn for the coming raid (not saved)
# Farm estates: a connected patch of farm zone is one farm. village_growth.gd fills this in from the
# zone on its own clock: house building id -> {tiles, fields: Array[Vector2i], name}. Derived, not saved.
var estates: Dictionary = {}
const UNSTAFFED_RATE: float = 0.35
# Regeneration trio: veins and ponds thin under work and recover at rest.
# Stock 0..1 lives on the building dict (additive save key; old saves read 1.0).
const REGEN_VEIN_SECONDS: Dictionary = {"mine": 1200.0, "stone_quarry": 1200.0, "pond": 900.0}
const REGEN_RECOVER_SECONDS: Dictionary = {"mine": 2400.0, "stone_quarry": 2400.0, "pond": 1200.0}   # workplace output with nobody posted (economy spine)
# Farming depth: crop soil thins under work and recovers at rest, same language as
# veins/ponds. Soil 0..1 lives on the building dict (additive save keys "soil"/"fallow";
# old saves read rich and worked). A standing pasture's manure composts the fields
# (recovery x2); growing wheat, berries and pasture together is rotation (drain x0.5).
# Either one makes a staffed field sustainable; neither means tired soil and thin yield.
const SOIL_TYPES: Array[String] = ["farm", "grove"]
const SOIL_DRAIN_SECONDS: float = 1200.0
const SOIL_RECOVER_SECONDS: float = 2400.0
const FESTIVAL_COLLECT: int = 100        # one rich-soil haul this big starts a harvest festival
const FESTIVAL_GAP_SECONDS: float = 600.0
var festival_at: float = -1.0e9          # elapsed of the last harvest festival (saved, additive)
const ESTATE_TILES_PER_HAND: int = 4
const ESTATE_MAX_HANDS: int = 8
var navigation_revision: int = 0
const ROLES: Array[String] = ["builder", "warrior", "archer", "farmer", "lumberjack", "miner", "fisherman", "shepherd"]
const XP_LEVELS: Array[int] = [0, 100, 220, 380, 580, 830, 1150, 1500, 2100, 2400, 2600]
const DIRECTIONS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
# The starting 20x16 village. Claimed expansion plots extend it (see in_world).
const BASE_RECT: Rect2i = Rect2i(0, 0, 20, 16)
# Expansion plots ring the base. "region" is the Frontier region that must be secured before claiming.
const EXPANSION_PLOTS: Dictionary = {
	"north": {"label": "North Reach", "rect": Rect2i(-10, -10, 40, 10), "region": "starwatch-ridge"},
	"east": {"label": "East Reach", "rect": Rect2i(20, 0, 10, 16), "region": "whisperwood"},
	"south": {"label": "South Reach", "rect": Rect2i(-10, 16, 40, 10), "region": "southreach"},
	"west": {"label": "West Reach", "rect": Rect2i(-10, 0, 10, 16), "region": "blackwater-mouth"},
}
# "No point here". The north and west reaches lie at negative tiles, so (-1, -1) or any x < 0 is
# real ground there and cannot mean "none".
const NO_POINT := Vector2(-100000.0, -100000.0)


static func has_point(point: Vector2) -> bool:
	return point.x > -1000.0 and point.y > -1000.0

var building_specs: Dictionary = {}
var troop_specs: Dictionary = {}
var world_specs: Dictionary = {}
var quests: Array = []
var buildings: Array[Dictionary] = []
var units: Array[Dictionary] = []
var enemies: Array[Dictionary] = []
var resources: Dictionary = {}
var pending_rewards: Dictionary = {}
var gathered: Dictionary = {}
var completed_quests: Array[String] = []
var events: Array[Dictionary] = []
var elapsed: float = 0
var xp: int = 0
var wave: int = 0
var next_raid_at: float = 300
# Moon phase 0..7, advanced once per finished raid (optional in saves; defaults to 0).
var moon_phase: int = 0
var raid_active: bool = false
var raid_warning: bool = false
var paused: bool = false
var revision: int = 0
# Path caches key on path_revision, NOT revision: gate open/close flips
# change friendly walkability but need no 3D rebuild, so they invalidate
# paths without touching revision (which rebuilds the whole village view).
var path_revision: int = 0
# Transient per-tick caches (never saved): threat base ranks, tick counter.
var threat_ranks: Dictionary = {}
var threat_stamp: int = -1
var tick_count: int = 0
var notice: String = "The Manor stands."
var last_save_error: String = ""
var _save_refused: bool = false
var _saved_length: int = -1    # the text this village last saved, so the next save need not re-check it
var _saved_hash: int = 0
var quest_progress: Dictionary = {}
var optional_won: Dictionary = {}
var raid_stats: Dictionary = {"defended": 0, "kills": 0, "kills_by": {}, "built_lost": 0, "defenders_lost": 0, "gates_lost": 0, "seconds_held": 0.0, "prestige": 0, "expeditions": 0, "delivered": {}}
var scripted_raid: String = ""
var vale_sworn: int = 0           # rivals sworn to the manor, set by the realm layer (not saved)
var vale_united: bool = false     # Act XI, Unite the Vale, is done (saved)
const VALE_BONUS: float = 0.05    # each sworn rival: +5% to every workplace's output
var legacy_bonus: float = 1.0    # Moon Seals from Manor Renewal, set by the game from its legacy file (not saved here)
var blessing_factors: Dictionary = {}  # shrine blessings {hearth, stone}, set by the realm layer (not saved)
var relic_bonus: float = 1.0     # Ember Relic from a ruined temple, set by the realm layer (not saved)
var raid_span: float = 240.0      # seconds the threat meter takes to fill after the last raid (saved)
var region_progress: Dictionary = {}
var next_id: int = 1
var birth_timer: float = 0
var paths: Dictionary = {}
var motion_state: Dictionary = {}   # id -> {speed_factor} transient, never saved
var pending_strikes: Array[Dictionary] = []   # windup/projectile strikes, never saved
var pending_spawns: Array[Dictionary] = []    # staggered raid spawns, never saved
var spawn_clock: float = 0.0
var route_cache: Dictionary = {}
var job_timer: float = 0
var workplace_specs: Dictionary = {}
var stand_cache: Dictionary = {}
# Claimed expansion plot ids, in claim order.
var expansions: Array[String] = []

const KITE_TRIGGER: float = 1.5
const KITE_RELEASE_RATIO: float = 0.7
const KITE_THINK: float = 0.6
const APPROACH_THINK: float = 1.0
# Mission objectives that read a running total (harvest, deliveries, raids won, prestige, kills,
# expeditions). Each mission counts them from when its act opened, so work from earlier acts never
# finishes a later mission on the spot. The starting point lives in the mission's save record.
const SINCE_ACT_KINDS: Array[String] = ["gather", "deliver_resources", "survive_raid", "defeat", "prestige_unit", "prestige", "kill_enemy", "complete_expedition"]
# Guard Posts hold defenders without giving them a profession, so Organized
# Watch can fill them on its own.
const GUARD_POSTS: Array[String] = ["watchfire", "bastion", "gate", "tower", "archer_tower", "ballista", "oathstone"]


func _init() -> void:
	building_specs = _json("buildings")
	troop_specs = _json("troops")
	world_specs = _json("world")
	living.bind_chronicle(chronicle)
	living.tile_in_world = Callable(self, "in_world")
	world_specs["startingResources"]["stone"] = 0
	world_specs["storageBase"]["stone"] = living.config["stone"]["base_storage"]
	building_specs["hall"]["storage"]["stone"] = living.config["stone"]["hall_storage"]
	building_specs["storehouse"]["storage"]["stone"] = living.config["stone"]["storehouse_storage"]
	building_specs["stone_quarry"] = living.config["quarry"].duplicate(true)
	var work_spec: Dictionary = _json("workplaces")
	workplace_specs = work_spec["workplaces"] if work_spec.get("workplaces") is Dictionary else work_spec
	workplace_specs["stone_quarry"] = {"stands": [[-1.5, -0.5], [1.5, -0.5]], "target": [0, 0]}
	var all_quests: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/quests.json"))
	quests = _normalise_quests(all_quests)
	# Raid pacing is data, not hardcode: first raid, interval and warning all
	# come from world.json homeRaids (director.warning overrides warning).
	var raids: Dictionary = world_specs.get("homeRaids", {})
	next_raid_at = float(raids.get("firstAt", 300))
	raid_span = float(raids.get("interval", 240))
	resources = world_specs["startingResources"].duplicate(true)
	for entry: Dictionary in world_specs["buildings"]:
		buildings.append(_new_building(entry["type"], int(entry["x"]), int(entry["y"]), false))
	for role: String in world_specs["troops"]:
		_add_unit(role)
	_auto_assign()


# Every mission in the file is loaded. Availability is decided by act progress
# and the unlock registry, not by an array slice, so Acts IV-X need no rewrite.
func _normalise_quests(raw: Array) -> Array:
	var out: Array = []
	for entry: Variant in raw:
		if not entry is Dictionary:
			continue
		var quest: Dictionary = (entry as Dictionary).duplicate(true)
		var raw_act: Variant = quest.get("act", 1)
		quest["act"] = _roman(raw_act) if raw_act is String else int(raw_act)
		var objectives: Array = quest.get("objectives", [])
		if objectives.is_empty() and quest.has("task"):
			# Legacy single-task quests become a one-objective list.
			quest["objectives"] = [quest["task"]]
		quest["objectives"] = _normalise_objectives(quest.get("objectives", []))
		quest["optional"] = _normalise_objectives(quest.get("optional", []))
		for field: String in ["unlocks", "introduces"]:
			if not quest.get(field) is Array:
				quest[field] = []
		for field: String in ["xp", "insight", "reputation"]:
			if not _number(quest.get(field, 0)):
				quest[field] = 0
		if not quest.get("rewards") is Dictionary:
			quest["rewards"] = {}
		quest.erase("task")
		out.append(quest)
	return out


func _normalise_objectives(raw: Array) -> Array:
	var out: Array = []
	for entry: Variant in raw:
		if not entry is Dictionary:
			continue
		var objective: Dictionary = (entry as Dictionary).duplicate(true)
		var kinds: Array = objective.get("types", [])
		if objective.has("type") and not kinds.has(str(objective["type"])):
			kinds.append(str(objective["type"]))
		objective["types"] = kinds
		objective["count"] = int(objective.get("count", objective.get("amount", 1)))
		out.append(objective)
	return out


func _roman(value: String) -> int:
	var index: int = _roman_order().find(value.strip_edges().to_upper())
	return index + 1 if index >= 0 else 1


func _roman_order() -> Array[String]:
	return ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]


func _json(name: String) -> Dictionary:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % name))
	return value if value is Dictionary else {}


func _id() -> int:
	var value: int = next_id
	next_id += 1
	return value


func _new_building(type_name: String, x: int, y: int, constructing: bool) -> Dictionary:
	var spec: Dictionary = building_specs[type_name]
	var hp: float = float(spec["tiers"][0]["hp"])
	return {"id": _id(), "type": type_name, "x": x, "y": y, "size": int(spec["size"]), "tier": 1,
		"hp": hp, "max_hp": hp, "remaining": float(spec["buildSeconds"]) if constructing else 0.0,
		"reserve": 0.0, "cooldown": 0.0}


func _add_unit(role: String) -> void:
	var hp: float = float(troop_specs[role]["base"]["hp"])
	var unit_id: int = _id()
	units.append({"id": unit_id, "name": Seasons.name_for(unit_id), "trait": str(Seasons.trait_for(unit_id)["id"]), "type": role, "x": 8.0 + (units.size() % 6) * 0.65, "y": 10.8,
		"hp": hp, "max_hp": hp, "phase": "idle", "workplace": -1, "carry": 0.0, "carry_resource": "",
		"level": 1, "cooldown": 0.0, "order": [], "hold": false,
		"fx": NO_POINT.x, "fy": NO_POINT.y, "rx": NO_POINT.x, "ry": NO_POINT.y, "kite": false, "think": 0.0,
		"post": -1, "slot": 0, "sx": NO_POINT.x, "sy": NO_POINT.y})


func _invalidate() -> void:
	paths.clear()
	route_cache.clear()
	stand_cache.clear()
	path_revision += 1


func get_building(id: int) -> Dictionary:
	for b in buildings:
		if int(b["id"]) == id:
			return b
	return {}


func get_unit(id: int) -> Dictionary:
	for u in units:
		if int(u["id"]) == id:
			return u
	return {}


func center(b: Dictionary) -> Vector2:
	return Vector2(float(b["x"]) + float(b["size"]) / 2, float(b["y"]) + float(b["size"]) / 2)


func position_of(u: Dictionary) -> Vector2:
	return Vector2(float(u["x"]), float(u["y"]))


func tile_of(u: Dictionary) -> Vector2i:
	return Vector2i(floori(float(u["x"])), floori(float(u["y"])))


func village_level() -> int:
	var level: int = 1
	for threshold in XP_LEVELS:
		if xp >= threshold:
			level += 1
	return level - 1


func _affordable(cost: Dictionary) -> bool:
	for resource in cost:
		if float(resources.get(resource, 0)) < float(cost[resource]):
			return false
	return true


func _spend(cost: Dictionary) -> bool:
	if not _affordable(cost):
		return false
	for resource in cost:
		resources[resource] = float(resources.get(resource, 0)) - float(cost[resource])
	return true


func building_cost(type_name: String, tier: int = 1) -> Dictionary:
	var spec: Dictionary = building_specs.get(type_name, {})
	var cost: Dictionary = {}
	var curve: Array = spec.get("costCurve", [])
	var multiplier: float = float(curve[mini(tier - 1, curve.size() - 1)]) if not curve.is_empty() else float(tier)
	for resource in spec.get("cost", {}):
		cost[resource] = ceili(float(spec["cost"][resource]) * multiplier)
	var extra: Dictionary = spec.get("tierCosts", {}).get(str(tier), {})
	for resource in extra:
		cost[resource] = int(cost.get(resource, 0)) + int(extra[resource])
	return cost


func unlock_reason(id: String) -> String:
	# One registry for buildings, professions, equipment and behaviour. Nothing
	# outside it is reachable, and nothing in it has two owners.
	if chronicle.is_unlocked(id):
		return ""
	var spec: Dictionary = building_specs.get(id, {})
	if bool(spec.get("project", false)):
		if not chronicle.effect("command:great-works-permit"):
			return "Requires the Great Works charter."
		for work: String in chronicle.great_works_config():
			if chronicle.great_work_data(work)["building"] == id:
				return chronicle.great_work_reason(work, living.discoveries)
		return "No Great Work has been chartered for this yet."
	var source: String = chronicle.source_of(id)
	if source.is_empty():
		return "Not yet. Research or story has to introduce this."
	return "Not yet."


func playable_building_types() -> Array[String]:
	var out: Array[String] = []
	for type_name: Variant in building_specs:
		if not bool(building_specs[type_name].get("project", false)):
			out.append(str(type_name))
	return out


func playable_roles() -> Array[String]:
	var out: Array[String] = []
	for role: Variant in troop_specs:
		out.append(str(role))
	return out


func build_reason(type_name: String, x: int, y: int, ignore_id: int = -1) -> String:
	var spec: Dictionary = building_specs.get(type_name, {})
	if spec.is_empty():
		return "Unknown building."
	if ignore_id < 0:
		var gate: String = unlock_reason(type_name)
		if not gate.is_empty():
			return gate
	var size: int = int(spec["size"])
	if not _footprint_in_world(x, y, size, expansions):
		return "Outside the village."
	var bounds := Rect2i(x, y, size, size)
	for b in buildings:
		if int(b["id"]) != ignore_id and bounds.intersects(Rect2i(int(b["x"]), int(b["y"]), int(b["size"]), int(b["size"]))):
			return "This footprint is occupied."
	if ignore_id >= 0:
		return "" if not raid_active and not raid_warning else "No relocation during raids."
	if village_level() < int(spec.get("minLevel", 1)):
		return "Requires village level %d." % int(spec["minLevel"])
	# requiresBuilding (object) or requiresBuildings (array) of {type, level}.
	# Build-time only: moving an existing building returned earlier.
	var prereqs: Variant = spec.get("requiresBuildings", spec.get("requiresBuilding", []))
	if prereqs is Dictionary:
		prereqs = [prereqs]
	for req: Variant in prereqs:
		var need_type: String = str(req.get("type", ""))
		var need_level: int = int(req.get("level", 1))
		if need_type.is_empty() or _has_completed_building(need_type, need_level):
			continue
		var need_name: String = str(building_specs.get(need_type, {}).get("name", need_type))
		return "Needs %s first." % need_name if need_level <= 1 else "Needs %s (level %d) first." % [need_name, need_level]
	var limit: Variant = spec.get("maxCount", spec.get("maxPerVillage", 999))
	if limit is Array:
		limit = limit[mini(village_level() - 1, limit.size() - 1)]
	var count: int = 0
	for b in buildings:
		if b["type"] == type_name and b["hp"] > 0:
			count += 1
	if count >= int(limit):
		return "Building limit reached."
	return "" if _affordable(building_cost(type_name)) else "Not enough resources."


func _has_completed_building(type_name: String, min_tier: int) -> bool:
	# Tiers are one record per building (b["tier"]), so a t1..t6 variant of a
	# family counts when its tier reaches the requirement. Under construction
	# means remaining > 0; destroyed means hp <= 0.
	for b in buildings:
		if b["type"] == type_name and float(b["hp"]) > 0.0 and float(b["remaining"]) <= 0.0 and int(b["tier"]) >= min_tier:
			return true
	return false


func build(type_name: String, x: int, y: int) -> bool:
	notice = build_reason(type_name, x, y)
	if not notice.is_empty():
		return false
	_spend(building_cost(type_name))
	buildings.append(_new_building(type_name, x, y, true))
	revision += 1
	_invalidate()
	notice = "Raising %s." % building_specs[type_name]["name"]
	return true


func _scaled_cost(cost: Dictionary, count: int) -> Dictionary:
	var total: Dictionary = {}
	for resource: Variant in cost:
		total[resource] = int(cost[resource]) * count
	return total


func build_row_reason(type_name: String, tiles: Array[Vector2i]) -> String:
	if type_name not in ["wall", "stonewall"]:
		return "Wall-row placement is only for walls."
	if tiles.is_empty():
		return "Choose at least one wall tile."
	var same_x: bool = true
	var same_y: bool = true
	var unique: Dictionary = {}
	for tile: Vector2i in tiles:
		same_x = same_x and tile.x == tiles[0].x
		same_y = same_y and tile.y == tiles[0].y
		var key := "%d,%d" % [tile.x, tile.y]
		if unique.has(key):
			return "Wall row contains the same tile twice."
		unique[key] = true
	if not same_x and not same_y:
		return "Drag a straight wall row."
	var sorted: Array[Vector2i] = tiles.duplicate()
	sorted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a.y < b.y) if same_x else (a.x < b.x))
	for index in range(1, sorted.size()):
		if absi(sorted[index].x - sorted[index - 1].x) + absi(sorted[index].y - sorted[index - 1].y) != 1:
			return "Wall row must be continuous."
	var spec: Dictionary = building_specs.get(type_name, {})
	if spec.is_empty() or int(spec.get("size", 1)) != 1:
		return "This wall cannot be placed as a row."
	var limit: Variant = spec.get("maxCount", 999)
	if limit is Array:
		limit = limit[mini(village_level() - 1, limit.size() - 1)]
	var standing: int = 0
	for b: Dictionary in buildings:
		if str(b["type"]) == type_name and float(b["hp"]) > 0:
			standing += 1
	if standing + tiles.size() > int(limit):
		return "Building limit reached."
	var total_cost: Dictionary = _scaled_cost(building_cost(type_name), tiles.size())
	if not _affordable(total_cost):
		return "Not enough resources for %d wall segments." % tiles.size()
	for tile: Vector2i in tiles:
		var reason: String = build_reason(type_name, tile.x, tile.y)
		if not reason.is_empty():
			return reason
	return ""


func build_row(type_name: String, tiles: Array[Vector2i]) -> bool:
	notice = build_row_reason(type_name, tiles)
	if not notice.is_empty():
		return false
	_spend(_scaled_cost(building_cost(type_name), tiles.size()))
	for tile: Vector2i in tiles:
		buildings.append(_new_building(type_name, tile.x, tile.y, true))
	revision += 1
	_invalidate()
	notice = "Raising %d %s segments." % [tiles.size(), str(building_specs[type_name]["name"])]
	return true


func _wall_match(x: int, y: int, type_name: String, tier: int) -> int:
	for b: Dictionary in buildings:
		if int(b["x"]) == x and int(b["y"]) == y and str(b["type"]) == type_name and int(b["tier"]) == tier:
			return int(b["id"])
	return -1


func wall_row(id: int) -> Array[int]:
	var selected: Dictionary = get_building(id)
	if selected.is_empty() or str(selected["type"]) not in ["wall", "stonewall"] or int(selected["size"]) != 1:
		return []
	var type_name: String = str(selected["type"])
	var tier: int = int(selected["tier"])
	var x: int = int(selected["x"])
	var y: int = int(selected["y"])
	var horizontal: Array[int] = [id]
	var vertical: Array[int] = [id]
	for direction in [-1, 1]:
		var cursor: int = x + direction
		while in_world(Vector2i(cursor, y)):
			var found: int = _wall_match(cursor, y, type_name, tier)
			if found < 0:
				break
			if direction < 0: horizontal.push_front(found)
			else: horizontal.append(found)
			cursor += direction
	for direction in [-1, 1]:
		var cursor: int = y + direction
		while in_world(Vector2i(x, cursor)):
			var found: int = _wall_match(x, cursor, type_name, tier)
			if found < 0:
				break
			if direction < 0: vertical.push_front(found)
			else: vertical.append(found)
			cursor += direction
	return horizontal if horizontal.size() >= vertical.size() else vertical


func upgrade_wall_row_reason(id: int) -> String:
	var ids: Array[int] = wall_row(id)
	if ids.size() <= 1:
		return "No matching wall row is connected here."
	var total: Dictionary = {}
	for wall_id: int in ids:
		var b: Dictionary = get_building(wall_id)
		if float(b["remaining"]) > 0 or float(b["hp"]) <= 0:
			return "Finish or repair the whole row first."
		var spec: Dictionary = building_specs[b["type"]]
		if int(b["tier"]) >= spec["tiers"].size():
			return "This row is already at maximum tier."
		var next: int = int(b["tier"]) + 1
		var required: int = int(spec.get("tierGates", {}).get(str(next), 1))
		if village_level() < required:
			return "Requires village level %d." % required
		var cost: Dictionary = building_cost(str(b["type"]), next)
		for resource: Variant in cost:
			total[resource] = int(total.get(resource, 0)) + int(cost[resource])
	return "" if _affordable(total) else "Not enough resources to upgrade the whole row."


func upgrade_wall_row(id: int) -> bool:
	notice = upgrade_wall_row_reason(id)
	if not notice.is_empty():
		return false
	var ids: Array[int] = wall_row(id)
	var total: Dictionary = {}
	for wall_id: int in ids:
		var b: Dictionary = get_building(wall_id)
		var cost: Dictionary = building_cost(str(b["type"]), int(b["tier"]) + 1)
		for resource: Variant in cost:
			total[resource] = int(total.get(resource, 0)) + int(cost[resource])
	_spend(total)
	for wall_id: int in ids:
		var b: Dictionary = get_building(wall_id)
		b["tier"] = int(b["tier"]) + 1
		b["max_hp"] = float(building_specs[b["type"]]["tiers"][int(b["tier"]) - 1]["hp"])
		b["remaining"] = float(building_specs[b["type"]]["buildSeconds"])
		b["hp"] = float(b["max_hp"])
	revision += 1
	_invalidate()
	notice = "Wall row upgrade underway / %d segments." % ids.size()
	return true


func move_building(id: int, x: int, y: int) -> bool:
	var b: Dictionary = get_building(id)
	if b.is_empty() or b["remaining"] > 0:
		notice = "Wait until construction finishes."
		return false
	notice = build_reason(b["type"], x, y, id)
	if not notice.is_empty():
		return false
	b["x"] = x
	b["y"] = y
	revision += 1
	_invalidate()
	notice = "Building moved."
	return true


func building_at(x: int, y: int) -> Dictionary:
	for b in buildings:
		if Rect2i(int(b["x"]), int(b["y"]), int(b["size"]), int(b["size"])).has_point(Vector2i(x, y)):
			return b
	return {}


# Ceiling: straight rows only; diagonal drags snap to the dominant axis.
func build_line(type_name: String, x0: int, y0: int, x1: int, y1: int) -> int:
	var placed: int = 0
	var tiles: Array[Vector2i] = []
	if absi(x1 - x0) >= absi(y1 - y0):
		var step: int = signi(x1 - x0) if x0 != x1 else 0
		for i in range(absi(x1 - x0) + 1):
			tiles.append(Vector2i(x0 + step * i, y0))
	else:
		var step: int = signi(y1 - y0) if y0 != y1 else 0
		for i in range(absi(y1 - y0) + 1):
			tiles.append(Vector2i(x0, y0 + step * i))
	for tile in tiles:
		var existing: Dictionary = building_at(tile.x, tile.y)
		if not existing.is_empty() and str(existing.get("type", "")) == type_name and upgrade_reason(int(existing["id"])).is_empty():
			if upgrade(int(existing["id"])):
				placed += 1
		elif build_reason(type_name, tile.x, tile.y).is_empty():
			if build(type_name, tile.x, tile.y):
				placed += 1
	if placed > 0:
		notice = "Raising %s x%d." % [building_specs[type_name]["name"], placed]
	return placed


func upgrade_reason(id: int) -> String:
	var b: Dictionary = get_building(id)
	if b.is_empty():
		return "Unknown building."
	if b["remaining"] > 0 or b["hp"] <= 0:
		return "Finish construction or repair the ruin first."
	var spec: Dictionary = building_specs[b["type"]]
	if int(b["tier"]) >= spec["tiers"].size():
		return "Maximum gameplay tier."
	var next: int = int(b["tier"]) + 1
	var required: int = int(spec.get("tierGates", {}).get(str(next), 1))
	if village_level() < required:
		return "Requires village level %d." % required
	return "" if _affordable(building_cost(b["type"], next)) else "Not enough resources to upgrade."


func upgrade(id: int) -> bool:
	notice = upgrade_reason(id)
	if not notice.is_empty():
		return false
	var b: Dictionary = get_building(id)
	_spend(building_cost(b["type"], int(b["tier"]) + 1))
	b["tier"] = int(b["tier"]) + 1
	b["max_hp"] = float(building_specs[b["type"]]["tiers"][int(b["tier"]) - 1]["hp"])
	b["remaining"] = float(building_specs[b["type"]]["buildSeconds"])
	b["hp"] = float(b["max_hp"])
	revision += 1
	notice = "Upgrade underway."
	return true


func repair(id: int) -> bool:
	var b: Dictionary = get_building(id)
	if b.is_empty() or b["remaining"] > 0:
		return false
	# Tool Standardization: the same wall costs less timber to put back up.
	var per_unit: float = float(materials.config.get("repair", {}).get("hpPerUnit", 15.0)) / (1.0 - minf(0.6, chronicle.bonus("repair")))
	# Stone-built types take Stone as well once Stoneworking is known (data/materials.json).
	var restored: float = materials.affordable_hp(self, b, float(b["max_hp"]) - float(b["hp"]), per_unit)
	var cost: Dictionary = materials.repair_cost(self, b, restored, per_unit)
	if restored <= 0.0 or cost.is_empty() or not _affordable(cost):
		var missing: String = "Stone" if materials.stone_built(str(b["type"])) and materials.stone_known(self) else "Wood"
		notice = "No repair needed, or not enough %s." % missing
		return false
	_spend(cost)
	b["hp"] = minf(float(b["max_hp"]), float(b["hp"]) + restored)
	revision += 1
	_invalidate()
	var paid: Array[String] = []
	for resource: String in ["wood", "stone"]:
		if int(cost.get(resource, 0)) > 0:
			paid.append("%d %s" % [int(cost[resource]), resource.capitalize()])
	notice = "Repaired / %s." % ", ".join(PackedStringArray(paid))
	return true


func reserve_cap(b: Dictionary) -> float:
	var harvest: Dictionary = building_specs[b["type"]].get("harvest", {})
	return (float(harvest.get("capacity", 0)) + float(harvest.get("perTier", 0)) * (int(b["tier"]) - 1)) * estate_scale(b)


func storage_cap(resource: String) -> float:
	var value: float = float(world_specs.get("storageBase", {}).get(resource, 0))
	for b in buildings:
		if b["hp"] > 0 and b["remaining"] <= 0:
			var amount: float = float(building_specs[b["type"]].get("storage", {}).get(resource, 0))
			value += amount * float(building_specs[b["type"]]["tiers"][int(b["tier"]) - 1]["rateMultiplier"])
	return value


func _bank(resource: String, amount: float, harvest: bool = false) -> int:
	var accepted: int = maxi(0, mini(floori(amount), floori(storage_cap(resource) - float(resources.get(resource, 0)))))
	resources[resource] = float(resources.get(resource, 0)) + accepted
	if harvest:
		gathered[resource] = float(gathered.get(resource, 0)) + accepted
	return accepted


func collect(id: int) -> int:
	var b: Dictionary = get_building(id)
	if b.is_empty() or b["hp"] <= 0 or b["remaining"] > 0:
		return 0
	var resource: Variant = building_specs[b["type"]].get("production")
	if resource == null:
		return 0
	var accepted: int = _bank(resource, float(b["reserve"]), true)
	b["reserve"] -= accepted
	if accepted > 0:
		notice = "+%d %s." % [accepted, str(resource).capitalize()]
		if str(b["type"]) in SOIL_TYPES and accepted >= FESTIVAL_COLLECT and soil_of(b) >= 0.66 and not bool(b.get("fallow", false)) and elapsed - festival_at >= FESTIVAL_GAP_SECONDS:
			festival_at = elapsed
			needs.morale = minf(100.0, needs.morale + 5.0)
			notice = "Harvest festival / rich soil, full baskets, +5 morale."
		var point: Vector2 = center(b)
		events.append({"kind": "collect", "resource": resource, "amount": accepted, "x": point.x, "y": point.y})
	elif b["reserve"] >= 1:
		notice = "Central stores are full / goods remain at the workplace."
	return accepted


func collect_all() -> int:
	var total: int = 0
	for b in buildings:
		total += collect(int(b["id"]))
	return total


func beds() -> int:
	var total: int = 6
	for b in buildings:
		var housing: Array = building_specs[b["type"]].get("housing", [])
		if b["hp"] > 0 and b["remaining"] <= 0 and not housing.is_empty():
			total += int(housing[mini(int(b["tier"]) - 1, housing.size() - 1)])
	return total


# The profession a newcomer takes: the trade of a finished workplace with room in its crew (an
# empty one first), so new villagers go straight to work. Farmer when every job is filled.
# The trade a newcomer takes up: an open place at the workplace the village most needs filled.
# Empty crews come first; then work that answers a shortage (stone for stalled sites, food when the
# next meals are at risk, bread when the larder has none); farmer when every crew is full.
func open_job_role() -> String:
	var wants: Dictionary = job_wants()
	var best: String = ""
	var best_score: float = INF
	for b in buildings:
		if b["hp"] <= 0 or b["remaining"] > 0:
			continue
		var role: String = str(building_specs[b["type"]].get("workplace", ""))
		if role.is_empty() or not troop_specs.has(role):
			continue
		var crew: int = crew_of(b)
		var cap: int = crew_cap(b)
		if crew >= cap:
			continue
		var score: float = float(crew) / float(cap) * 20.0 - _job_urgency(b, wants)
		if score < best_score:
			best = role
			best_score = score
	return best if not best.is_empty() else "farmer"


# How many may work here: two, or one per ESTATE_TILES_PER_HAND tiles on a farm estate.
func crew_cap(b: Dictionary) -> int:
	var estate: Dictionary = estates.get(int(b["id"]), {})
	if estate.is_empty():
		return 2
	return clampi(ceili(float(estate["tiles"]) / ESTATE_TILES_PER_HAND), 2, ESTATE_MAX_HANDS)


# How much bigger than a lone farm this building's land is (1 for anything not an estate).
func estate_scale(b: Dictionary) -> float:
	var estate: Dictionary = estates.get(int(b["id"]), {})
	if estate.is_empty():
		return 1.0
	var own: float = float(int(b["size"]) * int(b["size"]))
	return maxf(1.0, float(aftermath.growing_tiles(self, int(b["id"]))) / own)


func crew_of(b: Dictionary) -> int:
	var crew: int = 0
	for u in units:
		if int(u["workplace"]) == int(b["id"]) and float(u["hp"]) > 0.0:
			crew += 1
	return crew


# How badly the village wants more of each resource right now, for open_job_role.
func job_wants() -> Dictionary:
	var wants: Dictionary = {}
	for b: Dictionary in buildings:
		if float(b["remaining"]) <= 0.0 or float(b["hp"]) <= 0.0:
			continue
		var need: Dictionary = materials.needed(b)
		for resource: String in need:
			if float(resources.get(resource, 0.0)) < float(need[resource]):
				wants[resource] = 5.0
	if float(resources.get("food", 0.0)) < needs.demand(self) * 2.0:
		wants["food"] = float(wants.get("food", 0.0)) + 3.0
	if float(resources.get("bread", 0.0)) < float(units.size()):
		wants["bread"] = float(wants.get("bread", 0.0)) + 2.0
	return wants


func _job_urgency(b: Dictionary, wants: Dictionary) -> float:
	var spec: Dictionary = building_specs[b["type"]]
	var best: float = float(wants.get(str(spec.get("production", "")), 0.0))
	for recipe: Dictionary in spec.get("refine", []):
		for resource: String in recipe.get("out", {}):
			best = maxf(best, float(wants.get(resource, 0.0)))
	return best


# One line for the people panel: workplace places filled, and villagers with no work.
func jobs_summary() -> String:
	var places: int = 0
	var filled: int = 0
	for b: Dictionary in buildings:
		if float(b["hp"]) <= 0.0 or float(b["remaining"]) > 0.0:
			continue
		var role: String = str(building_specs[b["type"]].get("workplace", ""))
		if role.is_empty() or not troop_specs.has(role) or str(troop_specs[role].get("role", "")) == "combat":
			continue
		places += crew_cap(b)
		filled += mini(crew_cap(b), crew_of(b))
	var idle: int = 0
	for u: Dictionary in units:
		var kind: String = str(troop_specs[u["type"]].get("role", ""))
		if float(u["hp"]) > 0.0 and kind not in ["combat", "builder"] and int(u["workplace"]) < 0:
			idle += 1
	return "Jobs %d/%d filled · %d idle" % [filled, places, idle]


func recruit_reason(role: String) -> String:
	if not troop_specs.has(role):
		return "Unknown role."
	var gate: String = unlock_reason(role)
	if not gate.is_empty():
		return gate
	if units.size() >= beds():
		return "No free beds / build or upgrade a Cottage."
	if troop_specs[role]["role"] == "combat":
		var found: bool = false
		for b in buildings:
			if b["type"] == "barracks" and b["hp"] > 0 and b["remaining"] <= 0:
				found = true
		if not found:
			return "Finish a Barracks first."
	if not _affordable(troop_specs[role]["recruitCost"]):
		return "Not enough resources to hire."
	# Veterans also need forged arms or cured leather (data/gear.json).
	return gear.gear_reason(self, role)


func recruit(role: String) -> bool:
	notice = recruit_reason(role)
	if not notice.is_empty():
		return false
	_spend(gear.hire_cost(self, role))
	_add_unit(role)
	_auto_assign()
	var label: String = str(troop_specs[role]["name"])
	notice = "%s %s joins the village." % ["An" if label.left(1).to_upper() in ["A", "E", "I", "O", "U"] else "A", label]
	return true


func assign(unit_id: int, building_id: int) -> bool:
	var u: Dictionary = get_unit(unit_id)
	if u.is_empty():
		return false
	if building_id < 0:
		u["workplace"] = -1
		u["post"] = -1
		u["slot"] = 0
		u["sx"] = NO_POINT.x
		u["sy"] = NO_POINT.y
		paths.erase(unit_id)
		stand_cache.clear()
		notice = "Worker released."
		return true
	var b: Dictionary = get_building(building_id)
	if b.is_empty() or b["hp"] <= 0 or b["remaining"] > 0:
		notice = "That workplace is not ready."
		return false
	var workplace: String = str(building_specs[b["type"]].get("workplace", ""))
	var is_post: bool = GUARD_POSTS.has(str(b["type"]))
	var is_defender: bool = str(troop_specs[u["type"]]["role"]) == "combat"
	if workplace != str(u["type"]) and not (is_post and is_defender):
		notice = "This profession does not match that workplace."
		return false
	var count: int = 0
	for other in units:
		if int(other["id"]) != unit_id and int(other["workplace"]) == building_id:
			count += 1
	if count >= crew_cap(b):
		notice = "This workplace crew is full."
		return false
	u["workplace"] = building_id
	u["post"] = -1
	u["slot"] = 0
	u["sx"] = NO_POINT.x
	u["sy"] = NO_POINT.y
	u["hold"] = false
	u["order"] = []
	paths.erase(unit_id)
	stand_cache.clear()
	notice = "Worker assigned."
	return true


func _auto_assign() -> void:
	var previous_notice: String = notice
	for u in units:
		if int(u["workplace"]) >= 0 or not u["order"].is_empty() or u["hold"]:
			continue
		for b in buildings:
			if str(building_specs[b["type"]].get("workplace", "")) == str(u["type"]) and assign(int(u["id"]), int(b["id"])):
				break
	notice = previous_notice


func order_unit(id: int, x: float, y: float, hold_position: bool = false) -> bool:
	var u: Dictionary = get_unit(id)
	if u.is_empty() or not is_finite(x) or not is_finite(y) or not in_world(Vector2i(floori(x), floori(y))):
		return false
	var goal := Vector2i(floori(x), floori(y))
	if not hold_position and _blocked(goal, false):
		notice = "Choose open ground."
		return false
	u["order"] = [x, y]
	u["hold"] = hold_position
	paths.erase(id)
	return true


func train(id: int) -> bool:
	var u: Dictionary = get_unit(id)
	if u.is_empty() or int(u["level"]) >= int(troop_specs[u["type"]]["maxLevel"]):
		return false
	var cost: Dictionary = troop_specs[u["type"]]["levelCost"].duplicate()
	# Education: the school makes further training cheaper.
	var discount: float = minf(0.6, chronicle.bonus("school-lessons"))
	for resource in cost:
		cost[resource] = ceilf(float(cost[resource]) * float(u["level"]) * (1.0 - discount))
	if not _spend(cost):
		notice = "Not enough resources to train."
		return false
	u["level"] += 1
	u["max_hp"] = _stat(u, "hp")
	u["hp"] = u["max_hp"]
	notice = "Training complete / level %d." % u["level"]
	return true


func _stat(u: Dictionary, stat: String) -> float:
	var spec: Dictionary = troop_specs[u["type"]]
	var honor: float = 1.0 + minf(5.0, float(u.get("prestige", 0))) * 0.1 if stat in ["hp", "damage"] else 1.0
	# Emberforge: staffed forges sharpen every fighter's blade.
	var forged: float = 1.0 + perks.total("damage") if stat == "damage" and str(spec.get("role", "")) == "combat" else 1.0
	return float(spec["base"].get(stat, 0)) * (1 + float(spec["growth"].get(stat, 0)) * (int(u["level"]) - 1)) * honor * forged * WarRules.rally_factor(self, u, stat)


# How much a gatherer brings back per trip. Hide Tannery: staffed tanneries add sturdier sacks.
func carry_of(u: Dictionary) -> int:
	return int(troop_specs[u["type"]]["carry"]) + int(perks.total("carry"))


func deliver(resource: String, amount: int) -> bool:
	if resource not in world_specs["storageBase"] or amount <= 0 or raid_active or raid_warning or not frontier.active.is_empty():
		return false
	var scouted: bool = false
	for region: String in chronicle.region_order():
		if chronicle.region_index(region) >= 1: scouted = true
	if not scouted or not _spend({resource: amount}):
		notice = "Scout the frontier and stock the delivery first."
		return false
	raid_stats["delivered"][resource] = float(raid_stats["delivered"].get(resource, 0.0)) + amount
	notice = "Delivered %d %s to the frontier." % [amount, resource.capitalize()]
	return true


func prestige(id: int) -> bool:
	var unit: Dictionary = get_unit(id)
	if unit.is_empty() or raid_active or raid_warning or not frontier.active.is_empty() or unit["hp"] <= 0.0 or int(unit["level"]) < int(troop_specs[unit["type"]]["maxLevel"]) or int(unit.get("prestige", 0)) >= 5:
		notice = "Prestige needs a living level-25 veteran in peaceful hours."
		return false
	if _buildings_of(["bell-tower"]) == 0:
		notice = "Finish a Bell Tower to remember this veteran."
		return false
	unit["prestige"] = int(unit.get("prestige", 0)) + 1
	unit["level"] = 1
	unit["max_hp"] = _stat(unit, "hp")
	unit["hp"] = unit["max_hp"]
	raid_stats["prestige"] += 1
	notice = "A veteran returns to training with honors kept."
	return true


func accept_contract(id: String) -> bool:
	notice = chronicle.board_accept(id)
	if not notice.is_empty(): return false
	for template: Dictionary in chronicle.board_templates():
		if template["id"] != id: continue
		var objective: Dictionary = _normalise_objectives([template["objective"]])[0]
		chronicle.board_contract(id)["baseline"] = 0.0 if objective["kind"] in ["maintain_resource", "scout_region", "secure_region"] else _objective_value(objective)
	notice = "Contract accepted. New work counts from now."
	return true


func develop_region(region: String) -> bool:
	if not frontier.active.is_empty() or raid_active or raid_warning: return false
	if chronicle.region_state(region) != "secured" or not chronicle.effect("aura:region-development"):
		notice = "Secure the region and research Regional Outposts first."
		return false
	if not _spend({"wood": 120, "stone": 40}):
		notice = "Development requires 120 Wood and 40 Stone."
		return false
	chronicle.set_region(region, "developed")
	return true


func _inside(tile: Vector2i) -> bool:
	return in_world(tile)


# True when the tile belongs to the base village or to a claimed expansion plot.
func in_world(tile: Vector2i) -> bool:
	return _tile_in_world(tile, expansions)


func world_bounds() -> Rect2i:
	var bounds: Rect2i = BASE_RECT
	for id: String in expansions:
		var rect: Rect2i = EXPANSION_PLOTS[id]["rect"]
		bounds = bounds.merge(rect)
	return bounds


# The reaches are never locked away: the manor can buy one outright, or fight for its region on the
# Frontier (secure it) and then pay only the cost of settling it.
func expansion_won(id: String) -> bool:
	if not EXPANSION_PLOTS.has(id):
		return false
	return chronicle.region_state(str(EXPANSION_PLOTS[id]["region"])) in ["secured", "developed"]


func expansion_cost(id: String) -> Dictionary:
	var claimed: int = expansions.size()
	if expansion_won(id):
		return {"wood": 250 + 150 * claimed, "stone": 100 + 60 * claimed}
	return {"wood": 300 + 150 * claimed, "stone": 100 + 60 * claimed, "gold": 120 + 80 * claimed}


func expansion_reason(id: String) -> String:
	if not EXPANSION_PLOTS.has(id):
		return "Unknown reach."
	if id in expansions:
		return "Already claimed."
	if raid_active or raid_warning:
		return "No claiming during a raid."
	var cost: Dictionary = expansion_cost(id)
	if not _affordable(cost):
		var parts: PackedStringArray = []
		for resource: String in cost:
			parts.append("%d %s" % [int(cost[resource]), resource.capitalize()])
		if expansion_won(id):
			return "Needs %s." % ", ".join(parts)
		var region: String = str(EXPANSION_PLOTS[id]["region"])
		return "Buy for %s, or win %s to pay less." % [", ".join(parts), str(chronicle.region_data(region).get("name", region))]
	return ""


func expand(id: String) -> bool:
	notice = expansion_reason(id)
	if not notice.is_empty():
		return false
	var bought: bool = not expansion_won(id)
	_spend(expansion_cost(id))
	expansions.append(id)
	notice = ("%s bought. The ground grows." if bought else "%s claimed. The ground grows.") % str(EXPANSION_PLOTS[id]["label"])
	_invalidate()
	return true


func _tile_in_world(tile: Vector2i, ids: Array) -> bool:
	if BASE_RECT.has_point(tile):
		return true
	for id: Variant in ids:
		if EXPANSION_PLOTS.has(id):
			var rect: Rect2i = EXPANSION_PLOTS[id]["rect"]
			if rect.has_point(tile):
				return true
	return false


func _footprint_in_world(x: int, y: int, size: int, ids: Array) -> bool:
	for dx in size:
		for dy in size:
			if not _tile_in_world(Vector2i(x + dx, y + dy), ids):
				return false
	return true


func _real(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


func _real_integer(value: Variant) -> bool:
	return _real(value) and float(value) == floorf(float(value))


func _valid_expansions(value: Variant) -> bool:
	if not value is Array:
		return false
	var seen: Dictionary = {}
	for id: Variant in value:
		if not id is String or not EXPANSION_PLOTS.has(id) or seen.has(id):
			return false
		seen[id] = true
	return true


# living.valid checks cells through the live sim, so a save's cells are checked
# against that save's own claimed plots, not whatever this village has claimed.
func _living_valid(data: Variant, claimed: Array) -> bool:
	var running: Array[String] = expansions.duplicate()
	expansions.assign(claimed)
	var ok: bool = living.valid(data)
	expansions.assign(running)
	return ok


func _blocked(tile: Vector2i, enemy: bool) -> bool:
	for b in buildings:
		if b["hp"] <= 0 or b["type"] == "trap" or (b["type"] == "gate" and not enemy and b.get("gate_open", true)):
			continue
		if Rect2i(int(b["x"]), int(b["y"]), int(b["size"]), int(b["size"])).has_point(tile):
			return true
	return false


# Walk grids for the pathfinders. _blocked() scans every building per tile, which made one
# route() on a developed village cost hundreds of milliseconds (a raid tick once hit ~950 ms).
# The grids hold 1 for "cannot step here" (blocked or outside the claimed world) and are
# rebuilt only when the building signature changes, so a search is O(tiles).
var _walk_signature: int = -1
var _walk_rect: Rect2i = Rect2i()
var _walk_friendly: PackedByteArray = PackedByteArray()
var _walk_enemy: PackedByteArray = PackedByteArray()


func _building_signature() -> int:
	var signature: int = buildings.size() * 7919 + expansions.size() * 104729
	for b in buildings:
		var state: int = 1
		if b["hp"] > 0:
			state += 1
			if b["type"] == "gate" and b.get("gate_open", true):
				state += 2
		# Order-sensitive mix (not a plain sum) so different layouts cannot cancel out.
		signature = (signature * 1000003) ^ ((int(b["id"]) << 20) + (int(b["x"]) << 14) + (int(b["y"]) << 8) + (int(b["size"]) << 4) + state)
	return signature


func _refresh_walk_grids() -> void:
	var rect: Rect2i = world_bounds()
	var signature: int = _building_signature()
	if signature == _walk_signature and rect == _walk_rect:
		return
	_walk_signature = signature
	_walk_rect = rect
	var width: int = rect.size.x
	var count: int = width * rect.size.y
	_walk_friendly.resize(count)
	_walk_enemy.resize(count)
	_walk_friendly.fill(1)
	_walk_enemy.fill(1)
	for y in range(rect.position.y, rect.position.y + rect.size.y):
		for x in range(rect.position.x, rect.position.x + rect.size.x):
			if in_world(Vector2i(x, y)):
				var index: int = (y - rect.position.y) * width + (x - rect.position.x)
				_walk_friendly[index] = 0
				_walk_enemy[index] = 0
	for b in buildings:
		if b["hp"] <= 0 or b["type"] == "trap":
			continue
		var friendly_open: bool = b["type"] == "gate" and b.get("gate_open", true)
		var footprint: Rect2i = Rect2i(int(b["x"]), int(b["y"]), int(b["size"]), int(b["size"])).intersection(rect)
		for y in range(footprint.position.y, footprint.position.y + footprint.size.y):
			for x in range(footprint.position.x, footprint.position.x + footprint.size.x):
				var index: int = (y - rect.position.y) * width + (x - rect.position.x)
				_walk_enemy[index] = 1
				if not friendly_open:
					_walk_friendly[index] = 1
	_label_friendly_areas()


# Connected open ground for defenders, one label per walled-off area, rebuilt with the walk
# grids. A fighter only chases a raider in its own area; one it cannot reach is met at the
# nearest ground it can.
var _friendly_area: PackedInt32Array = PackedInt32Array()
var _area_stamp := Vector2i(-1, -1)


func _label_friendly_areas() -> void:
	var width: int = _walk_rect.size.x
	var height: int = _walk_rect.size.y
	_friendly_area.resize(_walk_friendly.size())
	_friendly_area.fill(-1)
	var label: int = 0
	for seed in _walk_friendly.size():
		if _walk_friendly[seed] != 0 or _friendly_area[seed] >= 0:
			continue
		_friendly_area[seed] = label
		var queue: PackedInt32Array = PackedInt32Array([seed])
		var head: int = 0
		while head < queue.size():
			var current: int = queue[head]
			head += 1
			var cx: int = current % width
			var cy: int = current / width
			for direction in DIRECTIONS:
				var nx: int = cx + direction.x
				var ny: int = cy + direction.y
				if nx < 0 or ny < 0 or nx >= width or ny >= height:
					continue
				var next: int = ny * width + nx
				if _walk_friendly[next] == 0 and _friendly_area[next] < 0:
					_friendly_area[next] = label
					queue.append(next)
		label += 1


# The defenders' area a point belongs to, or -1 off the land. A fighter caught inside a
# footprint takes the area of the open ground beside it, the way its route would leave.
func friendly_area(point: Vector2) -> int:
	# Checked once a tick (or after a building change), not per call: fighters ask per raider.
	if _area_stamp != Vector2i(tick_count, path_revision) or _friendly_area.size() != _walk_friendly.size():
		_area_stamp = Vector2i(tick_count, path_revision)
		_refresh_walk_grids()
	var tile := Vector2i(floori(point.x), floori(point.y))
	if not _walk_rect.has_point(tile):
		return -1
	var width: int = _walk_rect.size.x
	var index: int = (tile.y - _walk_rect.position.y) * width + (tile.x - _walk_rect.position.x)
	if _friendly_area[index] >= 0 or not in_world(tile):
		return _friendly_area[index]
	for direction in DIRECTIONS:
		var next: Vector2i = tile + direction
		if _walk_rect.has_point(next):
			var area: int = _friendly_area[(next.y - _walk_rect.position.y) * width + (next.x - _walk_rect.position.x)]
			if area >= 0:
				return area
	return -1


# The open ground in the fighter's own area nearest to a raider it cannot reach: the wall or
# gap it should stand at so archers get their shot and the melee meet a breach.
func _approach_point(u: Dictionary, target: Vector2) -> Vector2:
	var area: int = friendly_area(position_of(u))
	if area < 0:
		return NO_POINT
	var width: int = _walk_rect.size.x
	var best := NO_POINT
	var best_distance: float = INF
	for index in _friendly_area.size():
		if _friendly_area[index] != area:
			continue
		var point := Vector2(_walk_rect.position.x + index % width, _walk_rect.position.y + index / width) + Vector2.ONE * 0.5
		var distance: float = point.distance_squared_to(target)
		if distance < best_distance:
			best_distance = distance
			best = point
	return best


func route(start: Vector2i, goal: Vector2i, enemy: bool = false) -> Array[Vector2i]:
	if not enemy and living.navigation_revision > 0:
		return _weighted_route(start, goal)
	var result: Array[Vector2i] = []
	if not _inside(start) or not _inside(goal):
		return result
	if start == goal:
		return [start]
	_refresh_walk_grids()
	var grid: PackedByteArray = _walk_enemy if enemy else _walk_friendly
	var origin: Vector2i = _walk_rect.position
	var width: int = _walk_rect.size.x
	var height: int = _walk_rect.size.y
	var goal_index: int = (goal.y - origin.y) * width + (goal.x - origin.x)
	if grid[goal_index] != 0:
		return result
	var start_index: int = (start.y - origin.y) * width + (start.x - origin.x)
	var previous: PackedInt32Array = PackedInt32Array()
	previous.resize(grid.size())
	previous.fill(-1)
	previous[start_index] = start_index
	var queue: PackedInt32Array = PackedInt32Array([start_index])
	var head: int = 0
	while head < queue.size():
		var current: int = queue[head]
		head += 1
		var cx: int = current % width
		var cy: int = current / width
		for direction in DIRECTIONS:
			var nx: int = cx + direction.x
			var ny: int = cy + direction.y
			if nx < 0 or ny < 0 or nx >= width or ny >= height:
				continue
			var next: int = ny * width + nx
			if previous[next] != -1 or grid[next] != 0:
				continue
			previous[next] = current
			queue.append(next)
			if next == goal_index:
				var step: int = goal_index
				while step != start_index:
					result.append(Vector2i(origin.x + step % width, origin.y + step / width))
					step = previous[step]
				result.append(start)
				result.reverse()
				return result
	return result


# Shared pathfinder memo: route() is deterministic for a given
# (start, goal, revision, trail revision, side), so units converging on the
# same objective reuse one search instead of each solving it per tick.
# The returned array is shared and MUST NOT be mutated by callers.
func _cached_route(start: Vector2i, goal: Vector2i, enemy: bool = false) -> Array:
	var weights: int = 0 if enemy else living.navigation_revision
	var key: String = "%d,%d|%d,%d|%d|%d|%d" % [start.x, start.y, goal.x, goal.y, path_revision, weights, int(enemy)]
	if route_cache.has(key):
		return route_cache[key]
	if route_cache.size() > 128:
		route_cache.clear()
	var found: Array[Vector2i] = route(start, goal, enemy)
	route_cache[key] = found
	return found


func _weighted_route(start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not _inside(start) or not _inside(goal): return result
	if start == goal: return [start]
	_refresh_walk_grids()
	var origin: Vector2i = _walk_rect.position
	var width: int = _walk_rect.size.x
	var height: int = _walk_rect.size.y
	var goal_index: int = (goal.y - origin.y) * width + (goal.x - origin.x)
	if _walk_friendly[goal_index] != 0: return result
	var start_index: int = (start.y - origin.y) * width + (start.x - origin.x)
	var count: int = _walk_friendly.size()
	var distances: PackedFloat64Array = PackedFloat64Array()
	distances.resize(count)
	distances.fill(INF)
	distances[start_index] = 0.0
	var previous: PackedInt32Array = PackedInt32Array()
	previous.resize(count)
	previous.fill(-1)
	var queued: PackedByteArray = PackedByteArray()
	queued.resize(count)
	queued[start_index] = 1
	# Same selection rule as before (lowest distance, earliest queued wins ties) so paths are unchanged.
	var frontier: PackedInt32Array = PackedInt32Array([start_index])
	while not frontier.is_empty():
		var best: int = 0
		var best_distance: float = distances[frontier[0]]
		for index in range(1, frontier.size()):
			var candidate: float = distances[frontier[index]]
			if candidate < best_distance:
				best = index
				best_distance = candidate
		var tile_index: int = frontier[best]
		frontier.remove_at(best)
		queued[tile_index] = 0
		if tile_index == goal_index:
			var step: int = goal_index
			while step != start_index:
				result.append(Vector2i(origin.x + step % width, origin.y + step / width))
				step = previous[step]
			result.append(start)
			result.reverse()
			return result
		var cx: int = tile_index % width
		var cy: int = tile_index / width
		for direction in DIRECTIONS:
			var nx: int = cx + direction.x
			var ny: int = cy + direction.y
			if nx < 0 or ny < 0 or nx >= width or ny >= height: continue
			var next: int = ny * width + nx
			if _walk_friendly[next] != 0: continue
			var cost: float = distances[tile_index] + living.route_cost(Vector2i(origin.x + nx, origin.y + ny))
			if cost < distances[next]:
				distances[next] = cost
				previous[next] = tile_index
				if queued[next] == 0:
					queued[next] = 1
					frontier.append(next)
	return result


func stand_candidates(b: Dictionary) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for offset in workplace_specs.get(str(b["type"]), {}).get("stands", []):
		if offset is Array and offset.size() == 2:
			result.append(center(b) + Vector2(float(offset[0]), float(offset[1])))
	return result


func job_target(b: Dictionary) -> Vector2:
	var target: Variant = workplace_specs.get(str(b["type"]), {}).get("target", [])
	if target is Array and target.size() == 2:
		return center(b) + Vector2(float(target[0]), float(target[1]))
	return center(b)


func stand_tile(b: Dictionary, slot: int) -> Vector2:
	var candidates := stand_candidates(b)
	return candidates[posmod(slot, candidates.size())] if not candidates.is_empty() else NO_POINT


func _declared_stands(b: Dictionary, except_slot: int) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var candidates := stand_candidates(b)
	for index in candidates.size():
		if index != posmod(except_slot, candidates.size()):
			result.append(candidates[index])
	return result


func _stand_slot(u: Dictionary, workplace_id: int) -> int:
	# The reservation lives on the unit, so it survives save and load with no world-wide table.
	if int(u.get("post", -1)) == workplace_id:
		return int(u.get("slot", 0))
	var taken: Dictionary = {}
	for other: Dictionary in units:
		if int(other["id"]) != int(u["id"]) and int(other.get("post", -1)) == workplace_id:
			taken[int(other.get("slot", 0))] = true
	var slot: int = 0
	while taken.has(slot):
		slot += 1
	if int(u["workplace"]) == workplace_id:
		u["post"] = workplace_id
		u["slot"] = slot
	return slot


func _walkable(start: Vector2i, point: Vector2) -> bool:
	var goal := Vector2i(floori(point.x), floori(point.y))
	if not _inside(goal) or _blocked(goal, false):
		return false
	return not _cached_route(start, goal, false).is_empty()


func edge_candidates(b: Dictionary, enemy: bool = false) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if b.is_empty():
		return result
	for x in range(int(b["x"]) - 1, int(b["x"]) + int(b["size"]) + 1):
		for y in range(int(b["y"]) - 1, int(b["y"]) + int(b["size"]) + 1):
			var tile := Vector2i(x, y)
			if _inside(tile) and not _blocked(tile, enemy):
				result.append(Vector2(tile) + Vector2.ONE * 0.5)
	return result


func _declared(b: Dictionary, slot: int, excluded: Array[Vector2]) -> Vector2:
	var candidates := stand_candidates(b)
	for offset in candidates.size():
		var point: Vector2 = candidates[(slot + offset) % candidates.size()]
		if not excluded.has(point):
			return point
	return NO_POINT


func _held_stand(u: Dictionary) -> Vector2:
	return Vector2(float(u.get("sx", NO_POINT.x)), float(u.get("sy", NO_POINT.y)))


func _remember_stand(u: Dictionary, point: Vector2) -> void:
	u["sx"] = point.x
	u["sy"] = point.y


func _resolve_stand(u: Dictionary, b: Dictionary, excluded: Array[Vector2]) -> Vector2:
	# The reserved stand first, then any other reachable safe edge, then wait.
	var start := tile_of(u)
	var point: Vector2 = _declared(b, _stand_slot(u, int(b["id"])), excluded)
	if has_point(point) and _walkable(start, point):
		_remember_stand(u, point)
		return point
	var best := NO_POINT
	var best_distance: float = INF
	for edge in edge_candidates(b):
		if excluded.has(edge) or not _walkable(start, edge):
			continue
		var distance: float = position_of(u).distance_squared_to(edge)
		if distance < best_distance:
			best_distance = distance
			best = edge
	_remember_stand(u, best)
	return best


func work_position(u: Dictionary, b: Dictionary) -> Vector2:
	# Reserved crew stand first, then any other reachable safe edge, then wait.
	if b.is_empty():
		return NO_POINT
	var start := tile_of(u)
	var field: Vector2 = _field_stand(u, b, start)
	if has_point(field):
		return field
	var crew: String = ""
	for other: Dictionary in units:
		if int(other["workplace"]) == int(b["id"]):
			var tile := tile_of(other)
			crew += "%d@%d,%d;" % [int(other["id"]), tile.x, tile.y]
	var key: String = "%d|%d|%d,%d|%d|%s" % [int(b["id"]), int(u["id"]), start.x, start.y, revision, crew]
	if stand_cache.has(key):
		return stand_cache[key]
	if stand_candidates(b).is_empty():
		stand_cache[key] = _edge_goal(u, b)
		return stand_cache[key]
	var _slot: int = _stand_slot(u, int(b["id"]))
	var taken: Array[Vector2] = []
	for other: Dictionary in units:
		if int(other["id"]) == int(u["id"]) or int(other["workplace"]) != int(b["id"]):
			continue
		var other_slot: int = _stand_slot(other, int(b["id"]))
		var other_held: Vector2 = _held_stand(other)
		if not has_point(other_held) or not _walkable(tile_of(other), other_held):
			other_held = stand_tile(b, other_slot)
			if not _walkable(tile_of(other), other_held):
				other_held = NO_POINT
		if has_point(other_held):
			taken.append(other_held)
	var held: Vector2 = _held_stand(u)
	if has_point(held) and not taken.has(held) and _walkable(start, held):
		stand_cache[key] = held
		return held
	var resolved: Vector2 = _resolve_stand(u, b, taken)
	stand_cache[key] = resolved
	return resolved


# On a farm estate the crew work the rows: each hand takes a field tile, and moves on to another
# every FIELD_SHIFT seconds of play. (-1, -1) when b is not an estate or no field is reachable.
const FIELD_SHIFT: float = 20.0

func _field_stand(u: Dictionary, b: Dictionary, start: Vector2i) -> Vector2:
	var estate: Dictionary = estates.get(int(b["id"]), {})
	var fields: Array = estate.get("fields", [])
	if fields.is_empty():
		return NO_POINT
	var shift: int = floori(elapsed / FIELD_SHIFT)
	var key: String = "field|%d|%d|%d|%d,%d|%d" % [int(b["id"]), int(u["id"]), shift, start.x, start.y, revision]
	if stand_cache.has(key):
		return stand_cache[key]
	if stand_cache.size() > 4000:
		stand_cache.clear()
	var pick: int = posmod(int(u["id"]) * 7 + shift * 3, fields.size())
	var out := NO_POINT
	for i in mini(fields.size(), 4):
		var tile: Vector2i = fields[(pick + i * 5) % fields.size()]
		var point := Vector2(tile) + Vector2(0.5, 0.5)
		if _walkable(start, point):
			out = point
			break
	stand_cache[key] = out
	return out


func facing_target(u: Dictionary) -> Vector2:
	var x: float = float(u.get("fx", NO_POINT.x))
	var y: float = float(u.get("fy", NO_POINT.y))
	if is_finite(x) and is_finite(y) and has_point(Vector2(x, y)):
		return Vector2(x, y)
	return position_of(u)


func _face_job(u: Dictionary, b: Dictionary) -> void:
	var point: Vector2 = job_target(b)
	u["fx"] = point.x
	u["fy"] = point.y


func _clear_facing(u: Dictionary) -> void:
	u["fx"] = NO_POINT.x
	u["fy"] = NO_POINT.y


func _edge_goal(u: Dictionary, b: Dictionary, enemy: bool = false) -> Vector2:
	var candidates: Array[Vector2] = edge_candidates(b, enemy)
	var start := Vector2i(floori(float(u["x"])), floori(float(u["y"])))
	var best := NO_POINT
	var best_distance: float = INF
	for point: Vector2 in candidates:
		var distance: float = position_of(u).distance_squared_to(point)
		if distance < best_distance:
			best_distance = distance
			best = point
	if has_point(best) and not _cached_route(start, Vector2i(floori(best.x), floori(best.y)), enemy).is_empty():
		return best
	# A nearby edge can be sealed while the far entrance is still reachable.
	for point: Vector2 in candidates:
		if not _cached_route(start, Vector2i(floori(point.x), floori(point.y)), enemy).is_empty():
			return point
	return NO_POINT


# Memoized edge goals: same result as _edge_goal, recomputed only when the
# unit changed tiles, the target building changed, or the world revision
# moved (walls/demolitions). Cached values ride on the unit dict, so they
# vanish with the unit and never touch saves (validation ignores extra keys).
func _cached_edge_goal(u: Dictionary, b: Dictionary, enemy: bool = false) -> Vector2:
	var tile := Vector2i(floori(float(u["x"])), floori(float(u["y"])))
	var bid: int = int(b.get("id", -1))
	# Type guards: older saves may carry these keys as JSON strings.
	var cached_tile: Variant = u.get("edge_tile")
	var cached_goal: Variant = u.get("edge_goal")
	if u.get("edge_rev") == path_revision and cached_tile is Vector2i and cached_tile == tile and int(u.get("edge_bid", -999)) == bid and cached_goal is Vector2:
		return cached_goal
	var goal: Vector2 = _edge_goal(u, b, enemy)
	u["edge_goal"] = goal
	u["edge_tile"] = tile
	u["edge_rev"] = path_revision
	u["edge_bid"] = bid
	return goal


# Reachability without a wasted pathfind: _walk's own paths cache already
# proves a goal reachable for this revision, so only probe route() on miss.
func _path_reachable(u: Dictionary, target: Vector2, enemy: bool) -> bool:
	var goal := Vector2i(floori(target.x), floori(target.y))
	var cached: Dictionary = paths.get(int(u["id"]), {})
	if not cached.is_empty() and cached.get("goal") == goal and cached.get("revision") == path_revision:
		return true
	var start := Vector2i(floori(float(u["x"])), floori(float(u["y"])))
	if start == goal:
		return true
	return not _cached_route(start, goal, enemy).is_empty()


# Straight segment stays on walkable tiles (sampled every 0.25 tile)?
func _segment_clear(from: Vector2, to: Vector2, enemy: bool) -> bool:
	var dist: float = from.distance_to(to)
	var samples: int = maxi(1, int(ceil(dist / 0.25)))
	for i in range(1, samples + 1):
		var at: Vector2 = from.lerp(to, float(i) / float(samples))
		var tile := Vector2i(floori(at.x), floori(at.y))
		if not in_world(tile) or _blocked(tile, enemy):
			return false
	return true


func _walk(u: Dictionary, target: Vector2, dt: float, enemy: bool = false) -> bool:
	if not in_world(Vector2i(floori(target.x), floori(target.y))):
		return false
	var id: int = int(u["id"])
	var start := Vector2i(floori(float(u["x"])), floori(float(u["y"])))
	var goal := Vector2i(floori(target.x), floori(target.y))
	var cached: Dictionary = paths.get(id, {})
	if cached.is_empty() or cached.get("goal") != goal or cached.get("revision") != path_revision:
		var fresh: Array = Array(_cached_route(start, goal, enemy)).duplicate()
		if fresh.is_empty():
			return false
		fresh.pop_front()
		cached = {"goal": goal, "revision": path_revision, "steps": fresh}
		paths[id] = cached
	var steps: Array = cached["steps"]
	var before: Vector2 = position_of(u)
	# String-pulling: aim at the farthest path step with a clear straight
	# segment (or the target itself), killing the tile-centre staircase.
	# Corner rounding: when the aim point is a corner step, aim 0.35 tiles
	# short of it so turns arc instead of snapping.
	var waypoint: Vector2 = target
	var aim_index: int = -1
	if _segment_clear(before, target, enemy):
		waypoint = target
	else:
		for i in range(steps.size() - 1, -1, -1):
			var cand: Vector2 = Vector2(steps[i]) + Vector2.ONE * 0.5
			if _segment_clear(before, cand, enemy):
				waypoint = cand
				aim_index = i
				break
		if aim_index < 0 and not steps.is_empty():
			waypoint = Vector2(steps[0]) + Vector2.ONE * 0.5
			aim_index = 0
		elif aim_index >= 0 and aim_index < steps.size() - 1:
			var to_corner: Vector2 = waypoint - before
			if to_corner.length() > 0.35:
				waypoint = before + to_corner.normalized() * (to_corner.length() - 0.35)
	var base_speed: float = 1.2 * float(_role_stats(str(u.get("role", ""))).get("speed", 1.0)) * (1.6 if u.has("routed") else 1.0) if enemy else _stat(u, "speed") * living.speed_at(before)
	# Acceleration ramp 0.25 s; ease-out over the last 0.6 tiles to 40%.
	var state: Dictionary = motion_state.get(id, {"factor": 0.0})
	var factor: float = minf(1.0, float(state.get("factor", 0.0)) + dt / 0.25)
	state["factor"] = factor
	motion_state[id] = state
	var remaining: float = before.distance_to(target)
	var ease: float = 1.0
	if remaining < 0.6:
		ease = lerpf(0.4, 1.0, remaining / 0.6)
	var speed: float = base_speed * factor * ease * dt
	var point: Vector2 = before.move_toward(waypoint, speed)
	if not enemy:
		living.walked(before, point, elapsed)
	u["x"] = point.x
	u["y"] = point.y
	var arrived: bool = point.distance_to(target) < 0.05
	if arrived:
		state["factor"] = 0.0
	if not arrived or not point.is_equal_approx(before):
		u["phase"] = "walk"
	# Drop path steps we have passed or can now skip.
	while not steps.is_empty() and point.distance_to(Vector2(steps[0]) + Vector2.ONE * 0.5) < 0.35:
		steps.pop_front()
	return arrived


# Separation: overlapping bodies push apart (0.42 tiles, 1.2 tiles/s cap).
# Spatial hash, skipped entirely past 60 actors, never into a blocked tile,
# derived from positions only (nothing saved).
func _separation_tick(dt: float) -> void:
	var bodies: Array = []
	for u: Dictionary in units:
		if float(u["hp"]) > 0.0:
			bodies.append([u, false])
	for e: Dictionary in enemies:
		if float(e["hp"]) > 0.0:
			bodies.append([e, true])
	if bodies.size() < 2 or bodies.size() > 60:
		return
	var sep_hash: Dictionary = {}
	for entry: Array in bodies:
		var pos: Vector2 = position_of(entry[0])
		var key := Vector2i(floori(pos.x), floori(pos.y))
		if not sep_hash.has(key):
			sep_hash[key] = []
		(sep_hash[key] as Array).append(entry)
	for entry: Array in bodies:
		var u: Dictionary = entry[0]
		var enemy: bool = bool(entry[1])
		if not enemy and bool(u.get("hold", false)):
			continue  # a held defender is never shoved off their post
		var pos: Vector2 = position_of(u)
		var push := Vector2.ZERO
		var cell := Vector2i(floori(pos.x), floori(pos.y))
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for other: Array in sep_hash.get(cell + Vector2i(dx, dy), []):
					if int(other[0]["id"]) == int(u["id"]):
						continue
					var away: Vector2 = pos - position_of(other[0])
					var dist: float = away.length()
					if dist > 0.001 and dist < 0.42:
						push += away.normalized() * (0.42 - dist) / 0.42
					elif dist <= 0.001:
						var angle: float = float(posmod(int(u["id"]), 8)) * TAU / 8.0
						push += Vector2(cos(angle), sin(angle)) * 0.5
		if push == Vector2.ZERO:
			continue
		var step: Vector2 = push.normalized() * minf(push.length(), 1.0) * 1.2 * dt
		var next: Vector2 = pos + step
		var tile := Vector2i(floori(next.x), floori(next.y))
		if in_world(tile) and not _blocked(tile, enemy):
			u["x"] = next.x
			u["y"] = next.y


func _hall() -> Dictionary:
	for b in buildings:
		if b["type"] == "hall":
			return b
	return {}


func tick(dt: float) -> void:
	if paused or not frontier.active.is_empty() or not is_finite(dt) or dt <= 0 or dt > 1:
		return
	tick_count += 1
	elapsed += dt
	needs.tick(self, dt)
	seasons.tick(self, dt)
	perks.tick(self, dt)
	aftermath.tick(self, dt)
	if not raid_active and not raid_warning:
		var builders: int = 0
		for u: Dictionary in units:
			if str(u["type"]) == "builder" and float(u["hp"]) > 0.0:
				builders += 1
		rebuild.tick(self, dt, builders)
	gear.tick(self, dt)
	_gate_tick()
	job_timer += dt
	if job_timer >= 5:
		job_timer = 0
		_auto_assign()
	for b in buildings:
		b["cooldown"] = maxf(0, float(b["cooldown"]) - dt)
		if b["hp"] <= 0:
			continue
		if b["remaining"] > 0:
			if not raid_active and not raid_warning:
				# Zone-grown sites need builders and delivered materials (village_materials.gd).
				# Mason Yard: staffed yards nearby speed the work.
				b["remaining"] = maxf(0, float(b["remaining"]) - materials.progress(self, b, dt) * perks.build_for(b))
				if float(b["remaining"]) <= 0.0:
					materials.close_site(b)
			continue
		for work: String in chronicle.great_works_config():
			if chronicle.great_work_data(work)["building"] == b["type"] and work not in chronicle.great_works:
				chronicle.great_works.append(work)
				chronicle.queue_banner("Old Bell", chronicle.great_work_data(work)["name"] + " stands in the village.")
		var spec: Dictionary = building_specs[b["type"]]
		if spec.get("production") != null:
			var rate: float = production_rate(b)
			b["reserve"] = maxf(float(b["reserve"]), minf(reserve_cap(b), float(b["reserve"]) + rate * dt))
			if REGEN_VEIN_SECONDS.has(str(b["type"])):
				var pace: float = clampf(rate / maxf(0.01, float(spec["rate"])), 0.0, 1.25)
				var stock: float = regen_stock(b) - dt * pace / float(REGEN_VEIN_SECONDS[str(b["type"])]) + dt / float(REGEN_RECOVER_SECONDS[str(b["type"])])
				b["regen_stock"] = clampf(stock, 0.0, 1.0)
			if str(b["type"]) in SOIL_TYPES:
				var soil_pace: float = clampf(rate / maxf(0.01, float(spec["rate"])), 0.0, 1.25)
				var drain: float = soil_pace / SOIL_DRAIN_SECONDS * (0.5 if rotation_active() else 1.0)
				var recover: float = 1.0 / SOIL_RECOVER_SECONDS * (2.0 if compost_active() else 1.0) * (3.0 if bool(b.get("fallow", false)) else 1.0)
				b["soil"] = clampf(soil_of(b) + dt * (recover - drain), 0.0, 1.0)
		for recipe: Dictionary in spec.get("refine", []):
			_refine(recipe, dt)
	for u in units:
		u["cooldown"] = maxf(0, float(u["cooldown"]) - dt)
		if not raid_active and not raid_warning and u["hp"] > 0 and u["hp"] < u["max_hp"]:
			# Village Medicine / Field Medicine: recovery between horns.
			u["hp"] = minf(float(u["max_hp"]), float(u["hp"]) + float(u["max_hp"]) * 0.012 * (1.0 + chronicle.bonus("heal") + needs.fed_bonus(self, "heal")) * perks.heal_at(self, position_of(u)) * dt)
		_unit_tick(u, dt)
	_raid_tick(dt)
	_separation_tick(dt)
	_pending_strikes_tick(dt)
	_automation_tick(dt)
	stewards.tick(self, dt)
	living.tick(self, dt)
	if navigation_revision != living.navigation_revision:
		navigation_revision = living.navigation_revision
		paths.clear()
	_quest_tick()
	chronicle.board_tick(dt)
	for resource in pending_rewards.keys():
		pending_rewards[resource] -= _bank(resource, float(pending_rewards[resource]))
	if not raid_active and not raid_warning and units.size() < beds() and float(resources.get("food", 0)) >= 30:
		birth_timer += dt * needs.growth_multiplier(self)
		if birth_timer >= 60:
			birth_timer = 0
			resources["food"] -= 20
			var trade: String = open_job_role()
			_add_unit(trade)
			_auto_assign()
			notice = "Warm beds and full bellies / a new %s joins and takes up work." % str(troop_specs[trade].get("name", trade)).to_lower()


func _gate_tick() -> void:
	# Gates never auto-shut for raiders, so friendly fighters can sally through
	# during a raid. Raiders still treat a gate as solid: _blocked() ignores
	# gate_open whenever enemy is true, so they have to breach it.
	for b in buildings:
		if b["type"] != "gate": continue
		if not bool(b.get("gate_open", true)):
			b["gate_open"] = true
			_invalidate()


# Research that changes behaviour instead of percentages. Runs on a slow clock:
# these are standing orders, not per-frame decisions.
var auto_clock: float = 0.0
const AUTO_INTERVAL: float = 10.0

func _automation_tick(dt: float) -> void:
	auto_clock += dt
	if auto_clock < AUTO_INTERVAL:
		return
	auto_clock = 0.0
	if raid_active or raid_warning:
		return
	if chronicle.effect("command:auto-post"):
		_auto_post()
	if chronicle.effect("command:auto-pave"):
		_auto_pave()


# Organized Watch: Guard Posts fill themselves from idle defenders.
func _auto_post() -> void:
	var posts: Array[Dictionary] = []
	for b in buildings:
		if float(b["hp"]) <= 0.0 or float(b.get("remaining", 0.0)) > 0.0:
			continue
		if GUARD_POSTS.has(str(b["type"])):
			posts.append(b)
	for post in posts:
		var posted: int = 0
		for u: Dictionary in units:
			if int(u["workplace"]) == int(post["id"]):
				posted += 1
		if posted >= 2:
			continue
		for u: Dictionary in units:
			if float(u["hp"]) <= 0.0 or not u["order"].is_empty() or u["hold"]:
				continue
			if str(troop_specs[u["type"]]["role"]) != "combat":
				continue
			var previous: String = notice
			if assign(int(u["id"]), int(post["id"])):
				notice = previous
				posted += 1
			if posted >= 2:
				break


# Road Masonry: builders convert heavily used dirt trails into permanent roads.
func _auto_pave() -> void:
	var cost: int = int(living.config["stone"]["pave_cost"])
	if not _affordable({"stone": cost}):
		return
	var builders: int = 0
	for u: Dictionary in units:
		if str(u["type"]) == "builder" and float(u["hp"]) > 0.0 and not u["hold"]:
			builders += 1
	if builders <= 0:
		return
	var previous: String = notice
	for id: String in living.cells.keys():
		if builders <= 0:
			break
		var cell: Dictionary = living.cells[id]
		if bool(cell.get("stone", false)) or float(cell.get("wear", 0.0)) < 0.999:
			continue
		var parts: PackedStringArray = id.split(",")
		if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
			continue
		if living.pave(self, Vector2i(int(parts[0]), int(parts[1]))):
			builders -= 1
	notice = previous


# Goods per second one built workplace adds to its reserve right now (0 for anything that does
# not produce). tick() fills reserves with it, and the HUD's income line reads it.
func production_rate(b: Dictionary) -> float:
	var spec: Dictionary = building_specs[b["type"]]
	if spec.get("production") == null or float(b["hp"]) <= 0.0 or float(b["remaining"]) > 0.0:
		return 0.0
	if bool(b.get("fallow", false)):
		return 0.0   # a resting field yields nothing while its soil recovers
	var posted: int = 0
	for u in units:
		if int(u["workplace"]) == int(b["id"]) and u["hp"] > 0 and u["order"].is_empty() and not u["hold"] and not raid_active and not raid_warning:
			posted += 1
	# Staffing is the economy spine: an unstaffed workplace only trickles (x0.35), one
	# posted hand works at the authored rate, and a full crew (crew_cap hands) adds 25%.
	# Professions are a real choice, not a flat bonus. Estates scale the same way.
	var hands: float = UNSTAFFED_RATE
	if posted > 0:
		hands = 1.0 + 0.25 * minf(1.0, float(maxi(0, posted - 1)) / float(maxi(1, crew_cap(b) - 1)))
	var rate: float = float(spec["rate"]) * float(spec["tiers"][int(b["tier"]) - 1]["rateMultiplier"]) * hands * estate_scale(b)
	rate *= needs.production_multiplier()
	if str(spec.get("production", "")) == "food":
		rate *= seasons.food_multiplier()
	rate *= seasons.trait_factor(self, b)
	# Well fed (bread at the last meal): townMeal.wellFed gathering bonus.
	rate *= 1.0 + needs.fed_bonus(self, "gather")
	# Tinker Workshop: a staffed workshop nearby speeds the work.
	rate *= perks.gather_for(b)
	# Crops swell under the Full Moon and thin under the New Moon (data/moon.json). The moon
	# turns with the raids, so the opening days before the first raid keep their plain yield.
	if wave > 0:
		rate *= MoonRules.harvest_multiplier(moon_phase, str(b["type"]))
	# Moon Orchards / Full Granaries: food production, not a flat buff.
	if str(spec.get("production", "")) == "food":
		rate *= 1.0 + chronicle.bonus("growth")
	# Zone income milestones (data/zones.json): set by the zoning layer from what stands.
	rate *= float(zone_boost.get(str(b["type"]), 1.0))
	# Unite the Vale: every rival sworn to the manor lifts all output a little.
	rate *= 1.0 + VALE_BONUS * float(vale_sworn)
	# Manor Renewal: Moon Seals kept from earlier villages.
	rate *= legacy_bonus
	# Today's omen (village_daily.gd) may favour one resource.
	rate *= daily.rate_for(str(spec.get("production", "")))
	# Shrine blessings and the Ember Relic (exploration finds, realm layer sets the factors).
	if str(spec.get("production", "")) == "food":
		rate *= float(blessing_factors.get("hearth", 1.0))
	if str(b["type"]) in ["mine", "stone_quarry"]:
		rate *= float(blessing_factors.get("stone", 1.0))
	rate *= relic_bonus
	rate *= regen_factor(b)
	rate *= soil_factor(b)
	return rate


func regen_stock(b: Dictionary) -> float:
	# "regen_stock", not "stock": that key is the materials bill's delivered stock.
	var saved: Variant = b.get("regen_stock", b.get("stock", 1.0))
	return clampf(float(saved), 0.0, 1.0) if saved is int or saved is float else 1.0


func regen_factor(b: Dictionary) -> float:
	if not REGEN_VEIN_SECONDS.has(str(b["type"])):
		return 1.0
	return 0.35 + 0.65 * regen_stock(b)   # a thin vein still yields, never zero


# Same resting/recovering language as forest and fishing.
func regen_state(b: Dictionary) -> Dictionary:
	if not REGEN_VEIN_SECONDS.has(str(b["type"])):
		return {"state": "none", "label": "", "stock": 1.0}
	var stock: float = regen_stock(b)
	var what: String = "pond" if str(b["type"]) == "pond" else "vein"
	if stock >= 0.66:
		return {"state": "thriving", "label": "Thriving — the %s is rich." % what, "stock": stock}
	if stock >= 0.33:
		return {"state": "recovering", "label": "Recovering — the %s is thinning; rest restores it." % what, "stock": stock}
	return {"state": "resting", "label": "Resting — the %s is thin; unstaff it a while to recover." % what, "stock": stock}


# --- Farming depth: soil, compost, rotation, fallow ---
func soil_of(b: Dictionary) -> float:
	var saved: Variant = b.get("soil", 1.0)
	return clampf(float(saved), 0.0, 1.0) if saved is int or saved is float else 1.0


func soil_factor(b: Dictionary) -> float:
	if str(b["type"]) not in SOIL_TYPES:
		return 1.0
	return 0.55 + 0.45 * soil_of(b)   # tired soil thins the yield, never to nothing


func _standing(type: String) -> bool:
	for b: Dictionary in buildings:
		if str(b["type"]) == type and float(b["hp"]) > 0.0 and float(b["remaining"]) <= 0.0:
			return true
	return false


# Manure from a standing pasture composts every crop field.
func compost_active() -> bool:
	return _standing("pasture")


# Wheat, berries and grazing together: the village rotates its ground.
func rotation_active() -> bool:
	return _standing("farm") and _standing("grove") and _standing("pasture")


func set_fallow(id: int, resting: bool) -> bool:
	var b: Dictionary = get_building(id)
	if b.is_empty() or str(b["type"]) not in SOIL_TYPES:
		return false
	b["fallow"] = resting
	notice = "Field resting / the soil recovers while it lies fallow." if resting else "Field back to work."
	revision += 1
	return true


# Same rich/tired/resting honesty as the regeneration trio, with the real numbers.
func soil_state(b: Dictionary) -> Dictionary:
	if str(b["type"]) not in SOIL_TYPES:
		return {"state": "none", "label": "", "soil": 1.0}
	var soil: float = soil_of(b)
	var pct: int = roundi(soil * 100.0)
	var help: Array[String] = []
	if compost_active():
		help.append("pasture compost is feeding it")
	if rotation_active():
		help.append("rotation is sparing it")
	var tail: String = (" (" + ", ".join(PackedStringArray(help)) + ")") if not help.is_empty() else ""
	if bool(b.get("fallow", false)):
		return {"state": "resting", "label": "Soil %d%% — resting fallow, recovering%s." % [pct, tail], "soil": soil}
	if soil >= 0.66:
		return {"state": "rich", "label": "Soil %d%% — rich, full yield%s." % [pct, tail], "soil": soil}
	if soil >= 0.33:
		return {"state": "tired", "label": "Soil %d%% — tiring, yield thinning; rest it, or add pasture compost / rotation%s." % [pct, tail], "soil": soil}
	return {"state": "resting", "label": "Soil %d%% — tired out; rest it fallow, or add pasture compost / rotation%s." % [pct, tail], "soil": soil}


# What the village makes in a minute at today's pace, per resource and source:
# {"wood": {"Workplaces": 42.0, "Mills": 0.0}, ...}. A workplace whose reserve is full has stalled
# until someone collects, so it counts nothing; a mill counts only while it has stock to work and
# room to put the result. Read-only: the HUD's income line uses it.
func income_per_minute() -> Dictionary:
	var income: Dictionary = {}
	for b: Dictionary in buildings:
		if float(b["hp"]) <= 0.0 or float(b["remaining"]) > 0.0:
			# A ruined workplace still yields a trickle until it is rebuilt.
			var trickle: float = rebuild.trickle_rate(self, b)
			if trickle > 0.0:
				_add_income(income, str(building_specs[b["type"]]["production"]), "Ruins", trickle * 60.0)
			continue
		var spec: Dictionary = building_specs[b["type"]]
		var resource: Variant = spec.get("production")
		if resource != null and float(b["reserve"]) < reserve_cap(b):
			_add_income(income, str(resource), "Workplaces", production_rate(b) * 60.0)
		for recipe: Dictionary in spec.get("refine", []):
			var stocked: bool = true
			for need: String in recipe["in"]:
				stocked = stocked and float(resources.get(need, 0)) >= float(recipe["in"][need])
			for made: String in recipe["out"]:
				if stocked and float(resources.get(made, 0)) < storage_cap(made):
					_add_income(income, made, "Mills", float(recipe["perSec"]) * float(recipe["out"][made]) * 60.0)
	return income


# OFFLINE EARNINGS: while the game is closed (or in the background) the manor keeps its
# workplaces going at today's pace for up to OFFLINE_CAP_SECONDS, and the town's lots keep
# sending. Nothing else happens offline: no raids, births, growth, hunger or research.
const OFFLINE_CAP_SECONDS: float = 8.0 * 3600.0
const OFFLINE_MIN_SECONDS: float = 180.0
var away_seconds: float = 0.0   # real seconds since the loaded save was written
var zone_boost: Dictionary = {}   # building type -> income multiplier from zone milestones (not saved)


# What the manor earned in `seconds` away, per resource, before storage limits.
# extra_per_minute adds income the simulation does not own (the town's lots).
func offline_earnings(seconds: float, extra_per_minute: Dictionary = {}) -> Dictionary:
	var counted: float = clampf(seconds, 0.0, OFFLINE_CAP_SECONDS)
	var earned: Dictionary = {}
	if counted <= 0.0:
		return earned
	for b: Dictionary in buildings:
		var resource: Variant = building_specs[b["type"]].get("production")
		if resource == null:
			continue
		var rate: float = production_rate(b) + rebuild.trickle_rate(self, b)
		if rate > 0.0:
			earned[str(resource)] = float(earned.get(str(resource), 0.0)) + rate * counted
	for resource: String in extra_per_minute:
		earned[resource] = float(earned.get(resource, 0.0)) + float(extra_per_minute[resource]) * counted / 60.0
	for resource: String in earned.keys():
		earned[resource] = floorf(float(earned[resource]))
		if float(earned[resource]) < 1.0 or not world_specs["storageBase"].has(resource):
			earned.erase(resource)
	return earned


# Banks offline earnings into the stores (capped by storage). Returns what was banked.
func bank_offline(earned: Dictionary) -> Dictionary:
	var banked: Dictionary = {}
	for resource: String in earned:
		var taken: int = _bank(resource, float(earned[resource]))
		if taken > 0:
			banked[resource] = taken
	return banked


func _add_income(income: Dictionary, resource: String, source: String, amount: float) -> void:
	if amount <= 0.0:
		return
	var sources: Dictionary = income.get(resource, {})
	sources[source] = float(sources.get(source, 0.0)) + amount
	income[resource] = sources


func _refine(recipe: Dictionary, dt: float) -> void:
	var times: float = float(recipe["perSec"]) * dt
	for resource in recipe["in"]:
		times = minf(times, float(resources.get(resource, 0)) / float(recipe["in"][resource]))
	for resource in recipe["out"]:
		times = minf(times, maxf(0, storage_cap(resource) - float(resources.get(resource, 0))) / float(recipe["out"][resource]))
	if times <= 0:
		return
	for resource in recipe["in"]:
		resources[resource] -= float(recipe["in"][resource]) * times
	for resource in recipe["out"]:
		var produced: float = float(recipe["out"][resource]) * times
		resources[resource] = float(resources.get(resource, 0.0)) + produced
		gathered[resource] = float(gathered.get(resource, 0.0)) + produced


func _unit_tick(u: Dictionary, dt: float) -> void:
	if u["hp"] <= 0:
		u["phase"] = "death"
		return
	u["phase"] = "idle"
	u["on_site"] = false
	u["think"] = maxf(0.0, float(u.get("think", 0.0)) - dt)
	if not u["order"].is_empty():
		if u["hold"] and troop_specs[u["type"]]["role"] == "combat":
			_fighter(u, dt)
		elif not u["hold"]:
			_clear_facing(u)
			if _walk(u, Vector2(float(u["order"][0]), float(u["order"][1])), dt):
				u["order"] = []
		return
	var role: String = str(troop_specs[u["type"]]["role"])
	if role == "combat":
		_fighter(u, dt)
		return
	if raid_active or raid_warning:
		_clear_facing(u)
		_walk(u, _cached_edge_goal(u, _hall()), dt)
		return
	if role == "builder":
		_builder_tick(u, dt)
		return
	if float(u["carry"]) >= 1 and str(u["carry_resource"]) not in resources and str(u["carry_resource"]) not in world_specs.get("storageBase", {}):
		# A load of nothing (a non-producing workplace's null production, saved
		# by older builds) can never be banked: drop it instead of freezing
		# at the Hall forever holding it.
		u["carry"] = 0.0
		u["carry_resource"] = ""
	if float(u["carry"]) >= 1:
		_clear_facing(u)
		if _walk(u, _edge_goal(u, _hall()), dt):
			var accepted: int = _bank(u["carry_resource"], float(u["carry"]), true)
			u["carry"] -= accepted
			if accepted > 0:
				events.append({"kind": "collect", "resource": u["carry_resource"], "amount": accepted, "x": float(u["x"]), "y": float(u["y"])})
		return
	var workplace: Dictionary = get_building(int(u["workplace"]))
	if workplace.is_empty() or workplace["hp"] <= 0 or workplace["remaining"] > 0:
		_clear_facing(u)
		return
	var stand: Vector2 = work_position(u, workplace)
	if not has_point(stand):
		_clear_facing(u)
		return
	_face_job(u, workplace)
	if _walk(u, stand, dt):
		u["phase"] = "work"
		# Own timer, NOT u["cooldown"]: tick() decrements cooldown every tick
		# for fighters, which cancelled this accumulation exactly, so workers
		# only hauled once the reserve was completely full and extra hands at
		# a workplace stood frozen while the first hand took every full load.
		u["work_wait"] = float(u.get("work_wait", 0.0)) + dt
		var production: Variant = building_specs[workplace["type"]].get("production")
		if production != null and (float(u["work_wait"]) >= 2 or float(workplace["reserve"]) >= float(carry_of(u))):
			var amount: int = mini(floori(float(workplace["reserve"])), carry_of(u))
			if amount > 0:
				workplace["reserve"] -= amount
				u["carry"] = amount
				u["carry_resource"] = str(production)
				u["work_wait"] = 0.0


# Builders pick a site, fetch what its bill still needs from the central stores, carry it over and
# work there. Sites bought from the Build menu have no bill: builders simply work at them.
func _builder_tick(u: Dictionary, dt: float) -> void:
	var site: Dictionary = _builder_site(u)
	if site.is_empty():
		u["site"] = -1
		var ruin: Dictionary = {} if float(u["carry"]) >= 1 else rebuild.target(self)
		if float(u["carry"]) >= 1:
			_return_haul(u, dt)
		elif not ruin.is_empty() and rebuild.can_work(self, ruin):
			# Rise again: with no site to raise, builders put the Hall and workplaces back up.
			_face_job(u, ruin)
			if _walk(u, _edge_goal(u, ruin), dt):
				u["phase"] = "work"
				u["on_site"] = true
				rebuild.work(self, ruin, 1.0, dt)
		elif not aftermath.rubble.is_empty():
			_salvage(u, dt)
		else:
			_clear_facing(u)
		return
	u["site"] = int(site["id"])
	var need: Dictionary = materials.needed(site)
	if float(u["carry"]) >= 1:
		if not need.has(str(u["carry_resource"])):
			_return_haul(u, dt)
			return
		_face_job(u, site)
		if _walk(u, _edge_goal(u, site), dt):
			var used: int = materials.drop_off(site, str(u["carry_resource"]), int(u["carry"]))
			u["carry"] = float(u["carry"]) - used
			if float(u["carry"]) < 1:
				u["carry"] = 0.0
				u["carry_resource"] = ""
		return
	var fetchable: bool = false
	for resource: String in need:
		if float(resources.get(resource, 0.0)) >= 1.0:
			fetchable = true
	# Nothing to fetch and nothing delivered left to work: gather rubble stone meanwhile, or wait.
	if not fetchable and materials.has_bill(site) and materials.work_left(site) <= 0.001:
		if not aftermath.rubble.is_empty():
			_salvage(u, dt)
			return
		_face_job(u, site)
		if _walk(u, _edge_goal(u, site), dt):
			u["on_site"] = true
		return
	if fetchable:
		_clear_facing(u)
		if _walk(u, _edge_goal(u, _hall()), dt):
			var load: Dictionary = materials.pick_up(self, site, materials.haul(self, u))
			if not load.is_empty():
				u["carry"] = float(load["amount"])
				u["carry_resource"] = str(load["resource"])
		return
	_face_job(u, site)
	if _walk(u, _edge_goal(u, site), dt):
		u["phase"] = "work"
		u["on_site"] = true


# With no site to work, a builder carries rubble from fallen stone buildings back to the stores.
func _salvage(u: Dictionary, dt: float) -> void:
	var pile: Dictionary = aftermath.nearest_rubble(position_of(u))
	if pile.is_empty():
		return
	var at := Vector2(float(pile["x"]), float(pile["y"]))
	u["fx"] = at.x
	u["fy"] = at.y
	# Stand on the pile when it lies on open ground, else beside it (a rebuilt wall may cover it).
	var start := Vector2i(floori(float(u["x"])), floori(float(u["y"])))
	var spot := NO_POINT
	var centre := Vector2i(floori(at.x), floori(at.y))
	for step: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
		var tile: Vector2i = centre + step
		if in_world(tile) and (tile == start or not _cached_route(start, tile, false).is_empty()):
			spot = Vector2(tile) + Vector2.ONE * 0.5
			break
	if not has_point(spot):
		aftermath.salvage(pile, int(pile["stone"]))   # nobody can reach it: the stone is lost
		return
	if position_of(u).distance_to(at) <= 1.6 or _walk(u, spot, dt):
		u["carry"] = float(aftermath.salvage(pile, materials.haul(self, u)))
		u["carry_resource"] = "stone"
		u["phase"] = "work"


# Bring back materials a site no longer needs.
func _return_haul(u: Dictionary, dt: float) -> void:
	_clear_facing(u)
	if _walk(u, _edge_goal(u, _hall()), dt):
		var accepted: int = _bank(str(u["carry_resource"]), float(u["carry"]))
		u["carry"] = float(u["carry"]) - accepted
		if float(u["carry"]) < 1:
			u["carry"] = 0.0
			u["carry_resource"] = ""


# The site this builder works: their current one while it still stands unfinished, else the
# billed site with the fewest builders on it (nearest first), else any unfinished site.
func _builder_site(u: Dictionary) -> Dictionary:
	var current: Dictionary = get_building(int(u.get("site", -1)))
	if not current.is_empty() and float(current["remaining"]) > 0.0 and float(current["hp"]) > 0.0:
		if materials.has_bill(current):
			materials.settle_bill(self, current)
		# Stay while the site can move on (or this load is for it); a stalled site lets them go.
		if not materials.has_bill(current) or materials.workable(self, current) \
				or (float(u["carry"]) >= 1 and materials.needed(current).has(str(u["carry_resource"]))):
			return current
	var crews: Dictionary = {}
	for other: Dictionary in units:
		if other != u and float(other["hp"]) > 0.0 and int(other.get("site", -1)) >= 0:
			crews[int(other["site"])] = int(crews.get(int(other["site"]), 0)) + 1
	var best: Dictionary = {}
	var best_score: float = INF
	for b: Dictionary in buildings:
		if float(b["remaining"]) <= 0.0 or float(b["hp"]) <= 0.0:
			continue
		var score: float = float(crews.get(int(b["id"]), 0)) * 1000.0 + position_of(u).distance_to(center(b))
		if not materials.has_bill(b):
			score += 100000.0
		else:
			materials.settle_bill(self, b)
			if not materials.workable(self, b):
				score += 1000000.0   # waiting on materials: only when nothing else can be worked
		if score < best_score:
			best_score = score
			best = b
	return best


func _nearest_enemy(point: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var distance: float = INF
	for enemy in enemies:
		if enemy["hp"] <= 0:
			continue
		var candidate: float = point.distance_squared_to(position_of(enemy))
		if candidate < distance:
			distance = candidate
			best = enemy
	return best


func _threat_rank(enemy: Dictionary) -> float:
	# The Manor first, then any standing structure; proximity to the defender only breaks ties.
	return _threat_base_rank(enemy, _hall())


func _threat_base_rank(enemy: Dictionary, hall: Dictionary) -> float:
	var point: Vector2 = position_of(enemy)
	var rank: float = 0.0
	if not hall.is_empty():
		rank += 60.0 / (1.0 + _building_distance(point, hall))
	for b: Dictionary in buildings:
		if b["hp"] > 0 and str(b["type"]) != "trap":
			rank += 10.0 / (1.0 + _building_distance(point, b))
	return rank


# Who a fighter goes for. A raider already within its reach comes first (the most dangerous
# one), so nobody watches an attacker swing at them while staring at a threat across the
# village. Otherwise the most dangerous raider it can actually get to, and only when none can
# be reached (walled off), the most dangerous one overall, to be met at the nearest ground.
func _threat_enemy(u: Dictionary) -> Dictionary:
	var here: Vector2 = position_of(u)
	var reach: float = _stat(u, "range")
	var in_reach: Dictionary = _ranked_enemy(u, func(enemy: Dictionary) -> bool:
		return here.distance_to(position_of(enemy)) <= reach)
	if not in_reach.is_empty() or u["hold"]:
		return in_reach if not in_reach.is_empty() else _ranked_enemy(u, Callable())
	var area: int = friendly_area(here)
	var reachable: Dictionary = _ranked_enemy(u, func(enemy: Dictionary) -> bool:
		return area >= 0 and friendly_area(position_of(enemy)) == area)
	return reachable if not reachable.is_empty() else _ranked_enemy(u, Callable())


func _ranked_enemy(u: Dictionary, accept: Callable) -> Dictionary:
	var best: Dictionary = {}
	var best_rank: float = -INF
	var here: Vector2 = position_of(u)
	if threat_stamp != tick_count:
		threat_stamp = tick_count
		threat_ranks.clear()
		var hall := _hall()
		for enemy in enemies:
			if enemy["hp"] > 0:
				threat_ranks[int(enemy["id"])] = _threat_base_rank(enemy, hall)
	for enemy in enemies:
		if enemy["hp"] <= 0 or (accept.is_valid() and not accept.call(enemy)):
			continue
		var rank: float = float(threat_ranks.get(int(enemy["id"]), -INF)) - 0.35 * here.distance_to(position_of(enemy))
		if rank > best_rank:
			best_rank = rank
			best = enemy
	return best


func _flee_point(u: Dictionary, enemy: Dictionary, release: float) -> Vector2:
	var here: Vector2 = position_of(u)
	var here_tile := Vector2i(floori(here.x), floori(here.y))
	var gap: float = here.distance_to(position_of(enemy))
	var options: Array = []
	for x in range(here_tile.x - 3, here_tile.x + 4):
		for y in range(here_tile.y - 3, here_tile.y + 4):
			var tile := Vector2i(x, y)
			if not _inside(tile) or _blocked(tile, false):
				continue
			var point := Vector2(tile) + Vector2.ONE * 0.5
			var away: float = point.distance_to(position_of(enemy))
			if away < release or away <= gap + 0.3:
				continue
			var steps: int = maxi(absi(x - here_tile.x), absi(y - here_tile.y))
			options.append([away - steps * 0.35, point])
	if options.is_empty():
		return NO_POINT
	options.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	for option: Array in options:
		var point: Vector2 = option[1]
		if _cached_route(here_tile, Vector2i(floori(point.x), floori(point.y)), false).is_empty():
			continue
		return point
	return NO_POINT


func _close_kite(u: Dictionary) -> void:
	u["kite"] = false
	u["rx"] = NO_POINT.x
	u["ry"] = NO_POINT.y


func _archer_space(u: Dictionary, enemy: Dictionary) -> Vector2:
	var here: Vector2 = position_of(u)
	var here_tile := Vector2i(floori(here.x), floori(here.y))
	var gap: float = here.distance_to(position_of(enemy))
	var release: float = maxf(KITE_TRIGGER + 0.9, _stat(u, "range") * KITE_RELEASE_RATIO)
	if bool(u.get("kite", false)):
		if gap >= release:
			_close_kite(u)
			return NO_POINT
	elif gap > KITE_TRIGGER:
		return NO_POINT
	else:
		u["kite"] = true
	var goal := Vector2(float(u.get("rx", NO_POINT.x)), float(u.get("ry", NO_POINT.y)))
	if has_point(goal) and u["think"] > 0 and _walkable(here_tile, goal):
		return goal
	var point: Vector2 = _flee_point(u, enemy, release)
	if not has_point(point):
		_close_kite(u)
		return NO_POINT
	u["rx"] = point.x
	u["ry"] = point.y
	u["think"] = KITE_THINK
	return point


func _shot(from: Vector2, to: Vector2) -> void:
	events.append({"kind": "shot", "from_x": from.x, "from_y": from.y, "x": to.x, "y": to.y})


# Decoration-only combat events. Never saved, never validated, dropped when the
# render cap is reached. Side is "home" or "foe" for hit tinting.
func _hit(at: Vector2, side: String) -> void:
	events.append({"kind": "hit", "x": at.x, "y": at.y, "side": side})


func _fall(at: Vector2, side: String) -> void:
	events.append({"kind": "fall", "x": at.x, "y": at.y, "side": side})


func _ruin(at: Vector2) -> void:
	events.append({"kind": "destroyed", "x": at.x, "y": at.y})


const ATTACK_WINDUP: float = 0.25
const PROJECTILE_SPEED: float = 14.0   # tiles per second
const FIGHTER_COOLDOWNS: Dictionary = {"warrior": 1.0, "archer": 1.4, "ranger": 1.2, "warden": 1.3, "oathsworn": 1.3}
const RAIDER_COOLDOWNS: Dictionary = {"raider": 1.1, "scout": 0.8}


# Windup, then strike: melee lands at 0.25 s, projectiles fly at 14 tiles/s
# and damage applies on arrival. Pending strikes are transient (never saved);
# a strike whose target fell meanwhile fizzles.
func _schedule_strike(attacker_id: int, target_id: int, damage: float, ranged: bool, from: Vector2, friendly_target: bool) -> void:
	pending_strikes.append({"t": ATTACK_WINDUP, "stage": "windup", "attacker": attacker_id,
		"target": target_id, "damage": damage, "ranged": ranged,
		"from_x": from.x, "from_y": from.y, "friendly_target": friendly_target})


func _find_body(id: int, friendly: bool) -> Dictionary:
	for body: Dictionary in (units if friendly else enemies):
		if int(body["id"]) == id:
			return body
	return {}


func _pending_strikes_tick(dt: float) -> void:
	for i in range(pending_strikes.size() - 1, -1, -1):
		var strike: Dictionary = pending_strikes[i]
		strike["t"] = float(strike["t"]) - dt
		if float(strike["t"]) > 0.0:
			continue
		var target: Dictionary = _find_body(int(strike["target"]), bool(strike["friendly_target"]))
		if target.is_empty() or float(target["hp"]) <= 0.0:
			pending_strikes.remove_at(i)
			continue
		if str(strike["stage"]) == "windup" and bool(strike["ranged"]):
			var from := Vector2(float(strike["from_x"]), float(strike["from_y"]))
			_shot(from, position_of(target))
			strike["stage"] = "flight"
			# Carry leftover tick time into the flight: a coarse tick (tests,
			# hitches) must not swallow the projectile's travel time.
			strike["t"] = maxf(0.03, from.distance_to(position_of(target)) / PROJECTILE_SPEED) + float(strike["t"])
			if float(strike["t"]) > 0.0:
				continue
		pending_strikes.remove_at(i)
		if bool(strike["friendly_target"]):
			target["hp"] = maxf(0.0, float(target["hp"]) - float(strike["damage"]))
			events.append({"kind": "hit", "x": float(target["x"]), "y": float(target["y"]), "amount": float(strike["damage"]), "friendly": true, "weapon": "arrow" if bool(strike["ranged"]) else "sword"})
			if float(target["hp"]) <= 0.0:
				raid_stats["defenders_lost"] += 1
				_fall(position_of(target), "home")
		else:
			var dealt: float = WarRules.harm(self, target, float(strike["damage"]), "")
			var attacker: Dictionary = _find_body(int(strike["attacker"]), true)
			if float(target["hp"]) <= 0.0 and not attacker.is_empty():
				WarRules.credit_kill(self, attacker, target)
			events.append({"kind": "hit", "x": float(target["x"]), "y": float(target["y"]), "amount": dealt, "friendly": false, "weapon": "arrow" if bool(strike["ranged"]) else "sword"})


func _fighter(u: Dictionary, dt: float) -> void:
	var enemy: Dictionary = _threat_enemy(u)
	if enemy.is_empty():
		_clear_facing(u)
		_close_kite(u)
		return
	var here: Vector2 = position_of(u)
	var gap: float = here.distance_to(position_of(enemy))
	u["fx"] = position_of(enemy).x
	u["fy"] = position_of(enemy).y
	if str(u["type"]) == "archer" and not u["hold"]:
		# Survival comes first: break from whatever is actually swinging at this archer.
		var closest: Dictionary = _nearest_enemy(here)
		if not closest.is_empty() and (here.distance_to(position_of(closest)) <= KITE_TRIGGER or bool(u.get("kite", false))):
			var space: Vector2 = _archer_space(u, closest)
			if has_point(space):
				_walk(u, space, dt)
				return
			_close_kite(u)
	if gap <= _stat(u, "range"):
		u["phase"] = "attack"
		if u["cooldown"] <= 0:
			var ranged: bool = _stat(u, "range") > 1.5
			_schedule_strike(int(u["id"]), int(enemy["id"]), _stat(u, "damage"), ranged, here, false)
			u["cooldown"] = float(FIGHTER_COOLDOWNS.get(str(u["type"]), 1.0))
			if not ranged:
				_hit(position_of(enemy), "home")
		return
	if u["hold"]:
		return
	# Melee fighters claim a slot on a 0.9-tile ring around their target
	# (8 slots by unit id) instead of all walking to the same point.
	var goal_point: Vector2 = position_of(enemy)
	if _stat(u, "range") <= 1.5:
		var slot_angle: float = float(posmod(int(u["id"]), 8)) * TAU / 8.0
		var slot: Vector2 = position_of(enemy) + Vector2(cos(slot_angle), sin(slot_angle)) * 0.9
		var slot_tile := Vector2i(floori(slot.x), floori(slot.y))
		if in_world(slot_tile) and not _blocked(slot_tile, false):
			goal_point = slot
	if _walk(u, goal_point, dt) or u["phase"] == "walk":
		return
	# No way through to this raider (a wall between): stand at the nearest open ground instead
	# of freezing where they are. Re-chosen every so often as the raider moves.
	var goal := Vector2(float(u.get("ax", NO_POINT.x)), float(u.get("ay", NO_POINT.y)))
	if not has_point(goal) or u["think"] <= 0:
		goal = _approach_point(u, position_of(enemy))
		u["ax"] = goal.x
		u["ay"] = goal.y
		u["think"] = APPROACH_THINK
	if has_point(goal) and here.distance_to(goal) > 0.1:
		_walk(u, goal, dt)


func start_raid() -> bool:
	if raid_active:
		# During a raid the Horn calls the defenders to rally instead.
		return WarRules.sound_rally(self)
	if raid_warning:
		notice = "A raid is already on the road."
		return false
	if _hall().get("hp", 0) <= 0:
		notice = "Repair the Manor Hall before testing defenses."
		return false
	raid_warning = true
	horn_called = true
	next_raid_at = elapsed + 3
	notice = "You sound the horn / they come in 3 seconds. Spoils +25% for calling them."
	return true


func _faction_for_wave(wave_number: int) -> Dictionary:
	var chosen: Dictionary = {}
	for entry: Dictionary in world_specs.get("enemyFactions", []):
		if wave_number < int(entry.get("minWave", 1)): continue
		if village_level() < int(entry.get("minLevel", 1)): continue
		chosen = entry
	return chosen


func _active_faction() -> Dictionary:
	return _faction_for_wave(maxi(1, wave))


func faction_color(id: String) -> Color:
	for entry: Dictionary in world_specs.get("enemyFactions", []):
		if str(entry.get("id", "")) == id:
			return Color(str(entry.get("color", "#997747")))
	return Color("997747")


func raid_faction_name() -> String:
	if raid_active and not enemies.is_empty():
		var faction_id: String = str(enemies[0].get("faction", "thornband"))
		for entry: Dictionary in world_specs.get("enemyFactions", []):
			if str(entry.get("id", "")) == faction_id:
				return str(entry.get("name", "Raiders"))
	var next_faction: Dictionary = _faction_for_wave(maxi(1, wave + 1))
	return str(next_faction.get("name", "Raiders"))


# Spawn sides for a wave: one side early, all four from wave 5.
func raid_sides(wave_number: int) -> Array[int]:
	var sides: int = mini(4, 1 + wave_number / 2)
	var out: Array[int] = []
	for i in sides:
		out.append((wave_number - 1 + i) % 4)
	return out


func raid_direction() -> String:
	var wave_number: int = wave if raid_active else wave + 1
	var sides: Array[int] = raid_sides(wave_number)
	if sides.size() >= 4:
		return "ALL SIDES"
	var names: Array[String] = []
	for side in sides:
		names.append(["WEST", "EAST", "NORTH", "SOUTH"][side])
	return " + ".join(names)


func _role_stats(role: String) -> Dictionary:
	return world_specs.get("enemyRoles", {}).get(role, {})


func _spawn_raid() -> void:
	raid_warning = false
	raid_active = true
	wave += 1
	home_raid.begin(self)
	aftermath.begin_raid()
	var faction: Dictionary = _active_faction()
	var roles: Array = faction.get("roles", ["raider"])
	var count: int = mini(int(world_specs["homeRaids"].get("maxCount", 8)), int(world_specs["homeRaids"].get("firstCount", 2)) if wave == 1 else wave + 1)
	count = maxi(1, roundi(float(count) * MoonRules.enemy_multiplier(moon_phase)))
	var base: float = 70.0 + mini(wave, 30) * 10.0
	var bounds: Rect2i = world_bounds()
	var sides: Array[int] = raid_sides(wave)
	pending_spawns.clear()
	spawn_clock = 0.0
	for index in count:
		var side: int = sides[index % sides.size()]
		var point := Vector2(bounds.position.x + 0.5, 3.5 + index * 1.1)
		match side:
			1: point = Vector2(bounds.end.x - 0.5, 4.5 + index)
			2: point = Vector2(5.5 + index, bounds.position.y + 0.5)
			3: point = Vector2(6.5 + index, bounds.end.y - 0.5)
		point = _entry_point(point)
		# Hostiles stay "raider" in the save schema; the role drives their stats.
		var role: String = str(roles[index % roles.size()])
		var stats: Dictionary = _role_stats(role)
		var hp: float = base * float(stats.get("hp", 1.0))
		pending_spawns.append({"id": _id(), "type": "raider", "role": role, "raids_resources": role == "scout" or (role == "raider" and index % 2 == 1), "faction": str(faction.get("id", "thornband")),
			"x": point.x, "y": point.y, "hp": hp, "max_hp": hp, "phase": "walk", "cooldown": 0.0})
	war_log = WarRules.new_log()
	war_log["base"] = raid_stats.duplicate(true)
	war_log["called"] = horn_called
	horn_called = false
	rally_time = 0.0
	rally_ready_at = 0.0
	raid_stats["seconds_held"] = 0.0
	notice = "Wave %d / %s / hold the Manor!" % [wave, str(faction.get("name", "Raiders"))]
	if WarRules.warlord_wave(wave):
		# The warlord rides in behind the first raider, from the same side.
		var lead: Vector2 = position_of(pending_spawns[0]) if not pending_spawns.is_empty() else _entry_point(Vector2(bounds.position.x + 0.5, 8.0))
		var stats: Dictionary = _role_stats("warlord")
		var hp: float = base * float(stats.get("hp", 4.5))
		pending_spawns.append({"id": _id(), "type": "raider", "role": "warlord", "raids_resources": false, "faction": str(faction.get("id", "thornband")),
			"x": lead.x, "y": lead.y, "hp": hp, "max_hp": hp, "phase": "walk", "cooldown": 0.0})
		war_log["warlord"] = WarRules.warlord_name(faction)
		events.append({"kind": "warlord", "name": war_log["warlord"], "faction": str(faction.get("name", "Raiders"))})
		notice = "Wave %d / %s rides with the %s. Bring the warlord down and the band will break!" % [wave, str(war_log["warlord"]), str(faction.get("name", "Raiders"))]
	# Raid strength follows defence strength; story raids keep their size.
	war_log["share"] = 1.0 if not scripted_raid.is_empty() else Threat.ease_raid(self)
	# Spawn stagger: first raider now, the rest one every 1.2 s.
	if not pending_spawns.is_empty():
		enemies.append(pending_spawns.pop_front())
		spawn_clock = 1.2


# Where a raider steps onto the land. The spawn lines follow the claimed land's bounding box,
# and with only the North or South Reach held its corners hang over nothing: a raider placed
# there could never walk in, and the defenders could never reach it, so the raid froze. Such a
# point moves to the nearest open tile on the edge of the land.
func _entry_point(point: Vector2) -> Vector2:
	var tile := Vector2i(floori(point.x), floori(point.y))
	if in_world(tile) and not _blocked(tile, true):
		return point
	_refresh_walk_grids()
	var width: int = _walk_rect.size.x
	var best := point
	var best_distance: float = INF
	for index in _walk_enemy.size():
		if _walk_enemy[index] != 0:
			continue
		var cell := Vector2i(_walk_rect.position.x + index % width, _walk_rect.position.y + index / width)
		var edge: bool = false
		for direction in DIRECTIONS:
			if not in_world(cell + direction):
				edge = true
				break
		if not edge:
			continue
		var centre := Vector2(cell) + Vector2.ONE * 0.5
		var distance: float = centre.distance_squared_to(point)
		if distance < best_distance:
			best_distance = distance
			best = centre
	return best


func _building_distance(point: Vector2, b: Dictionary) -> float:
	var near := Vector2(clampf(point.x, float(b["x"]), float(b["x"]) + float(b["size"])), clampf(point.y, float(b["y"]), float(b["y"]) + float(b["size"])))
	return point.distance_to(near)


# Watchtower Doctrine: towers shoot siege engines and breakers first instead of
# whoever happens to be nearest. Siege Doctrine widens that list.
func _tower_target(origin: Vector2) -> Dictionary:
	var nearest: Dictionary = _nearest_enemy(origin)
	if not chronicle.effect("command:tower-priority"):
		return nearest
	var wanted: Array[String] = ["ram", "bombard", "breaker"]
	if chronicle.effect("command:siege-response"):
		wanted = ["ram", "bombard", "breaker", "archer", "scout"]
	var best: Dictionary = {}
	var best_distance: float = INF
	for enemy in enemies:
		if float(enemy.get("hp", 0.0)) <= 0.0:
			continue
		if not wanted.has(str(enemy.get("role", "raider"))):
			continue
		var gap: float = origin.distance_to(position_of(enemy))
		if gap < best_distance:
			best_distance = gap
			best = enemy
	return best if not best.is_empty() else nearest


func raid_warning_seconds() -> float:
	var raids: Dictionary = world_specs.get("homeRaids", {})
	var director: Dictionary = raids.get("director", {})
	return float(director.get("warning", raids.get("warning", 25)))


func _raid_tick(dt: float) -> void:
	if not raid_active:
		# Ambient raids stay out of the onboarding lane until the Chronicle has
		# taught defenses. Manual/test and scripted warnings still proceed.
		if not raid_warning and "the-first-horn" not in completed_quests and elapsed < 600.0:
			# Ambient raids wait until the defense lesson is done, unless the
			# Chronicle deliberately summons the first defense lesson sooner.
			next_raid_at = maxf(next_raid_at, elapsed + 90.0)
			return
		if _hall().get("hp", 0) <= 0 and not raid_warning:
			# The threat meter holds while the Hall lies in ruins: the village rises before it is raided again.
			# Once it stands there is at least a minute of quiet before the horns.
			next_raid_at = maxf(next_raid_at + dt, elapsed + 85.0)
		elif elapsed >= next_raid_at - raid_warning_seconds():
			raid_warning = true
		if raid_warning and elapsed >= next_raid_at:
			_spawn_raid()
		return
	if not pending_spawns.is_empty():
		spawn_clock -= dt
		if spawn_clock <= 0.0:
			enemies.append(pending_spawns.pop_front())
			spawn_clock = 1.2
	if home_raid.active.is_empty(): home_raid.begin(self)
	for b in buildings:
		var target: Dictionary = home_raid.active["targets"].get(str(int(b["id"])), {})
		if not target.is_empty() and not target["destroyed"] and b["hp"] <= 0.0:
			home_raid.hit(self, b, float(target["hp"]) - float(target["damage"]))
	home_raid.active["seconds"] = minf(HomeRaid.MAX_SECONDS, float(home_raid.active["seconds"]) + dt)
	raid_stats["seconds_held"] = float(raid_stats.get("seconds_held", 0.0)) + dt
	rally_time = maxf(0.0, rally_time - dt)
	for b in buildings:
		if b["hp"] <= 0 or b["remaining"] > 0 or b["cooldown"] > 0:
			continue
		var stats: Dictionary = building_specs[b["type"]]["tiers"][int(b["tier"]) - 1]
		if float(stats["damage"]) <= 0:
			continue
		WarRules.fire(self, b, drill.drilled(stats))
	WarRules.tick_raiders(self, dt)
	var gone: Array[int] = []
	for enemy in enemies:
		if enemy["hp"] <= 0:
			continue
		if enemy.has("routed"):
			if WarRules.flee(self, enemy, dt):
				gone.append(int(enemy["id"]))
			continue
		enemy["cooldown"] = maxf(0, float(enemy["cooldown"]) - dt)
		enemy["phase"] = "idle"
		if not in_world(tile_of(enemy)):
			# A raider saved off the land by an older build steps back on at the nearest edge.
			var entry: Vector2 = _entry_point(position_of(enemy))
			enemy["x"] = entry.x
			enemy["y"] = entry.y
			paths.erase(int(enemy["id"]))
		var reach: float = float(_role_stats(str(enemy.get("role", "raider"))).get("range", 1.1))
		var opponent: Dictionary = {}
		for u in units:
			if u["hp"] > 0 and troop_specs[u["type"]]["role"] == "combat" and position_of(enemy).distance_to(position_of(u)) < reach:
				opponent = u
				break
		if not opponent.is_empty():
			enemy["phase"] = "attack"
			enemy["fx"] = float(opponent["x"])
			enemy["fy"] = float(opponent["y"])
			if enemy["cooldown"] <= 0:
				var damage: float = WarRules.raider_damage(enemy, (8 + wave * 2) * float(_role_stats(str(enemy.get("role", "raider"))).get("damage", 1.0)))
				_schedule_strike(int(enemy["id"]), int(opponent["id"]), damage, reach > 1.5, position_of(enemy), true)
				if reach <= 1.5: _hit(position_of(opponent), "foe")
				enemy["cooldown"] = float(RAIDER_COOLDOWNS.get(str(enemy.get("role", "raider")), 1.0))
			continue
		var role_name: String = str(enemy.get("role", "raider"))
		if role_name == "bombard":
			# A bombard shells what it can reach from where it stands.
			var mark: Dictionary = WarRules.bombard_target(self, enemy, reach)
			if not mark.is_empty():
				enemy["phase"] = "attack"
				enemy["fx"] = center(mark).x
				enemy["fy"] = center(mark).y
				if enemy["cooldown"] <= 0:
					_siege_blow(enemy, mark, true)
					enemy["cooldown"] = 2.5
				continue
		var objective: Dictionary = _hall()
		if bool(enemy.get("raids_resources", false)):
			var site: Dictionary = home_raid.loot_target(self, position_of(enemy))
			if not site.is_empty(): objective = site
		elif role_name == "ram":
			var gate: Dictionary = WarRules.ram_target(self, enemy)
			if not gate.is_empty(): objective = gate
		var goal := NO_POINT
		if not objective.is_empty() and objective["hp"] > 0.0:
			goal = _cached_edge_goal(enemy, objective, true)
		if not has_point(goal):
			# Hall edge unreachable (walled off): fall back to the nearest
			# building. The reachability probes already ran inside _edge_goal
			# via the shared cache, so this costs no extra search.
			var nearest: float = INF
			for b in buildings:
				if b["hp"] > 0 and b["type"] != "trap":
					var distance: float = _building_distance(position_of(enemy), b)
					if distance < nearest:
						nearest = distance
						objective = b
			goal = _cached_edge_goal(enemy, objective, true)
		if objective.is_empty() or objective["hp"] <= 0.0: continue
		if _building_distance(position_of(enemy), objective) <= 0.8:
			enemy["phase"] = "attack"
			enemy["fx"] = center(objective).x
			enemy["fy"] = center(objective).y
			if enemy["cooldown"] <= 0:
				_siege_blow(enemy, objective, false)
				enemy["cooldown"] = 1
		else:
			_walk(enemy, goal, dt, true)
			aftermath.trample(self, tile_of(enemy))
	var warlord_down := NO_POINT
	var warlord_faction: String = ""
	for index in range(enemies.size() - 1, -1, -1):
		if gone.has(int(enemies[index]["id"])) and enemies[index]["hp"] > 0:
			paths.erase(int(enemies[index]["id"]))
			war_log["routed"] = int(war_log["routed"]) + 1
			enemies.remove_at(index)
			continue
		if enemies[index]["hp"] <= 0:
			if str(enemies[index].get("role", "")) == "warlord":
				warlord_down = position_of(enemies[index])
				warlord_faction = str(enemies[index].get("faction", ""))
			_fall(position_of(enemies[index]), "foe")
			paths.erase(int(enemies[index]["id"]))
			events.append({"kind": "defeat", "x": float(enemies[index]["x"]), "y": float(enemies[index]["y"]), "friendly": false})
			var role: String = str(enemies[index].get("role", "raider"))
			raid_stats["kills"] = int(raid_stats["kills"]) + 1
			var by_role: Dictionary = raid_stats["kills_by"]
			by_role[role] = int(by_role.get(role, 0)) + 1
			var slain: Dictionary = war_log["slain"]
			slain[role] = int(slain.get(role, 0)) + 1
			enemies.remove_at(index)
	if has_point(warlord_down):
		WarRules.rout(self, warlord_down, warlord_faction)
	if (enemies.is_empty() and pending_spawns.is_empty()) or home_raid.stars() == 3 or home_raid.active["seconds"] >= HomeRaid.MAX_SECONDS:
		_finish_raid(home_raid.stars() == 0)


# A raider's blow on a building: walls take more from wall-breakers, a braced gate less.
# Bombards lob theirs from range (the view draws the shell), everyone else strikes in reach.
func _siege_blow(enemy: Dictionary, objective: Dictionary, lobbed: bool) -> void:
	var wall_mult: float = float(_role_stats(str(enemy.get("role", "raider"))).get("wallDamage", 1.0))
	# Gate Engineering braces a gate while a ram works on it.
	if str(objective["type"]) == "gate" and chronicle.effect("command:gate-brace"):
		wall_mult *= 0.6
	var damage: float = WarRules.raider_damage(enemy, (8 + wave * 2) * wall_mult)
	var previous_hp: float = objective["hp"]
	objective["hp"] = maxf(0, previous_hp - damage)
	home_raid.hit(self, objective, previous_hp - float(objective["hp"]))
	events.append({"kind": "hit", "x": center(objective).x, "y": center(objective).y, "amount": damage, "friendly": true})
	if lobbed:
		events.append({"kind": "lob", "from_x": float(enemy["x"]), "from_y": float(enemy["y"]), "x": center(objective).x, "y": center(objective).y})
	else:
		_hit(center(objective), "foe")
	if objective["hp"] <= 0:
		raid_stats["built_lost"] = int(raid_stats["built_lost"]) + 1
		if str(objective["type"]) == "gate":
			raid_stats["gates_lost"] = int(raid_stats["gates_lost"]) + 1
		_ruin(center(objective))
		aftermath.fell(self, objective)
		revision += 1
		_invalidate()


func _finish_raid(victory: bool) -> void:
	if not raid_active: return
	if home_raid.active.is_empty(): home_raid.begin(self)
	victory = home_raid.finish()
	var held: float = float(raid_stats.get("seconds_held", 0.0))
	raid_active = false
	raid_warning = false
	rally_time = 0.0
	enemies.clear()
	pending_spawns.clear()
	pending_strikes.clear()
	_invalidate()
	scripted_raid = ""
	raid_span = (240.0 if victory else 360.0) * daily.span_scale()
	next_raid_at = elapsed + raid_span
	# The fallen come round beside the Chapel (or another healer) when one stands, else by the Hall.
	var recovery: Vector2 = aftermath.recovery_spot(self)
	for u in units:
		if u["hp"] <= 0:
			u["hp"] = float(u["max_hp"]) * 0.5
			u["x"] = recovery.x if has_point(recovery) else 8.0
			u["y"] = recovery.y if has_point(recovery) else 10.8
			u["phase"] = "idle"
	if victory:
		raid_stats["defended"] = int(raid_stats["defended"]) + 1
		# Organized Watch research repairs the damage instead of leaving it.
		if chronicle.effect("command:auto-repair"):
			# The masons still spend materials: as much of each repair as the stores cover.
			var per_unit: float = float(materials.config.get("repair", {}).get("hpPerUnit", 15.0)) / (1.0 - minf(0.6, chronicle.bonus("repair")))
			for b: Dictionary in buildings:
				if float(b["hp"]) > 0.0 and float(b["remaining"]) <= 0.0:
					var want: float = minf(float(b["max_hp"]) - float(b["hp"]), float(b["max_hp"]) * 0.35)
					var restored: float = materials.affordable_hp(self, b, want, per_unit)
					if restored > 0.0:
						_spend(materials.repair_cost(self, b, restored, per_unit))
						b["hp"] = minf(float(b["max_hp"]), float(b["hp"]) + restored)
			notice = "The Manor stands / masons put the damage back."
		else:
			notice = "The Manor stands / salvage and recovery."
		var spoils: float = WarRules.spoils(self, (20 + wave * 10) * MoonRules.loot_multiplier(moon_phase))
		war_log["spoils"] = spoils
		_reward({"gold": spoils})
	else:
		notice = "Defense breached / attackers earned %d stars. Repair and rise again." % home_raid.last["stars"]
	var marks: String = aftermath.raid_summary()
	if not marks.is_empty():
		notice += " " + marks
	raid_stats["seconds_held"] = maxf(held, 0.0)
	war_log["wave"] = wave
	war_log["victory"] = victory
	war_log["done"] = true
	events.append({"kind": "raid_result", "victory": victory})
	moon_phase = MoonRules.next_phase(moon_phase)


func _reward(rewards: Dictionary) -> void:
	for resource in rewards:
		if not _number(rewards[resource]): continue
		if str(resource) == "insight":
			living.insight = minf(float(living.config["research"]["insight_cap"]), living.insight + float(rewards[resource]))
			continue
		if str(resource) == "reputation":
			chronicle.reputation += int(rewards[resource])
			continue
		pending_rewards[resource] = float(pending_rewards.get(resource, 0)) + float(rewards[resource])


func quest_current() -> Dictionary:
	# Availability is campaign progress, not an array slice.
	for quest: Dictionary in quests:
		var id: String = str(quest["id"])
		if id in completed_quests or int(quest["act"]) > chronicle.act:
			continue
		return quest
	return {}


func quest_by_id(id: String) -> Dictionary:
	for quest: Dictionary in quests:
		if str(quest["id"]) == id:
			return quest
	return {}


func _quest_record(id: String) -> Dictionary:
	if not quest_progress.has(id):
		quest_progress[id] = {"optional": {}, "raid_started": false, "started_at": elapsed, "baseline": {}}
		# A mission introduces its own content while it is the current mission,
		# so objectives can ask for what the mission itself introduces.
		var quest: Dictionary = quest_by_id(id)
		chronicle.grant_many(quest.get("introduces", []), "story:" + id + "/introduces")
		for objective: Dictionary in quest.get("objectives", []):
			if str(objective["kind"]) in SINCE_ACT_KINDS:
				objective.erase("from")
				quest_progress[id]["baseline"][str(objective.get("id", ""))] = _objective_value(objective)
		_apply_baselines(quest)
	return quest_progress[id]


# Puts each mission's saved starting points on its objectives. Records saved before baselines
# existed have none, and their objectives keep counting the whole total, as they always did.
func _apply_baselines(quest: Dictionary) -> void:
	var baseline: Variant = quest_progress.get(str(quest["id"]), {}).get("baseline", {})
	for objective: Dictionary in quest.get("objectives", []):
		objective.erase("from")
		if baseline is Dictionary and baseline.has(str(objective.get("id", ""))):
			objective["from"] = float(baseline[str(objective.get("id", ""))])


func _quest_tick() -> void:
	# Every mission in the current act can be completed. Nothing blocks on
	# anything else: the player pursues the objective they can actually do.
	var active: Dictionary = quest_current()
	var active_id: String = str(active.get("id", ""))
	for quest: Dictionary in quests:
		if int(quest["act"]) > chronicle.act:
			continue
		var id: String = str(quest["id"])
		if id in completed_quests:
			continue
		var record: Dictionary = _quest_record(id)
		if id == active_id:
			_maybe_start_scripted_raid(quest, record)
		var complete: bool = true
		for objective: Dictionary in quest["objectives"]:
			if _objective_value(objective) < _objective_target(objective):
				complete = false
				break
		if not complete:
			continue
		completed_quests.append(id)
		# Scriptorium: staffed scribes record more from every mission.
		xp += int(round(float(quest.get("xp", 0)) * (1.0 + perks.total("xp") + needs.fed_bonus(self, "xp"))))
		living.insight = minf(float(living.config["research"]["insight_cap"]), living.insight + float(quest.get("insight", 0)))
		chronicle.reputation += int(quest.get("reputation", 0))
		_reward(quest.get("rewards", {}))
		chronicle.grant_many(quest.get("unlocks", []), "story:" + id)
		_award_optionals(quest, record)
		chronicle.queue_banner(str(quest.get("giver", "")), str(quest.get("log", "%s complete." % str(quest["name"]))))
		notice = "Act %d / %s complete / +%d XP." % [int(quest["act"]), str(quest["name"]), int(quest.get("xp", 0))]
	_check_act_complete()
	for contract_id: String in chronicle.board_active_ids():
		for template: Dictionary in chronicle.board_templates():
			if template["id"] != contract_id: continue
			var objective: Dictionary = _normalise_objectives([template["objective"]])[0]
			var contract: Dictionary = chronicle.board_contract(contract_id)
			if not contract.has("baseline"):
				contract["baseline"] = 0.0 if objective["kind"] in ["maintain_resource", "scout_region", "secure_region"] else _objective_value(objective)
			var progress: float = maxf(0.0, _objective_value(objective) - float(contract["baseline"]))
			chronicle.board_advance(contract_id, maxf(0.0, progress - float(contract["progress"])))


func _award_optionals(quest: Dictionary, record: Dictionary) -> void:
	for objective: Dictionary in quest.get("optional", []):
		var oid: String = str(objective["id"])
		if bool(record["optional"].get(oid, false)) or not _optional_met(objective, record):
			continue
		record["optional"][oid] = true
		var reward: Dictionary = objective.get("reward", {})
		_reward(reward)
		chronicle.grant_many(reward.get("unlocks", []), "story:%s/%s" % [str(quest["id"]), oid])


func _check_act_complete() -> void:
	for quest: Dictionary in quests:
		if int(quest["act"]) == chronicle.act and str(quest["id"]) not in completed_quests:
			return
	if chronicle.act >= chronicle.act_count():
		if not chronicle.endless:
			chronicle.endless = true
			chronicle.queue_banner("Old Bell", "The Chronicle is written. The Manor endures: tend your village and patrol the frontier.")
		return
	chronicle.advance_act()
	notice = "Act %s opens / %s." % [chronicle.act_name(chronicle.act), str(chronicle.act_data(chronicle.act).get("summary", ""))]


func _objective_target(objective: Dictionary) -> float:
	match str(objective["kind"]):
		"upgrade": return float(objective.get("count", 1))
		"under_time", "defend_for_time": return float(objective.get("seconds", 0))
		"all": return float(objective.get("count", 1))
	return float(objective.get("count", 1))


func _buildings_of(types: Array, tier_level: int = 0) -> int:
	var count: int = 0
	for b: Dictionary in buildings:
		if not types.has(str(b["type"])): continue
		if float(b["hp"]) <= 0.0 or float(b.get("remaining", 0.0)) > 0.0: continue
		if tier_level > 0 and int(b["tier"]) < tier_level: continue
		count += 1
	return count


func _units_of(types: Array) -> int:
	var count: int = 0
	for u: Dictionary in units:
		if types.has(str(u["type"])):
			count += 1
	return count


func _objective_value(objective: Dictionary) -> float:
	return maxf(0.0, _objective_total(objective) - float(objective.get("from", 0.0)))


func _objective_total(objective: Dictionary) -> float:
	var kinds: Array = objective.get("types", [])
	var resource: String = str(objective.get("resource", ""))
	match str(objective["kind"]):
		"build": return float(_buildings_of(kinds))
		"upgrade": return float(_buildings_of(kinds, int(objective.get("level", 1))))
		"recruit": return float(_units_of(kinds))
		"assign":
			var assigned: int = 0
			for u: Dictionary in units:
				if int(u["workplace"]) >= 0: assigned += 1
			return float(assigned)
		"population": return float(units.size())
		"gather": return float(gathered.get(resource, 0))
		"deliver_resources": return float(raid_stats.get("delivered", {}).get(resource, 0))
		"maintain_resource": return float(resources.get(resource, 0))
		"research": return float(living.discoveries.size())
		"defeat", "survive_raid": return float(int(raid_stats["defended"]))
		"prestige_unit", "prestige": return float(int(raid_stats["prestige"]))
		"kill_enemy": return float(int(raid_stats["kills_by"].get(str(objective.get("enemy", "raider")), 0)))
		"preserve_gate":
			var gates: int = 0
			for b: Dictionary in buildings:
				if str(b["type"]) in ["gate", "stonewall"] and float(b["hp"]) > 0.0: gates += 1
			return float(gates)
		"defend_for_time": return float(raid_stats["seconds_held"])
		"complete_expedition": return float(int(raid_stats["expeditions"]))
		# Sworn neighbours in the Realm (vale_sworn is kept by the realm layer).
		"vassals": return float(vale_sworn)
		"secure_region", "scout_region":
			var region_id: String = str(objective.get("region", ""))
			var wanted: int = 2 if str(objective["kind"]) == "scout_region" else 3
			var states: Array = chronicle.region_states()
			return float(states.find(chronicle.region_state(region_id)) + 1) if chronicle.region_index(region_id) >= wanted else 0.0
		"construct_great_work":
			var gw: String = str(objective.get("id", objective.get("type", "")))
			return float(_buildings_of([str(chronicle.great_work_data(gw).get("building", gw))]))
		"wonder":
			var want: String = str(objective.get("type", ""))
			return 1.0 if (chronicle.great_works.has(want) or chronicle.is_unlocked(want)) else 0.0
		"all": return 1.0
	return 0.0


func _optional_met(objective: Dictionary, record: Dictionary) -> bool:
	match str(objective["kind"]):
		"no_buildings_destroyed": return int(raid_stats["built_lost"]) == 0
		"no_defenders_lost": return int(raid_stats["defenders_lost"]) == 0
		"no_gate_breached": return int(raid_stats["gates_lost"]) == 0
		"under_time": return float(record.get("started_at", elapsed)) + float(objective.get("seconds", 0)) >= elapsed
		"keep_resource_above": return float(resources.get(str(objective.get("resource", "")), 0)) >= float(objective.get("amount", 1))
	return true


# The first horn is a story beat, not a random timer: a mission that asks the
# player to survive a raid summons one once its build objectives are done.
func _maybe_start_scripted_raid(quest: Dictionary, record: Dictionary) -> void:
	if bool(record.get("raid_started", false)) or raid_active or raid_warning:
		return
	var wants_raid: bool = false
	for objective: Dictionary in quest["objectives"]:
		var kind: String = str(objective["kind"])
		if kind == "survive_raid":
			wants_raid = true
		elif kind != "defend_for_time" and _objective_value(objective) < _objective_target(objective):
			return
	if not wants_raid:
		return
	record["raid_started"] = true
	_start_story_raid(int(quest["act"]))
	notice = "The horn sounds / %s" % str(quest["name"])


func _start_story_raid(act_number: int) -> void:
	raid_warning = true
	next_raid_at = elapsed + 6
	scripted_raid = "act%d" % act_number
	notice = "Horn on the road / hold for 6 seconds."


func export_state() -> Dictionary:
	if raid_active and home_raid.active.is_empty(): home_raid.begin(self)
	# Strip transient memoization keys: Vector2i/Vector2 serialize as JSON
	# strings and would come back as Strings on load.
	for group in [units, enemies]:
		for u in (group as Array):
			for transient in ["edge_goal", "edge_tile", "edge_rev", "edge_bid"]:
				(u as Dictionary).erase(transient)
	return {"version": 4, "living": living.state(), "chronicle": chronicle.state(), "needs": needs.state(), "aftermath": aftermath.state(), "stewards": stewards.state(), "daily": daily.state(), "drill": drill.state(), "vale_united": vale_united, "frontier": frontier.state(), "home_raid": home_raid.state(),
		"buildings": buildings.duplicate(true), "units": units.duplicate(true), "enemies": (enemies + pending_spawns).duplicate(true),
		"resources": resources.duplicate(true), "pending_rewards": pending_rewards.duplicate(true), "gathered": gathered.duplicate(true),
		"completed_quests": completed_quests.duplicate(), "quest_progress": quest_progress.duplicate(true),
		"optional_won": optional_won.duplicate(), "raid_stats": raid_stats.duplicate(true),
		"elapsed": elapsed, "xp": xp, "wave": wave, "next_raid_at": next_raid_at, "raid_span": raid_span,
		"raid_active": raid_active, "raid_warning": raid_warning, "festival_at": festival_at, "next_id": next_id, "birth_timer": birth_timer, "moon_phase": moon_phase, "expansions": expansions.duplicate(), "seasons": seasons.state()}


func _migrate(state: Dictionary) -> Dictionary:
	# v1 and v2 saves stay valid. New progression sections get safe defaults and
	# the act is derived from the quests the player already finished.
	var version: int = int(state.get("version", 1))
	if version >= 4:
		return state
	var migrated: Dictionary = state.duplicate(true)
	migrated["version"] = 4
	migrated["needs"] = Needs.new().state()
	migrated["frontier"] = Frontier.new().state()
	if version == 3:
		return migrated
	# v1 predates Living Village and v2 predates the Chronicle: give the new
	# sections their real defaults instead of rejecting the save.
	if not migrated.get("living") is Dictionary:
		migrated["living"] = Living.new().state()
	migrated["quest_progress"] = state.get("quest_progress", {})
	migrated["optional_won"] = state.get("optional_won", {})
	migrated["raid_stats"] = {"defended": 0, "kills": 0, "kills_by": {}, "built_lost": 0,
		"defenders_lost": 0, "gates_lost": 0, "seconds_held": 0.0, "prestige": 0,
		"expeditions": 0, "delivered": {}}
	migrated["home_raid"] = {"active": {}, "last": {}}
	migrated["raid_active"] = false
	migrated["raid_warning"] = false
	migrated["enemies"] = []
	var migrated_chronicle = Chronicle.new()
	if migrated_chronicle.valid(state.get("chronicle")):
		migrated_chronicle.restore(state["chronicle"])
	# A returning player is as far along as their quest record proves.
	var reached: int = 1
	var done: Dictionary = {}
	for quest_id: Variant in state.get("completed_quests", []):
		done[str(quest_id)] = true
	for quest: Dictionary in quests:
		if str(quest["id"]) in done:
			reached = maxi(reached, int(quest["act"]) + 1)
	for quest: Dictionary in quests:
		if str(quest["id"]) in done:
			continue
		reached = mini(reached, int(quest["act"]))
		break
	migrated_chronicle.act = clampi(reached, 1, chronicle.act_count())
	# Re-derive what the player's finished missions already introduced, so an old
	# save never loses content it had earned. Missions complete independently,
	# so membership is checked per mission rather than by list position.
	for quest: Dictionary in quests:
		if str(quest["id"]) not in done:
			continue
		migrated_chronicle.grant_many(quest.get("introduces", []), "story:" + str(quest["id"]) + "/introduces")
		migrated_chronicle.grant_many(quest.get("unlocks", []), "story:" + str(quest["id"]))
	for technology: String in migrated["living"]["discoveries"]:
		migrated_chronicle.grant_many(migrated_chronicle.node(technology).get("unlocks", []), "research:" + technology)
	migrated["chronicle"] = migrated_chronicle.state()
	# Stone is a v3 resource; old saves simply start at zero.
	var clean: Dictionary = migrated["resources"]
	if not clean.has("stone"):
		clean["stone"] = 0.0
	return migrated


func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= 0


func restore_state(state: Dictionary) -> bool:
	if not _validate_state(state):
		return false
	var data: Dictionary = _migrate(state)
	if not _validate_state(data):
		return false
	# Real time since this save was written; older saves carry no clock and pay nothing.
	var saved_at: Variant = state.get("saved_at")
	away_seconds = 0.0
	if saved_at is float or saved_at is int:
		var gap: float = Time.get_unix_time_from_system() - float(saved_at)
		away_seconds = gap if is_finite(gap) and gap > 0.0 else 0.0
	expansions.assign(data.get("expansions", []))
	buildings.assign(data["buildings"].duplicate(true))
	units.assign(data["units"].duplicate(true))
	for u: Dictionary in units:
		# Saves from before NO_POINT marked "no stand / facing / goal" as (-1, -1), real ground in a reach.
		for pair: Array in [["sx", "sy"], ["fx", "fy"], ["ax", "ay"], ["rx", "ry"]]:
			if u.has(pair[0]) and float(u[pair[0]]) == -1.0 and float(u.get(pair[1], -1.0)) == -1.0:
				u[pair[0]] = NO_POINT.x
				u[pair[1]] = NO_POINT.y
	enemies.assign(data["enemies"].duplicate(true))
	resources = data["resources"].duplicate(true)
	for resource in world_specs["storageBase"]:
		resources[resource] = resources.get(resource, 0)
	pending_rewards = data["pending_rewards"].duplicate(true)
	gathered = data["gathered"].duplicate(true)
	completed_quests.assign(data["completed_quests"])
	quest_progress = data.get("quest_progress", {}).duplicate(true)
	for quest: Dictionary in quests:
		_apply_baselines(quest)
	optional_won = data.get("optional_won", {}).duplicate()
	raid_stats = data.get("raid_stats", {"defended": 0, "kills": 0, "kills_by": {}, "built_lost": 0,
		"defenders_lost": 0, "gates_lost": 0, "seconds_held": 0.0, "prestige": 0,
		"expeditions": 0, "delivered": {}}).duplicate(true)
	elapsed = float(data["elapsed"])
	xp = int(data["xp"])
	wave = int(data["wave"])
	next_raid_at = float(data["next_raid_at"])
	var span: Variant = data.get("raid_span", 240.0)
	raid_span = clampf(float(span), 60.0, 3600.0) if (span is float or span is int) else 240.0
	moon_phase = MoonRules.clamp_phase(data.get("moon_phase", 0))
	festival_at = float(data["festival_at"]) if data.get("festival_at") is int or data.get("festival_at") is float else -1.0e9
	raid_active = data["raid_active"]
	raid_warning = data["raid_warning"]
	next_id = int(data["next_id"])
	birth_timer = float(data["birth_timer"])
	living.restore(data.get("living", Living.new().state()))
	chronicle.restore(data["chronicle"])
	needs.restore(data["needs"])
	aftermath.restore(data.get("aftermath"))
	stewards.restore(data.get("stewards"))
	daily.restore(data.get("daily"))
	drill.restore(data.get("drill"))
	vale_united = data.get("vale_united", false) is bool and bool(data.get("vale_united", false))
	frontier.restore(data["frontier"])
	home_raid.restore(data.get("home_raid", {"active": {}, "last": {}}))
	seasons.restore(data.get("seasons"))
	seasons.ensure_names(units)
	navigation_revision = living.navigation_revision
	_invalidate()
	revision += 1
	return true


func _integer(value: Variant) -> bool:
	return _number(value) and float(value) == floorf(float(value))


func _validate_state(state: Dictionary) -> bool:
	# JSON hands back every number as a float, so the version is checked as a finite integer and cast once.
	if not _integer(state.get("version")) or int(state["version"]) not in [1, 2, 3, 4]:
		return false
	# Expansions are validated first: buildings and units may sit on the plots they claim.
	if state.has("expansions") and not _valid_expansions(state["expansions"]): return false
	var claimed: Array = state.get("expansions", [])
	if state.has("moon_phase") and not _integer(state["moon_phase"]): return false
	if state.has("seasons") and not seasons.valid(state["seasons"]): return false
	if int(state["version"]) >= 4 and not needs.valid(state.get("needs"), float(world_specs["townMeal"]["secondsPerDay"])):
		return false
	if not aftermath.valid(state.get("aftermath")):
		return false
	if (int(state["version"]) >= 2 or state.has("living")) and not _living_valid(state.get("living"), claimed):
		return false
	if int(state["version"]) >= 3 and not chronicle.valid(state.get("chronicle")):
		return false
	for key in ["buildings", "units", "enemies", "completed_quests"]:
		if not state.get(key) is Array:
			return false
	for key in ["resources", "pending_rewards", "gathered"]:
		if not state.get(key) is Dictionary:
			return false
		for resource in state[key]:
			if resource not in world_specs["storageBase"] or not _number(state[key][resource]):
				return false
	for key in ["elapsed", "xp", "wave", "next_raid_at", "next_id", "birth_timer"]:
		if not _number(state.get(key)):
			return false
	if int(state["version"]) >= 2:
		for cell: Dictionary in state["living"]["cells"].values():
			if float(cell["last"]) > float(state["elapsed"]) + 0.01: return false
			if cell["stone"] and "road_masonry" not in state["living"]["discoveries"]: return false
	if not state.get("raid_active") is bool or not state.get("raid_warning") is bool:
		return false
	if int(state.get("version", 1)) >= 4 and state.has("home_raid") and not home_raid.valid(state["home_raid"], state): return false
	if state["units"].size() > 200 or state["buildings"].size() > 320 or state["enemies"].size() > _max_raiders():
		return false
	if (state["raid_active"] and state["raid_warning"]) or (not state["raid_active"] and not state["enemies"].is_empty()):
		return false
	var ids: Dictionary = {}
	var building_index: Dictionary = {}
	var occupied: Dictionary = {}
	var hall_count: int = 0
	for b in state["buildings"]:
		if not b is Dictionary or not building_specs.has(str(b.get("type", ""))):
			return false
		for key in ["id", "size", "tier", "hp", "max_hp", "remaining", "reserve", "cooldown"]:
			if not _number(b.get(key)):
				return false
		var spec: Dictionary = building_specs[b["type"]]
		if b.has("soil") and not _number(b["soil"]): return false
		if b.has("fallow") and not b["fallow"] is bool: return false
		if not materials.valid_site(b):
			return false
		for key in ["id", "size", "tier"]:
			if not _integer(b[key]):
				return false
		if not _real_integer(b.get("x")) or not _real_integer(b.get("y")) or int(b["size"]) != int(spec["size"]) or int(b["tier"]) < 1 or int(b["tier"]) > spec["tiers"].size() or not _footprint_in_world(int(b["x"]), int(b["y"]), int(b["size"]), claimed):
			return false
		if ids.has(int(b["id"])) or int(b["id"]) >= int(state["next_id"]) or b["hp"] > b["max_hp"]:
			return false
		# Overlap by shared tiles (sizes are small) rather than against every other building.
		for dy in int(b["size"]):
			for dx in int(b["size"]):
				var spot := Vector2i(int(b["x"]) + dx, int(b["y"]) + dy)
				if occupied.has(spot):
					return false
				occupied[spot] = true
		ids[int(b["id"])] = true
		building_index[int(b["id"])] = b
		hall_count += 1 if b["type"] == "hall" else 0
	if hall_count != 1:
		return false
	for group in [state["units"], state["enemies"]]:
		for u in group:
			if not u is Dictionary:
				return false
			var hostile: bool = group == state["enemies"]
			if hostile and u.has("raids_resources") and not u["raids_resources"] is bool: return false
			if (hostile and u.get("type") != "raider") or (not hostile and not troop_specs.has(str(u.get("type", "")))):
				return false
			for key in ["id", "hp", "max_hp", "cooldown"]:
				if not _number(u.get(key)):
					return false
			if not _real(u.get("x")) or not _real(u.get("y")) or not _tile_in_world(Vector2i(floori(float(u["x"])), floori(float(u["y"]))), claimed) or ids.has(int(u["id"])) or int(u["id"]) >= int(state["next_id"]) or u["hp"] > u["max_hp"] or not u.get("phase") is String:
				return false
			ids[int(u["id"])] = true
			if not hostile:
				if not _number(u.get("level")) or int(u["level"]) < 1 or int(u["level"]) > 25 or not _number(u.get("carry")) or not u.get("carry_resource") is String or not u.get("order") is Array or not u.get("hold") is bool:
					return false
				if float(u["carry"]) > 0 and u["carry_resource"] not in world_specs["storageBase"]:
					return false
				if not _integer(u["carry"]) or not _integer(u["level"]) or not _integer(u["id"]):
					return false
				if not _integer(u.get("prestige", 0)) or int(u.get("prestige", 0)) > 5: return false
				if not u.get("workplace") is int and not u.get("workplace") is float:
					return false
				if u["workplace"] != -1:
					if not _integer(u["workplace"]) or not building_index.has(int(u["workplace"])):
						return false
					var post: Dictionary = building_index[int(u["workplace"])]
					if str(building_specs[post["type"]].get("workplace", "")) != str(u["type"]) \
							and not (GUARD_POSTS.has(str(post["type"])) and str(troop_specs[str(u["type"])]["role"]) == "combat"):
						return false
				if not u["order"].is_empty() and (u["order"].size() != 2 or not _real(u["order"][0]) or not _real(u["order"][1]) or not _tile_in_world(Vector2i(floori(float(u["order"][0])), floori(float(u["order"][1]))), claimed)):
					return false
				for key in ["fx", "fy", "rx", "ry", "think", "sx", "sy"]:
					var extra: Variant = u.get(key, -1.0)
					if not (extra is int or extra is float) or not is_finite(float(extra)):
						return false
				# Older saves mark an unset stand as (-1, -1), newer ones as NO_POINT; stands are tile
				# centres, so a stand in the West or North Reach has a negative coordinate and is real.
				if (float(u.get("sx", NO_POINT.x)) == -1.0) != (float(u.get("sy", NO_POINT.y)) == -1.0):
					return false
				if not u.get("kite", false) is bool:
					return false
				if not _integer(u.get("slot", 0)) or int(u.get("slot", 0)) < 0:
					return false
				var reserved: Variant = u.get("post", -1)
				if reserved != -1 and not _integer(reserved):
					return false
				if int(reserved) != -1 and int(reserved) != int(u["workplace"]):
					return false
	var known: Array = []
	for quest: Dictionary in quests:
		known.append(quest["id"])
	for quest_id in state["completed_quests"]:
		if quest_id not in known:
			return false
	if int(state["version"]) >= 3:
		if not state.get("quest_progress") is Dictionary or state["quest_progress"].size() > known.size():
			return false
		for quest_id: Variant in state["quest_progress"]:
			if str(quest_id) not in known or not state["quest_progress"][quest_id] is Dictionary:
				return false
			var record: Dictionary = state["quest_progress"][quest_id]
			if not record.get("optional") is Dictionary or not record.get("raid_started", false) is bool:
				return false
			if not _number(record.get("started_at", 0)):
				return false
			var baseline: Variant = record.get("baseline", {})
			if not baseline is Dictionary or baseline.size() > 16:
				return false
			for objective_id: Variant in baseline:
				if not _number(baseline[objective_id]):
					return false
		if not state.get("raid_stats") is Dictionary:
			return false
		var stats: Dictionary = state["raid_stats"]
		for field in ["defended", "kills", "built_lost", "defenders_lost", "gates_lost", "seconds_held", "prestige", "expeditions"]:
			if not _number(stats.get(field, 0)):
				return false
		for field in ["kills_by", "delivered"]:
			var tally: Dictionary = stats.get(field, {})
			if not tally is Dictionary:
				return false
			if tally.size() > 64:
				return false
			for tally_key: Variant in tally:
				if not tally_key is String or not _number(tally[tally_key]) or float(tally[tally_key]) < 0:
					return false
	if int(state["version"]) >= 4 and not frontier.valid(state.get("frontier"), state["units"], state["chronicle"], troop_specs):
		return false
	return true


func _max_raiders() -> int:
	# The spawner caps a raid at maxCount and then scales it by the moon (a blood moon is 1.25x),
	# so the validator must allow the largest raid the spawner can actually produce.
	var base: int = int(world_specs["homeRaids"].get("maxCount", 8))
	# One more for the warlord who leads every fourth wave.
	return roundi(float(base) * maxf(1.0, float(MoonRules.config()["blood_moon_enemy_multiplier"]))) + 1


func save_game(path: String = "user://village-v1.json") -> bool:
	# One retry after a short pause: antivirus or the search indexer can hold a file for a moment.
	# A refused save (the state failed its own check) is a logic problem, so it is not retried.
	_save_refused = false
	if _save_once(path):
		return true
	if _save_refused:
		return false
	OS.delay_msec(250)
	return _save_once(path)


func _save_fail(message: String, code: int = OK) -> bool:
	last_save_error = "" if code == OK else "%s (code %d)" % [error_string(code), code]
	notice = "Save failed / " + message + ("" if last_save_error.is_empty() else " " + last_save_error)
	return false


func _save_once(path: String) -> bool:
	var tmp_path: String = path + ".tmp"
	var bak_path: String = path + ".bak"
	# Check the village the same way a load does, once, before anything on disk is touched.
	# saved_at (real clock seconds) lets the next load pay out the time the manor was away.
	var saved: Dictionary = export_state()
	saved["saved_at"] = Time.get_unix_time_from_system()
	var text: String = JSON.stringify(saved)
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary or not _validate_state(parsed):
		_save_refused = true
		return _save_fail("the village state did not pass its own check; original and backup retained.")
	var primary_exists: bool = FileAccess.file_exists(path)
	if primary_exists:
		var source := FileAccess.open(path, FileAccess.READ)
		if source == null:
			return _save_fail("existing save could not be opened; original and backup retained.", FileAccess.get_open_error())
		var existing_text: String = source.get_as_text()
		source.close()
		# The save this village wrote last was checked before it was written; anything else (a save
		# from before this session, or one changed on disk since) is read and checked first.
		if existing_text.length() != _saved_length or existing_text.hash() != _saved_hash:
			var existing: Variant = JSON.parse_string(existing_text)
			if not (existing is Dictionary and _validate_state(existing)):
				# Never overwrite a save we cannot read: the file and the good backup stay put.
				_save_refused = true
				return _save_fail("existing save unreadable; original and backup retained.")
	# Write beside the old save, then read the copy back and make sure it is exactly what was checked.
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return _save_fail("could not open storage.", FileAccess.get_open_error())
	file.store_string(text)
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(tmp_path)
		return _save_fail("could not write storage.", write_error)
	var written_file := FileAccess.open(tmp_path, FileAccess.READ)
	if written_file == null:
		return _save_fail("could not verify the written copy.", FileAccess.get_open_error())
	var written: String = written_file.get_as_text()
	written_file.close()
	if written != text:
		DirAccess.remove_absolute(tmp_path)
		return _save_fail("could not verify the written copy; original and backup retained.")
	if primary_exists:
		if FileAccess.file_exists(bak_path):
			var clear_error: Error = DirAccess.remove_absolute(bak_path)
			if clear_error != OK:
				DirAccess.remove_absolute(tmp_path)
				return _save_fail("could not replace the old backup; previous save retained.", clear_error)
		var rotate_error: Error = DirAccess.rename_absolute(path, bak_path)
		if rotate_error != OK:
			DirAccess.remove_absolute(tmp_path)
			return _save_fail("previous save retained.", rotate_error)
	var commit_error: Error = DirAccess.rename_absolute(tmp_path, path)
	if commit_error != OK:
		if primary_exists and not FileAccess.file_exists(path) and FileAccess.file_exists(bak_path):
			DirAccess.rename_absolute(bak_path, path)
		return _save_fail("previous save retained.", commit_error)
	_saved_length = text.length()
	_saved_hash = text.hash()
	return true


func load_game(path: String = "user://village-v1.json") -> bool:
	for candidate in [path, path + ".bak"]:
		if not FileAccess.file_exists(candidate):
			continue
		var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(candidate))
		if value is Dictionary and restore_state(value):
			notice = "Village restored." if candidate == path else "Primary save unreadable / restored backup."
			return true
	notice = "Save unreadable / original files retained."
	return false
