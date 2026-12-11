extends RefCounted

# The Realm (data only): the open world around the manor, in the spirit of a WorldBox-style sandbox.
#
# The home village stays exactly where it was, at the centre of a 512 m (256 x 256 tile) square of
# rolling hills, woods and one winding river with bridges and fishing spots. Every bit of dry land is
# buildable; slopes get stilts. Five rival settlements sit out in the realm. Each one has a population that
# grows over active play time, and every settlement claims the land around it. Where two claims
# overlap the stronger claim (radius minus distance) wins the ground, which is how borders move when
# a neighbour grows: the groundwork for taking land and fighting neighbours.
#
# Nothing here draws anything or touches the village simulation or its save. The realm layer
# (village_realm.gd) renders it, and its own small save lives beside the village save.
#
# Phone budget: the world is sized for streaming. Terrain is one low-poly mesh, trees are built per
# 64 m chunk only near the camera, and rival settlements are simulated as numbers (population,
# claim radius); only the one or two nearest the camera get models and walking people.

const SeasonRules = preload("res://scripts/game/season_rules.gd")

const VERSION: int = 4                    # v1/v2 growth+outposts, v3 trade, v4 seasons/allegiance all load
const HALF: float = 256.0                 # metres from the centre to the realm edge
const TILE: float = 2.0
const REALM_TILES: int = 256              # 512 m / 2 m tiles per side
const TREE_CHUNK: float = 64.0            # tree streaming cell, metres
const BASE_Y: float = -0.58               # just under the outskirts slab top (-0.55)
const WATER_Y: float = -1.3
const HOME_BOX: Vector2 = Vector2(42.0, 38.0)     # buildable village+expansions half-extent (m); flat inside
const HOME_CALM: Vector2 = Vector2(3.0, 55.0)     # hills fade in over this distance past HOME_BOX
const SCENERY_CLEAR: Vector2 = Vector2(44.0, 40.0)  # just past the buildable box; realm woods start at the fence
const EDGE_DROP_FROM: float = 236.0         # playable ground ends about here (camera pan limit)
# Past the realm's edge the land runs on to the horizon: foothills rise into a ring of mountains
# (scenery only), with the river's valley cutting through them, so the realm never ends in a cliff.
const OUTER_HALF: float = 720.0            # the scenery ring reaches this far from the centre
const FOOTHILLS_FROM: float = 250.0
const MOUNTAIN_HEIGHT: float = 60.0
const HILL_HEIGHT: float = 12.5           # rolling hills; slopes stay gentle enough to build on
const KNOLL_HEIGHT: float = 1.1          # small ridges and knolls over the hills
const SITE_CORE: float = 16.0             # a settlement's streets (trees and outposts keep clear)
const SITE_RIVER_CLEAR: float = 36.0      # settlements keep their streets this far from the river
# The river: one winding river crosses the whole realm (the only water apart from the sea at the
# edge). It keeps RIVER_CLEAR from home so the village is never flooded, and its banks are a
# straight slope one terrain cell wide or more, so the shoreline stays smooth on phones' 8 m grid.
const RIVER_CLEAR: float = 74.0           # closest the river line comes to the manor
const RIVER_HALF: float = 3.0             # flat bed either side of the line
const RIVER_BANK: float = 8.0             # bed up to the bank top
const RIVER_VALLEY: float = 44.0          # the valley floor rises into the hills over this
const RIVER_STEP: float = 4.0
const RIVER_WIGGLE: Vector2 = Vector2(18.0, 7.0)  # the two meanders' amplitudes, metres
const BRIDGE_WIDTH: float = 2.4
const FISH_MAX: int = 8
const FISH_SECONDS: float = 60.0          # active seconds per catch
const FISH_FOOD: int = 6                  # Food per catch from each spot on the manor's land
const FISH_DRAIN: float = 0.04            # stock a catch takes from one spot (overfishing thins it)
const FISH_RECOVER_SECONDS: float = 900.0 # a rested spot refills over this long
const HOME_COLOR := Color("d4b275")
const HOME_CLAIM_BASE: float = 52.0
const HOME_CLAIM_PER_PLOT: float = 8.0
const GROWTH_SECONDS: float = 75.0        # active seconds per new settler
const POP_CAP: int = 40
# Neighbours: relations drift with border pressure and what the manor does.
const RELATION_START: float = 50.0
const FRIENDLY_AT: float = 65.0
const HOSTILE_BELOW: float = 35.0
const PRESSURE_PER_SECOND: float = 0.05   # touching borders sour a neighbour by about 3 a minute
const DRIFT_PER_SECOND: float = 0.02      # apart, relations ease back toward the start
const HOSTILE_GROWTH: float = 1.5         # hostile neighbours spread faster
const TRADER_SECONDS: float = 90.0        # a friendly neighbour sends a trader this often
const SCOUT_SECONDS: float = 70.0         # a hostile one sends a scout
const TRADER_GIFT: Dictionary = {"gold": 10}
const GIFT_COST: Dictionary = {"gold": 40}
const GIFT_RELATION: float = 20.0
# Outposts: the manor's way to take land.
const OUTPOST_RADIUS: float = 26.0
const OUTPOST_REACH: float = 36.0         # how far past the manor's land a new outpost may stand
const OUTPOST_MAX: int = 6
const OUTPOST_COST: Dictionary = {"wood": 120, "gold": 60}
const OUTPOST_SITE_CLEAR: float = 24.0    # never inside a settlement's own streets
const OUTPOST_OVERRUN: float = 10.0       # a hostile claim this far past an outpost takes it
const DEED_RADIUS: float = 14.0           # land bought for the town: this far around the spot
const DEED_MAX: int = 40
const CLEAR_WOOD: int = 12                # wood per cleared tile: ~45s of unstaffed timber income, a reward not a farm
const CLEAR_MAX: int = 512                # saved cleared-tile deltas cap
const STUMP_SECONDS: float = 600.0        # stump shows this long after clearing
const REGROW_SECONDS: float = 1800.0      # outside home claim, forest returns after this
# Streaming expansion (slice 8): seeded outer chunks past the handcrafted realm edge.
# Content is deterministic from (seed, chunk); saves store only player-change deltas.
const STREAM_HALF: float = 512.0          # streamed world reaches this far from centre (1024 m square)
const STREAM_DELTA_MAX: int = 256         # saved outer-chunk deltas cap
const STREAM_FELLED_MAX: int = 64         # felled trees remembered per chunk
# Raids: the manor's fighters march out and fight a neighbour.
const RAID_COST: Dictionary = {"food": 20, "gold": 10}
const RAID_MIN_FIGHTERS: int = 2
const RAID_COOLDOWN: float = 120.0
const MARCH_SPEED: float = 4.0            # m/s, start at the village edge
const RAID_RELATION: float = 25.0         # starting a raid sours the target
const RAID_LOSS_RELATION: float = 15.0
const VASSAL_POP: int = 5                 # a beaten settlement this small submits
const SWEAR_AT: float = 90.0              # Unite the Vale: a neighbour this warm can be asked to swear
# Trade with friendly neighbours (the full caravan economy, values tunable here).
# Tuning constants live beside the relations they read, like RELATION_START.
const TRADE_CAPACITY: int = 40            # units moved per caravan
const TRADE_STOCK_TARGET: int = 60        # a village's comfortable stock per good
const TRADE_STOCK_FLOOR: float = 0.25     # it never sells below this share of target
const TRADE_RESTOCK_SECONDS: float = 300.0
const TRADE_DAY_SECONDS: float = 480.0    # same 8-minute day ceiling as the village
const TRADE_DAILY_CAP: int = 240          # gold-equivalent per settlement per day (playtest pending)
const TRADE_SPREAD: float = 0.4           # sell at 60%; narrows to the floor with relations
const TRADE_SPREAD_FLOOR: float = 0.2
const TITHE_SECONDS: float = 180.0        # a sworn neighbour pays this often
const GOOD_VALUE: Dictionary = {"wood": 1.0, "food": 1.2, "stone": 1.5, "gold": 1.0,
	"plate": 3.0, "frostwood": 2.5, "lumber": 2.0, "rations": 2.0}
# What each neighbour trades, keyed by faction id (kept beside FACTIONS above).
const TRADE_WARES: Dictionary = {
	"ashfen": {"sells": ["stone", "plate"], "wants": "food"},
	"briar": {"sells": ["wood", "lumber"], "wants": "gold"},
	"cinder": {"sells": ["plate", "frostwood"], "wants": "food"},
	"gallow": {"sells": ["frostwood"], "wants": "stone"},
	"thorn": {"sells": ["food", "rations"], "wants": "wood"},
}

# Exploration finds (slice 7): handcrafted-feeling shrines and ruined temples seeded into the
# realm. Tap one, leave an offering, and a blessing bends an existing system for a while;
# temples give a relic, a permanent village-wide keepsake. One blessing per shrine type;
# re-offering renews it. Discoveries persist as an additive save delta.
const BLESSING_SECONDS: float = 1200.0   # 20 active minutes per offering
const FIND_TAP_RADIUS: float = 7.0
const FINDS: Array = [
	{"id": "hearth_shrine", "kind": "shrine", "name": "Shrine of the Hearth", "blessing": "hearth",
		"offering": {"food": 20}, "distance": 78.0,
		"effect": "Hearth blessing: food workplaces yield 15% more for 20 minutes.",
		"lore": "A stone hearth in a ring of ash-blackened bricks, still warm. Someone tends this fire, or something does."},
	{"id": "grove_shrine", "kind": "shrine", "name": "Shrine of the Grove", "blessing": "grove",
		"offering": {"wood": 20}, "distance": 96.0,
		"effect": "Grove blessing: cleared forest outside your claim regrows twice as fast for 20 minutes.",
		"lore": "Standing stones grown through with roots. The carvings are leaves, and the leaves are moving."},
	{"id": "stone_shrine", "kind": "shrine", "name": "Shrine of the Stone", "blessing": "stone",
		"offering": {"stone": 15}, "distance": 118.0,
		"effect": "Stone blessing: mines and quarries yield 15% more for 20 minutes.",
		"lore": "A pick left point-down in the rock, rustless after who knows how long. The hill hums, faintly, in tune."},
	{"id": "tide_shrine", "kind": "shrine", "name": "Shrine of the Tide", "blessing": "tide",
		"offering": {"food": 15}, "distance": 140.0,
		"effect": "Tide blessing: fishing spots recover twice as fast for 20 minutes.",
		"lore": "A drowned statue on the bank, one hand raised. The river slows as it passes, out of respect or fear."},
	{"id": "ember_temple", "kind": "temple", "name": "Ruined Temple of Embers", "relic": "ember_relic",
		"offering": {"gold": 40}, "distance": 168.0,
		"effect": "Relic: the Ember Relic. Every workplace yields 5% more, for good.",
		"lore": "Roof gone, altar intact, coals that have never gone out. Take the ember; it wants a hearth, not a ruin."},
	{"id": "moonwater_temple", "kind": "temple", "name": "Ruined Temple of Moonwater", "relic": "moonwater_phial",
		"offering": {"gold": 40}, "distance": 196.0,
		"effect": "Relic: the Moonwater Phial. Every fishing catch lands 2 more Food, for good.",
		"lore": "A basin of black water reflecting a moon that is not in the sky. The phial fills itself. Do not ask how."},
]

const FACTIONS: Array = [
	{"id": "ashfen", "name": "Ashfen Hollow", "color": "b0543a"},
	{"id": "briar", "name": "Briarwatch", "color": "7c9a3c"},
	{"id": "cinder", "name": "Cinderholt", "color": "d08a2e"},
	{"id": "gallow", "name": "Gallowmere", "color": "7a64b0"},
	{"id": "thorn", "name": "Thornvale", "color": "3f8a99"},
]

const BIOME_COLORS: Dictionary = {
	"meadow": Color("5f6b33"),
	"wheat": Color("8f7d3c"),
	"forest": Color("3f4a26"),
	"rocky": Color("6d6857"),
	"shore": Color("7d745a"),
	"water": Color("2c3a3e"),
}

var seed_value: int = 7
var elapsed: float = 0.0
var revision: int = 0                     # bumps when any claim radius changes
var home_plots: int = 0
var settlements: Array[Dictionary] = []  # {id, name, color, centre: Vector2, ground: float, pop, growth,
                                          #  relation, vassal, cooldown, travel}
