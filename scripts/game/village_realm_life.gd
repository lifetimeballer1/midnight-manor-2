extends "res://scripts/game/village_realm.gd"

# Realm life, over the realm layer: neighbours that act, outposts that take land, and raids.
#
#   * Neighbours: each settlement's mood (friendly / wary / hostile, or sworn once beaten) follows
#     border pressure and what the manor does. It shows on its banner. Friendly neighbours send
#     traders who walk to the manor's edge and leave a little Gold; hostile ones send scouts, grow
#     faster and overrun outposts their land swallows.
#   * Tap a settlement (or its land) out in the realm for its card: people, mood, defence, and the
#     two things the manor can do: send gifts or raid it.
#   * Tap wild land near the manor's own to found an outpost. Its claim joins the manor's, so the
#     border moves out, and land a neighbour claimed more weakly changes hands.
#   * Fishing: jetties along the river land Food for the manor while they stand on its land. Tap one
#     for its card; an outpost on a wild bank brings it in.
#   * Raid: the manor's fighters (the village's own warriors and archers, never removed from it)
#     march out as a column you can watch. Their combined levels against the settlement's people
#     decide it. A win brings loot and shrinks the neighbour; beaten down small enough it swears to
#     the manor and its land becomes yours.
#
# Everything the realm decides lives in realm_map.gd and its own save. The only village changes are
# the costs paid on the cards (outpost, gifts, raid supplies) and the Gold/Food that traders and
# raids bring back, all through the simulation's own spend/bank rules (bank respects storage).
#
# Phone budget: at most REALM_TRAVELLERS travelling models and REALM_WARBAND marchers at once;
# outposts are a model and a banner each (at most six).

const REALM_TRAVELLERS: int = 4
const REALM_WARBAND: int = 4
const REALM_TRAVEL_SPEED: float = 2.4
const REALM_TAP_SITE: float = 18.0            # metres from a settlement centre that count as tapping it
const REALM_TAP_OUTPOST: float = 7.0
const REALM_TAP_FISH: float = 6.0
const CLEAR_JOBS_MAX: int = 3               # concurrent clearing jobs (phone perf)
const CLEAR_CHOP_SECONDS: float = 6.0
const REALM_EDGE: float = 44.0                # where travellers stop, just past the village plots
const REALM_FIGHTER_MODELS: Array[String] = ["char_warrior", "char_archer", "char_halberdier", "char_pikewoman"]

var _realm_outpost_views: Dictionary = {}     # outpost id -> Node3D
var _realm_travellers: Array[Dictionary] = []  # {model, player, path: Array[Vector3], leg, arrive: Callable}
var _realm_warband: Array[Dictionary] = []     # {model, player, offset: Vector3}
var _realm_card_site: String = ""
var _realm_card_point: Vector2 = Vector2.ZERO
var _realm_card_outpost: int = -1
var _realm_card_fish: int = -1
var _realm_card_find: String = ""
var _clear_jobs: Array[Dictionary] = []     # {model, player, at: Vector2, phase, left, clip}
var _last_sound_season: String = ""


func _ready() -> void:
	super()
	if realm == null:
		return
	_realm_sync_outposts()
	# Vassal defenders are temporary: a save made mid-raid must not leave
	# them in the village for ever.
	_dismiss_vassal_defenders()


# Sworn neighbours answer the horn: they lend fighters while the manor is
# under threat and take them home afterwards.
var _vassal_defenders: Array[int] = []
var _raid_was_active: bool = false


func _vassal_defence_tick() -> void:
	var active: bool = sim.raid_active or sim.raid_warning
	if active and not _raid_was_active:
		_call_vassal_defenders()
	elif not active and _raid_was_active:
		_dismiss_vassal_defenders()
	_raid_was_active = active


func _call_vassal_defenders() -> void:
	_vassal_defenders.clear()
	for site: Dictionary in realm.settlements:
		if not bool(site["vassal"]):
			continue
		for guard in 2:
			sim._add_unit("warrior")
			var unit: Dictionary = sim.units.back()
			unit["vassal_of"] = str(site["id"])
			_vassal_defenders.append(int(unit["id"]))
	if not _vassal_defenders.is_empty():
		sim.notice = "Your sworn neighbours send %d defenders." % _vassal_defenders.size()


func _dismiss_vassal_defenders() -> void:
	var leaving: Dictionary = {}
	for id: int in _vassal_defenders:
		leaving[id] = true
	_vassal_defenders.clear()
	for index in range(sim.units.size() - 1, -1, -1):
		var unit: Dictionary = sim.units[index]
		if leaving.has(int(unit["id"])) or unit.has("vassal_of"):
			sim.units.remove_at(index)


func _process(delta: float) -> void:
	super(delta)
	if realm == null:
		return
	for event: Dictionary in realm.take_events():
		_realm_event(event)
	_vale_check()
	_realm_sync_outposts()
	_vassal_defence_tick()
	_season_sound_tick()
	var moving: float = delta if started and not sim.paused else 0.0
	_realm_move_travellers(moving)
	_realm_move_clearers(moving)
	_realm_move_warband(moving)


# Season audio follows the same cached key as the look: no per-frame re-mixing.
func _season_sound_tick() -> void:
	if realm == null or not started:
		return
	var season_id: String = str(SeasonRules.season_at(realm.season_cursor).get("id", ""))
	var night: bool = bool(realm.long_night.get("active", false))
	var key: String = "%s|%s" % [season_id, "night" if night else "day"]
	if key == _last_sound_season:
		return
	_last_sound_season = key
	music.set_season(season_id, night)
	if soundscape != null and soundscape.has_method("set_season"):
		soundscape.call("set_season", season_id)
	if night and soundscape != null and soundscape.has_method("long_night_horn"):
		soundscape.call("long_night_horn")


