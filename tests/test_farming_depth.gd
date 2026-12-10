extends SceneTree

# Farming depth: crop soil thins under work, recovers at rest, pasture compost and
# rotation sustain it, fallow is an explicit rest verb, and a rich-soil haul can
# start a harvest festival. Old saves (no soil/fallow keys) read rich and worked.
const Sim = preload("res://scripts/game/village_sim.gd")
var checks: int = 0
var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func check(value: bool, text: String) -> void:
	checks += 1
	if not value:
		failures.append(text)
		printerr("FAIL ", text)


func fresh() -> Variant:
	var sim = Sim.new()
	sim.paused = false
	sim.next_raid_at = 1.0e9
	return sim


func building(sim, type: String) -> Dictionary:
	for b: Dictionary in sim.buildings:
		if str(b["type"]) == type:
			return b
	return {}


func staff(sim, type: String) -> void:
	var post: Dictionary = building(sim, type)
	for u: Dictionary in sim.units:
		if str(u["type"]) == str(sim.building_specs[type].get("workplace", "")):
			u["workplace"] = int(post["id"])
			u["order"] = []
			u["hold"] = false


func run(sim, seconds: float) -> void:
	var t: float = 0.0
	while t < seconds:
		sim.tick(0.5)
		t += 0.5


func _run() -> void:
	test_old_save_defaults()
	test_soil_thins_and_thins_yield()
	test_rest_recovers()
	test_compost_and_rotation_sustain()
	test_fallow()
	test_festival()
	test_save_round_trip()
	print("FARMING_DEPTH ", "PASS" if failures.is_empty() else "FAIL", " checks=", checks, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)


func test_old_save_defaults() -> void:
	var sim = fresh()
	var farm: Dictionary = building(sim, "farm")
	check(not farm.has("soil") and sim.soil_of(farm) == 1.0, "old saves read rich soil")
	check(sim.soil_factor(farm) == 1.0, "rich soil yields in full")
	check(str(sim.soil_state(farm)["state"]) == "rich", "rich soil is labelled rich")
	check(str(sim.soil_state(building(sim, "hall"))["state"]) == "none", "non-fields have no soil state")


func test_soil_thins_and_thins_yield() -> void:
	var sim = fresh()
	staff(sim, "farm")
	var farm: Dictionary = building(sim, "farm")
	var rich_rate: float = sim.production_rate(farm)
	run(sim, 600.0)
	check(sim.soil_of(farm) < 0.85, "a staffed field's soil thins under work (%.2f)" % sim.soil_of(farm))
	farm["soil"] = 0.0
	check(sim.soil_factor(farm) > 0.5, "tired soil never yields nothing")
	check(sim.production_rate(farm) < rich_rate, "tired soil thins the yield")
	check(str(sim.soil_state(farm)["label"]).contains("tired out"), "tired soil is labelled honestly")


func test_rest_recovers() -> void:
	var sim = fresh()
	var farm: Dictionary = building(sim, "farm")
	farm["soil"] = 0.4
	for u: Dictionary in sim.units:
		u["hold"] = true   # nobody posted (and no auto-assign): the field rests
	run(sim, 600.0)
	check(sim.soil_of(farm) > 0.5, "an unstaffed field's soil recovers (%.2f)" % sim.soil_of(farm))


func test_compost_and_rotation_sustain() -> void:
	var sim = fresh()
	check(not sim.compost_active() and not sim.rotation_active(), "no pasture, no compost or rotation yet")
	sim.buildings.append(sim._new_building("pasture", 15, 11, false))
	check(sim.compost_active(), "a standing pasture composts the fields")
	check(not sim.rotation_active(), "rotation also needs a grove")
	sim.buildings.append(sim._new_building("grove", 15, 7, false))
	check(sim.rotation_active(), "wheat, berries and grazing together is rotation")
	staff(sim, "farm")
	var farm: Dictionary = building(sim, "farm")
	farm["soil"] = 0.8
	run(sim, 600.0)
	check(sim.soil_of(farm) >= 0.8, "compost and rotation sustain a staffed field (%.2f)" % sim.soil_of(farm))
	check(str(sim.soil_state(farm)["label"]).contains("compost"), "the label names the compost helping it")


func test_fallow() -> void:
	var sim = fresh()
	staff(sim, "farm")
	var farm: Dictionary = building(sim, "farm")
	farm["soil"] = 0.3
	check(sim.set_fallow(int(farm["id"]), true), "a field can be rested fallow")
	check(sim.production_rate(farm) == 0.0, "a fallow field yields nothing")
	var before: float = sim.soil_of(farm)
	run(sim, 300.0)
	check(sim.soil_of(farm) > before + 0.1, "fallow soil recovers fast (%.2f)" % sim.soil_of(farm))
	check(str(sim.soil_state(farm)["state"]) == "resting", "fallow is labelled resting")
	check(sim.set_fallow(int(farm["id"]), false) and sim.production_rate(farm) > 0.0, "the field can go back to work")
	check(not sim.set_fallow(int(building(sim, "hall")["id"]), true), "only fields can lie fallow")


func test_festival() -> void:
	var sim = fresh()
	var farm: Dictionary = building(sim, "farm")
	farm["reserve"] = 150.0
	sim.resources["food"] = 0.0
	var morale: float = sim.needs.morale
	check(sim.collect(int(farm["id"])) >= 100, "the rich haul is collected")
	check(sim.needs.morale > morale, "a rich-soil haul starts a harvest festival (+morale)")
	check(sim.notice.contains("Harvest festival"), "the festival is announced")
	farm["reserve"] = 150.0
	var again: float = sim.needs.morale
	sim.collect(int(farm["id"]))
	check(sim.needs.morale == again, "festivals do not chain back to back")
	var tired = fresh()
	var tired_farm: Dictionary = building(tired, "farm")
	tired_farm["soil"] = 0.2
	tired_farm["reserve"] = 150.0
	tired.resources["food"] = 0.0
	var tired_morale: float = tired.needs.morale
	tired.collect(int(tired_farm["id"]))
	check(tired.needs.morale == tired_morale, "tired soil throws no festival")


func test_save_round_trip() -> void:
	var sim = fresh()
	var farm: Dictionary = building(sim, "farm")
	farm["soil"] = 0.42
	farm["fallow"] = true
	sim.festival_at = 123.0
	var restored = fresh()
	check(restored.restore_state(sim.export_state()), "a farming save restores")
	var restored_farm: Dictionary = building(restored, "farm")
	check(is_equal_approx(restored.soil_of(restored_farm), 0.42), "soil survives the save")
	check(bool(restored_farm.get("fallow", false)), "fallow survives the save")
	check(restored.festival_at == 123.0, "the festival clock survives the save")
	var old: Dictionary = sim.export_state()
	old.erase("festival_at")
	for b: Dictionary in old["buildings"]:
		b.erase("soil")
		b.erase("fallow")
	var old_restored = fresh()
	check(old_restored.restore_state(old), "a pre-farming save still loads")
	check(old_restored.soil_of(building(old_restored, "farm")) == 1.0, "pre-farming fields read rich")