var outposts: Array[Dictionary] = []     # {id, pos: Vector2}
var deeds: Array[Vector2] = []           # land the manor bought outright (wild ground beside its own)
var cleared: Dictionary = {}             # "tile_x,tile_y" (2 m tiles) -> elapsed when cleared; save delta
var cleared_revision: int = 0            # bumps when cleared set changes (chunk rebuilds)
var raid: Dictionary = {}                # {site, strength, left, total, start: Vector2} while marching
var events: Array[Dictionary] = []       # for the realm layer: take_events() drains them
var bridges: Array[Dictionary] = []      # {pos: Vector2, dir: Vector2, length: float}
var fishing_spots: Array[Dictionary] = []  # {id, pos: Vector2 (bank end of the jetty), dir: Vector2 (toward the water)}
var fish_clock: float = 0.0
var fish_stock: Dictionary = {}         # spot id (String) -> 0..1 stock; additive save delta
# v4: the season wheel rides the moon's phase counter. All values are active-time only.
var season_cursor: int = 0
var season_cycle: int = 0
var last_long_night_cycle: int = -1        # -1 means no Long Night has fired yet
var long_night_settled: bool = false
var allegiance: Dictionary = {}            # {offices, decrees, cooldowns, loyalty}
var raid_mission: Dictionary = {}          # a playable neighbour raid, while one is in flight
var finds: Array[Dictionary] = []          # seeded shrines/temples {id, kind, name, pos, ...} from FINDS
var finds_found: Dictionary = {}           # find id -> elapsed when first offered at; additive save delta
var blessings: Dictionary = {}             # blessing id -> elapsed when it fades; additive save delta
var relics: Array[String] = []             # relic ids kept at the manor; additive save delta
var stream_deltas: Dictionary = {}         # "cx,cz" -> {visited, felled:{index:at}}; additive save delta
var stream_revision: int = 0               # bumps when outer deltas change (chunk rebuilds)
var long_night: Dictionary = {}            # {cycle, wave, start_elapsed, next_at, active}
var _next_outpost: int = 1
var _elev := FastNoiseLite.new()
var _moist := FastNoiseLite.new()
var _river_axis: Vector2 = Vector2.RIGHT  # the river runs along this, meandering across it
var _river_from: float = 0.0              # along-axis position of the first river sample
var _river_line := PackedFloat32Array()   # across-axis offset of the river line every RIVER_STEP


func generate(new_seed: int) -> void:
	seed_value = new_seed
	elapsed = 0.0
	_setup_noise()
	settlements.clear()
	outposts.clear()
	deeds.clear()
	cleared.clear()
	cleared_revision += 1
	raid = {}
	events.clear()
	_next_outpost = 1
	fish_clock = 0.0
	fish_stock.clear()
	season_cursor = 0
	season_cycle = 0
	last_long_night_cycle = -1
	long_night_settled = false
	raid_mission = {}
	long_night = {}
	finds.clear()
	finds_found.clear()
	blessings.clear()
	relics.clear()
	stream_deltas.clear()
	stream_revision += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = new_seed * 7919 + 13
	_setup_river(rng)
	var turn: float = rng.randf_range(0.0, TAU)
	for index in FACTIONS.size():
		var faction: Dictionary = FACTIONS[index]
		var angle: float = turn + TAU * float(index) / float(FACTIONS.size()) + rng.randf_range(-0.25, 0.25)
		# The nearest neighbour is close enough to spot from home when zoomed out; the rest are farther.
		var distance: float = 92.0 + float((index * 3) % FACTIONS.size()) * 26.0 + rng.randf_range(0.0, 10.0)
		var centre: Vector2 = _dry_spot(angle, distance)
		settlements.append({
			"id": faction["id"], "name": faction["name"], "color": Color(faction["color"]),
			"centre": centre, "ground": maxf(_raw_height(centre.x, centre.y), 0.25),
			"pop": 6 + rng.randi_range(0, 8), "growth": 0.0,
			"relation": RELATION_START + rng.randf_range(-8.0, 8.0), "vassal": false, "cooldown": 0.0,
			"travel": rng.randf_range(0.0, 40.0),
			"stock": _fresh_stock(faction["id"]), "order": {"mode": "", "resource": "", "qty": 0},
			"traded": 0.0, "trade_day": 0, "restock": 0.0, "tithe": 0.0,
		})
	_place_bridges()
	_place_fishing_spots()
	_place_finds()
	allegiance = _fresh_allegiance()
	revision += 1


func _setup_noise() -> void:
	_elev.noise_type = FastNoiseLite.TYPE_PERLIN
	_elev.seed = seed_value
	_elev.frequency = 0.006
	_elev.fractal_type = FastNoiseLite.FRACTAL_FBM
	_elev.fractal_octaves = 3
	_moist.noise_type = FastNoiseLite.TYPE_PERLIN
	_moist.seed = seed_value + 101
	_moist.frequency = 0.012
	_moist.fractal_type = FastNoiseLite.FRACTAL_FBM
	_moist.fractal_octaves = 2


# Walks outward along a bearing until the ground is dry and inside the realm.
func _dry_spot(angle: float, distance: float) -> Vector2:
	var direction := Vector2(cos(angle), sin(angle))
	var best: Vector2 = direction * distance
	for step in 12:
		var spot: Vector2 = direction * (distance + float(step) * 8.0)
		if absf(spot.x) > HALF - 40.0 or absf(spot.y) > HALF - 40.0:
			break
		if _raw_height(spot.x, spot.y) > 0.25 and river_distance(spot.x, spot.y) > SITE_RIVER_CLEAR:
			return spot
		best = spot
	return best


# --- Ground -------------------------------------------------------------------------------------

# Rolling hills with flat meadows between them, never below the waterline: every bit of dry land
# can take a building (slopes get stilts). Calm near home so the village diorama looks as before.
func _land_height(x: float, z: float) -> float:
	var t: float = _elev.get_noise_2d(x, z) + 0.12
	var hill: float = (t + sqrt(t * t + 0.004)) * 0.5   # a soft max(t, 0): meadows meet hills smoothly
	# Knolls and low ridges ride on the big hills (and rumple the meadows a little), so the land
	# reads as rolling country from above rather than a few smooth domes.
	var bump: float = _moist.get_noise_2d(x * 1.9 + 300.0, z * 1.9 - 170.0)
	var ridge: float = 1.0 - minf(bump * bump * 4.0, 1.0)   # rounded crests where the noise crosses zero
	var knolls: float = ridge * ridge * (0.6 + hill * 1.2) * KNOLL_HEIGHT
	return (0.3 + hill * HILL_HEIGHT + knolls) * home_calm(x, z)


# 0 over the buildable village box (the grid stays perfectly flat), rising to
# 1 HOME_CALM.y metres past its fence: hills and knolls now start right where
# building stops instead of a radial 62-100 m away, so the town sits in
# rolling country rather than on a flat disc. Box distance, not radius, so
# expansion-plot corners stay flat too.
func home_calm(x: float, z: float) -> float:
	var outside := Vector2(maxf(absf(x) - HOME_BOX.x, 0.0), maxf(absf(z) - HOME_BOX.y, 0.0))
	return smoothstep(HOME_CALM.x, HOME_CALM.y, outside.length())


# Woodland moisture in -1..1 (the same field that places the forests), for scenery placement.
func woodland(x: float, z: float) -> float:
	return _moist.get_noise_2d(x, z)


# Height above BASE_Y: the land, the river cut through it, and the drop to the sea at the edge.
func _raw_height(x: float, z: float) -> float:
	var h: float = _land_height(x, z)
	var d: float = river_distance(x, z)
	if d < RIVER_HALF + RIVER_BANK + RIVER_VALLEY:
		var water: float = WATER_Y - BASE_Y
		var bed: float = water - 0.9
		var bank: float = water + 0.5
		if d <= RIVER_HALF:
			h = bed
		elif d <= RIVER_HALF + RIVER_BANK:
			h = lerpf(bed, bank, (d - RIVER_HALF) / RIVER_BANK)
		else:
			h = lerpf(bank, maxf(h, bank), smoothstep(RIVER_HALF + RIVER_BANK, RIVER_HALF + RIVER_BANK + RIVER_VALLEY, d))
	var edge: float = maxf(absf(x), absf(z))
	if edge > FOOTHILLS_FROM:
		h += _mountains(x, z, edge, river_distance(x, z, 96.0))
	return h


# Scenery past the edge: a rise that grows with distance, rumpled into ridges and peaks, held
# low along the river so it leaves through a valley.
func _mountains(x: float, z: float, edge: float, river: float) -> float:
	var rise: float = smoothstep(FOOTHILLS_FROM - 10.0, FOOTHILLS_FROM + 170.0, edge)
	var ridges: float = 1.0 - absf(_elev.get_noise_2d(x * 0.55 + 911.0, z * 0.55 - 377.0))
	var peaks: float = 0.45 + ridges * ridges * 0.75 + _moist.get_noise_2d(x * 0.7, z * 0.7) * 0.25
	var valley: float = smoothstep(RIVER_HALF + RIVER_BANK + 6.0, 90.0, river)
	return rise * (0.35 + rise * 0.65) * MOUNTAIN_HEIGHT * peaks * valley + smoothstep(FOOTHILLS_FROM, FOOTHILLS_FROM + 60.0, edge) * 2.0 * valley


# World Y of the ground at (x, z), metres. Settlements are no longer levelled: their buildings
# stand on footings or stilts where the ground slopes.
func height_at(x: float, z: float) -> float:
	return BASE_Y + _raw_height(x, z)


func is_water(x: float, z: float) -> bool:
	return height_at(x, z) < WATER_Y


# Where people walk: bridge decks over the river, otherwise the ground, wading at most knee deep.
func walk_height(x: float, z: float) -> float:
	var deck: float = bridge_deck_at(x, z)
	if not is_nan(deck):
		return deck
	return maxf(height_at(x, z), WATER_Y - 0.4)


func biome_at(x: float, z: float) -> String:
	return _biome_for(x, z, height_at(x, z))


# biome_at with the ground height already known (height_at is the costly part).
func _biome_for(x: float, z: float, y: float) -> String:
	if y < WATER_Y:
		return "water"
	if y < WATER_Y + 0.3:
		return "shore"
	var m: float = _moist.get_noise_2d(x, z)
	if m > 0.18:
		return "forest"
	if _elev.get_noise_2d(x, z) > 0.42:
		return "rocky"
	if m < -0.22:
		return "wheat"
	return "meadow"


# Ground colour, blended rather than banded: meadow, wheat and woodland floor by moisture,
# sun-bleached hilltops, bare earth and stone on the steeper slopes, mud and sand down to the
# water, and a little patchiness so open country never reads as one flat wash. slope is
# rise over run, from the terrain normals. Callers that already know height_at(x, z) pass it as y.
func ground_color(x: float, z: float, slope: float = 0.0, y: float = NAN) -> Color:
	if is_nan(y):
		y = height_at(x, z)
	if y < WATER_Y:
		return BIOME_COLORS["water"]
	var m: float = _moist.get_noise_2d(x, z)
	var colour: Color = BIOME_COLORS["meadow"]
	colour = colour.lerp(BIOME_COLORS["wheat"], 1.0 - smoothstep(-0.32, -0.12, m))
	colour = colour.lerp(BIOME_COLORS["forest"], smoothstep(0.08, 0.26, m))
	var h: float = y - BASE_Y
	# Elevation bands (2026-12-09 map update): hollows keep the dark moss,
	# mid slopes bleach toward dry grass, high crests turn to dry gold.
	colour = colour.lerp(Color("4f5a2c"), (1.0 - smoothstep(0.5, 3.0, h)) * 0.30)
	colour = colour.lerp(Color("8c8452"), smoothstep(3.0, 10.0, h) * 0.4)
	colour = colour.lerp(Color("a39463"), smoothstep(10.0, 18.0, h) * 0.25)
	var stony: float = smoothstep(0.14, 0.32, slope) * 0.65 + smoothstep(0.4, 0.58, _elev.get_noise_2d(x, z)) * 0.5
	colour = colour.lerp(BIOME_COLORS["rocky"], clampf(stony, 0.0, 0.8))
	var above: float = y - WATER_Y
	if above < 0.7:
		colour = colour.lerp(BIOME_COLORS["shore"], 1.0 - smoothstep(0.25, 0.7, above))
		colour = colour.lerp(Color("4a4130"), 1.0 - smoothstep(0.0, 0.22, above))
	var shade: float = _moist.get_noise_2d(x * 3.1, z * 3.1) * 0.06 + _elev.get_noise_2d(x * 7.3, z * 7.3) * 0.035
	return Color(colour.r + shade, colour.g + shade, colour.b + shade * 0.6)


# --- River --------------------------------------------------------------------------------------

# The river line in its own frame: along the axis it crosses the realm; across it, two meanders
# add up around an offset that keeps it RIVER_CLEAR from the manor at its closest.
func _setup_river(rng: RandomNumberGenerator) -> void:
	_river_axis = Vector2.from_angle(rng.randf_range(0.0, TAU))
	var side: float = -1.0 if rng.randf() < 0.5 else 1.0
	var offset: float = side * (RIVER_CLEAR + RIVER_WIGGLE.x + RIVER_WIGGLE.y)
	var wave_a: float = TAU / rng.randf_range(190.0, 240.0)
	var wave_b: float = TAU / rng.randf_range(70.0, 95.0)
	var phase_a: float = rng.randf_range(0.0, TAU)
	var phase_b: float = rng.randf_range(0.0, TAU)
	var reach: float = OUTER_HALF * 1.45   # the river runs on through the scenery ring
	_river_from = -reach
	var count: int = int(reach * 2.0 / RIVER_STEP) + 1
	_river_line.resize(count)
	for index in count:
		var along: float = _river_from + float(index) * RIVER_STEP
		_river_line[index] = offset + sin(along * wave_a + phase_a) * RIVER_WIGGLE.x + sin(along * wave_b + phase_b) * RIVER_WIGGLE.y
	# A meander leaning toward home can bring the line closer than its offset; push it back out.
	for attempt in 6:
		var closest: float = river_distance(0.0, 0.0)
		if closest >= RIVER_CLEAR:
			break
		for index in count:
			_river_line[index] += side * (RIVER_CLEAR - closest + 1.0)


