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
	p04_all()
	data.set_experiments({})
	check(data.fusions == base_f, "fusion baseline restored")
	check(data.relics == base_r, "relic baseline restored")
	check(not data.exp_on("fusion_roles") and not data.exp_on("growth_relics") and not data.exp_on("growth_rewards"), "all new experiments default off")
	check(not data.exp_on("growth_relics_add") and data.exp.get("growth_relics_add", true) == false, "growth_relics_add off after reset")
	print("RESULT: ", passed, " passed, ", failed, " failed")
	quit(0 if failed == 0 else 1)


# ================================================================ P0-04: 추가형 growth_relics_add (기본 꺼짐)
# 유물 6종의 원래 정의 (data/relics.json 에서 확인한 값. 추가형은 이 훅·조건·제한을 그대로 둔다):
#   phoenix_heart  damage_bonus +8   limit none  when recipe=fire|fire         (전투 중 피해 계산)
#   ember_shard    damage_bonus +4   limit turn  when individual + fire        (전투 중 피해 계산)
#   frozen_heart   damage_bonus +4   limit turn  when element=water            (전투 중 피해 계산)
#   jade_whistle   damage_bonus +4   limit turn  when individual + wind        (전투 중 피해 계산)
#   sun_medallion  heal_bonus   +4   limit turn  when (조건 없음)              (전투 중 회복 계산)
#   moon_pendant   weak_mult    1.4  limit none  when element=dark + weak      (전투 중 약점 배율)
# 6종 모두 전투 엔진 훅이다. 배분(RunState)·런(GameRun) 훅을 쓰는 유물은 없다 → 그 경로는 결과 불변만 확인한다.
const P04_ORIGINAL := {
	"phoenix_heart": {"hook": "damage_bonus", "amount": 8.0, "limit": "none", "when": {"recipe": "fire|fire"}},
	"ember_shard": {"hook": "damage_bonus", "amount": 4.0, "limit": "turn", "when": {"individual": true, "element": "fire"}},
	"frozen_heart": {"hook": "damage_bonus", "amount": 4.0, "limit": "turn", "when": {"element": "water"}},
	"jade_whistle": {"hook": "damage_bonus", "amount": 4.0, "limit": "turn", "when": {"individual": true, "element": "wind"}},
	"sun_medallion": {"hook": "heal_bonus", "amount": 4.0, "limit": "turn", "when": {}},
	"moon_pendant": {"hook": "weak_mult", "amount": 1.4, "limit": "none", "when": {"element": "dark", "weak": true}},
}
const P04_AUX_HOOK := {"phoenix_heart": "burn_catalyst", "ember_shard": "burn_bonus", "frozen_heart": "expose_bonus",
	"jade_whistle": "disrupt_bonus", "sun_medallion": "overheal_guard", "moon_pendant": "curse_consume_bonus"}
const P04_NON_BATTLE_HOOKS := ["deal_force_last", "deal_weight", "redeal_bonus", "partial_redeal", "keep_card", "victory_gold", "instant_heal"]
const MODE_A := {}
const MODE_REPLACE := {"growth_relics": true}
const MODE_ADD := {"growth_relics_add": true}
var _tag := ""


func ck(ok: bool, msg: String) -> void:
	check(ok, "[P0-04 %s] %s" % [_tag, msg])


func eqv(a, b, msg: String) -> void:
	check(a == b, "[P0-04 %s] %s (expected %s, got %s)" % [_tag, msg, str(b), str(a)])


func mode(cfg: Dictionary) -> void:
	check(data.set_experiments(cfg), "set_experiments accepted %s" % str(cfg))


func plan_f(r, ids: Array, fuses: Array = []) -> void:
	r.plan.clear()
	for i in ids:
		r.plan.add_card(i)
	for f in fuses:
		ck(r.plan.fuse(f, data, r.state.hand), "valid fusion at slot %d" % f)


## 예측(preview)과 실행(execute)의 이벤트·요약이 같은지 단언하고 실행 결과를 돌려준다.
func run_turn(r) -> Dictionary:
	var p: Dictionary = r.preview()
	var x: Dictionary = r.execute()
	ck(JSON.stringify(p["events"]) == JSON.stringify(x["events"]), "preview events == execute events")
	ck(JSON.stringify(p["summary"]) == JSON.stringify(x["summary"]), "preview summary == execute summary")
	return x


func next_hand(r, hand: Array) -> void:
	r.state.hand = hand.duplicate()
	r.plan.clear()


func base_hit(ev: Dictionary, id: String) -> bool:
	return id in ev.get("relics", [])


func aux_hit(ev: Dictionary, id: String) -> bool:
	return id in ev.get("aux_relics", [])


func pl(res: Dictionary, slot: int) -> Dictionary:
	return event_at(res, "player", slot)


func en(res: Dictionary, slot: int) -> Dictionary:
	return event_at(res, "enemy", slot)


