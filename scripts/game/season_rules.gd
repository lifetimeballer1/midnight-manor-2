# Season rules: pure data and arithmetic, with no scene dependencies, so the realm
# simulation, the HUD layers and the tests share one source. Numbers come from
# data/seasons.json; the DEFAULTS below only cover a missing or damaged file.
# The season wheel rides on the moon's existing 8-phase counter (moon.json) rather
# than starting a second clock.
extends RefCounted

const CONFIG_PATH: String = "res://data/seasons.json"
const MoonRules = preload("res://scripts/game/village_moon_rules.gd")
const DEFAULTS: Dictionary = {
	"phase_seconds": 90,
	"long_night_every_blood_moons": 4,
	"seasons": [
		{"id": "spring", "name": "Thaw", "harvest": 1.0, "hunger": 1.0, "threat": 1.0, "mood_drift": 0.0, "palette": "spring", "music": "lattice"},
		{"id": "summer", "name": "High Sun", "harvest": 1.15, "hunger": 1.0, "threat": 0.95, "mood_drift": 0.0, "palette": "summer", "music": "dawn"},
		{"id": "autumn", "name": "Ember Vale", "harvest": 1.25, "hunger": 1.0, "threat": 1.1, "mood_drift": 0.0, "palette": "autumn", "music": "ember"},
		{"id": "winter", "name": "Hollow Frost", "harvest": 0.6, "hunger": 1.25, "threat": 1.25, "mood_drift": -0.05, "palette": "winter", "music": "slate"}
	],
	"long_night": {
		"waves": [0, 45, 90, 135], "warband_size": [0.8, 1.0, 1.25, 1.5], "betrayal_chance": 0.25,
		"success": {"gold": 120, "food": 80, "stone": 30, "insight": 25},
		"failure": {"food_loss": 0.25, "relation_loss": 10}, "settle_once": true
	},
	"council": {
		"offices": ["steward", "warden", "envoy", "reeve"],
		"decrees": ["hold-the-line", "open-roads", "night-watch", "full-granaries", "master-craftsmen", "frontier-reach"],
		"decree_cost_insight": 20, "decree_cooldown_seconds": 300
	},
	"raid": {
		"food_cost": 20, "gold_cost": 10, "min_fighters": 2, "max_fighters": 4,
		"guard_seconds": 120, "swear_at_pop": 5
	}
}

static var _config: Dictionary = {}


# Read once, like village_moon_rules.gd. Missing keys keep their defaults; a damaged
# file never stops the game from booting.
static func config() -> Dictionary:
	if _config.is_empty():
		_config = DEFAULTS.duplicate(true)
		if FileAccess.file_exists(CONFIG_PATH):
			var file: FileAccess = FileAccess.open(CONFIG_PATH, FileAccess.READ)
			var parsed: Variant = JSON.parse_string(file.get_as_text()) if file != null else null
			if parsed is Dictionary:
				for key in parsed:
					_config[key] = parsed[key]
	return _config


static func section(name: String) -> Dictionary:
	var value: Variant = config().get(name, {})
	return value if value is Dictionary else {}


static func phases_per_season() -> int:
	return MoonRules.PHASE_COUNT


static func phase_seconds() -> float:
	return maxf(1.0, float(config().get("phase_seconds", 90.0)))


static func phase_at(cursor: int) -> int:
	return posmod(maxi(0, cursor), phases_per_season())


static func cycle_at(cursor: int) -> int:
	return maxi(0, cursor) / phases_per_season()


static func season_count() -> int:
	var seasons: Variant = config().get("seasons", [])
	return (seasons as Array).size() if seasons is Array else 0


static func season_index_at(cursor: int) -> int:
	var count: int = season_count()
	return posmod(cycle_at(cursor), count) if count > 0 else 0


static func season_at(cursor: int) -> Dictionary:
	var seasons: Variant = config().get("seasons", [])
	if not (seasons is Array) or (seasons as Array).is_empty():
		return {}
	var entry: Variant = (seasons as Array)[season_index_at(cursor)]
	return entry if entry is Dictionary else {}


# Multipliers default to 1; additive or negative fields (mood_drift) pass their own
# fallback so a missing winter entry never turns into a free harvest.
static func modifier(field: String, cursor: int, fallback: float) -> float:
	var season: Dictionary = season_at(cursor)
	if not season.has(field):
		return fallback
	return float(season[field])


static func multiplier(field: String, cursor: int) -> float:
	return modifier(field, cursor, 1.0)


# Advance a saved cursor by active seconds. The caller owns the event trigger;
# this only converts time into whole moon phases.
static func advance_cursor(cursor: int, seconds: float) -> int:
	if seconds <= 0.0:
		return maxi(0, cursor)
	var steps: int = int(floor(seconds / phase_seconds()))
	return maxi(0, cursor) + steps


# The moon's own wave multiplier, keyed by the season cursor's phase.
static func enemy_multiplier(cursor: int) -> float:
	return MoonRules.enemy_multiplier(phase_at(cursor))


static func long_night_every() -> int:
	return maxi(1, int(config().get("long_night_every_blood_moons", 4)))


# The modulo must be on the cycle: a modulo on the cursor would fire on the very
# first blood moon. cycle is zero-based, so cycle+1 = 4 is the fourth season.
static func should_long_night(cursor: int, last_cycle: int) -> bool:
	var cycle: int = cycle_at(cursor)
	var blood: int = MoonRules.clamp_phase(int(MoonRules.config().get("blood_moon_phase", 4)))
	return phase_at(cursor) == blood and (cycle + 1) % long_night_every() == 0 and last_cycle != cycle


static func long_night_config() -> Dictionary:
	return section("long_night")


static func council_config() -> Dictionary:
	return section("council")


static func raid_config() -> Dictionary:
	return section("raid")


static func council_offices() -> Array:
	var value: Variant = council_config().get("offices", [])
	return value if value is Array else []


static func decree_ids() -> Array:
	var value: Variant = council_config().get("decrees", [])
	return value if value is Array else []


static func known_office(id: String) -> bool:
	for office: Variant in council_offices():
		if str(office) == id:
			return true
	return false


static func known_decree(id: String) -> bool:
	for decree: Variant in decree_ids():
		if str(decree) == id:
			return true
	return false


static func max_decrees() -> int:
	# chronicle.json allows two doctrine slots; keep that ceiling in one place.
	return maxi(1, mini(2, decree_ids().size()))