func _river_frame(x: float, z: float) -> Vector2:
	var across := Vector2(-_river_axis.y, _river_axis.x)
	var p := Vector2(x, z)
	return Vector2(p.dot(_river_axis), p.dot(across))


func _river_world(along: float, across: float) -> Vector2:
	return _river_axis * along + Vector2(-_river_axis.y, _river_axis.x) * across


# Point on the river line at sample index (world metres).
func river_point(index: int) -> Vector2:
	index = clampi(index, 0, _river_line.size() - 1)
	return _river_world(_river_from + float(index) * RIVER_STEP, _river_line[index])


func river_samples() -> int:
	return _river_line.size()


# Metres from (x, z) to the river line. Far from the river a cheap bound answers without the
# segment search (the meanders never turn more than about 50 degrees off the axis).
func river_distance(x: float, z: float, limit: float = RIVER_HALF + RIVER_BANK + RIVER_VALLEY + 4.0) -> float:
	if _river_line.is_empty():
		return INF
	var f: Vector2 = _river_frame(x, z)
	var i: int = clampi(int(floor((f.x - _river_from) / RIVER_STEP)), 0, _river_line.size() - 2)
	var rough: float = absf(f.y - _river_line[i])
	if rough * 0.6 > limit:
		return rough * 0.6
	var span: int = ceili(minf(rough, limit) / RIVER_STEP) + 1
	var best: float = INF
	for k in range(maxi(i - span, 0), mini(i + span, _river_line.size() - 2) + 1):
		var a := Vector2(_river_from + float(k) * RIVER_STEP, _river_line[k])
		var b := Vector2(a.x + RIVER_STEP, _river_line[k + 1])
		var ab: Vector2 = b - a
		var t: float = clampf((f - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		best = minf(best, f.distance_to(a + ab * t))
	return best


# Unit vector across the river at the line point nearest (x, z), pointing toward (x, z)'s side.
func river_side(x: float, z: float) -> Vector2:
	var f: Vector2 = _river_frame(x, z)
	var i: int = clampi(int(floor((f.x - _river_from) / RIVER_STEP)), 0, _river_line.size() - 2)
	var tangent := Vector2(RIVER_STEP, _river_line[i + 1] - _river_line[i]).normalized()
	var normal := Vector2(-tangent.y, tangent.x)
	if (f - Vector2(_river_from + float(i) * RIVER_STEP, _river_line[i])).dot(normal) < 0.0:
		normal = -normal
	return _river_world(normal.x, normal.y)


# Bridges carry the roads from the manor to each neighbour over the river, so traders, scouts and
# the warband cross dry-shod (anyone else wades). One bridge per crossing; near ones are shared.
func _place_bridges() -> void:
	bridges.clear()
	for site: Dictionary in settlements:
		var to: Vector2 = site["centre"]
		var from: Vector2 = to.normalized() * 40.0
		var heading: Vector2 = (to - from).normalized()
		var length: float = from.distance_to(to)
		var wet_from: float = -1.0
		var wet_to: float = -1.0
		var step: float = 0.5
		var along: float = 0.0
		while along <= length:
			var p: Vector2 = from + heading * along
			if height_at(p.x, p.y) < WATER_Y + 0.15:
				if wet_from < 0.0:
					wet_from = along
				wet_to = along
			elif wet_from >= 0.0:
				break
			along += step
		if wet_from < 0.0:
			continue
		var middle: Vector2 = from + heading * (wet_from + wet_to) * 0.5
		var shared: bool = false
		for bridge: Dictionary in bridges:
			if (bridge["pos"] as Vector2).distance_to(middle) < 24.0:
				shared = true
		if not shared:
			bridges.append({"pos": middle, "dir": heading, "length": wet_to - wet_from + 5.0})


# Deck height at (x, z), or NAN off every bridge. The deck arches a little over the water.
func bridge_deck_at(x: float, z: float) -> float:
	for bridge: Dictionary in bridges:
		var offset: Vector2 = Vector2(x, z) - (bridge["pos"] as Vector2)
		var dir: Vector2 = bridge["dir"]
		var along: float = offset.dot(dir)
		var half: float = float(bridge["length"]) * 0.5
		if absf(along) <= half and absf(offset.dot(Vector2(-dir.y, dir.x))) <= BRIDGE_WIDTH * 0.5:
			var t: float = along / half
			return WATER_Y + 0.5 + 0.45 * (1.0 - t * t)
	return NAN


# Fishing spots: little jetties along the banks, nearest the manor first, never at a bridge or in
# a neighbour's streets. Any on the manor's land feed it (see advance).
func _place_fishing_spots() -> void:
	fishing_spots.clear()
	var found: Array[Dictionary] = []
	var side: float = 1.0
	var index: int = 6
	while index < _river_line.size() - 6:
		var line: Vector2 = river_point(index)
		var tangent: Vector2 = (river_point(index + 1) - river_point(index - 1)).normalized()
		var normal: Vector2 = Vector2(-tangent.y, tangent.x) * side
		var pos: Vector2 = line + normal * (RIVER_HALF + RIVER_BANK * 0.82)
		index += 14
		side = -side
		if absf(pos.x) > HALF - 24.0 or absf(pos.y) > HALF - 24.0 or is_water(pos.x, pos.y):
			continue
		if _near_site(pos.x, pos.y, SITE_CORE + 8.0):
			continue
		var clear: bool = true
		for bridge: Dictionary in bridges:
			if (bridge["pos"] as Vector2).distance_to(pos) < 26.0:
				clear = false
		if clear:
			found.append({"pos": pos, "dir": -normal})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["pos"] as Vector2).length() < (b["pos"] as Vector2).length())
	for spot_index in mini(found.size(), FISH_MAX):
		var spot: Dictionary = found[spot_index]
		spot["id"] = spot_index + 1
		fishing_spots.append(spot)


func fishing_spot(id: int) -> Dictionary:
	for spot: Dictionary in fishing_spots:
		if int(spot["id"]) == id:
			return spot
	return {}


# Fishing spots on the manor's land right now (its village, outposts and sworn neighbours).
func home_fishing_spots() -> int:
	var all_claims: Array[Dictionary] = claims()
	var count: int = 0
	for spot: Dictionary in fishing_spots:
		var pos: Vector2 = spot["pos"]
		if _owner_from(all_claims, pos) == "home":
			count += 1
	return count

# --- Regeneration trio: one honest resting/recovering language ----------------
func fish_stock_of(id: int) -> float:
	return clampf(float(fish_stock.get(str(id), 1.0)), 0.0, 1.0)


func fish_factor(id: int) -> float:
	return 0.5 + 0.5 * fish_stock_of(id)   # a thinned spot still feeds, just less


func fish_state(id: int) -> Dictionary:
	var stock: float = fish_stock_of(id)
	if stock >= 0.66:
		return {"state": "thriving", "label": "Thriving — the river is generous here.", "stock": stock}
	if stock >= 0.33:
		return {"state": "recovering", "label": "Recovering — catches are thinning; rest helps.", "stock": stock}
	return {"state": "resting", "label": "Resting — overfished for now; let the spot recover.", "stock": stock}


# Cleared ground: permanent inside the claim; outside it rests (stump), then
# recovers (sapling), then the forest returns. Seconds left is honest.
func forest_state(pos: Vector2) -> Dictionary:
	if not is_cleared(pos):
		return {"state": "standing", "label": "Standing forest.", "seconds_left": 0.0}
	var age: float = elapsed - float(cleared[_tile_key(tile_of(pos))])
	if owner_at(pos.x, pos.y) == "home":
		return {"state": "cleared", "label": "Cleared for good — inside your claim.", "seconds_left": 0.0}
	if age < STUMP_SECONDS:
		return {"state": "resting", "label": "Resting — a stump remains; saplings in ~%d min." % int(ceil((STUMP_SECONDS - age) / 60.0)), "seconds_left": regrow_seconds() - age}
	return {"state": "recovering", "label": "Recovering — saplings up; forest returns in ~%d min." % int(ceil((regrow_seconds() - age) / 60.0)), "seconds_left": regrow_seconds() - age}



# Moves a point that ended up in the river (an old save's outpost) out to the nearest dry bank.
func dry_ground_near(pos: Vector2) -> Vector2:
	if not is_water(pos.x, pos.y):
		return pos
	var out: Vector2 = river_side(pos.x, pos.y)
	for step in 30:
		var spot: Vector2 = pos + out * float(step + 1)
		if not is_water(spot.x, spot.y):
			return spot + out * 2.0
	return pos


# --- Territory ----------------------------------------------------------------------------------

func home_radius() -> float:
	return HOME_CLAIM_BASE + HOME_CLAIM_PER_PLOT * float(home_plots)


func claim_radius(site: Dictionary) -> float:
	return 20.0 + sqrt(float(site["pop"])) * 5.5


# Every claim on the land: {owner, centre, radius}. The manor's village, its outposts and any
# settlement that has submitted all claim for "home".
func claims() -> Array[Dictionary]:
	var result: Array[Dictionary] = [{"owner": "home", "centre": Vector2.ZERO, "radius": home_radius()}]
	for outpost: Dictionary in outposts:
		result.append({"owner": "home", "centre": outpost["pos"], "radius": OUTPOST_RADIUS})
	for deed: Vector2 in deeds:
		result.append({"owner": "home", "centre": deed, "radius": DEED_RADIUS})
	for site: Dictionary in settlements:
		result.append({"owner": "home" if bool(site["vassal"]) else str(site["id"]), "centre": site["centre"], "radius": claim_radius(site)})
	return result


# "home", a settlement id, or "" for wild land. The strongest claim (radius minus distance) wins.
func owner_at(x: float, z: float) -> String:
	return _owner_from(claims(), Vector2(x, z))


func _owner_from(all_claims: Array[Dictionary], point: Vector2) -> String:
	var best: String = ""
	var best_margin: float = 0.0
	for claim: Dictionary in all_claims:
		var margin: float = float(claim["radius"]) - (claim["centre"] as Vector2).distance_to(point)
		if margin > best_margin:
			best = str(claim["owner"])
			best_margin = margin
	return best


# Faster owner lookups for many points (the ground repaint): the same rule as _owner_from, with
# the claims gathered once into flat arrays so the per-vertex loop does no Dictionary lookups.
func owners_at(points: PackedVector3Array) -> Array[String]:
	var all_claims: Array[Dictionary] = claims()
	var centres := PackedVector2Array()
	var radii := PackedFloat64Array()
	var names: Array[String] = []
	for claim: Dictionary in all_claims:
		centres.append(claim["centre"])
		radii.append(float(claim["radius"]))
		names.append(str(claim["owner"]))
	var count: int = centres.size()
	var result: Array[String] = []
	result.resize(points.size())
	for index in points.size():
		var point := Vector2(points[index].x, points[index].z)
		var best: int = -1
		var best_margin: float = 0.0
		for c in count:
			var margin: float = radii[c] - centres[c].distance_to(point)
			if margin > best_margin:
				best = c
				best_margin = margin
		result[index] = names[best] if best >= 0 else ""
	return result


func owner_color(owner: String) -> Color:
	if owner == "home":
		return HOME_COLOR
	var site: Dictionary = settlement(owner)
	return site.get("color", Color.WHITE)


# --- Neighbours ---------------------------------------------------------------------------------

func attitude(site: Dictionary) -> String:
	if bool(site["vassal"]):
		return "sworn"
	if float(site["relation"]) >= FRIENDLY_AT:
		return "friendly"
	if float(site["relation"]) < HOSTILE_BELOW:
		return "hostile"
	return "wary"


func _touches_home(site: Dictionary) -> bool:
	var reach: float = claim_radius(site)
	for claim: Dictionary in claims():
		if claim["owner"] == "home" and (claim["centre"] as Vector2).distance_to(site["centre"]) < reach + float(claim["radius"]):
			return true
	return false


func _shift_relation(site: Dictionary, amount: float) -> void:
	var before: String = attitude(site)
	site["relation"] = clampf(float(site["relation"]) + amount, 0.0, 100.0)
	var after: String = attitude(site)
	if after != before:
		events.append({"kind": "attitude", "site": site["id"], "attitude": after})


# Gifts buy goodwill; the caller pays GIFT_COST first.
func send_gift(id: String) -> bool:
	var site: Dictionary = settlement(id)
	if site.is_empty() or bool(site["vassal"]):
		return false
	_shift_relation(site, GIFT_RELATION * float(council_effects()["gift"]))
	return true


# Unite the Vale (Act XI): a neighbour won over by gifts can swear to the manor, as one beaten in war does.
func swear_cost(site: Dictionary) -> Dictionary:
	return {"gold": 150 + int(site["pop"]) * 20, "food": 100 + int(site["pop"]) * 10}