# --- Events -------------------------------------------------------------------------------------

func _realm_event(event: Dictionary) -> void:
	var site: Dictionary = realm.settlement(str(event.get("site", "")))
	var name: String = str(site.get("name", "A neighbour"))
	match str(event["kind"]):
		"long_night_start":
			sim.notice = "The blood moon rises. The Long Night has begun — hold the manor."
		"long_night_wave":
			sim.notice = "The Long Night: wave %d reaches the walls (%d raiders)." % [int(event["wave"]) + 1, int(round(float(event["size"])))]
		"long_night_end":
			sim.notice = "The last horns fall silent. Resolve the Long Night at dawn."
		"long_night_settled":
			if bool(event["success"]):
				var gained: Array[String] = []
				for resource: String in (event.get("gain", {}) as Dictionary):
					var banked: int = sim._bank(resource, float((event["gain"] as Dictionary)[resource]))
					if banked > 0:
						gained.append("+%d %s" % [banked, resource.capitalize()])
				sim.notice = "The Long Night breaks at dawn: %s." % (" ".join(PackedStringArray(gained)) if not gained.is_empty() else "stores full")
			else:
				var ratio: float = float((event.get("loss", {}) as Dictionary).get("food_ratio", 0.0))
				var lost: int = int(floor(float(sim.resources.get("food", 0)) * ratio))
				if lost > 0:
					sim._spend({"food": float(lost)})
				sim.notice = "The Long Night cost the manor %d Food; the walls still stand." % lost
		"attitude":
			sim.notice = "%s is now %s." % [name, event["attitude"]]
		"trader":
			_realm_send_traveller(site, "char_haggler", _realm_trader_arrives.bind(name, str(site["id"])))
		"scout":
			_realm_send_traveller(site, "char_scout", func() -> void: sim.notice = "A scout from %s is watching the manor's border." % name)
		"outpost_lost":
			sim.notice = "%s overran one of the manor's outposts." % name
		"raid_won":
			var loot: Dictionary = event["loot"]
			var gained: Array[String] = []
			for resource: String in loot:
				var banked: int = sim._bank(resource, float(loot[resource]))
				if banked > 0:
					gained.append("+%d %s" % [banked, resource.capitalize()])
			sim.notice = "Victory at %s! %s." % [name, " ".join(PackedStringArray(gained)) if not gained.is_empty() else "Stores are full"]
			if bool(event.get("sworn", false)):
				sim.notice += " %s swears to the manor; its land is yours." % name
		"sworn":
			sim.notice = "%s swears to the manor. Its land is yours, and every workplace yields %d%% more." % [name, int(Sim.VALE_BONUS * 100.0)]
		"raid_lost":
			sim.notice = "The warband was beaten back at %s." % name
		"trade":
			# The realm already moved its stock; apply the manor's side once.
			var spent: Array[String] = []
			for resource: String in event.get("cost", {}):
				var paid: int = int(event["cost"][resource])
				sim._spend({resource: float(paid)})
				spent.append("-%d %s" % [paid, resource.capitalize()])
			var earned: Array[String] = []
			for resource: String in event.get("loot", {}):
				var banked: int = sim._bank(resource, float(event["loot"][resource]))
				if banked > 0:
					earned.append("+%d %s" % [banked, resource.capitalize()])
			sim.notice = "Caravan from %s: %s %s." % [name, " ".join(PackedStringArray(spent)), " ".join(PackedStringArray(earned))]
		"tithe":
			var gained: Array[String] = []
			for resource: String in event.get("loot", {}):
				var banked: int = sim._bank(resource, float(event["loot"][resource]))
				if banked > 0:
					gained.append("+%d %s" % [banked, resource.capitalize()])
			sim.notice = "%s pays its tithe: %s." % [name, " ".join(PackedStringArray(gained))]
		"forest_regrown":
			sim.notice = "The forest has grown back over cleared ground outside your claim."
		"catch":
			var food: int = sim._bank("food", float(event["loot"]["food"]))
			if food > 0:
				sim.notice = "The manor's fishers land +%d Food from %d spot%s on the river." % [food, int(event["spots"]), "" if int(event["spots"]) == 1 else "s"]
	_realm_refresh_card()


func _realm_trader_arrives(name: String, id: String) -> void:
	# A standing order settles first; the realm moves the goods and the
	# "trade" event below applies the manor's side once.
	var offer: Dictionary = realm.trade_offer(id)
	if not offer.is_empty() and sim._affordable(offer["cost"]):
		realm.execute_trade(id)
		return
	var gained: Array[String] = []
	for resource: String in RealmMap.TRADER_GIFT:
		var banked: int = sim._bank(resource, float(RealmMap.TRADER_GIFT[resource]))
		if banked > 0:
			gained.append("%d %s" % [banked, resource.capitalize()])
	sim.notice = "A trader from %s arrives%s." % [name, (" with " + ", ".join(PackedStringArray(gained))) if not gained.is_empty() else ""]


# --- Travellers ---------------------------------------------------------------------------------