func p04_all() -> void:
	p04_definitions()
	p04_phoenix()
	p04_ember()
	p04_frozen()
	p04_jade()
	p04_sun()
	p04_moon()
	p04_run_paths()
	mode(MODE_A)


func p04_definitions() -> void:
	_tag = "definitions"
	mode(MODE_A)
	for id in P04_ORIGINAL.keys():
		var o: Dictionary = P04_ORIGINAL[id]
		var r: Dictionary = data.relic_by_id[id]
		eqv(r["hook"], o["hook"], "%s original hook" % id)
		eqv(float(r["amount"]), o["amount"], "%s original amount" % id)
		eqv(r["limit"], o["limit"], "%s original limit" % id)
		eqv(r["when"], o["when"], "%s original when" % id)
		ck(not (r["hook"] in P04_NON_BATTLE_HOOKS), "%s original hook is a battle-engine hook" % id)
		ck(not r.has("aux"), "%s has no aux in A" % id)
	var a_desc := {}
	for id in P04_ORIGINAL.keys():
		a_desc[id] = String(data.relic_by_id[id]["desc"])
	mode(MODE_REPLACE)
	for id in P04_ORIGINAL.keys():
		ck(not data.relic_by_id[id].has("aux"), "%s has no aux in replace variant" % id)
		eqv(data.relic_by_id[id]["hook"], P04_AUX_HOOK[id], "%s replace variant swaps the hook" % id)
	mode(MODE_ADD)
	eqv(data.validate_relics(), [], "validate_relics clean in add variant")
	eqv(data.relics.size(), 30, "30 relics kept")
	var with_aux := 0
	for r in data.relics:
		if r.has("aux"):
			with_aux += 1
	eqv(with_aux, 6, "exactly 6 relics carry an aux effect")
	for id in P04_ORIGINAL.keys():
		var o: Dictionary = P04_ORIGINAL[id]
		var r: Dictionary = data.relic_by_id[id]
		eqv(r["hook"], o["hook"], "%s add variant keeps original hook" % id)
		eqv(float(r["amount"]), o["amount"], "%s add variant keeps original amount" % id)
		eqv(r["limit"], o["limit"], "%s add variant keeps original limit" % id)
		eqv(r["when"], o["when"], "%s add variant keeps original when" % id)
		ck(is_same(r.get("aux"), data.exp_def["growth_relics"][id]), "%s aux is the shared growth_relics definition" % id)
		eqv(r["aux"]["hook"], P04_AUX_HOOK[id], "%s aux hook" % id)
		eqv(r["aux"]["limit"], "turn", "%s aux limit turn" % id)
		ck(String(r["desc"]).begins_with(a_desc[id]) and String(r["desc"]).ends_with(String(r["aux"]["desc"])) and String(r["desc"]).length() > a_desc[id].length() + String(r["aux"]["desc"]).length(), "%s description shows both effects" % id)
	ck(data.relic_by_id["moon_pendant"].get("available", false), "moon_pendant available in add variant (same pool as replace)")