func swear_reason(id: String) -> String:
	var site: Dictionary = settlement(id)
	if site.is_empty():
		return "Unknown settlement."
	if bool(site["vassal"]):
		return "%s is already sworn to the manor." % site["name"]
	if float(site["relation"]) < SWEAR_AT:
		return "Warm %s to %d goodwill first (now %d)." % [site["name"], int(SWEAR_AT), int(float(site["relation"]))]
	return ""


# The caller pays swear_cost first.
func swear(id: String) -> bool:
	if not swear_reason(id).is_empty():
		return false
	var site: Dictionary = settlement(id)
	site["vassal"] = true
	site["relation"] = RELATION_START
	revision += 1
	events.append({"kind": "sworn", "site": id})
	return true


func sworn_count() -> int:
	var count: int = 0
	for site: Dictionary in settlements:
		if bool(site["vassal"]):
			count += 1
	return count


func take_events() -> Array[Dictionary]:
	var drained: Array[Dictionary] = events.duplicate()
	events.clear()
	return drained


# --- Outposts -----------------------------------------------------------------------------------

func outpost_reason(pos: Vector2) -> String:
	if outposts.size() >= OUTPOST_MAX:
		return "The manor can hold %d outposts." % OUTPOST_MAX
	if absf(pos.x) > HALF - 12.0 or absf(pos.y) > HALF - 12.0:
		return "Too close to the edge of the realm."
	if is_water(pos.x, pos.y):
		return "An outpost needs dry ground."
	if pos.length() < home_radius() * 0.6:
		return "The manor already holds this ground."
	for site: Dictionary in settlements:
		if (site["centre"] as Vector2).distance_to(pos) < OUTPOST_SITE_CLEAR:
			return "That is %s's own streets." % site["name"]
	var near_home: bool = false
	for claim: Dictionary in claims():
		if claim["owner"] == "home" and (claim["centre"] as Vector2).distance_to(pos) <= float(claim["radius"]) + OUTPOST_REACH:
			near_home = true
	if not near_home:
		return "Too far from the manor's land. Build outward step by step."
	return ""


# The caller pays OUTPOST_COST first.
func found_outpost(pos: Vector2) -> bool:
	if not outpost_reason(pos).is_empty():
		return false
	outposts.append({"id": _next_outpost, "pos": pos})
	_next_outpost += 1
	revision += 1
	# Planting a flag on someone's land is noticed.
	var holder: String = _owner_from(_site_claims(), pos)
	if holder != "":
		_shift_relation(settlement(holder), -10.0)
	return true


# --- Buying land ----------------------------------------------------------------------------------

# Wild ground beside the manor's own can be bought outright; a neighbour's land has to be fought for
# (or won over) instead. Each parcel costs a little more than the last.
func deed_cost() -> Dictionary:
	var count: int = deeds.size()
	return {"gold": 50 + 25 * count, "wood": 40 + 20 * count}


# Why the land at pos cannot be bought, or "". all_claims may be passed in for many lookups.
func deed_reason(pos: Vector2, all_claims: Array[Dictionary] = []) -> String:
	if all_claims.is_empty():
		all_claims = claims()
	if deeds.size() >= DEED_MAX:
		return "The manor has bought all the land it can hold."
	if absf(pos.x) > EDGE_DROP_FROM - 8.0 or absf(pos.y) > EDGE_DROP_FROM - 8.0:
		return "Too far out."
	if is_water(pos.x, pos.y):
		return "The river runs here."
	var owner: String = _owner_from(all_claims, pos)
	if owner == "home":
		return "The manor holds this land already."
	if owner != "":
		return "%s holds this land. Take it by force, or win them over." % str(settlement(owner).get("name", "A neighbour"))
	for claim: Dictionary in all_claims:
		if claim["owner"] == "home" and (claim["centre"] as Vector2).distance_to(pos) <= float(claim["radius"]) + DEED_RADIUS * 0.8:
			return ""
	return "Buy land next to the manor's own, step by step."


# The caller pays deed_cost() first.
func buy_deed(pos: Vector2) -> bool:
	if not deed_reason(pos).is_empty():
		return false
	deeds.append(pos)
	revision += 1
	return true


func _site_claims() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for site: Dictionary in settlements:
		if not bool(site["vassal"]):
			result.append({"owner": str(site["id"]), "centre": site["centre"], "radius": claim_radius(site)})
	return result


# --- Raids --------------------------------------------------------------------------------------

func raid_reason(id: String, fighters: int) -> String:
	var site: Dictionary = settlement(id)
	if site.is_empty():
		return "Unknown settlement."
	if bool(site["vassal"]):
		return "%s is already sworn to the manor." % site["name"]
	if not raid.is_empty():
		return "The warband is already marching."
	if float(site["cooldown"]) > 0.0:
		return "%s is still on guard (%ds)." % [site["name"], ceili(float(site["cooldown"]))]
	if fighters < RAID_MIN_FIGHTERS:
		return "Raise at least %d fighters first." % RAID_MIN_FIGHTERS
	return ""


# The caller pays RAID_COST first. strength is the warband's combined fighter levels.
func start_raid(id: String, fighters: int, strength: int) -> bool:
	if not raid_reason(id, fighters).is_empty():
		return false
	var site: Dictionary = settlement(id)
	var target: Vector2 = site["centre"]
	var start: Vector2 = target.normalized() * 40.0
	var total: float = maxf(start.distance_to(target) / MARCH_SPEED, 1.0)
	raid = {"site": id, "strength": strength, "fighters": fighters, "left": total, "total": total, "start": start}
	_shift_relation(site, -RAID_RELATION)
	return true


# 0 at the village edge .. 1 at the target.
func raid_progress() -> float:
	if raid.is_empty():
		return 0.0
	return clampf(1.0 - float(raid["left"]) / maxf(float(raid["total"]), 0.001), 0.0, 1.0)


func defence_of(site: Dictionary) -> float:
	return float(site["pop"]) * 1.6 + float(tier_of(site)) * 4.0


func _resolve_raid() -> void:
	var site: Dictionary = settlement(str(raid["site"]))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 31 + int(elapsed * 10.0)
	var attack: float = float(raid["strength"]) * 4.0 * rng.randf_range(0.8, 1.25)
	var won: bool = attack > defence_of(site)
	site["cooldown"] = RAID_COOLDOWN
	if won:
		var lost: int = maxi(3, int(site["pop"]) / 4)
		var loot: Dictionary = {"gold": 25 + int(site["pop"]) * 3, "food": 15 + int(site["pop"]) * 2}
		site["pop"] = maxi(1, int(site["pop"]) - lost)
		var sworn: bool = int(site["pop"]) <= VASSAL_POP
		if sworn:
			site["vassal"] = true
			site["relation"] = RELATION_START
		events.append({"kind": "raid_won", "site": site["id"], "loot": loot, "sworn": sworn})
		revision += 1
	else:
		_shift_relation(site, -RAID_LOSS_RELATION)
		events.append({"kind": "raid_lost", "site": site["id"]})
	raid = {}


# A playable raid replaces the old "resolve on arrival" column with a fight on the
# Frontier battle map. The supplies are paid by the game layer before this is called.
func playable_raid_reason(id: String, fighters: int) -> String:
	var why: String = raid_reason(id, fighters)
	if not why.is_empty():
		return why
	if not raid_mission.is_empty():
		return "A warband is already engaged."
	return ""


func start_playable_raid(id: String, fighters: int, strength: int, battle: Dictionary) -> bool:
	if not playable_raid_reason(id, fighters).is_empty():
		return false
	var site: Dictionary = settlement(id)
	var start: Vector2 = (site["centre"] as Vector2).normalized() * 40.0
	raid_mission = {"site": id, "fighters": fighters, "strength": strength,
		"stage": "battle", "left": 60.0, "total": 60.0, "x": start.x, "z": start.y,
		"battle": battle.duplicate(true)}
	_shift_relation(site, -RAID_RELATION)
	return true


# The battle view calls this once with its own outcome. The old raid settle rule is
# reused for loot, population loss, vassalage and the guard timer, so playable and
# arrival-resolved raids cannot drift apart.
func resolve_playable_raid(status: String) -> Dictionary:
	if raid_mission.is_empty() or str(raid_mission.get("stage", "")) != "battle" or not raid.is_empty():
		return {}
	var id: String = str(raid_mission["site"])
	var fighters: int = int(raid_mission.get("fighters", 2))
	raid_mission = {}
	var site: Dictionary = settlement(id)
	if status == "withdrawn":
		site["cooldown"] = RAID_COOLDOWN
		_shift_relation(site, -RAID_LOSS_RELATION)
		events.append({"kind": "raid_lost", "site": id})
		return {"site": id, "won": false, "withdrawn": true, "loot": {}}
	var won: bool = status == "won"
	# The battle decides the winner; the temporary march only drives the shared math.
	var target: Vector2 = site["centre"]
	var start: Vector2 = target.normalized() * 40.0
	raid = {"site": id, "strength": 100000 if won else 0, "fighters": fighters,
		"left": 0.0, "total": 1.0, "start": start}
	var before: int = events.size()
	_resolve_raid()
	var settled: Dictionary = {}
	for index: int in range(before, events.size()):
		var event: Dictionary = events[index]
		if str(event.get("site", "")) == id and str(event.get("kind", "")).begins_with("raid_"):
			settled = event
	var loot: Dictionary = settled.get("loot", {})
	return {"site": id, "won": won, "withdrawn": false, "loot": loot,
		"sworn": bool(settled.get("sworn", false))}


func settlement(id: String) -> Dictionary:
	for site: Dictionary in settlements:
		if site["id"] == id:
			return site
	return {}


func set_home_plots(count: int) -> void:
	if count != home_plots:
		home_plots = count
		revision += 1


# --- Growth -------------------------------------------------------------------------------------

# Active time only: the caller skips this while the village is paused. Returns true when borders moved.
func advance(seconds: float) -> bool:
	elapsed += seconds
	# The season wheel is active time only, like every other realm clock. The caller
	# skips advance() while paused, so closed time can never move the calendar.
	var before_cursor: int = season_cursor
	season_cursor = SeasonRules.advance_cursor(season_cursor, seconds)
	season_cycle = SeasonRules.cycle_at(season_cursor)
	_advance_council(seconds)
	var season_threat: float = SeasonRules.multiplier("threat", season_cursor) * float(council_effects()["threat"])
	var season_drift: float = SeasonRules.modifier("mood_drift", season_cursor, 0.0)
	var moved: bool = false
	for site: Dictionary in settlements:
		site["cooldown"] = maxf(0.0, float(site["cooldown"]) - seconds)
		site["restock"] = float(site["restock"]) + seconds
		if float(site["restock"]) >= TRADE_RESTOCK_SECONDS:
			site["restock"] = 0.0
			_restock(site)
		var trade_day: int = int(elapsed / TRADE_DAY_SECONDS)
		if trade_day != int(site["trade_day"]):
			site["trade_day"] = trade_day
			site["traded"] = 0.0
		if bool(site["vassal"]):
			site["tithe"] = float(site["tithe"]) + seconds
			if float(site["tithe"]) >= TITHE_SECONDS:
				site["tithe"] = 0.0
				events.append({"kind": "tithe", "site": site["id"], "loot": _tithe_loot(site)})
		if not bool(site["vassal"]):
			if _touches_home(site):
				_shift_relation(site, (-PRESSURE_PER_SECOND * season_threat + season_drift) * seconds)
			else:
				var gap: float = RELATION_START - float(site["relation"])
				var ease: float = clampf(gap, -DRIFT_PER_SECOND * seconds, DRIFT_PER_SECOND * seconds)
				_shift_relation(site, ease + season_drift * seconds)
			var mood: String = attitude(site)
			site["travel"] = float(site["travel"]) + seconds
			if mood == "friendly" and float(site["travel"]) >= TRADER_SECONDS:
				site["travel"] = 0.0
				events.append({"kind": "trader", "site": site["id"]})
			elif mood == "hostile" and float(site["travel"]) >= SCOUT_SECONDS:
				site["travel"] = 0.0
				events.append({"kind": "scout", "site": site["id"]})
		if int(site["pop"]) >= POP_CAP:
			continue
		var rate: float = HOSTILE_GROWTH if attitude(site) == "hostile" else 1.0
		site["growth"] = float(site["growth"]) + seconds * rate
		while float(site["growth"]) >= GROWTH_SECONDS and int(site["pop"]) < POP_CAP:
			site["growth"] = float(site["growth"]) - GROWTH_SECONDS
			site["pop"] = int(site["pop"]) + 1
			moved = true
	# A hostile neighbour whose land swallows an outpost takes it.
	for index in range(outposts.size() - 1, -1, -1):
		var pos: Vector2 = outposts[index]["pos"]
		for site: Dictionary in settlements:
			if attitude(site) == "hostile" and claim_radius(site) - (site["centre"] as Vector2).distance_to(pos) > OUTPOST_OVERRUN:
				events.append({"kind": "outpost_lost", "site": site["id"], "outpost": outposts[index]["id"]})
				outposts.remove_at(index)
				moved = true
				break
	# Forest regrows outside the manor's claim; inside it clearing is permanent.
	for key: Variant in cleared.keys():
		var tile: Vector2i = _tile_from_key(str(key))
		var centre: Vector2 = tile_centre(tile)
		var age: float = elapsed - float(cleared[key])
		if age >= STUMP_SECONDS and age - seconds < STUMP_SECONDS and owner_at(centre.x, centre.y) != "home":
			cleared_revision += 1   # stump -> sapling: rebuild chunks so recovery is visible
		if age >= regrow_seconds() and owner_at(centre.x, centre.y) != "home":
			cleared.erase(key)
			cleared_revision += 1
			events.append({"kind": "forest_regrown", "x": centre.x, "z": centre.y})
	# Fish stock recovers while a spot rests; catches thin it (honest overfishing).
	for id: Variant in fish_stock.keys():
		fish_stock[id] = minf(1.0, float(fish_stock[id]) + seconds / fish_recover_seconds())
	# Fishers on the manor's banks land a catch every FISH_SECONDS of active play.
	fish_clock += seconds
	if fish_clock >= FISH_SECONDS:
		fish_clock -= FISH_SECONDS
		var food: int = 0
		var spots: int = 0
		for spot: Dictionary in fishing_spots:
			var at: Vector2 = spot["pos"]
			if owner_at(at.x, at.y) != "home":
				continue
			spots += 1
			food += maxi(1, int(round(float(FISH_FOOD) * fish_factor(int(spot["id"])))) + (2 if has_relic("moonwater_phial") else 0))
			fish_stock[str(int(spot["id"]))] = maxf(0.0, fish_stock_of(int(spot["id"])) - FISH_DRAIN)
		if spots > 0:
			events.append({"kind": "catch", "spots": spots, "loot": {"food": food}})
	if not raid.is_empty():
		raid["left"] = float(raid["left"]) - seconds
		if float(raid["left"]) <= 0.0:
			_resolve_raid()
			moved = true
	# Check each crossed phase, not just the destination, so a long tick cannot step
	# over the one blood moon that should fire the Long Night.
	if season_cursor > before_cursor:
		for cursor: int in range(before_cursor + 1, season_cursor + 1):
			if SeasonRules.should_long_night(cursor, last_long_night_cycle):
				_start_long_night(SeasonRules.cycle_at(cursor))
				break
	_long_night_tick()
	if moved:
		revision += 1
	return moved


