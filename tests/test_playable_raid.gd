extends SceneTree

# Phase 2: a playable neighbour raid owns a mission in the realm save, settles once
# through the old raid math, and keeps its battle model across a JSON round trip.
# The view itself is a thin presentation layer over these bodies.

const RealmMap = preload("res://scripts/game/realm_map.gd")

var checks: int = 0
var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		printerr("FAIL ", message)


func _fresh():
	var realm = RealmMap.new()
	realm.generate(7)
	realm.take_events()
	return realm


func _battle() -> Dictionary:
	return {"site": "ashfen", "clock": 0.0, "status": "running", "rallied": false,
		"army": [{"id": 1, "type": "warrior", "x": 3.0, "y": 4.0, "hp": 80.0, "max_hp": 80.0,
			"damage": 12.0, "range": 1.1, "speed": 2.0, "cooldown": 0.0}],
		"enemies": [{"type": "raider", "x": 17.0, "y": 3.0, "hp": 45.0, "max_hp": 45.0,
			"damage": 7.0, "range": 1.2, "speed": 1.6, "cooldown": 0.0}]}


func _run() -> void:
	_start_checks()
	_settle_checks()
	_save_checks()
	print("test_playable_raid: %d checks, %d failures" % [checks, failures.size()])
	if failures.is_empty():
		print("PASS test_playable_raid")
	quit(0 if failures.is_empty() else 1)


func _start_checks() -> void:
	var realm = _fresh()
	var id: String = str(realm.settlements[0]["id"])
	check(realm.playable_raid_reason(id, 2).is_empty(), "two fighters can march")
	check(not realm.playable_raid_reason(id, 1).is_empty(), "one fighter cannot march")
	check(realm.start_playable_raid(id, 3, 6, _battle()), "the playable mission starts")
	check(str(realm.raid_mission["site"]) == id, "the mission names its target")
	check(str(realm.raid_mission["stage"]) == "battle", "the mission is in the battle stage")
	check((realm.raid_mission["battle"] as Dictionary).has("army"), "the battle model is stored")
	check(not realm.playable_raid_reason(str(realm.settlements[1]["id"]), 2).is_empty(), "only one warband at a time")
	check(not realm.start_playable_raid(str(realm.settlements[1]["id"]), 3, 6, _battle()), "a second mission is refused")


func _settle_checks() -> void:
	var won = _fresh()
	var id: String = str(won.settlements[0]["id"])
	won.start_playable_raid(id, 3, 6, _battle())
	won.take_events()
	var population: int = int(won.settlement(id)["pop"])
	var result: Dictionary = won.resolve_playable_raid("won")
	check(bool(result["won"]), "the battle's win is honoured")
	check(float((result["loot"] as Dictionary).get("gold", 0.0)) > 0.0, "a win pays loot")
	check(int(won.settlement(id)["pop"]) < population, "a win shrinks the neighbour")
	check(float(won.settlement(id)["cooldown"]) > 0.0, "the target goes on guard")
	check(won.raid_mission.is_empty(), "the mission is cleared")
	check(won.resolve_playable_raid("won").is_empty(), "a playable raid settles only once")
	var kinds: Array[String] = []
	for event: Dictionary in won.take_events():
		kinds.append(str(event["kind"]))
	check(kinds.has("raid_won"), "the win is announced through the shared event")

	var lost = _fresh()
	var lost_id: String = str(lost.settlements[1]["id"])
	lost.start_playable_raid(lost_id, 3, 6, _battle())
	lost.take_events()
	check(not bool(lost.resolve_playable_raid("lost")["won"]), "a battle loss is honoured")
	check(lost.raid_mission.is_empty(), "the loss clears the mission")

	var out = _fresh()
	var out_id: String = str(out.settlements[2]["id"])
	out.start_playable_raid(out_id, 3, 6, _battle())
	var withdrawn: Dictionary = out.resolve_playable_raid("withdrawn")
	check(bool(withdrawn["withdrawn"]) and (withdrawn["loot"] as Dictionary).is_empty(), "withdrawal pays nothing")


func _save_checks() -> void:
	var realm = _fresh()
	var id: String = str(realm.settlements[0]["id"])
	realm.start_playable_raid(id, 3, 7, _battle())
	var restored = RealmMap.new()
	check(restored.from_dict(JSON.parse_string(JSON.stringify(realm.to_dict()))), "a mid-battle mission saves")
	check(str(restored.raid_mission["site"]) == id, "the target survives JSON")
	check(int(restored.raid_mission["fighters"]) == 3, "the warband size survives JSON")
	check((restored.raid_mission["battle"] as Dictionary)["army"].size() == 1, "the battle bodies survive JSON")
	check(bool(restored.resolve_playable_raid("won")["won"]), "a restored mission can be settled")