func p04_phoenix() -> void:
	_tag = "phoenix_heart"
	var id := "phoenix_heart"
	var h := ["fireball", "flare", "fireball", "gust", "heal", "wall"]
	# 기준: A 와 교체형의 같은 입력 (대폭발, 화상 2)
	mode(MODE_A)
	var r = battle(h, [id])
	r.state.burn = 2
	plan_f(r, [0, 1], [0])
	eqv(pl(r.preview(), 1).get("damage", -1), 62, "A: fire_fire 54+8")
	ck(not pl(r.preview(), 1).has("burn_consumed"), "A: no burn consumed")
	mode(MODE_REPLACE)
	r = battle(h, [id])
	r.state.burn = 2
	plan_f(r, [0, 1], [0])
	eqv(pl(r.preview(), 1).get("damage", -1), 64, "replace: 54+10 (original +8 lost)")
	mode(MODE_ADD)
	# 1) 두 효과 동시: 대폭발 + 화상 2
	r = battle(h, [id])
	r.state.burn = 2
	plan_f(r, [0, 1], [0])
	var x := run_turn(r)
	var e := pl(x, 1)
	eqv(e.get("damage", -1), 72, "add: 54 + original 8 + aux 2x5")
	ck(base_hit(e, id), "original effect fired (damage_bonus)")
	ck(aux_hit(e, id), "aux effect fired (burn_catalyst)")
	eqv(e.get("burn_consumed", -1), 2, "aux consumed 2 burn stacks")
	eqv(e.get("burn", -1), 1, "burn 2-2 then +1 from the fire hit")
	# 2) 다른 경로: 화염 폭풍(fire|wind, 원소 화) — 원래 효과 조건 불충족, 보조만
	r = battle(h, [id])
	r.state.burn = 2
	plan_f(r, [0, 3], [0])
	e = pl(run_turn(r), 1)
	eqv(e.get("damage", -1), 56, "fire_wind 46 + aux 10, no original")
	ck(not base_hit(e, id) and aux_hit(e, id), "only aux fired on fire_wind")
	# 3) 조건 불충족(화상 0)은 보조 횟수를 소비하지 않는다 → 같은 턴 두 번째 화 융합에서 발동
	r = battle(h, [id])
	plan_f(r, [0, 1, 2, 3], [0, 2])
	x = run_turn(r)
	e = pl(x, 1)
	eqv(e.get("damage", -1), 62, "burn 0: only original +8")
	ck(base_hit(e, id) and not aux_hit(e, id) and not e.has("burn_consumed"), "burn 0: aux not fired")
	e = pl(x, 3)
	eqv(e.get("burn_consumed", -1), 1, "second fusion consumes the 1 stack from the first")
	eqv(e.get("damage", -1), 51, "fire_wind 46 + 1x5")
	ck(aux_hit(e, id), "aux fired on the second fusion (not consumed by the unmet first)")
	# 4) 같은 턴 재발동 차단 + 원래 효과의 제한(none) 보존 + 다음 턴 재사용
	var h2 := ["fireball", "flare", "flare", "fireball", "heal", "wall"]
	r = battle(h2, [id])
	r.state.burn = 3
	plan_f(r, [0, 1, 2, 3], [0, 2])
	x = run_turn(r)
	e = pl(x, 1)
	eqv(e.get("damage", -1), 72, "first fire_fire: 54+8+10")
	e = pl(x, 3)
	eqv(e.get("damage", -1), 62, "second fire_fire: original +8 again, aux blocked")
	ck(base_hit(e, id), "original limit none preserved (fires twice a turn)")
	ck(not aux_hit(e, id) and not e.has("burn_consumed"), "aux blocked on same-turn second fusion")
	eqv(r.state.outcome, "ongoing", "battle continues")
	eqv(r.state.burn, 2, "burn 3 after hits, decays to 2")
	r.state.enemy_hp = 155
	next_hand(r, h)
	plan_f(r, [0, 3], [0])
	e = pl(run_turn(r), 1)
	eqv(e.get("burn_consumed", -1), 2, "next turn: aux usable again")
	eqv(e.get("damage", -1), 56, "next turn: fire_wind 46+10")
	# 5) 개별 화 공격은 보조 조건(융합) 불충족
	r = battle(h, [id])
	r.state.burn = 2
	plan_f(r, [0])
	e = pl(run_turn(r), 0)
	eqv(e.get("damage", -1), 20, "individual fireball untouched")
	ck(not aux_hit(e, id) and not base_hit(e, id) and not e.has("burn_consumed"), "no effect on individual fire")
	eqv(e.get("burn", -1), 3, "burn 2+1")


func p04_ember() -> void:
	_tag = "ember_shard"
	var id := "ember_shard"
	var h := ["fireball", "flare", "fireball", "fireball", "heal", "wall"]
	mode(MODE_A)
	var r = battle(h, [id])
	plan_f(r, [0])
	eqv(pl(r.preview(), 0).get("damage", -1), 24, "A: fireball 20+4")
	eqv(pl(r.preview(), 0).get("burn", -1), 1, "A: burn 1")
	mode(MODE_REPLACE)
	r = battle(h, [id])
	plan_f(r, [0])
	eqv(pl(r.preview(), 0).get("damage", -1), 20, "replace: fireball 20 (original +4 lost)")
	eqv(pl(r.preview(), 0).get("burn", -1), 2, "replace: burn 2")
	mode(MODE_ADD)
	# 1) 두 효과 동시
	r = battle(h, [id])
	plan_f(r, [0])
	var x := run_turn(r)
	var e := pl(x, 0)
	eqv(e.get("damage", -1), 24, "add: original +4")
	eqv(e.get("burn", -1), 2, "add: aux burn +1")
	ck(base_hit(e, id) and aux_hit(e, id), "both effects fired")
	# 다음 턴 재사용 (화상 2 → 턴 종료 1)
	eqv(r.state.burn, 1, "burn decays to 1")
	next_hand(r, h)
	plan_f(r, [0])
	e = pl(run_turn(r), 0)
	eqv(e.get("damage", -1), 24, "next turn: original again")
	eqv(e.get("burn", -1), 3, "next turn: aux again (1+1+1)")
	ck(base_hit(e, id) and aux_hit(e, id), "next turn: both fired")
	# 2) 같은 턴 재발동 차단: 불사조가 화상을 비워 상한 조건이 다시 성립해도 두 번째 개별 화 공격은 +1 없음
	r = battle(h, [id, "phoenix_heart"])
	plan_f(r, [0, 1, 2, 3], [1])
	x = run_turn(r)
	e = pl(x, 0)
	eqv(e.get("burn", -1), 2, "first fireball: burn 2")
	ck(aux_hit(e, id), "first fireball: aux fired")
	e = pl(x, 2)
	eqv(e.get("damage", -1), 72, "fire_fire 54 + phoenix 8 + catalyst 10")
	eqv(e.get("burn", -1), 1, "burn consumed to 0 then +1")
	ck(not aux_hit(e, id) and not base_hit(e, id), "ember does nothing on a fusion")
	e = pl(x, 3)
	eqv(e.get("damage", -1), 20, "second individual fire: original turn limit preserved")
	eqv(e.get("burn", -1), 2, "second individual fire: aux blocked (1+1, not 3)")
	ck(not aux_hit(e, id) and not base_hit(e, id), "neither effect on the second individual fire")
	# 3) 조건 불충족(융합)은 횟수를 소비하지 않는다
	r = battle(h, [id])
	plan_f(r, [0, 1, 2], [0])
	x = run_turn(r)
	ck(not aux_hit(pl(x, 1), id) and not base_hit(pl(x, 1), id), "fusion does not trigger ember")
	eqv(pl(x, 1).get("damage", -1), 54, "fire_fire 54")
	e = pl(x, 2)
	eqv(e.get("damage", -1), 24, "individual fire after fusion: original +4")
	eqv(e.get("burn", -1), 3, "individual fire after fusion: 1+1+1")
	ck(base_hit(e, id) and aux_hit(e, id), "both fired after an unmet fusion")
	# 4) 상한: 이미 2중첩이면 보조 없이 3
	r = battle(h, [id])
	r.state.burn = 2
	plan_f(r, [0])
	e = pl(run_turn(r), 0)
	eqv(e.get("burn", -1), 3, "cap 3")
	ck(base_hit(e, id) and not aux_hit(e, id), "aux not fired at the cap, original still fires")


