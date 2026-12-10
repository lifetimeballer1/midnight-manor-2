extends RefCounted

# Seasons as deepenings of the endless autumn (brainstorm slice 6), plus the
# wanderer cast v1 and a village chronicle diary. The realm keeps its own
# season wheel (season_rules.gd); this is the village's felt year: High Autumn
# deepens, first snow hushes the vale, a brief thaw, then autumn again.
# Everything here is additive in saves: old villages start in High Autumn.

const PHASES: Array[Dictionary] = [
	{"id": "high_autumn", "name": "High Autumn", "seconds": 600.0, "food": 1.0,
		"line": "Harvest weather. Food work runs at its plain pace."},
	{"id": "deep_autumn", "name": "Deep Autumn", "seconds": 480.0, "food": 0.95,
		"line": "Mist thickens and nights bite. Food work runs 5% slower."},
	{"id": "first_snow", "name": "First Snow", "seconds": 300.0, "food": 0.80,
		"line": "Snow hushes the vale. Food work runs 20% slower; stores matter."},
	{"id": "thaw", "name": "The Thaw", "seconds": 240.0, "food": 1.10,
		"line": "Meltwater and woodsmoke. Food work runs 10% keener."},
]
const FIRST_VISIT_SECONDS: float = 420.0
const VISIT_STAY_SECONDS: float = 180.0
const VISIT_GAP_SECONDS: float = 600.0
const CHRONICLE_CAP: int = 24
const NAMES: Array[String] = ["Marta", "Bram", "Sella", "Fen", "Odile", "Tam", "Wren", "Hollis",
	"Petra", "Silas", "Maren", "Corin", "Alba", "Rurik", "Tansy", "Emrys", "Lio", "Greta", "Osric", "Vale"]
const TRAITS: Array[Dictionary] = [
	{"id": "green_thumb", "name": "green thumb", "line": "+5% food work while posted"},
	{"id": "strong_back", "name": "strong back", "line": "+5% wood and stone work while posted"},
	{"id": "deft_hands", "name": "deft hands", "line": "+5% gold and insight work while posted"},
	{"id": "night_owl", "name": "night owl", "line": "+3% any work while posted"},
]
const WANDERERS: Dictionary = {
	"tinker": {"name": "Bram the tinker", "cost": {"gold": 15}, "goods": {"wood": 25, "stone": 10},
		"arrive": "Bram the tinker rattles in by the forest path, pots chiming.",
		"greet": "Bram trades fair: timber and stone for your coin, and a story free.",
		"button": "Trade with Bram · 15 Gold for 25 Wood, 10 Stone"},
	"hedge_witch": {"name": "Sella the hedge-witch", "cost": {"food": 10}, "goods": {},
		"arrive": "Sella the hedge-witch comes out of the mist, herbs at her belt.",
		"greet": "Sella blesses the hearths. The village breathes easier.",
		"button": "Ask Sella's blessing · 10 Food, +6 morale, wounds eased"},
}

var clock: float = 0.0            # seconds into the deepening cycle
var phase_index: int = 0
var next_visit_in: float = FIRST_VISIT_SECONDS
var visitor: String = ""          # wanderer kind currently in the village, "" = none
var visitor_left: float = 0.0
var visitor_greeted: bool = false
var visits: int = 0
var chronicle_entries: Array[String] = []


static func cycle_seconds() -> float:
	var total: float = 0.0
	for phase: Dictionary in PHASES:
		total += float(phase["seconds"])
	return total


func phase() -> Dictionary:
	return PHASES[clampi(phase_index, 0, PHASES.size() - 1)]


func phase_id() -> String:
	return str(phase()["id"])


func food_multiplier() -> float:
	return float(phase()["food"])


func seconds_to_next_phase() -> float:
	var start: float = 0.0
	for index: int in phase_index:
		start += float(PHASES[index]["seconds"])
	return maxf(0.0, start + float(phase()["seconds"]) - clock)


# Honest forecast: what season it is, what it does, and what comes next.
func label() -> String:
	var next_phase: Dictionary = PHASES[(phase_index + 1) % PHASES.size()]
	return "%s · %s %s in ~%d min." % [str(phase()["name"]), str(phase()["line"]),
		str(next_phase["name"]), maxi(1, int(ceil(seconds_to_next_phase() / 60.0)))]


