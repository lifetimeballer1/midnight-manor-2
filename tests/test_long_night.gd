extends SceneTree

# Phase 1: the season clock runs on active time, the Long Night fires only at the
# fourth season's blood moon and settles once, council offices/decrees are validated
# and drive one set of effects, and the realm panel can read live benefit numbers.

const RealmMap = preload("res://scripts/game/realm_map.gd")
const SeasonRules = preload("res://scripts/game/season_rules.gd")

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


func _kinds(realm) -> Array[String]:
	var result: Array[String] = []
	for event: Dictionary in realm.take_events():
		result.append(str(event["kind"]))
	return result


func _run() -> void:
	_clock_checks()
	_event_checks()
	_settle_checks()
	_council_checks()
	_readout_checks()
	print("test_long_night: %d checks, %d failures" % [checks, failures.size()])
	if failures.is_empty():
		print("PASS test_long_night")
	quit(0 if failures.is_empty() else 1)


func _clock_checks() -> void:
	var realm = _fresh()
	realm.advance(90.0 * 4.0)
	check(realm.season_cursor == 4, "four phases advance the moon cursor")
	check(realm.season_cycle == 0 and SeasonRules.season_index_at(realm.season_cursor) == 0, "still the first season")
	check(not _kinds(realm).has("long_night_start"), "the first blood moon is quiet")
	realm.advance(90.0 * 24.0)
	check(realm.season_cursor == 28 and realm.season_cycle == 3, "28 phases reach the fourth season")
	check(realm.benefit_readout()["season"] == "winter", "the fourth season is winter")


func _event_checks() -> void:
	var realm = _fresh()
	# One long step must not skip over the only blood moon that should fire.
	realm.advance(90.0 * 28.0)
	var kinds: Array[String] = _kinds(realm)
	check(kinds.has("long_night_start"), "the fourth season announces the Long Night")
	check(kinds.has("long_night_wave"), "the first wave arrives with the blood moon")
	check(realm.last_long_night_cycle == 3, "the fired cycle is remembered")
	check(realm.long_night_settled == false, "nothing has settled yet")
	check(bool(realm.benefit_readout()["long_night_pending"]), "the panel sees a pending Long Night")
	var wave_count: int = 0
	for step in 4:
		realm.advance(45.0)
		for event: Dictionary in realm.take_events():
			if str(event["kind"]) == "long_night_wave":
				wave_count += 1
				check(float(event["size"]) > 0.0, "a wave has a positive size")
			if str(event["kind"]) == "long_night_end":
				wave_count += 100
	check(wave_count == 103, "three more waves then the end (%d)" % wave_count)
	check(not bool(realm.benefit_readout()["long_night_pending"]), "the night is no longer pending")


func _settle_checks() -> void:
	var realm = _fresh()
	realm.advance(90.0 * 28.0)
	realm.take_events()
	var result: Dictionary = realm.settle_long_night(true)
	check(bool(result["success"]), "a defended manor succeeds")
	check(float((result["gain"] as Dictionary).get("gold", 0.0)) > 0.0, "success pays gold")
	var events: Array[String] = _kinds(realm)
	check(events.has("long_night_settled"), "the settle is announced once")
	check(realm.long_night_settled, "the settle flag is set")
	check(realm.settle_long_night(true).is_empty(), "a second settle does nothing")
	check(_kinds(realm).is_empty(), "a second settle emits no event")

	var failed = _fresh()
	failed.advance(90.0 * 28.0)
	failed.take_events()
	var loss: Dictionary = failed.settle_long_night(false)
	check(float((loss["loss"] as Dictionary).get("food_ratio", 0.0)) > 0.0, "failure is a food loss, not a wipe")
	check(failed.settlements.size() == RealmMap.FACTIONS.size(), "the realm survives a failure")


func _council_checks() -> void:
	var realm = _fresh()
	var site_id: String = str(realm.settlements[0]["id"])
	check(realm.assign_office("steward", site_id), "a vassal can be made Steward")
	check(not realm.assign_office("warden", site_id), "one holder cannot fill two offices")
	check(not realm.assign_office("made-up", site_id), "unknown offices are refused")
	check(realm.assign_office("steward", ""), "an office can be cleared")
	check(realm.set_decree("open-roads"), "a decree can be passed")
	check(realm.set_decree("night-watch"), "two doctrine slots are available")
	check(not realm.set_decree("hold-the-line"), "a third decree is refused")
	check(not realm.set_decree("open-roads"), "a decree cannot be doubled")
	check(realm.clear_decree("night-watch"), "a decree can be cleared")
	check(not realm.set_decree("night-watch"), "the cooldown holds")
	realm.advance(301.0)
	check(realm.set_decree("night-watch"), "the cooldown expires in active time")

	var effects: Dictionary = realm.council_effects()
	check(is_equal_approx(float(effects["trade"]), 1.15), "open-roads improves trade")
	check(is_equal_approx(float(effects["threat"]), 0.9), "night-watch lowers threat")
	check(is_equal_approx(float(effects["hunger"]), 1.0), "an unpassed decree has no effect")
	check(realm.clear_decree("open-roads"), "a slot is freed for another decree")
	check(realm.set_decree("hold-the-line"), "hold-the-line can now be passed")
	check(float(realm.council_effects()["defense"]) > 1.0, "hold-the-line improves defense")

	var steward = _fresh()
	steward.assign_office("steward", str(steward.settlements[0]["id"]))
	check(float(steward.council_effects()["tithe"]) > 1.0, "a Steward raises tithes")
	var envoy = _fresh()
	envoy.settlements[0]["relation"] = 40.0
	envoy.assign_office("envoy", str(envoy.settlements[0]["id"]))
	envoy.send_gift(str(envoy.settlements[0]["id"]))
	check(float(envoy.settlements[0]["relation"]) >= 70.0, "an Envoy improves gifts")


func _readout_checks() -> void:
	var realm = _fresh()
	realm.set_home_plots(2)
	realm.assign_office("warden", str(realm.settlements[0]["id"]))
	var readout: Dictionary = realm.benefit_readout()
	check(int(readout["claims"]) >= 0, "claim count is readable")
	check(int(readout["effects"]["defenders"]) == 1, "a Warden adds a defender")
	check(float(readout["mean_loyalty"]) >= 0.0, "loyalty is readable")
	check(float(readout["trades_per_hour"]) >= 0.0, "trade rate is readable")
	check(str(readout["season"]) == "spring", "the readout names the season")

	var saved: Dictionary = realm.to_dict()
	var restored = RealmMap.new()
	check(restored.from_dict(JSON.parse_string(JSON.stringify(saved))), "phase 1 state survives a save")
	check(str(restored.allegiance["offices"]["warden"]) == str(realm.settlements[0]["id"]), "council survives a save")
	check(restored.benefit_readout()["season"] == "spring", "the season survives a save")