func p04_frozen() -> void:
	_tag = "frozen_heart"
	var id := "frozen_heart"
	var h := ["erosion", "wave", "wave", "rock", "mark", "erosion"]
	mode(MODE_A)
	var r = battle(h, [id])
	plan_f(r, [0, 1])
	eqv(pl(r.preview(), 0).get("expose_set", -1), 6, "A: erosion 6")
	eqv(pl(r.preview(), 1).get("damage", -1), 22, "A: wave 18+4")
	mode(MODE_REPLACE)
	r = battle(h, [id])
	plan_f(r, [0, 1])
	eqv(pl(r.preview(), 0).get("expose_set", -1), 9, "replace: erosion 9")
	eqv(pl(r.preview(), 1).get("damage", -1), 18, "replace: wave 18 (original +4 lost)")
	mode(MODE_ADD)
	# 1) 침식(노출)과 파도(피해): 효과 경로가 달라 각각 다른 행동에서 발동
	r = battle(h, [id])
	plan_f(r, [0, 1])
	var x := run_turn(r)
	var e := pl(x, 0)
	eqv(e.get("expose_set", -1), 9, "add: aux expose 6+3")
	ck(aux_hit(e, id) and not base_hit(e, id), "erosion: aux only (no damage -> original not consumed)")
	e = pl(x, 1)
	eqv(e.get("damage", -1), 22, "add: original wave 18+4")
	ck(base_hit(e, id) and not aux_hit(e, id), "wave: original only")
	# 다음 턴 재사용
	r.state.expose = 0
	next_hand(r, h)
	plan_f(r, [0, 1])
	x = run_turn(r)
	eqv(pl(x, 0).get("expose_set", -1), 9, "next turn: aux again")
	eqv(pl(x, 1).get("damage", -1), 22, "next turn: original again")
	# 2) 같은 턴 재발동 차단: 침식(9) 뒤 수증기 융합의 노출 8 은 +3 을 받지 못해 9 유지, 피해에는 원래 +4
	r = battle(h, [id])
	plan_f(r, [0, 1, 3], [1])
	x = run_turn(r)
	e = pl(x, 2)
	eqv(e.get("expose_set", -1), 9, "fusion expose 8 without aux, max stays 9")
	eqv(e.get("damage", -1), 36, "water_earth 32 + original 4")
	ck(base_hit(e, id) and not aux_hit(e, id), "fusion after erosion: original only")
	# 3) 한 행동에서 두 효과: 융합이 먼저면 노출 11 + 피해 36, 뒤의 침식은 보조 차단
	r = battle(h, [id])
	plan_f(r, [1, 3, 0], [0])
	x = run_turn(r)
	e = pl(x, 1)
	eqv(e.get("expose_set", -1), 11, "fusion expose 8+3")
	eqv(e.get("damage", -1), 36, "fusion 32+4")
	ck(base_hit(e, id) and aux_hit(e, id), "both fired on one fusion")
	e = pl(x, 2)
	eqv(e.get("expose_set", -1), 11, "erosion afterwards keeps 11")
	ck(not aux_hit(e, id), "aux blocked on same-turn erosion")
	# 4) 조건 불충족(암흑 노출)은 소비하지 않는다
	r = battle(h, [id])
	plan_f(r, [4, 0])
	x = run_turn(r)
	eqv(pl(x, 0).get("expose_set", -1), 8, "mark 8 untouched")
	ck(not aux_hit(pl(x, 0), id), "dark expose does not trigger aux")
	eqv(pl(x, 1).get("expose_set", -1), 9, "erosion after mark: 6+3")
	ck(aux_hit(pl(x, 1), id), "aux fired after an unmet action")
	# 5) 원래 효과의 턴 제한 보존
	r = battle(h, [id])
	plan_f(r, [1, 2])
	x = run_turn(r)
	eqv(pl(x, 0).get("damage", -1), 22, "first wave +4")
	eqv(pl(x, 1).get("damage", -1), 18, "second wave no bonus")
	ck(base_hit(pl(x, 0), id) and not base_hit(pl(x, 1), id), "original fires once a turn")


