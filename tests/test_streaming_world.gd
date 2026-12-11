extends SceneTree

# Streaming expansion: seeded outer chunks past the realm edge load near the
# camera focus and unload beyond it, content is deterministic from the seed,
# and only player-change deltas (visited/felled) are saved.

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
	# Chunk maths: outer only past the edge, bounded by the streamed square.
	check(not realm.is_outer_chunk(Vector2i(0, 0)), "home chunk is not outer")
	check(realm.is_outer_chunk(Vector2i(4, 0)), "chunk past east edge is outer")
	check(realm.is_outer_chunk(Vector2i(-5, -5)), "chunk past corner is outer")
	check(not realm.is_outer_chunk(Vector2i(8, 0)), "chunk past streamed square refused")
	check(realm.stream_chunk_of(300.0, -300.0) == Vector2i(4, -5), "chunk of outer point")
	# Deterministic content: same seed+chunk, same trees; different chunk differs.
	var chunk := Vector2i(4, 0)
	var first: Array = realm.outer_trees_in_chunk(chunk)
	var again: Array = realm.outer_trees_in_chunk(chunk)
	check(first.size() == again.size() and first.size() > 0, "outer chunk has seeded trees (%d)" % first.size())
	var same: bool = true
	for i in first.size():
		if (first[i]["pos"] as Vector3) != (again[i]["pos"] as Vector3) or int(first[i]["index"]) != int(again[i]["index"]):
			same = false
	check(same, "outer content deterministic")
	var twin = RealmMap.new()
	twin.generate(7)
	check(twin.outer_trees_in_chunk(chunk).size() == first.size(), "same seed same outer world")
	for tree: Dictionary in first:
		var pos: Vector3 = tree["pos"]
		check(maxf(absf(pos.x), absf(pos.z)) > RealmMap.HALF, "outer tree past the edge")
		check(maxf(absf(pos.x), absf(pos.z)) <= RealmMap.STREAM_HALF, "outer tree inside streamed square")
	check(realm.outer_trees_in_chunk(Vector2i(0, 0)).is_empty(), "inner chunk generates no outer trees")
	# Load/unload set: pure function of focus, nearest first, capped.
	var focus := Vector2(320.0, 0.0)
	var wanted: Array = realm.stream_wanted_chunks(focus, 130.0, 20)
	check(wanted.size() > 0 and wanted.size() <= 20, "wanted outer chunks capped (%d)" % wanted.size())
	check(wanted == realm.stream_wanted_chunks(focus, 130.0, 20), "wanted set deterministic")
	check(realm.stream_wanted_chunks(focus, 130.0, 3).size() == 3, "phone cap honoured")
	check(realm.stream_wanted_chunks(Vector2.ZERO, 60.0, 20).is_empty(), "nothing outer loads at home zoom")
	var far: Array = realm.stream_wanted_chunks(Vector2(-320.0, 0.0), 130.0, 20)
	var overlap: bool = false
	for c: Vector2i in wanted:
		if c in far:
			overlap = true
	check(not overlap, "moving focus unloads the old side")
	# Deltas: visited + felled only; felled tree absent, then lazily regrows.
	check(realm.mark_stream_visited(chunk), "first visit recorded")
	check(not realm.mark_stream_visited(chunk), "second visit is not a new delta")
	check(not realm.mark_stream_visited(Vector2i(0, 0)), "inner chunk visit refused")
	var victim: int = int(first[0]["index"])
	check(realm.fell_stream_tree(chunk, victim), "fell outer tree")
	var after: Array = realm.outer_trees_in_chunk(chunk)
	check(after.size() == first.size() - 1, "felled tree gone from chunk")
	realm.elapsed += RealmMap.REGROW_SECONDS + 1.0
	check(realm.outer_trees_in_chunk(chunk).size() == first.size(), "felled tree regrows lazily")
	check(int(realm.stream_readout()["visited"]) == 1, "readout counts visited")
	# Save round-trip: deltas survive, content itself is never saved.
	var saved: Dictionary = realm.to_dict()
	check(saved.has("stream"), "stream deltas saved")
	var restored = RealmMap.new()
	check(restored.from_dict(saved), "save with stream deltas loads")
	check(int(restored.stream_readout()["visited"]) == 1, "visited survives save")
	check(int(restored.stream_readout()["felled"]) == 1, "felled survives save")
	# Old save without the stream key loads unexplored.
	saved.erase("stream")
	var old = RealmMap.new()
	check(old.from_dict(saved), "old save without stream loads")
	check(int(old.stream_readout()["visited"]) == 0, "old save starts unexplored")
	print("STREAMING_WORLD %s checks=%d failures=%d" % ["PASS" if failures.is_empty() else "FAIL", checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