# --- Seasons, Long Night and council -------------------------------------------------------------

func _advance_council(seconds: float) -> void:
	var offices: Dictionary = allegiance.get("offices", {})
	var loyalties: Dictionary = allegiance.get("loyalty", {})
	var cooldowns: Dictionary = allegiance.get("cooldowns", {})
	for id: Variant in cooldowns:
		cooldowns[str(id)] = maxf(0.0, float(cooldowns[str(id)]) - seconds)
	var steady: float = 1.25 if str(offices.get("reeve", "")) != "" else 1.0
	for site: Dictionary in settlements:
		if not bool(site["vassal"]):
			continue
		var id: String = str(site["id"])
		var current: float = float(loyalties.get(id, 50.0))
		var target: float = clampf(float(site["relation"]) * steady, 0.0, 100.0)
		loyalties[id] = clampf(current + clampf(target - current, -0.02 * seconds, 0.02 * seconds), 0.0, 100.0)


func _start_long_night(cycle: int) -> void:
	var waves_value: Variant = SeasonRules.long_night_config().get("waves", [])
	if not (waves_value is Array) or (waves_value as Array).is_empty():
		return
	var waves: Array = waves_value as Array
	last_long_night_cycle = cycle
	long_night_settled = false
	long_night = {"cycle": cycle, "wave": 0, "start_elapsed": elapsed,
		"next_at": elapsed + float(waves[0]), "active": true}
	events.append({"kind": "long_night_start", "cycle": cycle, "waves": waves.duplicate()})


func _long_night_tick() -> void:
	if not bool(long_night.get("active", false)):
		return
	var waves_value: Variant = SeasonRules.long_night_config().get("waves", [])
	var sizes_value: Variant = SeasonRules.long_night_config().get("warband_size", [])
	if not (waves_value is Array) or (waves_value as Array).is_empty():
		return
	var waves: Array = waves_value as Array
	var index: int = int(long_night.get("wave", 0))
	if index >= waves.size() or elapsed < float(long_night.get("next_at", 0.0)):
		return
	var size: float = 1.0
	if sizes_value is Array and not (sizes_value as Array).is_empty():
		var sizes: Array = sizes_value as Array
		size = float(sizes[mini(index, sizes.size() - 1)])
	size *= SeasonRules.multiplier("threat", season_cursor) * SeasonRules.enemy_multiplier(season_cursor)
	events.append({"kind": "long_night_wave", "cycle": int(long_night["cycle"]), "wave": index, "size": size})
	index += 1
	long_night["wave"] = index
	if index < waves.size():
		long_night["next_at"] = float(long_night["start_elapsed"]) + float(waves[index])
	else:
		long_night["active"] = false
		events.append({"kind": "long_night_end", "cycle": int(long_night["cycle"])})


# Called once by the game layer after the final wave is resolved. Rewards are storage-
# capped there; the realm only owns state, loyalty and relation. Returns the settle dict.
func settle_long_night(success: bool) -> Dictionary:
	if long_night.is_empty() or not long_night.has("cycle") or long_night_settled:
		return {}
	long_night_settled = true
	long_night["active"] = false
	var cfg: Dictionary = SeasonRules.long_night_config()
	var effects: Dictionary = council_effects()
	var result: Dictionary = {"success": success, "cycle": int(long_night["cycle"]), "gain": {}, "loss": {}}
	if success:
		var gain: Dictionary = (cfg.get("success", {}) as Dictionary).duplicate(true)
		gain["gold"] = float(gain.get("gold", 0)) * float(effects["tithe"])
		result["gain"] = gain
		for site: Dictionary in settlements:
			if bool(site["vassal"]):
				_raise_loyalty(str(site["id"]), 5.0)
	else:
		var failure: Dictionary = cfg.get("failure", {})
		result["loss"] = {"food_ratio": float(failure.get("food_loss", 0.0))}
		var relation_loss: float = float(failure.get("relation_loss", 0.0))
		for site: Dictionary in settlements:
			_shift_relation(site, -relation_loss)
			if bool(site["vassal"]):
				_raise_loyalty(str(site["id"]), -10.0)
	events.append({"kind": "long_night_settled", "success": success, "cycle": result["cycle"],
		"gain": result["gain"], "loss": result["loss"]})
	return result


func _raise_loyalty(id: String, amount: float) -> void:
	var loyalties: Dictionary = allegiance.get("loyalty", {})
	if loyalties.has(id):
		loyalties[id] = clampf(float(loyalties[id]) + amount, 0.0, 100.0)


func assign_office(office: String, holder: String) -> bool:
	if not SeasonRules.known_office(office):
		return false
	if holder != "" and settlement(holder).is_empty():
		return false
	var offices: Dictionary = allegiance.get("offices", {})
	if holder != "":
		for key: Variant in offices:
			if str(offices[key]) == holder and str(key) != office:
				return false
	offices[office] = holder
	allegiance["offices"] = offices
	return true


func set_decree(id: String) -> bool:
	if not SeasonRules.known_decree(id):
		return false
	var decrees: Array = allegiance.get("decrees", [])
	var cooldowns: Dictionary = allegiance.get("cooldowns", {})
	if decrees.has(id) or decrees.size() >= SeasonRules.max_decrees() or float(cooldowns.get(id, 0.0)) > 0.0:
		return false
	decrees.append(id)
	cooldowns[id] = float(SeasonRules.council_config().get("decree_cooldown_seconds", 300.0))
	allegiance["decrees"] = decrees
	allegiance["cooldowns"] = cooldowns
	return true


func clear_decree(id: String) -> bool:
	var decrees: Array = allegiance.get("decrees", [])
	if not decrees.has(id):
		return false
	decrees.erase(id)
	allegiance["decrees"] = decrees
	return true


# Derived numbers, kept in one place so the HUD and the simulation cannot disagree.
func council_effects() -> Dictionary:
	var effects: Dictionary = {"harvest": 1.0, "hunger": 1.0, "threat": 1.0, "trade": 1.0,
		"defense": 1.0, "tithe": 1.0, "gift": 1.0, "defenders": 0}
	for item: Variant in allegiance.get("decrees", []):
		match str(item):
			"hold-the-line": effects["defense"] = 1.1
			"open-roads": effects["trade"] = 1.15
			"night-watch": effects["threat"] = 0.9
			"full-granaries": effects["hunger"] = 0.9
			"master-craftsmen": effects["harvest"] = 1.1
			"frontier-reach": effects["trade"] = float(effects["trade"]) * 1.05
	var offices: Dictionary = allegiance.get("offices", {})
	if str(offices.get("steward", "")) != "":
		effects["tithe"] = 1.25
	if str(offices.get("warden", "")) != "":
		effects["defenders"] = 1
	if str(offices.get("envoy", "")) != "":
		effects["gift"] = 1.5
	if str(offices.get("reeve", "")) != "":
		effects["trade"] = float(effects["trade"]) * 1.1
	return effects


# Live numbers for the realm panel. Nothing here allocates per frame: the panel polls.
func benefit_readout() -> Dictionary:
	var vassals: int = 0
	var traded: float = 0.0
	var loyalty_sum: float = 0.0
	var loyalties: Dictionary = allegiance.get("loyalty", {})
	for site: Dictionary in settlements:
		traded += float(site.get("traded", 0.0))
		if bool(site["vassal"]):
			vassals += 1
			loyalty_sum += float(loyalties.get(str(site["id"]), 50.0))
	var season: Dictionary = SeasonRules.season_at(season_cursor)
	return {"claims": outposts.size() + deeds.size(), "outposts": outposts.size(),
		"deeds": deeds.size(), "vassals": vassals,
		"mean_loyalty": (loyalty_sum / float(vassals)) if vassals > 0 else 0.0,
		"trades_per_hour": traded * 3600.0 / TRADE_DAY_SECONDS,
		"tithes_per_hour": float(vassals) * 3600.0 / TITHE_SECONDS,
		"season": str(season.get("id", "")), "phase": SeasonRules.phase_at(season_cursor),
		"cycle": season_cycle, "long_night_pending": bool(long_night.get("active", false)),
		"effects": council_effects()}


# --- Trade -----------------------------------------------------------------------------------
# Friendly neighbours trade. The realm owns the stock and prices; the game layer owns the
# player's resources, so it asks for an offer and settles it only when it can pay.

func _wares(id: String) -> Dictionary:
	return TRADE_WARES.get(id, {"sells": [], "wants": ""})


func _fresh_stock(id: String) -> Dictionary:
	var stock: Dictionary = {}
	for resource: Variant in _wares(id)["sells"]:
		stock[str(resource)] = TRADE_STOCK_TARGET
	stock[str(_wares(id)["wants"])] = TRADE_STOCK_TARGET / 2
	return stock


func trade_stock(id: String, resource: String) -> int:
	var site: Dictionary = settlement(id)
	return 0 if site.is_empty() else int((site["stock"] as Dictionary).get(resource, 0))


# Every good this neighbour deals in, with the price the manor would see.
func trade_wares(id: String) -> Array[Dictionary]:
	var site: Dictionary = settlement(id)
	if site.is_empty():
		return []
	var out: Array[Dictionary] = []
	for resource: Variant in _wares(id)["sells"]:
		out.append({"resource": str(resource), "stock": trade_stock(id, str(resource)),
			"sell": trade_sell_price(site, str(resource)), "buy": trade_buy_price(site, str(resource))})
	var wanted: String = str(_wares(id)["wants"])
	if not wanted.is_empty():
		out.append({"resource": wanted, "stock": trade_stock(id, wanted), "wanted": true,
			"sell": trade_sell_price(site, wanted), "buy": trade_buy_price(site, wanted)})
	return out


# The band narrows as goodwill rises: a friend quotes a fairer spread.
func trade_spread(site: Dictionary) -> float:
	return lerpf(TRADE_SPREAD, TRADE_SPREAD_FLOOR, clampf(float(site["relation"]) / 100.0, 0.0, 1.0))


func trade_price(site: Dictionary, resource: String) -> float:
	var base: float = float(GOOD_VALUE.get(resource, 1.0))
	var stock: int = int((site["stock"] as Dictionary).get(resource, TRADE_STOCK_TARGET))
	# Scarce goods cost more, glutted ones less; bounded so one village cannot swing it wildly.
	var pressure: float = clampf(float(TRADE_STOCK_TARGET - stock) / float(TRADE_STOCK_TARGET), -0.5, 0.5)
	return base * (1.0 + pressure)


func trade_sell_price(site: Dictionary, resource: String) -> float:
	return trade_price(site, resource) * (1.0 - trade_spread(site))


func trade_buy_price(site: Dictionary, resource: String) -> float:
	return trade_price(site, resource) * (1.0 + trade_spread(site) * 0.5)