func _realm_send_traveller(site: Dictionary, asset: String, arrive: Callable) -> void:
	if site.is_empty() or _realm_travellers.size() >= REALM_TRAVELLERS or not _asset_exists(asset):
		arrive.call()
		return
	var from: Vector2 = site["centre"]
	var edge: Vector2 = from.normalized() * REALM_EDGE
	var body: Node3D = _model(asset)
	_realm_root.add_child(body)
	characters.dress(body, asset.trim_prefix("char_"))
	var path: Array[Vector3] = [_realm_ground_point(from), _realm_ground_point(edge), _realm_ground_point(from)]
	body.position = path[0]
	_realm_travellers.append({"model": body, "player": _find_player_cached(asset, body), "path": path, "leg": 1, "arrive": arrive, "clip": ""})


func _realm_ground_point(at: Vector2) -> Vector3:
	return Vector3(at.x, realm_walk_y(at.x, at.y), at.y)


# Out to the manor's edge (the arrival fires there), then home again.
func _realm_move_travellers(delta: float) -> void:
	for index in range(_realm_travellers.size() - 1, -1, -1):
		var record: Dictionary = _realm_travellers[index]
		var body: Node3D = record["model"]
		var player: AnimationPlayer = record["player"]
		if player != null:
			player.speed_scale = 0.0 if delta <= 0.0 else 1.0
			if record["clip"] != "walk" and player.has_animation("walk"):
				player.get_animation("walk").loop_mode = Animation.LOOP_LINEAR
				player.play("walk", 0.15)
				record["clip"] = "walk"
		if delta <= 0.0:
			continue
		var path: Array[Vector3] = record["path"]
		var goal: Vector3 = path[int(record["leg"])]
		var travel := Vector3(goal.x - body.position.x, 0, goal.z - body.position.z)
		if travel.length() < 0.3:
			if int(record["leg"]) == 1:
				(record["arrive"] as Callable).call()
			record["leg"] = int(record["leg"]) + 1
			if int(record["leg"]) >= path.size():
				body.queue_free()
				_realm_travellers.remove_at(index)
			continue
		body.position += travel.limit_length(REALM_TRAVEL_SPEED * delta)
		body.position.y = realm_walk_y(body.position.x, body.position.z)
		body.rotation.y = rotate_toward(body.rotation.y, atan2(travel.x, travel.z), 8.0 * delta)


func realm_traveller_count() -> int:
	return _realm_travellers.size()


# --- Warband ------------------------------------------------------------------------------------

func _realm_move_warband(delta: float) -> void:
	if realm.raid.is_empty():
		for marcher: Dictionary in _realm_warband:
			(marcher["model"] as Node3D).queue_free()
		_realm_warband.clear()
		return
	var site: Dictionary = realm.settlement(str(realm.raid["site"]))
	var start: Vector2 = realm.raid["start"]
	var target: Vector2 = site["centre"]
	var heading: Vector2 = (target - start).normalized()
	if _realm_warband.is_empty():
		var count: int = mini(int(realm.raid.get("fighters", REALM_WARBAND)), REALM_WARBAND)
		for index in count:
			var asset: String = REALM_FIGHTER_MODELS[index % REALM_FIGHTER_MODELS.size()]
			if not _asset_exists(asset):
				continue
			var body: Node3D = _model(asset)
			_realm_root.add_child(body)
			# A short column, two abreast.
			var side := Vector2(-heading.y, heading.x) * (0.7 if index % 2 == 0 else -0.7)
			var back: Vector2 = -heading * 1.3 * float(index / 2)
			_realm_warband.append({"model": body, "player": _find_player_cached(asset, body), "offset": side + back, "clip": ""})
	var at: Vector2 = start.lerp(target, realm.raid_progress())
	for marcher: Dictionary in _realm_warband:
		var body: Node3D = marcher["model"]
		var spot: Vector2 = at + (marcher["offset"] as Vector2)
		body.position = _realm_ground_point(spot)
		body.rotation.y = atan2(heading.x, heading.y)
		var player: AnimationPlayer = marcher["player"]
		if player != null:
			player.speed_scale = 0.0 if delta <= 0.0 else 1.2
			if marcher["clip"] != "walk" and player.has_animation("walk"):
				player.get_animation("walk").loop_mode = Animation.LOOP_LINEAR
				player.play("walk", 0.15)
				marcher["clip"] = "walk"


func realm_warband_count() -> int:
	return _realm_warband.size()


# The village's own fighters ride out on paper; they never leave the village's defence.
func realm_fighters() -> Dictionary:
	var count: int = 0
	var strength: int = 0
	for u: Dictionary in sim.units:
		if str(sim.troop_specs.get(str(u["type"]), {}).get("role", "")) == "combat" and float(u.get("hp", 1)) > 0:
			count += 1
			strength += maxi(1, int(u.get("level", 1)))
	return {"count": count, "strength": strength}


# --- Outposts -----------------------------------------------------------------------------------