func short_label() -> String:
	return str(phase()["name"])


func note(entry: String) -> void:
	if entry.is_empty():
		return
	chronicle_entries.append(entry)
	while chronicle_entries.size() > CHRONICLE_CAP:
		chronicle_entries.pop_front()


func tick(sim, dt: float) -> void:
	clock += dt
	if clock >= cycle_seconds():
		clock = fmod(clock, cycle_seconds())
	var at: float = clock
	var index: int = 0
	while index < PHASES.size() - 1 and at >= float(PHASES[index]["seconds"]):
		at -= float(PHASES[index]["seconds"])
		index += 1
	if index != phase_index:
		phase_index = index
		var line: String = "%s settles over the vale. %s" % [str(phase()["name"]), str(phase()["line"])]
		sim.notice = line
		note(line)
		sim.chronicle.queue_banner("The Vale", line)
		if phase_id() == "thaw":
			sim.needs.morale = clampf(sim.needs.morale + 3.0, 0.0, 100.0)
		elif phase_id() == "first_snow":
			sim.needs.morale = clampf(sim.needs.morale - 2.0, 0.0, 100.0)
	_visitor_tick(sim, dt)


func _visitor_tick(sim, dt: float) -> void:
	if visitor.is_empty():
		next_visit_in -= dt
		if next_visit_in <= 0.0:
			next_visit_in = 0.0
			visitor = "tinker" if visits % 2 == 0 else "hedge_witch"
			visits += 1
			visitor_left = VISIT_STAY_SECONDS
			visitor_greeted = false
			var line: String = str(WANDERERS[visitor]["arrive"])
			sim.notice = line + " Greet them in People."
			note(line)
			sim.chronicle.queue_banner(str(WANDERERS[visitor]["name"]), line)
		return
	visitor_left -= dt
	if visitor_left <= 0.0:
		var line: String = "%s takes the forest path again." % str(WANDERERS[visitor]["name"])
		sim.notice = line
		note(line)
		visitor = ""
		visitor_left = 0.0
		next_visit_in = VISIT_GAP_SECONDS


func visitor_label() -> String:
	if visitor.is_empty():
		return "No wanderer in the village. The path is quiet."
	return "%s is here for ~%d more min.%s" % [str(WANDERERS[visitor]["name"]),
		maxi(1, int(ceil(visitor_left / 60.0))), " Already greeted." if visitor_greeted else ""]


func greet_reason(sim) -> String:
	if visitor.is_empty():
		return "No wanderer is visiting."
	if visitor_greeted:
		return "Already greeted this visit."
	for resource: String in WANDERERS[visitor]["cost"]:
		if float(sim.resources.get(resource, 0.0)) < float(WANDERERS[visitor]["cost"][resource]):
			return "Needs %d %s." % [int(WANDERERS[visitor]["cost"][resource]), resource.capitalize()]
	return ""


# One honest exchange per visit: stated cost, stated goods, no hidden dice.
func greet(sim) -> bool:
	if not greet_reason(sim).is_empty():
		sim.notice = greet_reason(sim)
		return false
	for resource: String in WANDERERS[visitor]["cost"]:
		sim.resources[resource] = float(sim.resources.get(resource, 0.0)) - float(WANDERERS[visitor]["cost"][resource])
	var banked: Array[String] = []
	for resource: String in WANDERERS[visitor]["goods"]:
		var accepted: int = sim._bank(resource, float(WANDERERS[visitor]["goods"][resource]))
		banked.append("+%d %s" % [accepted, resource.capitalize()])
	if visitor == "hedge_witch":
		sim.needs.morale = clampf(sim.needs.morale + 6.0, 0.0, 100.0)
		for u: Dictionary in sim.units:
			if float(u["hp"]) > 0.0:
				u["hp"] = minf(float(u["max_hp"]), float(u["hp"]) + float(u["max_hp"]) * 0.2)
	visitor_greeted = true
	var line: String = str(WANDERERS[visitor]["greet"])
	sim.notice = line + (" " + ", ".join(banked) + "." if not banked.is_empty() else "")
	note(line)
	sim.chronicle.queue_banner(str(WANDERERS[visitor]["name"]), line)
	return true