func set_trade_order(id: String, mode: String, resource: String, qty: int) -> bool:
	var site: Dictionary = settlement(id)
	if site.is_empty() or mode not in ["sell", "buy"]:
		return false
	if not (site["stock"] as Dictionary).has(resource):
		return false
	site["order"] = {"mode": mode, "resource": resource, "qty": clampi(qty, 0, TRADE_CAPACITY)}
	return true


func clear_trade_order(id: String) -> void:
	var site: Dictionary = settlement(id)
	if not site.is_empty():
		site["order"] = {"mode": "", "resource": "", "qty": 0}


func trade_reason(id: String) -> String:
	var site: Dictionary = settlement(id)
	if site.is_empty():
		return "Unknown neighbour."
	if bool(site["vassal"]):
		return "Sworn to the manor: it pays tithes instead."
	if attitude(site) != "friendly":
		return "Warm them to %d goodwill first (now %d)." % [int(FRIENDLY_AT), int(float(site["relation"]))]
	if float(site["traded"]) >= float(TRADE_DAILY_CAP):
		return "Today's trade is done; the caravan rests."
	var order: Dictionary = site["order"]
	if str(order.get("mode", "")).is_empty() or int(order.get("qty", 0)) <= 0:
		return "Set a standing order first."
	return ""


# What the next caravan would do, without changing anything. Empty when nothing can move.
# "cost" is what the manor gives, "loot" what it receives.
func trade_offer(id: String) -> Dictionary:
	if not trade_reason(id).is_empty():
		return {}
	var site: Dictionary = settlement(id)
	var order: Dictionary = site["order"]
	var resource: String = str(order["resource"])
	var qty: int = int(order["qty"])
	var room: float = float(TRADE_DAILY_CAP) - float(site["traded"])
	var floor: int = int(float(TRADE_STOCK_TARGET) * TRADE_STOCK_FLOOR)
	var cap: int = TRADE_STOCK_TARGET + TRADE_STOCK_TARGET / 2
	if str(order["mode"]) == "sell":
		var price: float = trade_sell_price(site, resource)
		var fits: int = maxi(0, cap - int(site["stock"][resource]))
		var moved: int = mini(qty, mini(TRADE_CAPACITY, mini(fits, int(room / maxf(price, 0.01)))))
		if moved <= 0:
			return {}
		return {"mode": "sell", "resource": resource, "count": moved, "price": price,
			"cost": {resource: moved}, "loot": {"gold": int(price * moved)}}
	var buy_price: float = trade_buy_price(site, resource)
	var spare: int = maxi(0, int(site["stock"][resource]) - floor)
	var bought: int = mini(qty, mini(TRADE_CAPACITY, mini(spare, int(room / maxf(buy_price, 0.01)))))
	if bought <= 0:
		return {}
	return {"mode": "buy", "resource": resource, "count": bought, "price": buy_price,
		"cost": {"gold": int(buy_price * bought)}, "loot": {resource: bought}}


# Settles an offer the caller has already paid for: stock moves, the day's cap fills.
func execute_trade(id: String) -> Dictionary:
	var offer: Dictionary = trade_offer(id)
	if offer.is_empty():
		return {}
	var site: Dictionary = settlement(id)
	var resource: String = str(offer["resource"])
	var count: int = int(offer["count"])
	if str(offer["mode"]) == "sell":
		site["stock"][resource] = int(site["stock"][resource]) + count
	else:
		site["stock"][resource] = int(site["stock"][resource]) - count
	site["traded"] = float(site["traded"]) + float(offer["price"]) * float(count)
	events.append({"kind": "trade", "site": id, "mode": str(offer["mode"]), "resource": resource,
		"count": count, "cost": (offer["cost"] as Dictionary).duplicate(), "loot": (offer["loot"] as Dictionary).duplicate()})
	return offer


func _restock(site: Dictionary) -> void:
	var stock: Dictionary = site["stock"]
	var cap: int = TRADE_STOCK_TARGET + TRADE_STOCK_TARGET / 2
	for resource: String in stock.keys():
		stock[resource] = mini(cap, int(stock[resource]) + maxi(1, TRADE_STOCK_TARGET / 10))


# A sworn neighbour's tithe scales with its people and tier.
func _tithe_loot(site: Dictionary) -> Dictionary:
	var tier: int = tier_of(site)
	var scale: float = float(council_effects()["tithe"])
	return {"gold": int(round(10.0 * float(tier) * scale)), "food": int(round(5.0 * float(tier) * scale))}


# Settlement tier follows its population, like the home village's building tiers.
func tier_of(site: Dictionary) -> int:
	return clampi(1 + int(site["pop"]) / 12, 1, 3)


# Where each building of a settlement stands: {type, pos: Vector2, facing: float, size: int}.
# More people means more cottages, so a growing neighbour visibly spreads out.
func layout(site: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var centre: Vector2 = site["centre"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(site["id"])) + seed_value
	result.append({"type": "manor_hall", "pos": centre, "facing": rng.randf_range(0.0, TAU), "size": 2})
	var cottages: int = clampi(2 + int(site["pop"]) / 5, 2, 9)
	var turn: float = rng.randf_range(0.0, TAU)
	for index in cottages:
		var angle: float = turn + TAU * float(index) / float(cottages) + rng.randf_range(-0.15, 0.15)
		var ring: float = 8.0 + float(index % 2) * 3.5 + rng.randf_range(-0.5, 0.5)
		var spot: Vector2 = centre + Vector2(cos(angle), sin(angle)) * ring
		result.append({"type": "cottage", "pos": spot, "facing": angle + PI * 0.5, "size": 2})
	var extras: Array = ["farm", "tower", "storehouse", "farm", "market"]
	var extra_count: int = clampi(1 + int(site["pop"]) / 10, 1, extras.size())
	for index in extra_count:
		var angle: float = turn + PI / float(cottages) + TAU * float(index) / float(extra_count)
		var spot: Vector2 = centre + Vector2(cos(angle), sin(angle)) * (15.0 + rng.randf_range(0.0, 2.0))
		result.append({"type": extras[index], "pos": spot, "facing": angle, "size": 1 if extras[index] == "tower" else 2})
	return result



# --- Clearing forest ----------------------------------------------------------------------------
# Deep-world slice 1: mark a ring tree, a lumberjack chops it, wood is banked by the
# village layer, a stump remains, and the tile can then be claimed by deed. Clearing
# inside home claim is permanent; outside it the forest regrows (see advance()).

func tile_of(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x / TILE), floori(pos.y / TILE))


func tile_centre(tile: Vector2i) -> Vector2:
	return Vector2((float(tile.x) + 0.5) * TILE, (float(tile.y) + 0.5) * TILE)


func _tile_key(tile: Vector2i) -> String:
	return "%d,%d" % [tile.x, tile.y]


func _tile_from_key(key: String) -> Vector2i:
	var parts: PackedStringArray = key.split(",")
	return Vector2i(int(parts[0]), int(parts[1])) if parts.size() == 2 else Vector2i.ZERO


func is_cleared(pos: Vector2) -> bool:
	return cleared.has(_tile_key(tile_of(pos)))


func cleared_count() -> int:
	return cleared.size()


# A standing, choppable tree on this tile, or {} (deterministic placement).
func tree_at(pos: Vector2) -> Dictionary:
	var tile: Vector2i = tile_of(pos)
	for tree: Dictionary in trees_in_chunk(chunk_of(pos.x, pos.y)):
		var at: Vector3 = tree["pos"]
		if int(tree.get("kind", 0)) in [0, 1, 5, 6] and tile_of(Vector2(at.x, at.z)) == tile:
			return tree
	return {}


func clear_reason(pos: Vector2) -> String:
	if cleared.size() >= CLEAR_MAX:
		return "The manor has cleared all the forest it can tend."
	if absf(pos.x) < SCENERY_CLEAR.x and absf(pos.y) < SCENERY_CLEAR.y:
		return "This ground is already clear."
	if is_water(pos.x, pos.y) or river_distance(pos.x, pos.y) < RIVER_BANK:
		return "Leave the river bank standing."
	if _near_site(pos.x, pos.y, SITE_CORE):
		return "That is a neighbour's own streets."
	if is_cleared(pos):
		return "Already cleared — a stump remains."
	var owner: String = owner_at(pos.x, pos.y)
	if owner != "" and owner != "home":
		return "%s holds this land." % str(settlement(owner).get("name", "A neighbour"))
	if owner != "home":
		var near_home: bool = false
		for claim: Dictionary in claims():
			if claim["owner"] == "home" and (claim["centre"] as Vector2).distance_to(pos) <= float(claim["radius"]) + DEED_RADIUS:
				near_home = true
		if not near_home:
			return "Too deep in the forest. Clear outward from the manor's land."
	if tree_at(pos).is_empty():
		return "No tree to clear here."
	return ""


# Records the cleared tile; the village layer banks CLEAR_WOOD and shows the chop.
func clear_tile(pos: Vector2) -> bool:
	if not clear_reason(pos).is_empty():
		return false
	cleared[_tile_key(tile_of(pos))] = elapsed
	cleared_revision += 1
	revision += 1
	var centre: Vector2 = tile_centre(tile_of(pos))
	events.append({"kind": "forest_cleared", "x": centre.x, "z": centre.y, "wood": CLEAR_WOOD})
	return true


# --- Exploration finds --------------------------------------------------------------------------
# Seeded placement: each find on dry ground at its ring distance, clear of settlements and the
# river. Deterministic from the realm seed, so saves only store what was discovered.
func _place_finds() -> void:
	finds.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 104729 + 7
	var turn: float = rng.randf_range(0.0, TAU)
	for index in FINDS.size():
		var spec: Dictionary = FINDS[index]
		var angle: float = turn + TAU * float(index) / float(FINDS.size()) + rng.randf_range(-0.3, 0.3)
		var pos: Vector2 = _dry_spot(angle, float(spec["distance"]))
		var entry: Dictionary = (spec as Dictionary).duplicate(true)
		entry["pos"] = pos
		finds.append(entry)


func _near_find(x: float, z: float, reach: float) -> bool:
	for find: Dictionary in finds:
		if (find["pos"] as Vector2).distance_to(Vector2(x, z)) < reach:
			return true
	return false


func find_at(at: Vector2) -> Dictionary:
	for find: Dictionary in finds:
		if (find["pos"] as Vector2).distance_to(at) <= FIND_TAP_RADIUS:
			return find
	return {}


func find_by_id(id: String) -> Dictionary:
	for find: Dictionary in finds:
		if str(find["id"]) == id:
			return find
	return {}


func blessing_active(blessing: String) -> bool:
	return float(blessings.get(blessing, 0.0)) > elapsed


func blessing_left(blessing: String) -> float:
	return maxf(0.0, float(blessings.get(blessing, 0.0)) - elapsed)


func has_relic(relic: String) -> bool:
	return relic in relics


# Honest state for the card: undiscovered, blessing running (with minutes left), or quiet again.
func find_state(id: String) -> Dictionary:
	var find: Dictionary = find_by_id(id)
	if find.is_empty():
		return {}
	var found: bool = finds_found.has(id)
	var state: String = "undiscovered" if not found else "quiet"
	var label: String = "Undiscovered — no offering has been left here yet."
	if str(find["kind"]) == "temple" and has_relic(str(find.get("relic", ""))):
		state = "relic_kept"
		label = "The relic rests at the manor now. The ruin keeps its silence."
	elif found and blessing_active(str(find.get("blessing", ""))):
		state = "blessed"
		label = "Blessing holds for ~%d more minutes. Re-offering renews it." % int(ceil(blessing_left(str(find["blessing"])) / 60.0))
	elif found:
		label = "Known to the manor. The blessing has faded; an offering renews it."
	return {"state": state, "label": label, "found": found}


# Leave an offering (the caller spends it). Shrines grant/renew their blessing; temples give
# their relic once. Returns what changed, or {} for an unknown find / relic already kept.
func offer_find(id: String) -> Dictionary:
	var find: Dictionary = find_by_id(id)
	if find.is_empty():
		return {}
	if str(find["kind"]) == "temple":
		var relic: String = str(find.get("relic", ""))
		if has_relic(relic):
			return {}
		relics.append(relic)
		finds_found[id] = elapsed
		revision += 1
		events.append({"kind": "relic_found", "find": id, "relic": relic})
		return {"relic": relic, "name": find["name"], "effect": find["effect"]}
	var blessing: String = str(find.get("blessing", ""))
	blessings[blessing] = elapsed + BLESSING_SECONDS
	finds_found[id] = elapsed
	revision += 1
	events.append({"kind": "blessing", "find": id, "blessing": blessing})
	return {"blessing": blessing, "name": find["name"], "effect": find["effect"]}


# Blessing/relic factors the rest of the game reads. 1.0 means no blessing.
func regrow_seconds() -> float:
	return REGROW_SECONDS * 0.5 if blessing_active("grove") else REGROW_SECONDS


func fish_recover_seconds() -> float:
	return FISH_RECOVER_SECONDS * 0.5 if blessing_active("tide") else FISH_RECOVER_SECONDS


func blessing_factor(blessing: String) -> float:
	return 1.15 if blessing_active(blessing) else 1.0


