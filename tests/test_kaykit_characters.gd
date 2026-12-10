extends SceneTree

const Characters = preload("res://scripts/game/village_characters.gd")
var checks: int = 0
var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, text: String) -> void:
	checks += 1
	if not condition:
		failures.append(text)
		printerr("FAIL ", text)


func _run() -> void:
	var characters = Characters.new()
	check(Characters.SPECS.size() == 37, "all 37 professions mapped")
	var hooded: Array[String] = []
	for profession in Characters.SPECS:
		var spec: Dictionary = Characters.SPECS[profession]
		if str(spec["model"]) == "Rogue_Hooded":
			hooded.append(profession)
		var model: Node3D = characters.spawn(profession)
		get_root().add_child(model)
		characters.dress(model, profession)
		var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		check(player != null, profession + " has AnimationPlayer")
		if player != null:
			for clip in ["idle", "walk", "work", "gather", "attack", "death"]:
				check(player.has_animation(clip), profession + " clip " + clip)
		check(model.find_child("Skeleton3D", true, false) != null, profession + " skeleton")
		var build: float = Characters.WOMAN_BUILD if bool(spec.get("woman", false)) else 1.0
		check(is_equal_approx(model.scale.x, build * Characters.KAYKIT_SCALE),
			profession + " build scale")
		model.queue_free()
	# Hoods only where they fit: ranger/rogue/hedge-witch types, not everybody.
	check(hooded.size() <= 6, "only a few professions hooded: " + str(hooded))
	for profession in ["ranger", "scout", "woodward"]:
		check(profession in hooded, profession + " hooded")
	# Women built thick.
	for profession in ["pikewoman", "farmer", "healer"]:
		check(bool(Characters.SPECS[profession].get("woman", false)), profession + " woman build")
	print("KAYKIT_CHARACTERS ", "PASS" if failures.is_empty() else "FAIL",
		" checks=", checks, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
