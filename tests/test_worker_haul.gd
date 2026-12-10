extends SceneTree
const Sim = preload("res://scripts/game/village_sim.gd")
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void: _run.call_deferred()

func check(value: bool, text: String) -> void:
	checks += 1
	if not value:
		failures.append(text)
		printerr("FAIL ", text)

func place(sim, type_name: String, x: int, y: int) -> Dictionary:
	var b: Dictionary = sim._new_building(type_name, x, y, false)
	sim.buildings.append(b)
	sim._invalidate()
	return b

func worker(sim, role: String, x: float, y: float) -> Dictionary:
	sim._add_unit(role)
	var u: Dictionary = sim.units.back()
	u["x"] = x
	u["y"] = y
	return u

func _run() -> void:
	# Built-up village: cottages and a wall row with one gap, workplaces at
	# the corners, two hands sharing one mine. Every posted collector must
	# complete haul trips; nobody may stand at a stand indefinitely.
	var sim = Sim.new()
	sim.units.clear()
	sim.buildings.clear()
	sim.next_raid_at = 100000.0
	place(sim, "hall", 9, 7)
	for spot in [[1, 1], [4, 1], [13, 1], [16, 1], [1, 12], [16, 12]]:
		place(sim, "cottage", spot[0], spot[1])
	for x in range(0, 20):
		if x != 10:
			place(sim, "wall", x, 3)
	var mine := place(sim, "mine", 11, 5)
	var farm := place(sim, "farm", 17, 7)
	var lumber := place(sim, "lumber", 1, 7)
	var hands: Array = []
	for role in ["miner", "miner", "farmer", "lumberjack"]:
		hands.append(worker(sim, role, 10.5, 10.5))
	sim.assign(int(hands[0]["id"]), int(mine["id"]))
	sim.assign(int(hands[1]["id"]), int(mine["id"]))
	sim.assign(int(hands[2]["id"]), int(farm["id"]))
	sim.assign(int(hands[3]["id"]), int(lumber["id"]))
	var hauled := {}
	var still := {}
	var last := {}
	var gold_before: float = float(sim.resources["gold"])
	for step in 360:  # 180 s
		sim.tick(0.5)
		sim.next_raid_at = 100000.0
		for u in hands:
			var id := int(u["id"])
			if float(u["carry"]) >= 1:
				hauled[id] = true
			var pos := Vector2(float(u["x"]), float(u["y"]))
			if last.has(id) and pos.distance_to(last[id]) < 0.001 and u["phase"] == "work":
				still[id] = float(still.get(id, 0.0)) + 0.5
			else:
				still[id] = 0.0
			last[id] = pos
	for u in hands:
		check(bool(hauled.get(int(u["id"]), false)), "%s completes a haul trip" % u["type"])
		check(float(still.get(int(u["id"]), 0.0)) < 30.0, "%s never stands frozen at its stand" % u["type"])
	check(float(sim.resources["gold"]) > gold_before, "miners bank gold at the Hall")

	# A keeper at a non-producing workplace never picks up a null load, and
	# a saved unit already holding one unsticks instead of freezing.
	var odd = Sim.new()
	odd.units.clear()
	odd.buildings.clear()
	odd.next_raid_at = 100000.0
	place(odd, "hall", 9, 7)
	var cottage := place(odd, "cottage", 4, 4)
	cottage["reserve"] = 50.0
	var apprentice := worker(odd, "apprentice", 8.5, 10.5)
	odd.assign(int(apprentice["id"]), int(cottage["id"]))
	var stuck := worker(odd, "farmer", 10.5, 6.5)
	stuck["carry"] = 6.0
	stuck["carry_resource"] = "<null>"
	for step in 60:
		odd.tick(0.5)
		odd.next_raid_at = 100000.0
	check(float(apprentice["carry"]) == 0.0, "keeper at a cottage hauls no null load")
	check(float(stuck["carry"]) == 0.0 and str(stuck["carry_resource"]) == "", "null load is dropped, carrier unsticks")
	check(not odd.resources.has("<null>"), "no null resource is banked")

	print("WORKER_HAUL %s checks=%d failures=%d" % ["PASS" if failures.is_empty() else "FAIL", checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
