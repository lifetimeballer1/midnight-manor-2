extends SceneTree

# Phase 0: the season data model and the realm save v3 -> v4 migration.
# Old payloads must load with defaults, new fields must survive a JSON round trip,
# malformed fields must fall back without corrupting the rest, and the Long Night
# trigger must not fire on the first blood moon.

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


func _run() -> void:
	_data_checks()
	_trigger_checks()
	_round_trip_checks()
	_legacy_checks()
	_corrupt_checks()
	print("test_season_migration: %d checks, %d failures" % [checks, failures.size()])
	if failures.is_empty():
		print("PASS test_season_migration")
	quit(0 if failures.is_empty() else 1)


func _data_checks() -> void:
	check(RealmMap.VERSION == 4, "realm payload is version 4")
	check(SeasonRules.season_count() == 4, "four seasons are authored")
	check(is_equal_approx(SeasonRules.phase_seconds(), 90.0), "one phase is 90 active seconds")
	check(SeasonRules.long_night_every() == 4, "Long Night every fourth season")
	check(SeasonRules.phase_at(4) == 4 and SeasonRules.cycle_at(28) == 3, "phase and cycle come from the moon cursor")
	check(SeasonRules.season_index_at(28) == 3, "the fourth season is winter")
	var winter: Dictionary = SeasonRules.season_at(28)
	check(is_equal_approx(float(winter.get("harvest", 0.0)), 0.6), "winter harvest is 0.6")
	check(is_equal_approx(float(winter.get("hunger", 0.0)), 1.25), "winter hunger is 1.25")
	check(SeasonRules.advance_cursor(0, 90.0) == 1, "90 active seconds advance one phase")
	check(SeasonRules.advance_cursor(0, 720.0) == 8, "eight phases advance one season")
	check(SeasonRules.advance_cursor(0, 0.0) == 0 and SeasonRules.advance_cursor(0, -5.0) == 0, "paused or closed time does not advance the calendar")
	check(SeasonRules.known_decree("hold-the-line") and not SeasonRules.known_decree("made-up"), "decrees come from the authored list")
	check(SeasonRules.max_decrees() == 2, "two doctrine slots")


func _trigger_checks() -> void:
	check(not SeasonRules.should_long_night(4, -1), "the first blood moon is not the Long Night")
	check(not SeasonRules.should_long_night(12, -1), "the second season is not the Long Night")
	check(SeasonRules.should_long_night(28, -1), "the fourth season's blood moon triggers it")
	check(not SeasonRules.should_long_night(28, 3), "one Long Night per cycle")
	check(SeasonRules.should_long_night(60, 3), "the eighth season triggers the next one")


func _seed_state(realm) -> void:
	realm.generate(7)
	realm.season_cursor = 28
	realm.season_cycle = 3
	realm.last_long_night_cycle = 3
	realm.long_night_settled = true
	realm.allegiance = {
		"offices": {"steward": "ashfen", "warden": "", "envoy": "briar", "reeve": ""},
		"decrees": ["hold-the-line", "open-roads"],
		"cooldowns": {"night-watch": 120.0},
		"loyalty": {"ashfen": 77.0, "briar": 42.0, "cinder": 50.0, "gallow": 50.0, "thorn": 50.0}
	}
	realm.raid_mission = {"site": "briar", "fighters": 3, "stage": "battle", "left": 30.0, "total": 60.0, "x": 12.0, "z": -8.0}


func _round_trip_checks() -> void:
	var a = RealmMap.new()
	_seed_state(a)
	var saved: Dictionary = a.to_dict()
	check(int(saved["version"]) == 4, "to_dict writes version 4")
	check(saved.has("season") and saved.has("allegiance") and saved.has("raid_mission"), "new state is in the payload")
	var b = RealmMap.new()
	check(b.from_dict(JSON.parse_string(JSON.stringify(saved))), "v4 save loads")
	check(b.season_cursor == 28 and b.season_cycle == 3, "season cursor survives JSON")
	check(b.last_long_night_cycle == 3 and b.long_night_settled, "Long Night settle flag survives JSON")
	check(str(b.allegiance["offices"]["steward"]) == "ashfen", "council office survives JSON")
	check((b.allegiance["decrees"] as Array).size() == 2, "two decrees survive JSON")
	check(is_equal_approx(float(b.allegiance["loyalty"]["ashfen"]), 77.0), "loyalty survives JSON")
	check(str(b.raid_mission["site"]) == "briar" and str(b.raid_mission["stage"]) == "battle", "raid mission survives JSON")
	check(is_equal_approx(float(b.raid_mission["left"]), 30.0), "raid progress survives JSON")
	check(b.settlements.size() == RealmMap.FACTIONS.size(), "the realm still generates from its seed")