func relic_factor() -> float:
	return 1.05 if has_relic("ember_relic") else 1.0


# Found/unfound readout for the land card: never reveals where the unfound ones are.
func finds_readout() -> Dictionary:
	var active: Array[String] = []
	for blessing: Variant in blessings:
		if blessing_active(str(blessing)):
			active.append("%s (~%d min)" % [str(blessing).capitalize(), int(ceil(blessing_left(str(blessing)) / 60.0))])
	return {"found": finds_found.size(), "total": finds.size(), "blessings": active, "relics": relics.duplicate()}


# --- Trees --------------------------------------------------------------------------------------

func chunk_count() -> int:
	return int(HALF * 2.0 / TREE_CHUNK)


func chunk_of(x: float, z: float) -> Vector2i:
	var last: int = chunk_count() - 1
	return Vector2i(clampi(floori((x + HALF) / TREE_CHUNK), 0, last), clampi(floori((z + HALF) / TREE_CHUNK), 0, last))


func chunk_centre(chunk: Vector2i) -> Vector2:
	return Vector2((float(chunk.x) + 0.5) * TREE_CHUNK - HALF, (float(chunk.y) + 0.5) * TREE_CHUNK - HALF)


# Deterministic trees for one chunk: [{pos: Vector3, scale, turn, round: bool, kind, tone: int}].
# kind: 0 pine, 1 round tree, 2 reeds at the water's edge, 3 boulder, 4 meadow bush, 5 poplar, 6 dead tree.
# density < 1 thins them for phones. Trees never land on water, near settlements or over the
# outskirts box that already has its own hand-placed trees.
func trees_in_chunk(chunk: Vector2i, density: float = 1.0) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 92821 + chunk.x * 4099 + chunk.y * 131
	var step: float = 4.0
	var cells: int = int(TREE_CHUNK / step)
	var corner: Vector2 = chunk_centre(chunk) - Vector2.ONE * TREE_CHUNK * 0.5
	for gz in cells:
		for gx in cells:
			var x: float = corner.x + (float(gx) + rng.randf_range(0.1, 0.9)) * step
			var z: float = corner.y + (float(gz) + rng.randf_range(0.1, 0.9)) * step
			var roll: float = rng.randf()
			var shape: float = rng.randf()
			var size: float = rng.randf_range(0.85, 1.6)
			var turn: float = rng.randf_range(0.0, TAU)
			var tone: int = rng.randi() % 9
			if absf(x) < SCENERY_CLEAR.x and absf(z) < SCENERY_CLEAR.y:
				continue
			if _near_site(x, z, SITE_CORE + 4.0):
				continue
			if _near_find(x, z, 6.0):
				continue
			var y: float = height_at(x, z)
			var biome: String = _biome_for(x, z, y)
			if biome == "water":
				continue
			# Reeds crowd the river's edge; boulders sit on the stony hills.
			if y < WATER_Y + 0.45:
				if roll < 0.55 * density:
					result.append({"pos": Vector3(x, y, z), "scale": size * 0.8, "turn": turn, "round": false, "kind": 2, "tone": tone})
				continue
			var chance: float = {"forest": 0.7, "meadow": 0.05, "wheat": 0.02, "rocky": 0.08}.get(biome, 0.0) * density
			# A wooded ring hugs the manor: just past the fence the woods are
			# thick whatever the biome, thinning to the biome's own density
			# further out, so town reads as carved from forest.
			var ring: float = 1.0 - home_calm(x, z)
			if biome in ["meadow", "wheat"]:
				chance = maxf(chance, 0.5 * ring * density)
			if roll >= chance:
				if biome == "rocky" and roll < chance + 0.05 * density:
					result.append({"pos": Vector3(x, y, z), "scale": size * 0.9, "turn": turn, "round": false, "kind": 3, "tone": tone})
				elif biome in ["meadow", "wheat"] and roll < chance + 0.03 * density:
					result.append({"pos": Vector3(x, y, z), "scale": size * 0.85, "turn": turn, "round": false, "kind": 4, "tone": tone})
				continue
			# Kinds: 0 pine, 1 round broadleaf, 5 slim poplar, 6 dead tree on stony ground (2 reeds, 3 boulder, 4 bush above).
			var kind: int = 1 if shape < 0.45 else (5 if shape < 0.55 else 0)
			if biome == "rocky" and shape < 0.2:
				kind = 6
			var key: String = _tile_key(tile_of(Vector2(x, z)))
			if cleared.has(key):
				var cleared_age: float = elapsed - float(cleared[key])
				if cleared_age < STUMP_SECONDS:
					result.append({"pos": Vector3(x, y, z), "scale": size, "turn": turn, "round": false, "kind": 7, "tone": tone})
				elif owner_at(x, z) != "home":
					# Sapling stage: recovery you can see (bush mesh, half size).
					result.append({"pos": Vector3(x, y, z), "scale": size * 0.5, "turn": turn, "round": false, "kind": 4, "tone": tone})
				continue
			result.append({"pos": Vector3(x, y, z), "scale": size, "turn": turn, "round": kind == 1, "kind": kind, "tone": tone})
	return result


# --- Streaming outer chunks (slice 8) ----------------------------------------------------------
# Beyond the handcrafted 512 m realm the world runs on as seeded 64 m chunks to STREAM_HALF.
# A chunk's trees/rocks are a pure function of (seed, chunk) — never saved. Only player
# changes are deltas: chunks visited and trees felled (felled trees regrow lazily after
# REGROW_SECONDS, computed on load from elapsed time; distant chunks never simulate).

func stream_chunk_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / TREE_CHUNK), floori(z / TREE_CHUNK))


func stream_chunk_centre(chunk: Vector2i) -> Vector2:
	return Vector2((float(chunk.x) + 0.5) * TREE_CHUNK, (float(chunk.y) + 0.5) * TREE_CHUNK)


func _stream_key(chunk: Vector2i) -> String:
	return "%d,%d" % [chunk.x, chunk.y]


func _stream_chunk_from_key(key: String) -> Vector2i:
	var parts: PackedStringArray = key.split(",")
	if parts.size() != 2:
		return Vector2i(9999, 9999)
	return Vector2i(int(parts[0]), int(parts[1]))


# Outer = any part past the realm edge, wholly inside the streamed square.
func is_outer_chunk(chunk: Vector2i) -> bool:
	var lo := Vector2(float(chunk.x), float(chunk.y)) * TREE_CHUNK
	var hi: Vector2 = lo + Vector2.ONE * TREE_CHUNK
	if lo.x < -STREAM_HALF or lo.y < -STREAM_HALF or hi.x > STREAM_HALF or hi.y > STREAM_HALF:
		return false
	return lo.x < -HALF or lo.y < -HALF or hi.x > HALF or hi.y > HALF


# Outer chunks to keep loaded around a focus, nearest first, capped for the phone budget.
# Pure: same focus/reach/cap always yields the same set, so load/unload is deterministic.
func stream_wanted_chunks(focus: Vector2, reach: float, cap: int) -> Array[Vector2i]:
	var wanted: Array[Vector2i] = []
	var middle: Vector2i = stream_chunk_of(focus.x, focus.y)
	var span: int = ceili(reach / TREE_CHUNK) + 1
	for cz in range(middle.y - span, middle.y + span + 1):
		for cx in range(middle.x - span, middle.x + span + 1):
			var chunk := Vector2i(cx, cz)
			if is_outer_chunk(chunk) and stream_chunk_centre(chunk).distance_to(focus) <= reach + TREE_CHUNK * 0.71:
				wanted.append(chunk)
	wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return stream_chunk_centre(a).distance_squared_to(focus) < stream_chunk_centre(b).distance_squared_to(focus))
	if wanted.size() > cap:
		wanted.resize(cap)
	return wanted


func mark_stream_visited(chunk: Vector2i) -> bool:
	if not is_outer_chunk(chunk):
		return false
	var key: String = _stream_key(chunk)
	if stream_deltas.has(key):
		return false
	if stream_deltas.size() >= STREAM_DELTA_MAX:
		return false
	stream_deltas[key] = {"visited": elapsed, "felled": {}}
	return true


# Fell one generated tree (by its stable cell index) in an outer chunk: a saved delta only.
func fell_stream_tree(chunk: Vector2i, index: int) -> bool:
	if not is_outer_chunk(chunk) or index < 0:
		return false
	mark_stream_visited(chunk)
	var delta: Dictionary = stream_deltas.get(_stream_key(chunk), {})
	if delta.is_empty() or (delta["felled"] as Dictionary).size() >= STREAM_FELLED_MAX:
		return false
	(delta["felled"] as Dictionary)[str(index)] = elapsed
	stream_revision += 1
	return true


func stream_readout() -> Dictionary:
	var felled: int = 0
	for key: Variant in stream_deltas:
		felled += ((stream_deltas[key] as Dictionary).get("felled", {}) as Dictionary).size()
	return {"visited": stream_deltas.size(), "felled": felled}


# Deterministic outer scenery for one chunk, same entry shape as trees_in_chunk plus a
# stable "index" (cell id) so deltas can name a tree. Only past the realm edge, so it
# never duplicates the inner streamed trees; high peaks and the river stay bare.
func outer_trees_in_chunk(chunk: Vector2i, density: float = 1.0) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not is_outer_chunk(chunk):
		return result
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 104729 + chunk.x * 8191 + chunk.y * 271
	var step: float = 4.0
	var cells: int = int(TREE_CHUNK / step)
	var corner := Vector2(float(chunk.x), float(chunk.y)) * TREE_CHUNK
	var felled: Dictionary = (stream_deltas.get(_stream_key(chunk), {}) as Dictionary).get("felled", {})
	for gz in cells:
		for gx in cells:
			var index: int = gz * cells + gx
			var x: float = corner.x + (float(gx) + rng.randf_range(0.1, 0.9)) * step
			var z: float = corner.y + (float(gz) + rng.randf_range(0.1, 0.9)) * step
			var roll: float = rng.randf()
			var shape: float = rng.randf()
			var size: float = rng.randf_range(0.9, 1.9)
			var turn: float = rng.randf_range(0.0, TAU)
			var tone: int = rng.randi() % 9
			if maxf(absf(x), absf(z)) <= HALF or maxf(absf(x), absf(z)) > STREAM_HALF:
				continue
			if felled.has(str(index)) and elapsed - float(felled[str(index)]) < REGROW_SECONDS:
				continue   # still felled; regrowth is lazy, from elapsed time alone
			var y: float = height_at(x, z)
			if y < WATER_Y + 0.45 or y - BASE_Y > 30.0:
				continue
			if river_distance(x, z) < RIVER_HALF + RIVER_BANK + 3.0:
				continue
			var biome: String = _biome_for(x, z, y)
			var chance: float = {"forest": 0.62, "meadow": 0.06, "wheat": 0.03, "rocky": 0.1}.get(biome, 0.0) * density
			# Woods thin with altitude: foothills wooded, peaks bare rock.
			chance *= 1.0 - smoothstep(14.0, 30.0, y - BASE_Y) * 0.85
			if roll >= chance:
				if biome == "rocky" and roll < chance + 0.06 * density:
					result.append({"pos": Vector3(x, y, z), "scale": size * 0.9, "turn": turn, "round": false, "kind": 3, "tone": tone, "index": index})
				continue
			var kind: int = 1 if shape < 0.4 else (5 if shape < 0.5 else 0)
			if biome == "rocky" and shape < 0.25:
				kind = 6
			result.append({"pos": Vector3(x, y, z), "scale": size, "turn": turn, "round": kind == 1, "kind": kind, "tone": tone, "index": index})
	return result


func _near_site(x: float, z: float, reach: float) -> bool:
	for site: Dictionary in settlements:
		if (site["centre"] as Vector2).distance_to(Vector2(x, z)) < reach:
			return true
	return false


# --- v4 season and allegiance state ------------------------------------------------------------

func _fresh_allegiance() -> Dictionary:
	var offices: Dictionary = {}
	for office: Variant in SeasonRules.council_offices():
		offices[str(office)] = ""
	var loyalty: Dictionary = {}
	for site: Dictionary in settlements:
		loyalty[str(site["id"])] = 50.0
	return {"offices": offices, "decrees": [], "cooldowns": {}, "loyalty": loyalty}