func p04_jade() -> void:
	_tag = "jade_whistle"
	var id := "jade_whistle"
	var h := ["gust", "blade", "fireball", "wall", "heal", "gust"]
	# 언데드 기사 0턴 공격 [0, 12, 0, 10], 1턴 [8, 0, 16, 0]
	mode(MODE_A)
	var r = battle(h, [id])
	plan_f(r, [0])
	eqv(pl(r.preview(), 0).get("damage", -1), 20, "A: gust 16+4")
	eqv(en(r.preview(), 1).get("disrupted", -1), 4, "A: disrupt 4")
	mode(MODE_REPLACE)
	r = battle(h, [id])
	plan_f(r, [0])
	eqv(pl(r.preview(), 0).get("damage", -1), 16, "replace: gust 16 (original +4 lost)")
	eqv(en(r.preview(), 1).get("disrupted", -1), 7, "replace: disrupt 7")
	mode(MODE_ADD)
	# 1) 두 효과 동시
	r = battle(h, [id])
	plan_f(r, [0])
	var x := run_turn(r)
	var e := pl(x, 0)
	eqv(e.get("damage", -1), 20, "add: original +4")
	ck(base_hit(e, id) and aux_hit(e, id), "both effects fired")
	eqv(en(x, 1).get("disrupted", -1), 7, "add: next attack 12 reduced by 4+3")
	eqv(en(x, 1).get("attack_eff", -1), 5, "attack 12 -> 5")
	# 다음 턴 재사용 (1턴 첫 공격 8)
	next_hand(r, h)
	plan_f(r, [0])
	x = run_turn(r)
	eqv(pl(x, 0).get("damage", -1), 20, "next turn: original again")
	eqv(en(x, 0).get("disrupted", -1), 7, "next turn: aux again (8 -> 1)")
	# 2) 보스: 추가 감소 2
	r = battle(h, [id], "boss")
	plan_f(r, [0])
	x = run_turn(r)
	eqv(en(x, 1).get("disrupted", -1), 4, "boss: 2+2")
	ck(aux_hit(pl(x, 0), id), "boss: aux fired")
	# 3) 같은 턴 두 번째 풍 공격: 원래 +4 없음, 방해·보조 없음
	r = battle(h, [id])
	plan_f(r, [0, 1])
	x = run_turn(r)
	eqv(pl(x, 1).get("damage", -1), 23, "blade 23 without bonus (turn limit preserved)")
	ck(not base_hit(pl(x, 1), id) and not aux_hit(pl(x, 1), id), "nothing on the second wind attack")
	eqv(en(x, 1).get("disrupted", -1), 7, "first disrupt applied once")
	eqv(en(x, 3).get("disrupted", -1), 0, "no second disrupt this turn")
	# 4) 조건 불충족(화 공격)은 소비하지 않는다
	r = battle(h, [id])
	plan_f(r, [2, 0])
	x = run_turn(r)
	ck(not base_hit(pl(x, 0), id) and not aux_hit(pl(x, 0), id), "fireball does not trigger jade")
	eqv(pl(x, 1).get("damage", -1), 20, "gust after fireball: +4")
	ck(base_hit(pl(x, 1), id) and aux_hit(pl(x, 1), id), "both fired after an unmet action")
	eqv(en(x, 1).get("disrupted", -1), 7, "disrupt 7 after an unmet action")
	# 5) 융합(집중 화염, 원소 화)은 개별 풍 공격이 아니다
	r = battle(h, [id])
	plan_f(r, [0, 2], [0])
	x = run_turn(r)
	eqv(pl(x, 1).get("damage", -1), 50, "wind_fire 50 untouched")
	ck(not base_hit(pl(x, 1), id) and not aux_hit(pl(x, 1), id), "fusion does not trigger jade")
	eqv(en(x, 1).get("disrupted", -1), 0, "no disrupt from a fire fusion")


