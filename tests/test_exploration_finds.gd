extends SceneTree

# Exploration finds: seeded shrines/temples, offerings grant blessings/relics,
# effects bend regeneration, and discoveries survive a save round-trip while
# old saves (no finds key) still load undiscovered.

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


func _run() -> void:
	var realm = RealmMap.new()
	realm.generate(7)
	check(realm.finds.size() == 6, "six finds seeded")
	for find: Dictionary in realm.finds:
		var pos: Vector2 = find["pos"]
		check(not realm.is_water(pos.x, pos.y), "%s on dry ground" % find["id"])
		check(pos.length() > 60.0, "%s out in the realm, not at home" % find["id"])
		check(str(realm.find_state(str(find["id"]))["state"]) == "undiscovered", "%s starts undiscovered" % find["id"])
	var shrine: Dictionary = realm.find_by_id("grove_shrine")
	check(str(realm.find_at(shrine["pos"])["id"]) == "grove_shrine", "tap finds the shrine")
	check(realm.find_at(Vector2.ZERO).is_empty(), "nothing at the manor centre")
	check(realm.regrow_seconds() == RealmMap.REGROW_SECONDS, "no grove blessing yet")
	var result: Dictionary = realm.offer_find("grove_shrine")
	check(str(result.get("blessing", "")) == "grove", "offering grants grove blessing")
	check(realm.blessing_active("grove"), "grove blessing active")
	check(realm.regrow_seconds() == RealmMap.REGROW_SECONDS * 0.5, "forest regrows twice as fast")
	check(str(realm.find_state("grove_shrine")["state"]) == "blessed", "card state blessed")
	realm.advance(RealmMap.BLESSING_SECONDS + 1.0)
	check(not realm.blessing_active("grove"), "blessing fades")
	check(str(realm.find_state("grove_shrine")["state"]) == "quiet", "known but quiet after fading")
	realm.offer_find("tide_shrine")
	check(realm.fish_recover_seconds() == RealmMap.FISH_RECOVER_SECONDS * 0.5, "fish recover twice as fast")
	check(realm.blessing_factor("hearth") == 1.0, "hearth factor plain without offering")
	realm.offer_find("hearth_shrine")
	check(realm.blessing_factor("hearth") == 1.15, "hearth factor 1.15")
	var temple: Dictionary = realm.offer_find("ember_temple")
	check(str(temple.get("relic", "")) == "ember_relic", "temple gives the Ember Relic")
	check(realm.relic_factor() == 1.05, "relic factor 1.05")
	check(realm.offer_find("ember_temple").is_empty(), "relic given once only")
	check(realm.offer_find("nope").is_empty(), "unknown find refused")
	var readout: Dictionary = realm.finds_readout()
	check(int(readout["found"]) == 4 and int(readout["total"]) == 6, "readout counts found")
	# Save round-trip keeps discoveries, blessings and relics.
	var saved: Dictionary = realm.to_dict()
	var restored = RealmMap.new()
	check(restored.from_dict(saved), "save with finds loads")
	check(restored.has_relic("ember_relic"), "relic survives save")
	check(restored.blessing_active("hearth"), "blessing survives save")
	check(int(restored.finds_readout()["found"]) == 4, "found count survives save")
	# Old save without the finds key loads undiscovered.
	saved.erase("finds")
	var old = RealmMap.new()
	check(old.from_dict(saved), "old save without finds loads")
	check(int(old.finds_readout()["found"]) == 0, "old save starts undiscovered")
	check(old.relic_factor() == 1.0, "old save has no relic bonus")
	print("EXPLORATION_FINDS %s checks=%d failures=%d" % ["PASS" if failures.is_empty() else "FAIL", checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