func _legacy_checks() -> void:
	for old_version in [1, 2, 3]:
		var a = RealmMap.new()
		_seed_state(a)
		var old: Dictionary = a.to_dict()
		old.erase("season")
		old.erase("allegiance")
		old.erase("raid_mission")
		old["version"] = old_version
		var b = RealmMap.new()
		check(b.from_dict(JSON.parse_string(JSON.stringify(old))), "v%d save still loads" % old_version)
		check(b.season_cursor == 0 and b.season_cycle == 0, "v%d starts at the first season" % old_version)
		check(b.last_long_night_cycle == -1 and not b.long_night_settled, "v%d has no Long Night history" % old_version)
		check((b.allegiance["decrees"] as Array).is_empty(), "v%d has no decrees" % old_version)
		check(str(b.allegiance["offices"]["steward"]) == "", "v%d has an empty council" % old_version)
		check(is_equal_approx(float(b.allegiance["loyalty"]["ashfen"]), 50.0), "v%d starts at neutral loyalty" % old_version)
		check(b.raid_mission.is_empty(), "v%d has no raid mission" % old_version)
		check(b.settlements.size() == RealmMap.FACTIONS.size(), "v%d still restores the realm" % old_version)
	var junk = RealmMap.new()
	check(not junk.from_dict({"version": 5}), "unknown versions are refused")
	check(not junk.from_dict("nonsense"), "junk is refused")
	check(not junk.from_dict({"version": 1, "seed": "x"}), "a bad seed is refused")


func _corrupt_checks() -> void:
	var a = RealmMap.new()
	_seed_state(a)
	var bad: Dictionary = a.to_dict()
	bad["season"]["cursor"] = -50
	bad["season"]["cycle"] = -9
	bad["season"]["last_long_night_cycle"] = -80
	bad["allegiance"]["decrees"] = ["made-up", "hold-the-line", "open-roads", "night-watch"]
	bad["allegiance"]["cooldowns"] = {"made-up": 10.0, "night-watch": 99999.0}
	bad["allegiance"]["loyalty"] = {"ashfen": 500.0, "briar": -20.0, "made-up": 90.0}
	bad["raid_mission"]["site"] = "nowhere"
	var b = RealmMap.new()
	check(b.from_dict(JSON.parse_string(JSON.stringify(bad))), "a payload with bad new fields still loads")
	check(b.season_cursor == 0 and b.season_cycle == 0, "negative season values fall back to zero")
	check(b.last_long_night_cycle == -1, "an impossible cycle falls back to no Long Night")
	var decrees: Array = b.allegiance["decrees"]
	check(decrees.size() == 2 and str(decrees[0]) == "hold-the-line", "unknown decrees are dropped and the slot cap holds")
	check(not (b.allegiance["cooldowns"] as Dictionary).has("made-up"), "unknown decree cooldowns are dropped")
	check(is_equal_approx(float((b.allegiance["cooldowns"] as Dictionary)["night-watch"]), 300.0), "cooldowns clamp to the authored ceiling")
	check(is_equal_approx(float(b.allegiance["loyalty"]["ashfen"]), 100.0), "loyalty clamps high")
	check(is_equal_approx(float(b.allegiance["loyalty"]["briar"]), 0.0), "loyalty clamps low")
	check((b.allegiance["loyalty"] as Dictionary).size() == RealmMap.FACTIONS.size(), "unknown loyalty ids are ignored")
	check(b.raid_mission.is_empty(), "a raid mission with an unknown site is refused")

	var c = RealmMap.new()
	_seed_state(c)
	var bad_mission: Dictionary = c.to_dict()
	bad_mission["raid_mission"]["stage"] = "teleport"
	var d = RealmMap.new()
	check(d.from_dict(JSON.parse_string(JSON.stringify(bad_mission))), "a bad mission stage does not fail the realm")
	check(d.raid_mission.is_empty(), "an unknown mission stage is refused")

	var e = RealmMap.new()
	_seed_state(e)
	e.generate(7)
	check(e.season_cursor == 0 and e.raid_mission.is_empty(), "generate resets the new state")
	check((e.allegiance["decrees"] as Array).is_empty(), "generate resets the council")