func p04_sun() -> void:
	_tag = "sun_medallion"
	var id := "sun_medallion"
	var h := ["heal", "heal", "heal", "heal", "wall", "fireball"]
	var max_hp: int = int(data.rules["player_hp"])
	eqv(max_hp, 120, "max HP 120")
	mode(MODE_A)
	var r = battle(h, [id])
	r.state.player_hp = 90
	plan_f(r, [0, 1])
	eqv(pl(r.preview(), 0).get("heal", -1), 20, "A: heal 16+4")
	eqv(pl(r.preview(), 1).get("heal", -1), 10, "A: second heal capped at max HP")
	ck(not pl(r.preview(), 1).has("overheal_guard"), "A: no overheal guard")
	mode(MODE_REPLACE)
	r = battle(h, [id])
	r.state.player_hp = 90
	plan_f(r, [0, 1])
	eqv(pl(r.preview(), 0).get("heal", -1), 16, "replace: heal 16 (original +4 lost)")
	eqv(pl(r.preview(), 1).get("overheal_guard", -1), 2, "replace: overflow 2 -> guard 2")
	mode(MODE_ADD)
	# 1) 초과 없음: 원래 효과만, 보조는 소비되지 않음. 같은 턴 두 번째 회복에는 +4 없음
	r = battle(h, [id])
	r.state.player_hp = 80
	plan_f(r, [0, 1])
	var x := run_turn(r)
	var e := pl(x, 0)
	eqv(e.get("heal", -1), 20, "add: original +4")
	ck(base_hit(e, id) and not aux_hit(e, id) and not e.has("overheal_guard"), "no overflow: original only")
	e = pl(x, 1)
	eqv(e.get("heal", -1), 16, "second heal in the turn: no +4 (turn limit preserved)")
	eqv(e.get("player_hp", -1), 116, "80+20+16")
	ck(not base_hit(e, id) and not aux_hit(e, id), "nothing on the second heal without overflow")
	# 2) 첫 회복에서 소비하지 않은 보조가 같은 턴의 첫 초과 회복에서 발동
	r = battle(h, [id])
	r.state.player_hp = 90
	plan_f(r, [0, 1])
	x = run_turn(r)
	eqv(pl(x, 0).get("heal", -1), 20, "90 -> 110")
	e = pl(x, 1)
	eqv(e.get("heal", -1), 10, "110 -> 120 (HP cap)")
	eqv(e.get("overheal_guard", -1), 6, "overflow 6 -> guard 6")
	eqv(e.get("guard", -1), 6, "guard 6 after the heal")
	ck(aux_hit(e, id) and not base_hit(e, id), "aux fired on the first overflowing heal")
	# 3) 최대 HP 직전 (119)
	r = battle(h, [id])
	r.state.player_hp = 119
	plan_f(r, [0])
	e = pl(run_turn(r), 0)
	eqv(e.get("heal", -1), 1, "119: heals 1")
	eqv(e.get("player_hp", -1), 120, "119: HP capped at 120")
	eqv(e.get("overheal_guard", -1), 6, "119: overflow 19 -> guard capped 6")
	ck(base_hit(e, id) and aux_hit(e, id), "119: both fired in one heal")
	eqv(e["relics"].count(id), 1, "heal hook evaluated once in the event")
	eqv(e["aux_relics"].count(id), 1, "overheal hook evaluated once in the event")
	# 초과가 6 미만이면 그만큼만
	r = battle(h, [id])
	r.state.player_hp = 102
	plan_f(r, [0])
	e = pl(run_turn(r), 0)
	eqv(e.get("heal", -1), 18, "102: heals 18")
	eqv(e.get("overheal_guard", -1), 2, "102: overflow 2 -> guard 2")
	# 4) 최대 HP 상태 (120)
	r = battle(h, [id])
	plan_f(r, [0])
	eqv(r.state.player_hp, 120, "starts at max HP")
	var x4 := run_turn(r)
	e = pl(x4, 0)
	eqv(e.get("heal", -1), 0, "120: heals 0")
	eqv(e.get("player_hp", -1), 120, "120: HP stays 120")
	eqv(e.get("overheal_guard", -1), 6, "120: guard 6")
	eqv(x4["summary"]["healed"], 0, "120: no HP gained from the guard conversion")
	eqv(x4["summary"]["guard_gained"], 6, "120: guard gained 6")
	# 5) 한 턴 안의 연속 회복 4회 (최대 HP 에서 시작, 중간에 피해를 받음)
	r = battle(h, [id])
	plan_f(r, [0, 1, 2, 3])
	x = run_turn(r)
	var og_sum := 0
	var og_n := 0
	var base_n := 0
	var aux_n := 0
	var heal_sum := 0
	var hp_ok := true
	for ev in x["events"]:
		if ev.has("player_hp") and int(ev["player_hp"]) > max_hp:
			hp_ok = false
		if ev["type"] != "player":
			continue
		heal_sum += int(ev["heal"])
		base_n += ev["relics"].count(id)
		aux_n += ev["aux_relics"].count(id)
		if ev.has("overheal_guard"):
			og_n += 1
			og_sum += int(ev["overheal_guard"])
	ck(hp_ok, "HP never above max during four heals")
	eqv(og_n, 1, "overheal guard once per turn")
	eqv(og_sum, 6, "overheal guard total 6")
	eqv(base_n, 1, "original heal bonus once per turn")
	eqv(aux_n, 1, "aux once per turn")
	eqv(pl(x, 0).get("overheal_guard", -1), 6, "first heal converts")
	eqv(en(x, 1).get("absorbed", -1), 6, "the 6 guard absorbs part of the attack 12")
	eqv(en(x, 1).get("player_hp", -1), 114, "120 - (12-6)")
	eqv(pl(x, 2).get("heal", -1), 6, "third heal refills 6")
	ck(not pl(x, 2).has("overheal_guard"), "third heal overflow not converted (aux used)")
	eqv(x["summary"]["healed"], heal_sum, "summary healed == sum of heal events (no re-entry)")
	eqv(x["summary"]["healed"], 6, "healed 6 in the turn")
	eqv(x["summary"]["guard_gained"], 6, "guard gained 6 in the turn")
	eqv(r.state.player_hp, 110, "120 -6 +6 -10")
	# 다음 턴 재사용
	r.state.player_hp = max_hp
	next_hand(r, h)
	plan_f(r, [0])
	e = pl(run_turn(r), 0)
	eqv(e.get("overheal_guard", -1), 6, "next turn: aux again")
	ck(base_hit(e, id), "next turn: original again")
	# 6) 다른 경로: 치유의 대지(융합 guard_heal 36/12)
	var h2 := ["wall", "heal", "heal", "heal", "wall", "fireball"]
	r = battle(h2, [id])
	plan_f(r, [0, 1], [0])
	e = pl(run_turn(r), 1)
	eqv(e.get("heal", -1), 0, "fusion at max HP heals 0")
	eqv(e.get("overheal_guard", -1), 6, "fusion overflow (12+4) -> guard 6")
	eqv(e.get("guard_gain", -1), 42, "guard 36 + 6")
	ck(base_hit(e, id) and aux_hit(e, id), "fusion: both fired")
	r = battle(h2, [id])
	r.state.player_hp = 100
	plan_f(r, [0, 1], [0])
	e = pl(run_turn(r), 1)
	eqv(e.get("heal", -1), 16, "fusion below max: heal 12 + original 4")
	ck(not e.has("overheal_guard") and not aux_hit(e, id), "fusion below max: no conversion")
	eqv(e.get("guard_gain", -1), 36, "fusion below max: guard 36")


