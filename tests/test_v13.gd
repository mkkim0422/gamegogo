extends SceneTree
const GameData = preload("res://scripts/core/game_data.gd")
const RunState = preload("res://scripts/core/run_state.gd")
const GameRun = preload("res://scripts/core/game_run.gd")
var data
var passed := 0
var failed := 0
func check(ok: bool, msg: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", msg)
func battle(hand: Array, relics: Array = [], tier := "normal"):
	var r = RunState.new(data, 7, {"encounters": [{"id": "undead_knight", "tier": tier}], "relics": relics})
	r.state.hand = hand.duplicate()
	return r
func plan(r, ids: Array, fusion := false) -> void:
	r.plan.clear()
	for i in ids:
		r.plan.add_card(i)
	if fusion:
		check(r.plan.fuse(0, data, r.state.hand), "valid fusion")
func event_at(res: Dictionary, typ: String, slot: int) -> Dictionary:
	for e in res["events"]:
		if e["type"] == typ and e.get("slot", -1) == slot:
			return e
	return {}
func _init() -> void:
	data = GameData.new()
	check(data.load_all("res://"), "load data")
	var base_f: Array = data.fusions.duplicate(true)
	var base_r: Array = data.relics.duplicate(true)
	data.set_experiments({"fusion_roles": true})
	var hand := ["fireball", "gust", "heal", "wall", "erosion", "mark"]
	var r = battle(hand)
	plan(r, [0, 1], true)
	var p: Dictionary = r.preview()
	check(event_at(p, "player", 1).get("damage", -1) == 44, "Firestorm damage 44")
	check(event_at(p, "enemy", 1).get("disrupted", -1) == 8, "Firestorm reduces attack 8")
	check(r.execute()["summary"] == p["summary"], "preview equals execute")
	r = battle(hand)
	plan(r, [1, 0], true)
	p = r.preview()
	check(event_at(p, "player", 1).get("damage", -1) == 50, "Focused Flame damage 50")
	check(event_at(p, "enemy", 1).get("disrupted", -1) == 0, "Focused Flame no reduction")
	data.set_experiments({"growth_relics": true})
	r = battle(hand, ["ember_shard"])
	plan(r, [0])
	check(event_at(r.preview(), "player", 0).get("burn", -1) == 2, "Ember adds burn")
	r = battle(hand, ["phoenix_heart"])
	r.state.burn = 2
	plan(r, [0, 1], true)
	p = r.preview()
	check(event_at(p, "player", 1).get("burn_consumed", -1) == 2, "Phoenix consumes two stacks")
	check(event_at(p, "player", 1).get("damage", -1) == 56, "Phoenix damage 46+10")
	r = battle(hand, ["sun_medallion"])
	plan(r, [2])
	check(event_at(r.preview(), "player", 0).get("overheal_guard", -1) == 6, "overheal becomes guard")
	r = battle(hand, ["frozen_heart"])
	plan(r, [4])
	check(event_at(r.preview(), "player", 0).get("expose_set", -1) == 9, "water exposure +3")
	r = battle(hand, ["moon_pendant"])
	r.state.curse = 1
	plan(r, [0])
	check(event_at(r.preview(), "player", 0).get("damage", -1) == 27, "curse consumption +3")
	check(data.relic_by_id["moon_pendant"].get("available", false), "moon available in experiment")
	r = battle(hand, ["jade_whistle"])
	plan(r, [1])
	check(event_at(r.preview(), "enemy", 1).get("disrupted", -1) == 7, "wind disruption 4+3")
	data.set_experiments({"growth_rewards": true})
	for seed in range(200):
		var game = GameRun.new(data)
		game.start(seed)
		game.relics = ["ember_shard"]
		game.hp = 20
		var choices: Array = game.roll_relics(3, [], true)
		check(choices.size() == 3, "reward count")
		check("phoenix_heart" in choices, "build option")
		check(not ("ember_shard" in choices), "no owned relic")
		var seen := {}
		var survival := false
		for id in choices:
			seen[id] = true
			if id in data.exp_def["growth_rewards"]["survival"]:
				survival = true
		check(seen.size() == choices.size(), "no duplicates")
		check(survival, "low HP survival option")
	data.set_experiments({})
	check(data.fusions == base_f, "fusion baseline restored")
	check(data.relics == base_r, "relic baseline restored")
	check(not data.exp_on("fusion_roles") and not data.exp_on("growth_relics") and not data.exp_on("growth_rewards"), "all new experiments default off")
	print("RESULT: ", passed, " passed, ", failed, " failed")
	quit(0 if failed == 0 else 1)