# Old saves get today's defaults; malformed new fields fall back field by field,
# never failing a whole restore (the same rule the v3 trade fields use).
func _restore_season_state(data: Dictionary) -> void:
	var season: Variant = data.get("season", {})
	if season is Dictionary:
		var s: Dictionary = season as Dictionary
		season_cursor = maxi(0, int(s.get("cursor", 0)))
		season_cycle = maxi(0, int(s.get("cycle", 0)))
		last_long_night_cycle = maxi(-1, int(s.get("last_long_night_cycle", -1)))
		long_night_settled = bool(s.get("settled", false))
	var saved_allegiance: Variant = data.get("allegiance", {})
	if saved_allegiance is Dictionary:
		var source: Dictionary = saved_allegiance as Dictionary
		var saved_offices: Dictionary = {}
		var offices_value: Variant = source.get("offices", {})
		if offices_value is Dictionary:
			saved_offices = offices_value as Dictionary
		var offices: Dictionary = {}
		for office: Variant in SeasonRules.council_offices():
			var key: String = str(office)
			offices[key] = str(saved_offices.get(key, "")).substr(0, 64)
		var decrees: Array[String] = []
		var saved_decrees: Variant = source.get("decrees", [])
		if saved_decrees is Array:
			for item: Variant in saved_decrees:
				var id: String = str(item)
				if SeasonRules.known_decree(id) and not decrees.has(id) and decrees.size() < SeasonRules.max_decrees():
					decrees.append(id)
		var cooldowns: Dictionary = {}
		var saved_cooldowns: Variant = source.get("cooldowns", {})
		if saved_cooldowns is Dictionary:
			var ceiling: float = float(SeasonRules.council_config().get("decree_cooldown_seconds", 300.0))
			for id: Variant in saved_cooldowns:
				var key: String = str(id)
				if SeasonRules.known_decree(key):
					cooldowns[key] = clampf(float(saved_cooldowns[key]), 0.0, ceiling)
		var loyalty: Dictionary = {}
		var saved_loyalty: Variant = source.get("loyalty", {})
		if saved_loyalty is Dictionary:
			for site: Dictionary in settlements:
				var id: String = str(site["id"])
				loyalty[id] = clampf(float((saved_loyalty as Dictionary).get(id, 50.0)), 0.0, 100.0)
		allegiance = {"offices": offices, "decrees": decrees, "cooldowns": cooldowns, "loyalty": loyalty}
	var mission: Variant = data.get("raid_mission", {})
	if mission is Dictionary and not (mission as Dictionary).is_empty():
		var m: Dictionary = mission as Dictionary
		if not settlement(str(m.get("site", ""))).is_empty():
			var stage: String = str(m.get("stage", ""))
			if stage in ["muster", "travel", "battle", "return"]:
				var x: float = float(m.get("x", 0.0))
				var z: float = float(m.get("z", 0.0))
				if is_finite(x) and is_finite(z) and absf(x) <= HALF and absf(z) <= HALF:
					var total: float = maxf(1.0, float(m.get("total", 1.0)))
					raid_mission = {"site": str(m["site"]),
						"fighters": clampi(int(m.get("fighters", 0)), 0, int(SeasonRules.raid_config().get("max_fighters", 4))),
						"strength": maxi(0, int(m.get("strength", 0))),
						"stage": stage, "left": clampf(float(m.get("left", 0.0)), 0.0, total), "total": total,
						"x": x, "z": z}
					var saved_battle: Variant = m.get("battle", {})
					if saved_battle is Dictionary:
						raid_mission["battle"] = (saved_battle as Dictionary).duplicate(true)
	var saved_night: Variant = data.get("long_night", {})
	if saved_night is Dictionary and not (saved_night as Dictionary).is_empty():
		var n: Dictionary = saved_night as Dictionary
		var waves_value: Variant = SeasonRules.long_night_config().get("waves", [])
		var wave_count: int = (waves_value as Array).size() if waves_value is Array else 0
		var start: float = maxf(0.0, float(n.get("start_elapsed", 0.0)))
		long_night = {"cycle": maxi(0, int(n.get("cycle", 0))),
			"wave": clampi(int(n.get("wave", 0)), 0, wave_count),
			"start_elapsed": start, "next_at": maxf(start, float(n.get("next_at", start))),
			"active": bool(n.get("active", false)) and wave_count > 0}


# --- Save ---------------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var sites: Array = []
	for site: Dictionary in settlements:
		sites.append({"id": site["id"], "pop": int(site["pop"]), "growth": float(site["growth"]),
			"relation": float(site["relation"]), "vassal": bool(site["vassal"]), "cooldown": float(site["cooldown"]),
			"travel": float(site["travel"]), "stock": (site["stock"] as Dictionary).duplicate(),
			"order": (site["order"] as Dictionary).duplicate(), "traded": float(site["traded"]),
			"trade_day": int(site["trade_day"]), "restock": float(site["restock"]), "tithe": float(site["tithe"])})
	var posts: Array = []
	for outpost: Dictionary in outposts:
		posts.append({"id": int(outpost["id"]), "x": (outpost["pos"] as Vector2).x, "z": (outpost["pos"] as Vector2).y})
	var march: Dictionary = {}
	if not raid.is_empty():
		march = {"site": raid["site"], "strength": int(raid["strength"]), "fighters": int(raid["fighters"]),
			"left": float(raid["left"]), "total": float(raid["total"]),
			"x": (raid["start"] as Vector2).x, "z": (raid["start"] as Vector2).y}
	var bought: Array = []
	var felled: Array = []
	for key: Variant in cleared:
		var tile: Vector2i = _tile_from_key(str(key))
		felled.append({"x": tile.x, "y": tile.y, "at": float(cleared[key])})
	for deed: Vector2 in deeds:
		bought.append({"x": deed.x, "z": deed.y})
	return {"version": VERSION, "seed": seed_value, "elapsed": elapsed, "settlements": sites, "outposts": posts, "raid": march, "fish_clock": fish_clock,
		"deeds": bought, "cleared": felled, "fish_stock": fish_stock.duplicate(),
		"season": {"cursor": season_cursor, "cycle": season_cycle, "last_long_night_cycle": last_long_night_cycle, "settled": long_night_settled},
		"allegiance": allegiance.duplicate(true),
		"raid_mission": raid_mission.duplicate(true),
		"long_night": long_night.duplicate(true),
		"finds": {"found": finds_found.duplicate(), "blessings": blessings.duplicate(), "relics": relics.duplicate()},
		"stream": stream_deltas.duplicate(true)}


# Regenerates the world from its seed, then restores each settlement's growth. Returns false and
# leaves a fresh realm for anything malformed.
func from_dict(data: Variant) -> bool:
	if not data is Dictionary or int((data as Dictionary).get("version", 0)) < 1 or int((data as Dictionary).get("version", 0)) > VERSION:
		return false
	var seed_read: Variant = data.get("seed")
	if not (seed_read is float or seed_read is int):
		return false
	generate(int(seed_read))
	elapsed = maxf(0.0, float(data.get("elapsed", 0.0)))
	fish_clock = clampf(float(data.get("fish_clock", 0.0)), 0.0, FISH_SECONDS)
	var saved_stock: Variant = data.get("fish_stock", {})
	if saved_stock is Dictionary:
		for id: Variant in (saved_stock as Dictionary).keys():
			fish_stock[str(id)] = clampf(float(saved_stock[id]), 0.0, 1.0)
	_restore_season_state(data as Dictionary)
	var saved: Variant = data.get("settlements", [])
	if not saved is Array:
		return false
	for entry: Variant in saved:
		if not entry is Dictionary:
			continue
		var site: Dictionary = settlement(str(entry.get("id", "")))
		if site.is_empty():
			continue
		site["pop"] = clampi(int(entry.get("pop", site["pop"])), 1, POP_CAP)
		site["growth"] = clampf(float(entry.get("growth", 0.0)), 0.0, GROWTH_SECONDS)
		site["relation"] = clampf(float(entry.get("relation", site["relation"])), 0.0, 100.0)
		site["vassal"] = bool(entry.get("vassal", false))
		site["cooldown"] = clampf(float(entry.get("cooldown", 0.0)), 0.0, RAID_COOLDOWN)
		site["travel"] = clampf(float(entry.get("travel", 0.0)), 0.0, maxf(TRADER_SECONDS, SCOUT_SECONDS))
		# v3 trade fields: v1/v2 saves get healthy defaults, never a failed restore.
		var stock: Dictionary = site["stock"]
		var saved_trade_stock: Variant = entry.get("stock", {})
		if saved_trade_stock is Dictionary:
			for resource: Variant in (saved_trade_stock as Dictionary):
				if stock.has(str(resource)):
					stock[str(resource)] = clampi(int(saved_trade_stock[resource]), 0, TRADE_STOCK_TARGET * 2)
		site["traded"] = clampf(float(entry.get("traded", 0.0)), 0.0, float(TRADE_DAILY_CAP))
		site["trade_day"] = maxi(0, int(entry.get("trade_day", 0)))
		site["restock"] = clampf(float(entry.get("restock", 0.0)), 0.0, TRADE_RESTOCK_SECONDS)
		site["tithe"] = clampf(float(entry.get("tithe", 0.0)), 0.0, TITHE_SECONDS)
		var order: Variant = entry.get("order", {})
		if order is Dictionary:
			var mode: String = str(order.get("mode", ""))
			var resource: String = str(order.get("resource", ""))
			if mode in ["sell", "buy"] and stock.has(resource):
				site["order"] = {"mode": mode, "resource": resource, "qty": clampi(int(order.get("qty", 0)), 0, TRADE_CAPACITY)}
		if bool(site["vassal"]) and not (saved_trade_stock is Dictionary):
			site["tithe"] = 0.0
	var posts: Variant = data.get("outposts", [])
	if posts is Array:
		for entry: Variant in posts:
			if entry is Dictionary and outposts.size() < OUTPOST_MAX:
				var pos := Vector2(float(entry.get("x", 0.0)), float(entry.get("z", 0.0)))
				if absf(pos.x) <= HALF and absf(pos.y) <= HALF:
					pos = dry_ground_near(pos)   # saves from before the river: never leave one in it
					var id: int = int(entry.get("id", _next_outpost))
					outposts.append({"id": id, "pos": pos})
					_next_outpost = maxi(_next_outpost, id + 1)
	var bought: Variant = data.get("deeds", [])
	if bought is Array:
		for entry: Variant in bought:
			if entry is Dictionary and deeds.size() < DEED_MAX:
				var spot := Vector2(float(entry.get("x", 0.0)), float(entry.get("z", 0.0)))
				if is_finite(spot.x) and is_finite(spot.y) and absf(spot.x) <= HALF and absf(spot.y) <= HALF:
					deeds.append(spot)
	var felled: Variant = data.get("cleared", [])
	if felled is Array:
		for entry: Variant in felled:
			if entry is Dictionary and cleared.size() < CLEAR_MAX:
				var tile := Vector2i(int(entry.get("x", 0)), int(entry.get("y", 0)))
				var centre: Vector2 = tile_centre(tile)
				if absf(centre.x) <= HALF and absf(centre.y) <= HALF:
					cleared[_tile_key(tile)] = clampf(float(entry.get("at", 0.0)), 0.0, elapsed)
		cleared_revision += 1
	var march: Variant = data.get("raid", {})
	if march is Dictionary and not (march as Dictionary).is_empty() and not settlement(str(march.get("site", ""))).is_empty():
		var total: float = maxf(float(march.get("total", 1.0)), 1.0)
		raid = {"site": str(march["site"]), "strength": maxi(0, int(march.get("strength", 0))), "fighters": maxi(0, int(march.get("fighters", 0))),
			"left": clampf(float(march.get("left", 0.0)), 0.0, total), "total": total,
			"start": Vector2(float(march.get("x", 0.0)), float(march.get("z", 0.0)))}
	# Exploration finds: additive; old saves simply have none discovered yet.
	var saved_finds: Variant = data.get("finds", {})
	if saved_finds is Dictionary:
		var found_read: Variant = (saved_finds as Dictionary).get("found", {})
		if found_read is Dictionary:
			for id: Variant in (found_read as Dictionary):
				if not find_by_id(str(id)).is_empty():
					finds_found[str(id)] = clampf(float(found_read[id]), 0.0, elapsed)
		var blessing_read: Variant = (saved_finds as Dictionary).get("blessings", {})
		if blessing_read is Dictionary:
			for blessing: Variant in (blessing_read as Dictionary):
				blessings[str(blessing)] = clampf(float(blessing_read[blessing]), 0.0, elapsed + BLESSING_SECONDS)
		var relic_read: Variant = (saved_finds as Dictionary).get("relics", [])
		if relic_read is Array:
			for relic: Variant in (relic_read as Array):
				for find: Dictionary in finds:
					if str(find.get("relic", "")) == str(relic) and not has_relic(str(relic)):
						relics.append(str(relic))
	# Streaming deltas: additive; old saves have explored nothing beyond the edge.
	var saved_stream: Variant = data.get("stream", {})
	if saved_stream is Dictionary:
		for key: Variant in (saved_stream as Dictionary):
			if stream_deltas.size() >= STREAM_DELTA_MAX:
				break
			var chunk: Vector2i = _stream_chunk_from_key(str(key))
			var entry: Variant = (saved_stream as Dictionary)[key]
			if not is_outer_chunk(chunk) or not entry is Dictionary:
				continue
			var delta: Dictionary = {"visited": clampf(float((entry as Dictionary).get("visited", 0.0)), 0.0, elapsed), "felled": {}}
			var felled_read: Variant = (entry as Dictionary).get("felled", {})
			if felled_read is Dictionary:
				for index: Variant in (felled_read as Dictionary):
					if (delta["felled"] as Dictionary).size() >= STREAM_FELLED_MAX:
						break
					(delta["felled"] as Dictionary)[str(int(str(index)))] = clampf(float(felled_read[index]), 0.0, elapsed)
			stream_deltas[_stream_key(chunk)] = delta
	revision += 1
	return true