# --- named villagers ---------------------------------------------------------

static func name_for(unit_id: int) -> String:
	return NAMES[posmod(unit_id * 7 + 3, NAMES.size())]


static func trait_for(unit_id: int) -> Dictionary:
	return TRAITS[posmod(unit_id * 5 + 1, TRAITS.size())]


# Additive unit keys; old saves gain names on load, nobody is renamed.
func ensure_names(units: Array) -> void:
	for u: Dictionary in units:
		if not u.get("name") is String or str(u["name"]).is_empty():
			u["name"] = name_for(int(u["id"]))
		if not u.get("trait") is String or str(u["trait"]).is_empty():
			u["trait"] = str(trait_for(int(u["id"]))["id"])


static func trait_line(trait_id: String) -> String:
	for trait_data: Dictionary in TRAITS:
		if str(trait_data["id"]) == trait_id:
			return "%s — %s" % [str(trait_data["name"]), str(trait_data["line"])]
	return ""


# Small real modifier from posted villagers' traits, capped so a lucky roster
# never becomes the economy. Only counts hands actually at the workplace.
func trait_factor(sim, building: Dictionary) -> float:
	var resource: String = str(sim.building_specs[building["type"]].get("production", ""))
	var bonus: float = 0.0
	for u: Dictionary in sim.units:
		if int(u["workplace"]) != int(building["id"]) or float(u["hp"]) <= 0.0:
			continue
		match str(u.get("trait", "")):
			"green_thumb":
				if resource == "food":
					bonus += 0.05
			"strong_back":
				if resource in ["wood", "lumber", "stone"]:
					bonus += 0.05
			"deft_hands":
				if resource in ["gold", "insight"]:
					bonus += 0.05
			"night_owl":
				bonus += 0.03
	return 1.0 + minf(0.10, bonus)


# --- save --------------------------------------------------------------------

func state() -> Dictionary:
	return {"clock": clock, "phase": phase_index, "next_visit_in": next_visit_in,
		"visitor": visitor, "visitor_left": visitor_left, "visitor_greeted": visitor_greeted,
		"visits": visits, "chronicle": chronicle_entries.duplicate()}


func valid(data: Variant) -> bool:
	if data == null:
		return true   # old saves predate the deepening year
	if not data is Dictionary:
		return false
	for field: String in ["clock", "next_visit_in", "visitor_left"]:
		var value: Variant = data.get(field, 0.0)
		if not (value is int or value is float) or not is_finite(float(value)) or float(value) < 0.0:
			return false
	if float(data.get("clock", 0.0)) >= cycle_seconds():
		return false
	var saved_phase: Variant = data.get("phase", 0)
	if not (saved_phase is int or saved_phase is float) or int(saved_phase) < 0 or int(saved_phase) >= PHASES.size():
		return false
	if str(data.get("visitor", "")) not in ["", "tinker", "hedge_witch"]:
		return false
	if not data.get("visitor_greeted", false) is bool:
		return false
	var entries: Variant = data.get("chronicle", [])
	if not entries is Array or entries.size() > CHRONICLE_CAP:
		return false
	for entry: Variant in entries:
		if not entry is String:
			return false
	return true


func restore(data: Variant) -> void:
	if not data is Dictionary:
		return
	clock = clampf(float(data.get("clock", 0.0)), 0.0, cycle_seconds() - 0.001)
	phase_index = clampi(int(data.get("phase", 0)), 0, PHASES.size() - 1)
	next_visit_in = maxf(0.0, float(data.get("next_visit_in", FIRST_VISIT_SECONDS)))
	visitor = str(data.get("visitor", ""))
	visitor_left = maxf(0.0, float(data.get("visitor_left", 0.0)))
	visitor_greeted = bool(data.get("visitor_greeted", false))
	visits = maxi(0, int(data.get("visits", 0)))
	chronicle_entries.clear()
	for entry: Variant in data.get("chronicle", []):
		chronicle_entries.append(str(entry))