func _realm_sync_outposts() -> void:
	var present: Array[int] = []
	for outpost: Dictionary in realm.outposts:
		var id: int = int(outpost["id"])
		present.append(id)
		if _realm_outpost_views.has(id):
			continue
		var pos: Vector2 = outpost["pos"]
		# The tower stands level on a footing or stilts; the footing is placed in world space.
		var base := Node3D.new()
		base.name = "Outpost_%d" % id
		_realm_root.add_child(base)
		var top: float = _realm_footing(base, pos, 0.0, TILE * 0.8)
		var root := Node3D.new()
		root.position = Vector3(pos.x, top, pos.y)
		base.add_child(root)
		var key: String = model_asset("tower", 1)
		if _asset_exists(key):
			var model: Node3D = _model(key)
			root.add_child(model)
			var dims: Array = catalog[key]["dimensions_m"] if catalog.has(key) else [2.0, 2.0, 2.0]
			model.scale = Vector3.ONE * minf(1.6, (TILE * 1.4) / maxf(float(dims[0]), float(dims[2])))
		root.add_child(_ao_disc(TILE * 1.8))
		var pole := _box(Vector3(0.18, 5.0, 0.18), Vector3(1.4, 2.5, 0), Color("2b2d33"), root)
		pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var flag := _box(Vector3(1.5, 0.9, 0.06), Vector3(2.2, 4.4, 0), RealmMap.HOME_COLOR, root)
		var flag_material := flag.material_override as StandardMaterial3D
		flag_material.emission_enabled = true
		flag_material.emission = RealmMap.HOME_COLOR.darkened(0.4)
		flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_realm_outpost_views[id] = base
	for id: int in _realm_outpost_views.keys():
		if id not in present:
			(_realm_outpost_views[id] as Node3D).queue_free()
			_realm_outpost_views.erase(id)


func realm_outpost_views() -> int:
	return _realm_outpost_views.size()


# --- Taps and cards -----------------------------------------------------------------------------

# Taps inside the village (and on its locked plots) behave exactly as before. A tap out in the
# realm opens the card for whatever is there.
func _map_click(screen: Vector2) -> void:
	if realm == null or _placement_active():
		super(screen)
		return
	var point: Vector2 = pick_ground(screen)
	var tile := Vector2i(floori(point.x), floori(point.y))
	if point == Vector2(-1, -1) or sim.in_world(tile) or not expansion.plot_at(point, Sim.EXPANSION_PLOTS, sim.expansions).is_empty():
		super(screen)
		return
	var world: Vector3 = world_position(point)
	if not realm_tap(Vector2(world.x, world.z)):
		super(screen)


# Opens the realm card for a point in world metres. Returns false when nothing of the realm is there.
func realm_tap(at: Vector2) -> bool:
	if absf(at.x) > RealmMap.HALF or absf(at.y) > RealmMap.HALF:
		return false
	_realm_card_site = ""
	_realm_card_outpost = -1
	_realm_card_fish = -1
	_realm_card_find = ""
	_realm_card_point = at
	for outpost: Dictionary in realm.outposts:
		if (outpost["pos"] as Vector2).distance_to(at) <= REALM_TAP_OUTPOST:
			_realm_card_outpost = int(outpost["id"])
			_open_panel("realm_outpost")
			return true
	for spot: Dictionary in realm.fishing_spots:
		var jetty: Vector2 = (spot["pos"] as Vector2) + (spot["dir"] as Vector2) * 2.5
		if jetty.distance_to(at) <= REALM_TAP_FISH:
			_realm_card_fish = int(spot["id"])
			_open_panel("realm_fish")
			return true
	var find: Dictionary = realm.find_at(at)
	if not find.is_empty():
		_realm_card_find = str(find["id"])
		_open_panel("realm_find")
		return true
	for site: Dictionary in realm.settlements:
		if (site["centre"] as Vector2).distance_to(at) <= REALM_TAP_SITE:
			_realm_card_site = str(site["id"])
			_open_panel("realm_site")
			return true
	var owner: String = realm.owner_at(at.x, at.y)
	if owner != "" and owner != "home":
		_realm_card_site = owner
		_open_panel("realm_site")
		return true
	_open_panel("realm_land")
	return true


func _open_panel(which: String) -> void:
	super(which)
	if realm == null or not which.begins_with("realm_"):
		return
	match which:
		"realm_site":
			_realm_site_card()
		"realm_land":
			_realm_land_card()
		"realm_fish":
			_realm_fish_card()
		"realm_find":
			_realm_find_card()
		"realm_outpost":
			ui.heading("MANOR OUTPOST", side_content)
			ui.rule(side_content)
			ui.body("A watch tower flying the manor's colours. Its land counts as the manor's. A hostile neighbour whose land swallows it will take it.", side_content)
			ui.body("Outposts: %d of %d" % [realm.outposts.size(), RealmMap.OUTPOST_MAX], side_content, 12)
	_layout_ui()


func _realm_refresh_card() -> void:
	if panel.begins_with("realm_") and sidebar.visible:
		_open_panel(panel)