func p04_moon() -> void:
	_tag = "moon_pendant"
	var id := "moon_pendant"
	var h := ["bolt", "bolt", "fireball", "mark", "heal", "wall"]
	mode(MODE_A)
	var r = battle(h, [id])
	r.state.enemy_element = "light"
	r.state.curse = 1
	plan_f(r, [0])
	eqv(pl(r.preview(), 0).get("damage", -1), 36, "A: floor((22+4)*1.4)")
	mode(MODE_REPLACE)
	r = battle(h, [id])
	r.state.enemy_element = "light"
	r.state.curse = 1
	plan_f(r, [0])
	eqv(pl(r.preview(), 0).get("damage", -1), 36, "replace: floor((22+4+3)*1.25) (original 1.4 lost)")
	mode(MODE_ADD)
	# 1) 두 효과 동시: 암흑이 약점인(빛) 적 + 저주 1
	r = battle(h, [id])
	r.state.enemy_element = "light"
	r.state.curse = 1
	plan_f(r, [0])
	var x := run_turn(r)
	var e := pl(x, 0)
	eqv(e.get("damage", -1), 40, "add: floor((22+4+3)*1.4)")
	eqv(e.get("curse_bonus", -1), 7, "curse bonus 4+3")
	ck(e.get("weak", false), "weak hit")
	ck(base_hit(e, id) and aux_hit(e, id), "both effects fired")
	# 2) 다른 경로: 약점이 아닌 적(암흑) — 보조만. 암흑이 아닌 공격의 저주 소비에도 보조
	r = battle(h, [id])
	r.state.curse = 1
	plan_f(r, [0])
	e = pl(run_turn(r), 0)
	eqv(e.get("damage", -1), 29, "22+4+3, no weakness")
	ck(not base_hit(e, id) and aux_hit(e, id), "aux only when not weak")
	r = battle(h, [id])
	r.state.curse = 1
	plan_f(r, [2])
	e = pl(run_turn(r), 0)
	eqv(e.get("damage", -1), 27, "fireball 20+4+3")
	ck(aux_hit(e, id), "aux on any curse consumption")
	# 3) 조건 불충족(저주 0)은 소비하지 않는다 → 같은 턴 두 번째 공격에서 발동. 다음 턴 재사용
	r = battle(h, [id])
	plan_f(r, [0, 1])
	x = run_turn(r)
	eqv(pl(x, 0).get("damage", -1), 22, "no curse: bolt 22")
	ck(not aux_hit(pl(x, 0), id), "no curse: aux not fired")
	eqv(pl(x, 1).get("damage", -1), 29, "second bolt consumes the new curse: 22+4+3")
	ck(aux_hit(pl(x, 1), id), "aux fired on the first curse consumption of the turn")
	eqv(r.state.curse, 1, "one curse stack left for the next turn")
	next_hand(r, h)
	plan_f(r, [0])
	e = pl(run_turn(r), 0)
	eqv(e.get("damage", -1), 29, "next turn: aux again")
	ck(aux_hit(e, id), "next turn: aux fired")
	# 4) 같은 턴 재발동 차단 + 원래 효과의 제한(none) 보존
	r = battle(h, [id])
	r.state.enemy_element = "light"
	r.state.curse = 2
	plan_f(r, [0, 1])
	x = run_turn(r)
	eqv(pl(x, 0).get("damage", -1), 40, "first: floor(29*1.4)")
	eqv(pl(x, 1).get("damage", -1), 36, "second: floor((22+4)*1.4), aux blocked")
	eqv(pl(x, 1).get("curse_bonus", -1), 4, "second: curse bonus 4 only")
	ck(base_hit(pl(x, 0), id) and base_hit(pl(x, 1), id), "original limit none preserved")
	ck(aux_hit(pl(x, 0), id) and not aux_hit(pl(x, 1), id), "aux once per turn")


