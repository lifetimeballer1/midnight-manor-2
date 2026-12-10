extends SceneTree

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


func _run() -> void:
	test_deepenings()
	test_wanderers()
	test_names_traits()
	test_save_round_trip()
	print("SEASONS_WANDERERS ", "PASS" if failures.is_empty() else "FAIL", " checks=", checks, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)


func test_deepenings() -> void:
	var sim = Sim.new()
	check(sim.seasons.phase_id() == "high_autumn", "village starts in High Autumn")
	check(sim.seasons.food_multiplier() == 1.0, "High Autumn keeps the plain food pace")
	check("Deep Autumn in ~10 min" in sim.seasons.label(), "forecast names the next deepening honestly")
	sim.seasons.tick(sim, 601.0)
	check(sim.seasons.phase_id() == "deep_autumn", "autumn deepens after its span")
	check(sim.seasons.food_multiplier() == 0.95, "Deep Autumn slows food work 5%")
	check(sim.seasons.chronicle_entries.any(func(e): return "Deep Autumn settles" in e), "season turn is written in the chronicle")
	sim.seasons.tick(sim, 480.0)
	check(sim.seasons.phase_id() == "first_snow", "first snow follows deep autumn")
	check(sim.seasons.food_multiplier() == 0.80, "First Snow slows food work 20%")
	sim.seasons.tick(sim, 300.0)
	check(sim.seasons.phase_id() == "thaw", "thaw follows first snow")
	sim.seasons.tick(sim, 240.0)
	check(sim.seasons.phase_id() == "high_autumn", "the year returns to High Autumn, never generic spring")


func test_wanderers() -> void:
	var sim = Sim.new()
	sim.seasons.next_visit_in = 1.0
	sim.seasons.tick(sim, 1.0)
	check(sim.seasons.visitor == "tinker", "the tinker visits first")
	sim.resources["gold"] = 100.0
	sim.resources["wood"] = 0.0
	sim.resources["stone"] = 0.0
	check(sim.seasons.greet(sim), "tinker trade goes through at the stated cost")
	check(sim.resources["gold"] == 85.0, "tinker takes exactly 15 gold")
	check(sim.resources["wood"] == 25.0 and sim.resources["stone"] == 10.0, "tinker leaves the stated goods")
	check(not sim.seasons.greet(sim), "one exchange per visit")
	sim.seasons.tick(sim, 181.0)
	check(sim.seasons.visitor.is_empty(), "wanderer leaves when the stay ends")
	sim.seasons.next_visit_in = 1.0
	sim.seasons.tick(sim, 1.0)
	check(sim.seasons.visitor == "hedge_witch", "the hedge-witch visits next")
	sim.resources["food"] = 50.0
	sim.needs.morale = 50.0
	sim.units[0]["hp"] = float(sim.units[0]["max_hp"]) * 0.5
	check(sim.seasons.greet(sim), "hedge-witch blessing goes through")
	check(sim.resources["food"] == 40.0, "blessing takes exactly 10 food")
	check(sim.needs.morale == 56.0, "blessing lifts morale by 6")
	check(float(sim.units[0]["hp"]) > float(sim.units[0]["max_hp"]) * 0.5, "blessing eases wounds")


func test_names_traits() -> void:
	var sim = Sim.new()
	for u: Dictionary in sim.units:
		check(str(u.get("name", "")) != "", "every villager has a name")
		check(str(u.get("trait", "")) != "", "every villager has one trait")
	var farm: Dictionary = {}
	for b: Dictionary in sim.buildings:
		if str(sim.building_specs[b["type"]].get("production", "")) == "food":
			farm = b
			break
	if not farm.is_empty():
		for u: Dictionary in sim.units:
			u["workplace"] = -1
		sim.units[0]["workplace"] = int(farm["id"])
		sim.units[0]["trait"] = "green_thumb"
		check(absf(sim.seasons.trait_factor(sim, farm) - 1.05) < 0.001, "green thumb adds 5% at food work")
		sim.units[0]["trait"] = "strong_back"
		check(sim.seasons.trait_factor(sim, farm) == 1.0, "strong back does not help food work")


func test_save_round_trip() -> void:
	var sim = Sim.new()
	sim.seasons.tick(sim, 700.0)
	sim.seasons.note("A bell tolled in the trees, though no one rang it.")
	var state: Dictionary = sim.export_state()
	check(state.has("seasons"), "seasons are saved additively")
	var restored = Sim.new()
	check(restored.restore_state(state), "save with seasons loads")
	check(restored.seasons.phase_id() == "deep_autumn", "season survives save/load")
	check(restored.seasons.chronicle_entries.size() == sim.seasons.chronicle_entries.size(), "chronicle survives save/load")
	state.erase("seasons")
	for u: Dictionary in state["units"]:
		u.erase("name")
		u.erase("trait")
	var legacy = Sim.new()
	check(legacy.restore_state(state), "old save without seasons or names still loads")
	check(legacy.seasons.phase_id() == "high_autumn", "old save starts in High Autumn")
	check(str(legacy.units[0].get("name", "")) != "", "old villagers gain names on load")