func _realm_site_card() -> void:
	var site: Dictionary = realm.settlement(_realm_card_site)
	if site.is_empty():
		_close_panel()
		return
	var mood: String = realm.attitude(site)
	ui.heading(str(site["name"]).to_upper(), side_content)
	ui.rule(side_content)
	ui.body("%d people · %s\nLand reaches %d m · Defence %d" % [int(site["pop"]), mood.capitalize(), int(realm.claim_radius(site)), int(realm.defence_of(site))], side_content)
	if mood == "sworn":
		ui.body("Sworn to the manor. Its land is yours, and it keeps growing under your banner.", side_content, 12)
		return
	# Trade: friendly neighbours run caravans; the manor sets what the next one carries.
	ui.heading("TRADE", side_content)
	var trade_why: String = realm.trade_reason(str(site["id"]))
	var order: Dictionary = site["order"]
	for ware: Dictionary in realm.trade_wares(str(site["id"])):
		var resource: String = str(ware["resource"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		side_content.add_child(row)
		var text := Label.new()
		text.text = "%s · %d kept" % [resource.capitalize(), int(ware["stock"])]
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_theme_font_size_override("font_size", 13)
		row.add_child(text)
		var sell: Button = ui.command_button("Sell %.1f" % float(ware["sell"]), _realm_trade_order.bind(str(site["id"]), "sell", resource), row, 40.0)
		sell.disabled = not trade_why.is_empty()
		sell.tooltip_text = "The next caravan buys up to %d for gold." % RealmMap.TRADE_CAPACITY
		var buy: Button = ui.command_button("Buy %.1f" % float(ware["buy"]), _realm_trade_order.bind(str(site["id"]), "buy", resource), row, 40.0)
		buy.disabled = not trade_why.is_empty()
		buy.tooltip_text = "The next caravan sells up to %d for gold." % RealmMap.TRADE_CAPACITY
	if str(order.get("mode", "")).is_empty():
		ui.body(trade_why if not trade_why.is_empty() else "No standing order: the next caravan carries nothing.", side_content, 12)
	else:
		ui.body("Next caravan: %s %d %s · traded %d of %d today." % [str(order["mode"]).capitalize(), int(order["qty"]), str(order["resource"]).capitalize(), int(float(site["traded"])), int(RealmMap.TRADE_DAILY_CAP)], side_content, 12)
		var clear: Button = ui.command_button("Clear Order", _realm_trade_clear.bind(str(site["id"])), side_content, 40.0)
		clear.tooltip_text = "The caravan carries nothing until a new order is set."
	var hint: Dictionary = {
		"friendly": "Friendly. Their traders bring Gold to the manor's edge.",
		"wary": "Wary. Pressing borders will sour them; gifts will warm them.",
		"hostile": "Hostile. They spread faster, send scouts, and will overrun outposts in their way.",
	}
	ui.body(str(hint.get(mood, "")), side_content, 12)
	var swear_why: String = realm.swear_reason(str(site["id"]))
	var swear_cost: Dictionary = realm.swear_cost(site)
	if swear_why.is_empty() and not sim._affordable(swear_cost):
		swear_why = "Not enough for the oath feast: " + _cost_text(swear_cost)
	var swear_button: Button = ui.gold_button("Ask to Swear  ·  " + _cost_text(swear_cost), _realm_swear.bind(str(site["id"])), side_content)
	swear_button.disabled = not swear_why.is_empty()
	swear_button.tooltip_text = swear_why
	ui.body(swear_why if not swear_why.is_empty() else "Their goodwill is high enough to swear them to the manor without a fight.", side_content, 12)
	var gift: Button = ui.command_button("Send Gifts  ·  " + _cost_text(RealmMap.GIFT_COST), _realm_gift.bind(str(site["id"])), side_content)
	gift.disabled = not sim._affordable(RealmMap.GIFT_COST)
	var fighters: Dictionary = realm_fighters()
	var reason: String = realm.raid_reason(str(site["id"]), int(fighters["count"]))
	if reason.is_empty() and not sim._affordable(RealmMap.RAID_COST):
		reason = "Not enough supplies: " + _cost_text(RealmMap.RAID_COST)
	var raid_button: Button = ui.gold_button("Raid  ·  " + _cost_text(RealmMap.RAID_COST), _realm_raid.bind(str(site["id"])), side_content)
	raid_button.disabled = not reason.is_empty()
	raid_button.tooltip_text = reason
	var playable_why: String = realm.playable_raid_reason(str(site["id"]), int(fighters["count"]))
	if playable_why.is_empty() and not sim._affordable(RealmMap.RAID_COST):
		playable_why = "Not enough supplies: " + _cost_text(RealmMap.RAID_COST)
	var fight_button: Button = ui.gold_button("Fight It Out  ·  " + _cost_text(RealmMap.RAID_COST), _realm_playable_raid.bind(str(site["id"])), side_content)
	fight_button.disabled = not playable_why.is_empty()
	fight_button.tooltip_text = playable_why
	ui.body(playable_why if not playable_why.is_empty() else "Fight the raid on the battle map: rally once, withdraw, and take the manor's living fighters home.", side_content, 12)
	ui.command_button("The Long Table · Council", _open_panel.bind("council"), side_content)


func _realm_land_card() -> void:
	var at: Vector2 = _realm_card_point
	var owner: String = realm.owner_at(at.x, at.y)
	ui.heading("YOUR LAND" if owner == "home" else "WILD LAND", side_content)
	ui.rule(side_content)
	# Deep-world slice 1: clear forest, then claim the cleared ground by deed.
	if realm.is_cleared(at):
		ui.body(str(realm.forest_state(at)["label"]) + " Buy the deed to claim it for the manor.", side_content)
	elif not realm.tree_at(at).is_empty():
		var clear_why: String = realm.clear_reason(at)
		if clear_why.is_empty() and _clear_jobs.size() >= CLEAR_JOBS_MAX:
			clear_why = "Your lumberjacks are already clearing %d spots." % CLEAR_JOBS_MAX
		if clear_why.is_empty() and not _has_lumberjack():
			clear_why = "No lumberjack in the village yet — build a lumber camp first."
		var clear_button: Button = ui.gold_button("Clear Forest  ·  +%d Wood" % RealmMap.CLEAR_WOOD, _realm_clear_forest, side_content)
		clear_button.disabled = not clear_why.is_empty()
		clear_button.tooltip_text = clear_why
		ui.body(clear_why if not clear_why.is_empty() else "A lumberjack walks out and chops this tree. Time is the only cost; a stump remains.", side_content, 12)
	var deed_why: String = realm.deed_reason(at)
	if deed_why.is_empty():
		if not sim._affordable(realm.deed_cost()):
			deed_why = "Not enough: " + _cost_text(realm.deed_cost())
		var deed_button: Button = ui.command_button("Buy Deed  ·  " + _cost_text(realm.deed_cost()), _realm_buy_deed, side_content)
		deed_button.disabled = not deed_why.is_empty()
		deed_button.tooltip_text = deed_why
		ui.body(deed_why if not deed_why.is_empty() else "Claims this ground for the manor and pushes the border out.", side_content, 12)
	ui.body("An outpost here claims the land around it for the manor and pushes the border out.", side_content)
	var reason: String = realm.outpost_reason(at)
	if reason.is_empty() and not sim._affordable(RealmMap.OUTPOST_COST):
		reason = "Not enough: " + _cost_text(RealmMap.OUTPOST_COST)
	var button: Button = ui.gold_button("Found Outpost  ·  " + _cost_text(RealmMap.OUTPOST_COST), _realm_found_outpost, side_content)
	button.disabled = not reason.is_empty()
	button.tooltip_text = reason
	ui.body(reason if not reason.is_empty() else "Outposts: %d of %d" % [realm.outposts.size(), RealmMap.OUTPOST_MAX], side_content, 12)
	var readout: Dictionary = realm.finds_readout()
	var finds_line: String = "Old places found: %d of %d." % [int(readout["found"]), int(readout["total"])]
	if not (readout["blessings"] as Array).is_empty():
		finds_line += " Blessings: " + ", ".join(PackedStringArray(readout["blessings"])) + "."
	if not (readout["relics"] as Array).is_empty():
		finds_line += " Relics kept: %d." % (readout["relics"] as Array).size()
	ui.body(finds_line, side_content, 12)


# A shrine or ruined temple: lore, honest state, and the offering that wakes it.
func _realm_find_card() -> void:
	var find: Dictionary = realm.find_by_id(_realm_card_find)
	if find.is_empty():
		_close_panel()
		return
	ui.heading(str(find["name"]).to_upper(), side_content)
	ui.rule(side_content)
	ui.body(str(find["lore"]), side_content)
	ui.body(str(find["effect"]), side_content, 12)
	ui.body(str(realm.find_state(_realm_card_find)["label"]), side_content, 12)
	if str(find["kind"]) == "temple" and realm.has_relic(str(find.get("relic", ""))):
		return
	var offering: Dictionary = find["offering"]
	var why: String = "" if sim._affordable(offering) else "Not enough for the offering: " + _cost_text(offering)
	var button: Button = ui.gold_button("Leave Offering  ·  " + _cost_text(offering), _realm_offer_find, side_content)
	button.disabled = not why.is_empty()
	button.tooltip_text = why
	if not why.is_empty():
		ui.body(why, side_content, 12)


func _realm_offer_find() -> void:
	var find: Dictionary = realm.find_by_id(_realm_card_find)
	if find.is_empty() or not sim._spend(find["offering"]):
		return
	var result: Dictionary = realm.offer_find(_realm_card_find)
	if result.is_empty():
		sim._bank(str((find["offering"] as Dictionary).keys()[0]), float((find["offering"] as Dictionary).values()[0]))
		return
	sim.notice = "%s: %s" % [str(find["name"]), str(find["effect"])]
	if sound:
		_play_sfx("upgrade")
	realm_save()
	_realm_refresh_card()
	_refresh_hud()


# A fishing spot: who fishes it, and how the manor can take it.
func _realm_fish_card() -> void:
	var spot: Dictionary = realm.fishing_spot(_realm_card_fish)
	if spot.is_empty():
		_close_panel()
		return
	var pos: Vector2 = spot["pos"]
	var owner: String = realm.owner_at(pos.x, pos.y)
	ui.heading("FISHING SPOT", side_content)
	ui.rule(side_content)
	if owner == "home":
		ui.body("The manor's fishers work this jetty. It lands about %d Food every minute of play." % maxi(1, int(round(float(RealmMap.FISH_FOOD) * realm.fish_factor(_realm_card_fish)))), side_content)
		ui.body(str(realm.fish_state(_realm_card_fish)["label"]), side_content, 12)
		ui.body("River spots held: %d of %d" % [realm.home_fishing_spots(), realm.fishing_spots.size()], side_content, 12)
		return
	if owner != "":
		ui.body("%s fishes here. Take this bank for the manor (an outpost or a sworn neighbour) and it lands %d Food a minute." % [realm.settlement(owner).get("name", "A neighbour"), RealmMap.FISH_FOOD], side_content)
	else:
		ui.body("An empty jetty on wild river bank. Found an outpost to bring it into the manor's land; its fishers land %d Food a minute." % RealmMap.FISH_FOOD, side_content)
	# The outpost goes on the dry bank behind the jetty.
	_realm_card_point = pos - (spot["dir"] as Vector2) * 4.0
	var reason: String = realm.outpost_reason(_realm_card_point)
	if reason.is_empty() and not sim._affordable(RealmMap.OUTPOST_COST):
		reason = "Not enough: " + _cost_text(RealmMap.OUTPOST_COST)
	var button: Button = ui.gold_button("Found Outpost  ·  " + _cost_text(RealmMap.OUTPOST_COST), _realm_found_outpost, side_content)
	button.disabled = not reason.is_empty()
	button.tooltip_text = reason
	ui.body(reason if not reason.is_empty() else "Outposts: %d of %d" % [realm.outposts.size(), RealmMap.OUTPOST_MAX], side_content, 12)


func _realm_trade_order(id: String, mode: String, resource: String) -> void:
	if realm.set_trade_order(id, mode, resource, RealmMap.TRADE_CAPACITY):
		sim.notice = "Standing order set: %s %s on the next caravan." % [mode, resource]
	_realm_refresh_card()
	_refresh_hud()


func _realm_trade_clear(id: String) -> void:
	realm.clear_trade_order(id)
	_realm_refresh_card()


func _realm_gift(id: String) -> void:
	if not sim._spend(RealmMap.GIFT_COST):
		return
	realm.send_gift(id)
	sim.notice = "Gifts sent to %s." % realm.settlement(id).get("name", "")
	_realm_refresh_card()
	_refresh_hud()


func _realm_swear(id: String) -> void:
	var site: Dictionary = realm.settlement(id)
	if site.is_empty() or not realm.swear_reason(id).is_empty() or not sim._spend(realm.swear_cost(site)):
		return
	realm.swear(id)
	_realm_refresh_card()
	_refresh_hud()


# Act XI, Unite the Vale: keeps the sim's count of sworn rivals and marks the day the last one swears.
func _vale_check() -> void:
	sim.vale_sworn = realm.sworn_count()
	# Exploration finds: shrine blessings and the Ember Relic bend workplace output.
	sim.blessing_factors = {"hearth": realm.blessing_factor("hearth"), "stone": realm.blessing_factor("stone")}
	sim.relic_bonus = realm.relic_factor()
	if sim.vale_united or realm.settlements.is_empty() or sim.vale_sworn < realm.settlements.size():
		return
	if legacy.vale:
		sim.vale_united = true   # united in an earlier village: the act is not paid twice
		return
	sim.vale_united = true
	sim._reward({"gold": 2000, "wood": 1500, "food": 1500})
	sim.chronicle.queue_banner("Old Bell", "Act XI is written: every banner in the Vale flies the manor's colour. The Vale is united.")
	sim.notice = "The Vale is united! +2,000 Gold, +1,500 Wood, +1,500 Food."
	if sound:
		_play_sfx("upgrade")


func _build_vale() -> void:
	ui.heading("ACT XI · UNITE THE VALE", side_content)
	ui.body("Bring all five rival settlements to swear to the manor, by gifts or by war. Each sworn rival adds %d%% to every workplace's output, for good." % int(Sim.VALE_BONUS * 100.0), side_content)
	ui.rule(side_content)
	for site: Dictionary in realm.settlements:
		var mood: String = realm.attitude(site)
		var line: String = "Sworn" if mood == "sworn" else "%s · goodwill %d of %d" % [mood.capitalize(), int(float(site["relation"])), int(RealmMap.SWEAR_AT)]
		ui.body("%s: %s" % [str(site["name"]), line], side_content)
	ui.rule(side_content)
	_label("Sworn: %d of %d" % [realm.sworn_count(), realm.settlements.size()], side_content, true)
	if sim.vale_united:
		ui.body("The Vale is united. Manor Renewal is open in More.", side_content, 12)
	else:
		ui.body("Tap a settlement in the realm to send gifts, ask it to swear, or raid it.", side_content, 12)


func _realm_raid(id: String) -> void:
	var fighters: Dictionary = realm_fighters()
	if not realm.raid_reason(id, int(fighters["count"])).is_empty() or not sim._spend(RealmMap.RAID_COST):
		return
	realm.start_raid(id, int(fighters["count"]), int(fighters["strength"]))
	sim.notice = "The warband marches on %s." % realm.settlement(id).get("name", "")
	_close_panel()
	_refresh_hud()


# Build a small battle from the same living fighters the old column used. Nobody
# leaves the village: the fight is a view over their levels and the neighbour's people.
func _make_raid_battle(id: String) -> Dictionary:
	var site: Dictionary = realm.settlement(id)
	var army: Array[Dictionary] = []
	for unit: Dictionary in sim.units:
		if army.size() >= 4:
			break
		if str(sim.troop_specs.get(str(unit["type"]), {}).get("role", "")) != "combat" or float(unit.get("hp", 0.0)) <= 0.0:
			continue
		var maximum: float = maxf(1.0, float(unit.get("max_hp", 1.0)))
		army.append({"id": int(unit["id"]), "type": str(unit["type"]),
			"x": 3.0 + float(army.size()) * 1.6, "y": 4.0 + float(army.size()) * 1.3,
			"hp": clampf(float(unit["hp"]), 1.0, maximum), "max_hp": maximum,
			"damage": sim._stat(unit, "damage") * 1.2, "range": sim._stat(unit, "range"),
			"speed": sim._stat(unit, "speed"), "cooldown": 0.0})
	var defence: float = realm.defence_of(site)
	var count: int = clampi(int(defence / 18.0), 2, 6)
	var enemies: Array[Dictionary] = []
	for slot in count:
		var hp: float = 30.0 + defence / float(count) * 1.5
		enemies.append({"type": "raider" if slot % 2 == 0 else "archer",
			"x": 17.0 + float(slot) * 0.8, "y": 3.0 + float(slot) * 1.3,
			"hp": hp, "max_hp": hp, "damage": 6.0 + defence * 0.03,
			"range": 1.2, "speed": 1.6, "cooldown": 0.0})
	return {"site": id, "army": army, "enemies": enemies,
		"clock": 0.0, "status": "running", "rallied": false}


func _realm_playable_raid(id: String) -> void:
	var fighters: Dictionary = realm_fighters()
	var why: String = realm.playable_raid_reason(id, int(fighters["count"]))
	if not why.is_empty() or not sim._spend(RealmMap.RAID_COST):
		return
	var battle: Dictionary = _make_raid_battle(id)
	if not realm.start_playable_raid(id, int(fighters["count"]), int(fighters["strength"]), battle):
		sim.notice = "The warband cannot march."
		return
	sim.notice = "The warband marches on %s — fight it out." % realm.settlement(id).get("name", "")
	_close_panel()
	_refresh_hud()
	_show_neighbour_raid(id, int(fighters["count"]), int(fighters["strength"]), battle)



func _has_lumberjack() -> bool:
	for u: Dictionary in sim.units:
		if str(u.get("type", "")) == "lumberjack" and float(u.get("hp", 1.0)) > 0.0:
			return true
	return false


func _realm_buy_deed() -> void:
	if not realm.deed_reason(_realm_card_point).is_empty() or not sim._spend(realm.deed_cost()):
		return
	realm.buy_deed(_realm_card_point)
	sim.notice = "Deed bought. The manor's claim grows."
	realm_save()
	_realm_refresh_card()
	_refresh_hud()


# Mark a tree: a lumberjack model walks out, chops, wood is banked, stump remains.
func _realm_clear_forest() -> void:
	var at: Vector2 = realm.tile_centre(realm.tile_of(_realm_card_point))
	if not realm.clear_reason(at).is_empty() or _clear_jobs.size() >= CLEAR_JOBS_MAX or not _has_lumberjack():
		return
	for job: Dictionary in _clear_jobs:
		if (job["at"] as Vector2).distance_to(at) < 1.0:
			return
	var body: Node3D = null
	var player: AnimationPlayer = null
	if _asset_exists("char_lumberjack"):
		body = _model("char_lumberjack")
		_realm_root.add_child(body)
		characters.dress(body, "lumberjack")
		var start: Vector2 = at.normalized() * REALM_EDGE if at.length() > REALM_EDGE else at - Vector2(6.0, 0.0)
		body.position = _realm_ground_point(start)
		player = _find_player_cached("char_lumberjack", body)
	_clear_jobs.append({"model": body, "player": player, "at": at, "phase": "walk", "left": CLEAR_CHOP_SECONDS, "clip": ""})
	sim.notice = "A lumberjack heads out to clear forest."
	_close_panel()


func _realm_move_clearers(delta: float) -> void:
	for index in range(_clear_jobs.size() - 1, -1, -1):
		var job: Dictionary = _clear_jobs[index]
		var body: Node3D = job["model"]
		var player: AnimationPlayer = job["player"]
		var at: Vector2 = job["at"]
		if delta <= 0.0:
			continue
		if str(job["phase"]) == "walk":
			_play_clear_clip(job, player, "walk")
			if body == null or Vector2(body.position.x, body.position.z).distance_to(at) < 1.2:
				job["phase"] = "chop"
			else:
				var travel := Vector3(at.x - body.position.x, 0, at.y - body.position.z)
				body.position += travel.limit_length(REALM_TRAVEL_SPEED * delta)
				body.position.y = realm_walk_y(body.position.x, body.position.z)
				body.rotation.y = rotate_toward(body.rotation.y, atan2(travel.x, travel.z), 8.0 * delta)
		elif str(job["phase"]) == "chop":
			_play_clear_clip(job, player, "work")
			job["left"] = float(job["left"]) - delta
			if float(job["left"]) <= 0.0:
				if realm.clear_tile(at):
					var banked: int = sim._bank("wood", float(RealmMap.CLEAR_WOOD))
					sim.notice = "Forest cleared: +%d Wood. A stump remains; buy the deed to claim the ground." % banked if banked > 0 else "Forest cleared, but the wood store is full."
					realm_save()
					_refresh_hud()
				job["phase"] = "return"
		else:
			_play_clear_clip(job, player, "walk")
			var home: Vector2 = at.normalized() * REALM_EDGE if at.length() > REALM_EDGE else at - Vector2(6.0, 0.0)
			if body == null or Vector2(body.position.x, body.position.z).distance_to(home) < 0.5:
				if body != null:
					body.queue_free()
				_clear_jobs.remove_at(index)
			else:
				var travel := Vector3(home.x - body.position.x, 0, home.y - body.position.z)
				body.position += travel.limit_length(REALM_TRAVEL_SPEED * delta)
				body.position.y = realm_walk_y(body.position.x, body.position.z)
				body.rotation.y = rotate_toward(body.rotation.y, atan2(travel.x, travel.z), 8.0 * delta)


func _play_clear_clip(job: Dictionary, player: AnimationPlayer, clip: String) -> void:
	if player == null or str(job["clip"]) == clip:
		return
	var name: String = clip if player.has_animation(clip) else ("walk" if player.has_animation("walk") else "")
	if name.is_empty():
		return
	player.get_animation(name).loop_mode = Animation.LOOP_LINEAR
	player.play(name, 0.15)
	job["clip"] = clip


func realm_clear_jobs() -> int:
	return _clear_jobs.size()


func _realm_found_outpost() -> void:
	if not realm.outpost_reason(_realm_card_point).is_empty() or not sim._spend(RealmMap.OUTPOST_COST):
		return
	realm.found_outpost(_realm_card_point)
	_realm_sync_outposts()
	sim.notice = "An outpost rises. The manor's border moves out."
	_close_panel()
	_refresh_hud()