## 배분(RunState)·런(GameRun) 경로: 6종의 원래 훅은 전부 전투 엔진 훅이라 이 경로에서 쓰이지 않는다.
## 추가형을 켜도 배분·능동 유물·런 훅 결과가 A 와 같은지 확인한다.
func p04_run_paths() -> void:
	_tag = "run_paths"
	var six: Array = P04_ORIGINAL.keys()
	var snap := {}
	for cfg in [MODE_A, MODE_ADD]:
		mode(cfg)
		var out: Array = []
		for sd in [3, 11, 42]:
			var r = RunState.new(data, sd, {"encounters": [{"id": "undead_knight", "tier": "normal"}, {"id": "flame_beast", "tier": "boss"}], "relics": six})
			out.append([r.state.hand.duplicate(), r.state.redeals_left, r.can_partial_redeal(), r.can_keep_card(), r.gold_earned])
			for hook in P04_NON_BATTLE_HOOKS:
				eqv(r.has_relic_hook(hook), "", "no %s among the six (%s)" % [hook, str(cfg)])
			ck(r.redeal(), "redeal works")
			out.append(r.state.hand.duplicate())
			r.state.enemy_hp = 1
			r.plan.add_card(0)
			r.plan.add_guard()
			var guard_n := 0
			while r.state.outcome == "ongoing" and guard_n < 20:
				guard_n += 1
				r.plan.clear()
				for i in 4:
					r.plan.add_card(i)
				r.execute()
			out.append([r.state.outcome, r.gold_earned])
		var g = GameRun.new(data)
		g.start(5)
		g.relics = []
		for id in six:
			ck(g.add_relic(id), "GameRun.add_relic %s" % id)
		eqv(g.relics, six, "six relics held in order (none is instant)")
		eqv(g.hp, g.max_hp, "no run-level heal from the six")
		for hook in P04_NON_BATTLE_HOOKS:
			eqv(g._relic_amount(hook), 0.0, "run hook %s amount 0 (%s)" % [hook, str(cfg)])
		var s = g.make_battle() if g.current_node().has("enemy") else null
		out.append(g.to_dict()["relics"])
		snap[str(cfg)] = JSON.stringify(out)
		if s != null:
			eqv(s.state.relics, six, "battle receives the six relics")
	eqv(snap[str(MODE_ADD)], snap[str(MODE_A)], "deal / redeal / victory gold / run state identical to A")
	# 보상 후보 풀: 추가형 = 교체형 (같은 시드 같은 추첨)
	var rolls := {}
	for cfg in [MODE_REPLACE, MODE_ADD]:
		mode(cfg)
		var acc: Array = []
		for sd in range(20):
			var g2 = GameRun.new(data)
			g2.start(sd)
			acc.append(g2.roll_relics(3))
		rolls[str(cfg)] = JSON.stringify(acc)
	eqv(rolls[str(MODE_ADD)], rolls[str(MODE_REPLACE)], "reward rolls identical to the replace variant")
