extends SceneTree
## 게임성 실험(공명 B / 신규 융합 C / 골렘 갑옷 균열 E) 검증. 전부 기본 비활성.
## 실행: godot --headless --path . --script res://tests/test_exp.gd

const GameData = preload("res://scripts/core/game_data.gd")
const RunState = preload("res://scripts/core/run_state.gd")
const BattleEngine = preload("res://scripts/core/battle_engine.gd")
const AutoPlayer = preload("res://scripts/core/auto_player.gd")

var data
var passed := 0
var failed := 0
var failures: Array = []
var _cur := ""


func _init() -> void:
	data = GameData.new()
	data.load_all("res://")
	for t in ["e01_default_off", "e02_resonance_quad", "e03_resonance_triple", "e04_resonance_pairs_diverse",
			"e05_recipes", "e06_golem_break", "e07_preview_equals_actual", "e08_off_equals_baseline",
			"e09_card_roles", "e10_fusion_roles_restore", "e11_growth_relics_add"]:
		_cur = t
		data.set_experiments({})
		var before := failed
		call(t)
		print("%s  %s" % ["PASS" if failed == before else "FAIL", t])
	print("")
	print("RESULT: %d checks passed, %d failed" % [passed, failed])
	for f in failures:
		print("  FAIL ", f)
	quit(0 if failed == 0 else 1)


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		failures.append("%s: %s" % [_cur, msg])


func eq(a, b, msg: String) -> void:
	check(a == b, "%s (기대 %s, 실제 %s)" % [msg, str(b), str(a)])


func battle(enemy_id: String, hand: Array, tier := "normal"):
	var r = RunState.new(data, 7, {"encounters": [{"id": enemy_id, "tier": tier}]})
	r.state.hand = hand.duplicate()
	return r


func plan_of(run, picks: Array, fuses: Array = []) -> void:
	run.plan.clear()
	for p in picks:
		if p < 0:
			run.plan.add_guard()
		else:
			run.plan.add_card(p)
	for f in fuses:
		check(run.plan.fuse(f, data, run.state.hand), "융합 가능 (슬롯 %d)" % f)


func pev(res: Dictionary, slot: int) -> Dictionary:
	for e in res["events"]:
		if e["type"] == "player" and e["slot"] == slot:
			return e
	return {}


func eev(res: Dictionary, slot: int) -> Dictionary:
	for e in res["events"]:
		if e["type"] == "enemy" and e["slot"] == slot:
			return e
	return {}


func has_ev(res: Dictionary, type_: String) -> bool:
	for e in res["events"]:
		if e["type"] == type_:
			return true
	return false


func e01_default_off() -> void:
	eq(data.exp["resonance"], false, "공명 기본 꺼짐")
	eq(data.exp["recipe"], "", "신규 융합 기본 없음")
	eq(data.exp["golem_break"], false, "골렘 기믹 기본 꺼짐")
	eq(data.fusions.size(), 6, "기본 융합 6종 유지")
	eq(data.fusion_by_pair.size(), 6, "활성 레시피 6종")
	var r = battle("undead_knight", ["fireball", "flare", "fireball", "flare", "heal", "wall"])
	plan_of(r, [0, 1, 2, 3])
	check(BattleEngine.resonance_of(data, r.plan, r.state.hand).is_empty(), "꺼져 있으면 공명 없음")
	eq(pev(r.preview(), 0)["damage"], 20, "꺼져 있으면 화염구 20 그대로")
	check(not pev(r.preview(), 0).has("resonance"), "이벤트에 공명 표시 없음")


func e02_resonance_quad() -> void:
	data.set_experiments({"resonance": true})
	var r = battle("undead_knight", ["fireball", "flare", "fireball", "flare", "heal", "wall"])
	plan_of(r, [0, 1, 2, 3])
	var rs: Dictionary = BattleEngine.resonance_of(data, r.plan, r.state.hand)
	eq(rs.get("type", ""), "quad", "화 4장 = 4장 공명")
	eq(rs.get("element", ""), "fire", "공명 원소")
	var res: Dictionary = r.preview()
	eq(pev(res, 0)["damage"], 30, "첫 화 행동 +10")
	eq(pev(res, 1)["damage"], 24, "두 번째는 보너스 없음 (턴당 1회)")
	eq(pev(res, 2)["damage"], 20, "세 번째도 없음")
	eq(pev(res, 0)["resonance"]["as"], "damage", "피해로 적용")
	check(not pev(res, 1).has("resonance"), "두 번째 이벤트에 공명 표시 없음")
	# 융합해도 고른 카드 기준으로 4장 공명. 대기 칸에는 붙지 않고 발동 칸에 붙는다.
	plan_of(r, [0, 1, 2, 3], [0])
	res = r.preview()
	check(not pev(res, 0).has("resonance"), "융합 대기 칸에는 공명 없음")
	eq(pev(res, 1)["damage"], 64, "대폭발 54 + 10")
	eq(pev(res, 2)["damage"], 20, "이후 행동 보너스 없음")
	# 약점·방어 규칙은 기존대로: 골렘(방어 8) 에게 30 - 8
	var g = battle("lava_golem", ["fireball", "flare", "fireball", "flare", "heal", "wall"], "boss")
	plan_of(g, [0, 1, 2, 3])
	eq(pev(g.preview(), 0)["damage"], 22, "방어 8 적용 (20+10-8)")
	# 적이 먼저 쓰러지면 남은 행동의 보너스는 없다 (이벤트 자체가 없음)
	var k = battle("undead_knight", ["fireball", "flare", "fireball", "flare", "heal", "wall"])
	k.state.enemy_hp = 25
	plan_of(k, [0, 1, 2, 3])
	res = k.preview()
	eq(res["summary"]["outcome"], "victory", "첫 행동으로 처치")
	check(pev(res, 1).is_empty(), "처치 후 행동 없음")


func e03_resonance_triple() -> void:
	data.set_experiments({"resonance": true})
	var r = battle("flame_beast", ["gust", "blade", "gust", "heal", "wall", "rock"])
	plan_of(r, [3, 0, 1, 2])
	var rs: Dictionary = BattleEngine.resonance_of(data, r.plan, r.state.hand)
	eq(rs.get("type", ""), "triple", "풍 3장 = 3장 공명")
	var res: Dictionary = r.preview()
	check(not pev(res, 0).has("resonance"), "다수 원소가 아닌 회복에는 없음")
	eq(pev(res, 1)["damage"], 21, "첫 풍 행동 16 + 5")
	eq(pev(res, 2)["damage"], 23, "다음 풍 행동은 그대로")
	# 회복 다수
	var h = battle("flame_beast", ["heal", "heal", "heal", "gust", "wall", "rock"])
	h.state.player_hp = 60
	plan_of(h, [0, 1, 2, 3])
	res = h.preview()
	eq(pev(res, 0)["heal"], 21, "첫 회복 16 + 5")
	eq(pev(res, 0)["resonance"]["as"], "heal", "회복으로 적용")
	# 보조 카드(노출)는 방어로 받는다
	var s = battle("flame_beast", ["erosion", "erosion", "erosion", "gust", "wall", "rock"])
	plan_of(s, [0, 1, 2, 3])
	res = s.preview()
	eq(pev(res, 0)["guard_gain"], 5, "보조 카드는 방어 +5")
	eq(pev(res, 0)["resonance"]["as"], "guard", "방어로 적용")
	# 방어 카드 다수: 방어에 더한다 (한 번만)
	var w = battle("flame_beast", ["wall", "wall", "rock", "gust", "heal", "bolt"])
	plan_of(w, [0, 1, 2, 3])
	res = w.preview()
	eq(pev(res, 0)["guard_gain"], 31, "대지 방벽 26 + 5")
	eq(pev(res, 1)["guard_gain"], 26, "두 번째 방벽은 그대로")
	# 카드 3장 + 기본 방어: 3장이 같은 원소면 3장 공명 (기본 방어는 계산에서 제외)
	var c = battle("flame_beast", ["gust", "blade", "gust", "heal", "wall", "rock"])
	plan_of(c, [0, 1, 2, -1])
	eq(BattleEngine.resonance_of(data, c.plan, c.state.hand).get("type", ""), "triple", "카드 3장 + 기본 방어")
	eq(pev(c.preview(), 3).get("guard_gain", 0), 10, "기본 방어에는 보너스 없음")


func e04_resonance_pairs_diverse() -> void:
	data.set_experiments({"resonance": true})
	var r = battle("flame_beast", ["fireball", "gust", "flare", "blade", "heal", "wall"])
	plan_of(r, [0, 1, 2, 3])
	eq(BattleEngine.resonance_of(data, r.plan, r.state.hand).get("type", ""), "pairs", "화2 + 풍2 = 쌍 공명")
	var res: Dictionary = r.preview()
	for i in 4:
		check(not pev(res, i).has("resonance"), "융합이 없으면 쌍 공명 효과 없음 (슬롯 %d)" % i)
	plan_of(r, [0, 1, 2, 3], [0])
	res = r.preview()
	eq(pev(res, 1)["damage"], 51, "화염 폭풍 46 + 5")
	plan_of(r, [0, 1, 2, 3], [0, 2])
	res = r.preview()
	eq(pev(res, 1)["damage"], 51, "첫 융합에만")
	eq(pev(res, 3)["damage"], 46, "두 번째 융합은 그대로")
	# 조화: 서로 다른 4원소 → 첫 행동 시작에 방어 +6
	var d = battle("flame_beast", ["fireball", "wave", "gust", "rock", "heal", "wall"])
	plan_of(d, [0, 1, 2, 3])
	eq(BattleEngine.resonance_of(data, d.plan, d.state.hand).get("type", ""), "diverse", "4원소 = 조화")
	res = d.preview()
	eq(pev(res, 0)["guard_gain"], 6, "첫 행동에 방어 +6")
	eq(pev(res, 0)["damage"], 20, "피해는 그대로")
	eq(eev(res, 0)["absorbed"], 6, "같은 칸의 적 공격 10 중 6 막음")
	# 해당 없음
	var n = battle("flame_beast", ["fireball", "flare", "gust", "rock", "heal", "wall"])
	plan_of(n, [0, 1, 2, 3])
	check(BattleEngine.resonance_of(data, n.plan, n.state.hand).is_empty(), "2+1+1 은 공명 없음")
	plan_of(n, [0, 2, 3, -1])
	check(BattleEngine.resonance_of(data, n.plan, n.state.hand).is_empty(), "카드 3장(서로 다름)은 조화 아님")
	plan_of(n, [])
	check(BattleEngine.resonance_of(data, n.plan, n.state.hand).is_empty(), "빈 계획")


func e05_recipes() -> void:
	data.set_experiments({"recipe": "water_light"})
	eq(data.exp["recipe"], "water_light", "신규 융합 활성")
	eq(data.fusion_by_pair.size(), 7, "기존 6 + 신규 1")
	eq(data.fusions.size(), 6, "기본 목록은 그대로")
	check(not data.get_recipe("water", "light").is_empty(), "수+광 가능")
	check(data.get_recipe("light", "water").is_empty(), "순서가 다르면 불가")
	var r = battle("undead_knight", ["wave", "heal", "rock", "gust", "bolt", "wall"])
	r.state.player_hp = 70
	plan_of(r, [0, 1], [0])
	var res: Dictionary = r.preview()
	eq(pev(res, 1)["name"], "생명의 샘", "이름")
	eq(pev(res, 1)["heal"], 18, "즉시 회복 18")
	eq(pev(res, 1)["damage"], 0, "피해 없음")
	eq(res["summary"]["dealt"], 0, "턴 피해 0")
	eq(res["summary"]["player_hp_after"], 72, "70 +18 -12 -10 +6(턴 종료)")
	check(has_ev(res, "turn_heal"), "턴 종료 회복 이벤트")
	# 한 번에 1종만
	data.set_experiments({"recipe": "dark_water"})
	eq(data.fusion_by_pair.size(), 7, "교체해도 7종")
	check(data.get_recipe("water", "light").is_empty(), "이전 신규 융합은 꺼짐")
	var g = battle("lava_golem", ["bolt", "wave", "rock", "gust", "heal", "wall"], "boss")
	plan_of(g, [0, 1], [0])
	res = g.preview()
	eq(pev(res, 1)["expose_set"], 6, "노출 6 먼저")
	eq(pev(res, 1)["damage"], 22, "24 - (방어 8 - 노출 6)")
	eq(res["final"].curse, 1, "저주 1 (기존 암흑 규칙)")
	data.set_experiments({"recipe": "wind_dark"})
	var k = battle("undead_knight", ["gust", "bolt", "rock", "wave", "heal", "wall"])
	plan_of(k, [0, 1], [0])
	res = k.preview()
	eq(pev(res, 1)["damage"], 34, "그림자 질풍 34")
	eq(eev(res, 1)["attack_eff"], 8, "같은 칸의 적 공격 12 → 8")
	eq(eev(res, 3)["attack_eff"], 10, "그 다음 공격은 그대로")
	var kb = battle("undead_knight", ["gust", "bolt", "rock", "wave", "heal", "wall"], "boss")
	plan_of(kb, [0, 1], [0])
	eq(eev(kb.preview(), 1)["attack_eff"], 10, "보스는 -2")
	data.set_experiments({"recipe": "no_such"})
	eq(data.exp["recipe"], "", "없는 id 는 무시")
	eq(data.fusion_by_pair.size(), 6, "6종 그대로")
	data.set_experiments({})
	check(data.get_recipe("wind", "dark").is_empty(), "끄면 사라짐")


func e06_golem_break() -> void:
	data.set_experiments({"golem_break": true})
	var hand := ["flare", "fireball", "blade", "rock", "heal", "wall"]
	var r = battle("lava_golem", hand, "boss")
	r.state.enemy_hp = 160
	plan_of(r, [0, 1, 2, 3])
	var res: Dictionary = r.preview()
	eq(pev(res, 0)["damage"], 16, "균열 턴에는 방어 8 그대로 (24-8)")
	check(has_ev(res, "armor_break"), "절반 이하로 살아남으면 균열 이벤트")
	eq(res["final"].enemy_armor, 4, "다음 턴부터 방어 4")
	eq(int(res["final"].flags["break_turn"]), 1, "다음 턴 번호 기록")
	eq(r.enemy_row(), [0, 12, 0, 30], "이번 턴 공격표는 그대로")
	r.execute()
	eq(r.enemy_row(), [15, 0, 29, 0], "다음 턴 가장 큰 공격 +4")
	r.state.hand = hand.duplicate()
	plan_of(r, [0, 1, 2, 3])
	res = r.preview()
	eq(pev(res, 0)["damage"], 20, "방어 4 적용 (24-4)")
	check(not has_ev(res, "armor_break"), "한 번만 발동")
	eq(eev(res, 2)["attack"], 29, "판정도 같은 공격표")
	r.execute()
	if r.state.outcome == "ongoing":
		eq(r.enemy_row(), [0, 20, 0, 20], "그 다음 턴은 원래 공격표")
		eq(r.state.enemy_armor, 4, "방어 감소는 전투 끝까지")
	# 동률이면 앞 칸
	var t = battle("lava_golem", hand, "boss")
	t.state.turn = 2
	t.state.flags["break_turn"] = 2
	eq(t.enemy_row(), [0, 24, 0, 20], "동률은 앞 칸에 +4")
	# 같은 턴에 처치하면 발동 없음
	var k = battle("lava_golem", hand, "boss")
	k.state.enemy_hp = 30
	plan_of(k, [0, 1, 2, 3])
	res = k.preview()
	eq(res["summary"]["outcome"], "victory", "처치")
	check(not has_ev(res, "armor_break"), "처치 시 균열 없음")
	# 절반 초과면 없음 / 정확히 절반이면 발동
	var a = battle("lava_golem", hand, "boss")
	plan_of(a, [0])
	check(not has_ev(a.preview(), "armor_break"), "HP 절반 초과면 없음")
	a.state.enemy_hp = 166
	check(has_ev(a.preview(), "armor_break"), "정확히 절반(150)이면 발동")
	# 다른 적·꺼짐
	var o = battle("flame_beast", hand)
	o.state.enemy_hp = 50
	plan_of(o, [4])
	check(not has_ev(o.preview(), "armor_break"), "골렘이 아니면 없음")
	data.set_experiments({})
	var off = battle("lava_golem", hand, "boss")
	off.state.enemy_hp = 160
	plan_of(off, [0, 1, 2, 3])
	check(not has_ev(off.preview(), "armor_break"), "꺼져 있으면 없음")
	eq(off.preview()["final"].enemy_armor, 8, "방어 그대로")


func e07_preview_equals_actual() -> void:
	# 실험을 전부 켠 채 자동 플레이: 미리보기와 실제 결과가 항상 같고, 전투가 끝난다
	for rec in ["water_light", "dark_water", "wind_dark"]:
		data.set_experiments({"resonance": true, "recipe": rec, "golem_break": true})
		for sd in 12:
			var r = RunState.new(data, 500 + sd)
			var t := 0
			while r.run_outcome == "ongoing" and t < 200:
				t += 1
				if r.state.outcome == "victory":
					r.advance_battle()
					continue
				r.plan = AutoPlayer.best_plan(data, r.state)
				var pv: Dictionary = r.preview()
				var again: Dictionary = r.preview()
				eq(JSON.stringify(pv["events"]), JSON.stringify(again["events"]), "같은 입력 = 같은 결과")
				var hp0: int = r.state.player_hp
				var res: Dictionary = r.execute()
				eq(JSON.stringify(res["summary"]), JSON.stringify(pv["summary"]), "미리보기 = 실제")
				eq(res["summary"]["player_hp_before"], hp0, "시작 HP")
				check(res["final"].guard == 0, "턴 종료 시 방어 소멸")
				var n_res := 0
				for e in res["events"]:
					if e.has("resonance"):
						n_res += 1
				check(n_res <= 1, "공명은 턴당 최대 1회")
			check(r.run_outcome in ["victory", "defeat"], "전투가 끝남 (%s 시드 %d)" % [rec, sd])


func e08_off_equals_baseline() -> void:
	# 실험을 켰다가 끈 뒤의 결과가 처음부터 꺼져 있던 것과 같다 (잔여 상태 없음)
	var base: Array = []
	for pass_ in 2:
		if pass_ == 1:
			data.set_experiments({"resonance": true, "recipe": "wind_dark", "golem_break": true})
			data.set_experiments({})
		var out: Array = []
		for sd in 10:
			var r = RunState.new(data, 900 + sd)
			var t := 0
			while r.run_outcome == "ongoing" and t < 200:
				t += 1
				if r.state.outcome == "victory":
					r.advance_battle()
					continue
				r.plan = AutoPlayer.best_plan(data, r.state)
				out.append(JSON.stringify(r.execute()["summary"]))
		if pass_ == 0:
			base = out
		else:
			eq(out.size(), base.size(), "턴 수 동일")
			eq("|".join(out), "|".join(base), "끄면 기준과 완전히 같은 결과")


# ---------------------------------------------------------------- P0-03: 감사 후보 (전부 기본 꺼짐)

func fresh_data():
	var d = GameData.new()
	d.load_all("res://")
	return d


## 변경 대상 배열·인덱스를 문자열로 (실험을 끈 새 인스턴스와 비교용).
func snapshot(d) -> Dictionary:
	var pair_keys: Array = d.fusion_by_pair.keys()
	pair_keys.sort()
	var pairs: Array = []
	for k in pair_keys:
		pairs.append([k, d.fusion_by_pair[k]])
	var by_id: Array = []
	for c in d.cards:
		by_id.append(d.card_by_id.get(c["id"], {}))
	return {"cards": JSON.stringify(d.cards), "card_by_id": JSON.stringify(by_id), "card_index_size": d.card_by_id.size(),
		"deal_pool": JSON.stringify(d.deal_pool), "fusions": JSON.stringify(d.fusions), "fusion_by_pair": JSON.stringify(pairs),
		"relics": JSON.stringify(d.relics), "exp": JSON.stringify(d.exp)}


## 대표 전투 결과: 자동 플레이 요약 문자열 (같은 시드 = 같은 배분).
func battle_trace(d, seeds: Array) -> String:
	var out: Array = []
	for sd in seeds:
		var r = RunState.new(d, sd)
		var t := 0
		while r.run_outcome == "ongoing" and t < 200:
			t += 1
			if r.state.outcome == "victory":
				r.advance_battle()
				continue
			r.plan = AutoPlayer.best_plan(d, r.state)
			out.append(JSON.stringify(r.execute()["summary"]))
	return "|".join(out)


func e09_card_roles() -> void:
	# 기본 꺼짐: experiments.json default, GameData.exp (로드 전·후) 양쪽
	check(data.exp_def["default"].has("card_roles"), "experiments.json default 에 card_roles 등록")
	eq(data.exp_def["default"].get("card_roles", true), false, "experiments.json default.card_roles = false")
	eq(GameData.new().exp.get("card_roles", true), false, "GameData.exp.card_roles 초기값 false")
	var fresh = fresh_data()
	eq(fresh.exp.get("card_roles", true), false, "로드 직후 card_roles false")
	check(not data.exp_on("card_roles"), "기본 상태에서 card_roles 꺼짐")
	var base_snap := snapshot(fresh)
	var base_trace := battle_trace(fresh, [900, 901, 902, 903])
	eq(snapshot(data), base_snap, "꺼진 상태 = 새 인스턴스")
	eq(data.card_by_id["erosion"]["effect"], "expose", "기본 침식 = 노출")
	eq(data.card_by_id["erosion"]["value"], 6, "기본 침식 값 6")
	check(not data.card_by_id["erosion"].has("expose"), "기본 침식에는 expose 키 없음")
	var r0 = battle("flame_beast", ["erosion", "wave", "rock", "wall", "heal", "mark"])
	plan_of(r0, [0])
	var p0: Dictionary = r0.preview()
	eq(pev(p0, 0)["damage"], 0, "꺼짐: 침식 피해 0")
	eq(pev(p0, 0)["expose_set"], 6, "꺼짐: 침식 노출 6")

	# 켰을 때의 효과
	data.set_experiments({"card_roles": true})
	check(data.exp_on("card_roles"), "card_roles 켜짐")
	for k in ["resonance", "golem_break", "fusion_roles", "growth_relics", "growth_rewards"]:
		eq(data.exp[k], false, "다른 실험 %s 는 꺼진 채" % k)
	eq(data.exp["recipe"], "", "신규 융합 꺼진 채")
	var er: Dictionary = data.card_by_id["erosion"]
	eq(er["effect"], "expose_damage", "켜짐: 침식 = 노출 후 피해")
	eq(er["value"], 12, "켜짐: 침식 피해 12")
	eq(er["expose"], 6, "켜짐: 침식 노출 6")
	check(er["value"] is int and er["expose"] is int, "패치 수치는 정수")
	eq(data.cards.size(), 12, "카드 12종 유지")
	eq(data.card_by_id.size(), 12, "id 인덱스 12종")
	eq(JSON.stringify(data.deal_pool), base_snap["deal_pool"], "배분 풀(순서 포함) 그대로")
	for c in data.cards:
		check(is_same(data.card_by_id[c["id"]], c), "id 인덱스가 카드 배열의 같은 사전을 가리킨다 (%s)" % c["id"])
		if c["id"] != "erosion":
			eq(JSON.stringify(c), JSON.stringify(fresh.card_by_id[c["id"]]), "다른 카드는 그대로 (%s)" % c["id"])
	eq(JSON.stringify(data.fusions), base_snap["fusions"], "융합 6종 그대로")
	eq(JSON.stringify(data.relics), base_snap["relics"], "유물 그대로")
	eq(data.validate().size(), 0, "켠 상태의 데이터 검증 오류 없음: %s" % str(data.validate()))
	# 화 속성 적(수에 약함, 방어 0): floor(12 * 1.25) = 15
	var r1 = battle("flame_beast", ["erosion", "wave", "rock", "wall", "heal", "mark"])
	plan_of(r1, [0])
	var p1: Dictionary = r1.preview()
	eq(pev(p1, 0)["damage"], 15, "켜짐: 화염 포식자에 침식 피해 15 (약점)")
	eq(pev(p1, 0)["expose_set"], 6, "켜짐: 노출 6 유지")
	check(pev(p1, 0)["weak"], "약점 표시")
	eq(JSON.stringify(r1.execute()["summary"]), JSON.stringify(p1["summary"]), "미리보기 = 실제 (같은 resolve_turn 경로)")
	# 용암 골렘(방어 8): 노출 6 먼저 → 12 - (8 - 6) = 10
	var r2 = battle("lava_golem", ["erosion", "wave", "rock", "wall", "heal", "mark"])
	plan_of(r2, [0, 1])
	var p2: Dictionary = r2.preview()
	eq(pev(p2, 0)["damage"], 10, "켜짐: 골렘에 침식 피해 10 (노출 먼저)")
	eq(pev(p2, 1)["damage"], 16, "뒤따르는 물의 파동 18 - 2 = 16")
	# 암흑 표식 뒤에서는 더 큰 노출을 유지하고 저주를 소모한다
	var r3 = battle("lava_golem", ["mark", "erosion", "rock", "wall", "heal", "wave"])
	plan_of(r3, [0, 1])
	var p3: Dictionary = r3.preview()
	eq(pev(p3, 1)["expose_set"], 8, "노출은 최대값 유지 (표식 8)")
	eq(pev(p3, 1)["damage"], 16, "침식 12 + 저주 4 = 16 (방어 8 - 노출 8 = 0)")
	# 수+토 융합 재료로는 그대로 쓰인다
	var r4 = battle("lava_golem", ["erosion", "rock", "wave", "wall", "heal", "mark"])
	plan_of(r4, [0, 1], [0])
	eq(pev(r4.preview(), 1)["id"], "water_earth", "침식+바위 = 침식 붕괴 그대로")
	# 강화는 피해에 붙고 노출은 그대로
	var r5 = RunState.new(data, 7, {"encounters": [{"id": "undead_knight", "tier": "normal"}], "upgrades": {"erosion": 3}})
	r5.state.hand = ["erosion", "wave", "rock", "wall", "heal", "mark"]
	plan_of(r5, [0])
	eq(pev(r5.preview(), 0)["damage"], 15, "강화 +3 은 피해에 (12 + 3)")
	eq(pev(r5.preview(), 0)["expose_set"], 6, "강화해도 노출 6")

	# 반복 적용: 두 번 켜도 한 번 켠 것과 같다
	var on_snap := snapshot(data)
	var on_trace := battle_trace(data, [900, 901, 902, 903])
	data.set_experiments({"card_roles": true})
	data.set_experiments({"card_roles": true})
	eq(snapshot(data), on_snap, "반복 적용해도 같은 데이터")
	eq(battle_trace(data, [900, 901, 902, 903]), on_trace, "반복 적용해도 같은 전투 결과")
	check(on_trace != base_trace, "켠 상태의 대표 전투 결과는 기준과 다르다 (효과가 실제로 반영됨)")
	# 다른 실험으로 바꾸면 card_roles 는 꺼진다
	data.set_experiments({"fusion_roles": true})
	eq(data.card_by_id["erosion"]["effect"], "expose", "다른 실험만 켜면 침식은 기본")
	eq(JSON.stringify(data.cards), base_snap["cards"], "다른 실험만 켜면 카드 배열은 기본")

	# set_experiments({}) 후 복원: 실험을 끈 새 인스턴스와 배열·인덱스·대표 전투 결과 비교
	data.set_experiments({"card_roles": true})
	data.set_experiments({})
	check(not data.exp_on("card_roles"), "끄면 꺼짐")
	eq(snapshot(data), base_snap, "끄면 카드 배열·id 인덱스·배분 풀·융합·유물이 새 인스턴스와 같다")
	for c in data.cards:
		check(is_same(data.card_by_id[c["id"]], c), "복원 뒤에도 인덱스가 배열의 사전을 가리킨다 (%s)" % c["id"])
	eq(battle_trace(data, [900, 901, 902, 903]), base_trace, "끄면 대표 전투 결과가 새 인스턴스와 같다")
	eq(data.validate().size(), 0, "끈 상태의 데이터 검증 오류 없음")
	var r6 = battle("flame_beast", ["erosion", "wave", "rock", "wall", "heal", "mark"])
	plan_of(r6, [0])
	eq(JSON.stringify(r6.preview()["summary"]), JSON.stringify(p0["summary"]), "끈 뒤 침식 단독 턴 = 처음과 같다")


func e10_fusion_roles_restore() -> void:
	# 기존 실험 fusion_roles 를 P0-03 후보로 재사용: 기본 꺼짐·효과·반복 적용·복원
	eq(data.exp_def["default"].get("fusion_roles", true), false, "experiments.json default.fusion_roles = false")
	eq(GameData.new().exp.get("fusion_roles", true), false, "GameData.exp.fusion_roles 초기값 false")
	var fresh = fresh_data()
	var base_snap := snapshot(fresh)
	var base_trace := battle_trace(fresh, [910, 911, 912, 913])
	eq(int(data.get_recipe("fire", "wind")["value"]), 46, "기본 화염 폭풍 46")
	check(not data.get_recipe("fire", "wind").has("attack_reduce"), "기본 화염 폭풍에 방해 없음")
	data.set_experiments({"fusion_roles": true})
	eq(data.exp["card_roles"], false, "card_roles 는 꺼진 채")
	eq(int(data.get_recipe("fire", "wind")["value"]), 44, "켜짐: 화염 폭풍 44")
	eq(int(data.get_recipe("fire", "wind")["attack_reduce"]), 8, "켜짐: 방해 8")
	eq(int(data.get_recipe("fire", "wind")["attack_reduce_boss"]), 6, "켜짐: 보스 방해 6")
	eq(int(data.get_recipe("wind", "fire")["value"]), 50, "집중 화염은 그대로 50")
	eq(data.fusions.size(), 6, "융합 6종 유지")
	for f in data.fusions:
		check(is_same(data.fusion_by_pair[GameData.pair_key(f["a"], f["b"])], f), "순서쌍 인덱스가 융합 배열의 같은 사전을 가리킨다 (%s_%s)" % [f["a"], f["b"]])
	eq(JSON.stringify(data.cards), base_snap["cards"], "카드는 그대로")
	# 화염 포식자 1턴: 적 공격 [10, 0, 18, 0]. 슬롯 0·1 융합 → 다음 공격(슬롯 2의 18)이 8 줄어든다
	var r = battle("flame_beast", ["fireball", "gust", "wall", "heal", "erosion", "mark"])
	plan_of(r, [0, 1], [0])
	var p: Dictionary = r.preview()
	eq(pev(p, 1)["damage"], 44, "켜짐: 화염 폭풍 피해 44")
	eq(eev(p, 2)["disrupted"], 8, "켜짐: 다음 적 공격 -8")
	eq(JSON.stringify(r.execute()["summary"]), JSON.stringify(p["summary"]), "미리보기 = 실제")
	var on_snap := snapshot(data)
	var on_trace := battle_trace(data, [910, 911, 912, 913])
	data.set_experiments({"fusion_roles": true})
	data.set_experiments({"fusion_roles": true})
	eq(snapshot(data), on_snap, "반복 적용해도 같은 데이터")
	eq(battle_trace(data, [910, 911, 912, 913]), on_trace, "반복 적용해도 같은 전투 결과")
	data.set_experiments({})
	eq(snapshot(data), base_snap, "끄면 융합 배열·순서쌍 인덱스가 새 인스턴스와 같다")
	for f in data.fusions:
		check(is_same(data.fusion_by_pair[GameData.pair_key(f["a"], f["b"])], f), "복원 뒤에도 인덱스가 배열의 사전을 가리킨다 (%s_%s)" % [f["a"], f["b"]])
	eq(battle_trace(data, [910, 911, 912, 913]), base_trace, "끄면 대표 전투 결과가 새 인스턴스와 같다")
	var r2 = battle("flame_beast", ["fireball", "gust", "wall", "heal", "erosion", "mark"])
	plan_of(r2, [0, 1], [0])
	eq(pev(r2.preview(), 1)["damage"], 46, "끈 뒤 화염 폭풍 46")
	eq(eev(r2.preview(), 2)["disrupted"], 0, "끈 뒤 방해 없음")


# ---------------------------------------------------------------- P0-04: 추가형 growth_relics_add (기본 꺼짐)

func e11_growth_relics_add() -> void:
	var A := {}
	var REPLACE := {"growth_relics": true}
	var ADD := {"growth_relics_add": true}
	var BOTH := {"growth_relics": true, "growth_relics_add": true}
	var six := ["phoenix_heart", "ember_shard", "frozen_heart", "jade_whistle", "sun_medallion", "moon_pendant"]
	# 1) 기본 꺼짐: experiments.json default, 코드 기본값(로드 전·후)
	check(data.exp_def["default"].has("growth_relics_add"), "experiments.json default 에 growth_relics_add 등록")
	eq(data.exp_def["default"].get("growth_relics_add", true), false, "experiments.json default.growth_relics_add = false")
	eq(data.exp_def["default"].get("growth_relics", true), false, "experiments.json default.growth_relics = false (교체형도 꺼짐 유지)")
	eq(GameData.new().exp.get("growth_relics_add", true), false, "GameData.exp.growth_relics_add 초기값 false")
	var fresh = fresh_data()
	eq(fresh.exp.get("growth_relics_add", true), false, "로드 직후 growth_relics_add false")
	check(not fresh.exp_on("growth_relics_add"), "로드 직후 exp_on(growth_relics_add) 꺼짐")
	check(not data.exp_on("growth_relics_add"), "기본 상태에서 growth_relics_add 꺼짐")
	eq(fresh.validate_relics(), [], "기본 상태 validate_relics 오류 없음")
	var def_snap := JSON.stringify(data.exp_def)
	var base_snap := snapshot(fresh)
	var base_trace := battle_trace(fresh, [920, 921, 922, 923])
	var base_six := six_turn(fresh, six)
	eq(snapshot(data), base_snap, "시작 상태 = 새 인스턴스")
	# 2) 동시 활성 거부: 반환 false + 사유, 이전 설정·데이터 그대로 (A / 교체형 / 추가형 어느 상태에서 넣어도)
	for prev in [A, REPLACE, ADD]:
		check(data.set_experiments(prev), "set_experiments(%s) 적용" % str(prev))
		eq(data.exp_error, "", "적용된 설정에는 거부 사유 없음")
		var before := snapshot(data)
		var before_six := six_turn(data, six)
		eq(data.set_experiments(BOTH), false, "두 플래그 동시 입력 거부 (이전 %s)" % str(prev))
		check(data.exp_error.find("growth_relics") >= 0 and data.exp_error.find("growth_relics_add") >= 0, "거부 사유에 두 실험 이름 (%s)" % data.exp_error)
		eq(snapshot(data), before, "거부 뒤 설정·데이터 그대로 (이전 %s)" % str(prev))
		eq(six_turn(data, six), before_six, "거부 뒤 전투 결과 그대로 (이전 %s)" % str(prev))
		check(not (data.exp["growth_relics"] and data.exp["growth_relics_add"]), "두 플래그가 함께 켜진 상태는 없다")
		eq(data.validate_relics(), [], "거부 뒤 validate_relics 오류 없음")
	# 다른 실험과 함께 넣어도 거부
	check(data.set_experiments(A), "A 로 복귀")
	eq(data.set_experiments({"growth_relics": true, "growth_relics_add": true, "fusion_roles": true, "resonance": true}), false, "다른 실험이 섞여도 거부")
	eq(snapshot(data), base_snap, "섞인 입력 거부 뒤에도 A 그대로")
	# validate_relics 가 잘못된 설정을 보고하는지 (exp 를 직접 깨뜨린 사본에서)
	var broken = fresh_data()
	broken.exp["growth_relics"] = true
	broken.exp["growth_relics_add"] = true
	check(not broken.validate_relics().is_empty(), "validate_relics: 두 플래그가 함께 켜진 설정을 오류로 보고")
	var broken2 = fresh_data()
	broken2.exp_def["default"]["growth_relics"] = true
	broken2.exp_def["default"]["growth_relics_add"] = true
	check(not broken2.validate_relics().is_empty(), "validate_relics: default 에 두 플래그가 함께 켜지면 오류로 보고")
	var broken3 = fresh_data()
	check(broken3.set_experiments(ADD), "사본 추가형")
	broken3.relic_by_id["ember_shard"]["hook"] = "burn_bonus"
	check(not broken3.validate_relics().is_empty(), "validate_relics: 추가형에서 원래 훅이 바뀌면 오류로 보고")
	# 3) 변형별 데이터: 교체형은 hook 교체·aux 없음, 추가형은 원래 정의 + aux(같은 정의 사전)
	check(data.set_experiments(REPLACE), "교체형")
	var rep_snap := snapshot(data)
	var rep_six := six_turn(data, six)
	for id in six:
		check(not data.relic_by_id[id].has("aux"), "교체형: %s 에 aux 없음" % id)
		eq(data.relic_by_id[id]["hook"], data.exp_def["growth_relics"][id]["hook"], "교체형: %s 훅 교체" % id)
	check(data.set_experiments(ADD), "추가형")
	check(data.exp_on("growth_relics_add") and not data.exp_on("growth_relics"), "추가형만 켜짐")
	var add_snap := snapshot(data)
	var add_six := six_turn(data, six)
	eq(data.validate_relics(), [], "추가형 validate_relics 오류 없음")
	for r in data.relics:
		var b: Dictionary = fresh.relic_by_id[r["id"]]
		check(is_same(data.relic_by_id[r["id"]], r), "추가형: 인덱스가 배열의 사전을 가리킨다 (%s)" % r["id"])
		for k in ["hook", "amount", "limit", "when", "rarity", "price", "icon", "ko"]:
			eq(JSON.stringify(r.get(k)), JSON.stringify(b.get(k)), "추가형: %s 의 %s 원본 그대로" % [r["id"], k])
		if r["id"] in six:
			check(is_same(r.get("aux"), data.exp_def["growth_relics"][r["id"]]), "추가형: %s aux = growth_relics 의 같은 정의 사전" % r["id"])
		else:
			check(not r.has("aux"), "추가형: 대상이 아닌 %s 에 aux 없음" % r["id"])
			eq(JSON.stringify(r), JSON.stringify(b), "추가형: 대상이 아닌 %s 전체 그대로" % r["id"])
	check(add_six != base_six and add_six != rep_six and rep_six != base_six, "세 변형의 6종 대표 턴 결과가 서로 다르다")
	eq(JSON.stringify(data.cards), base_snap["cards"], "추가형: 카드 그대로")
	eq(JSON.stringify(data.fusions), base_snap["fusions"], "추가형: 융합 그대로")
	# 4) 반복 전환 A → 교체형 → 추가형 → A: 누적·원본 변형 없음
	for round_ in 3:
		check(data.set_experiments(A), "A (%d회차)" % round_)
		eq(snapshot(data), base_snap, "A 데이터 = 새 인스턴스 (%d회차)" % round_)
		eq(six_turn(data, six), base_six, "A 6종 대표 턴 = 새 인스턴스 (%d회차)" % round_)
		check(data.set_experiments(REPLACE), "교체형 (%d회차)" % round_)
		eq(snapshot(data), rep_snap, "교체형 데이터 동일 (%d회차)" % round_)
		eq(six_turn(data, six), rep_six, "교체형 6종 대표 턴 동일 (%d회차)" % round_)
		check(data.set_experiments(ADD), "추가형 (%d회차)" % round_)
		check(data.set_experiments(ADD), "추가형 반복 적용 (%d회차)" % round_)
		eq(snapshot(data), add_snap, "추가형 데이터 동일 — 설명·효과 누적 없음 (%d회차)" % round_)
		eq(six_turn(data, six), add_six, "추가형 6종 대표 턴 동일 (%d회차)" % round_)
		eq(JSON.stringify(data.exp_def), def_snap, "실험 정의(exp_def) 변형 없음 (%d회차)" % round_)
	check(data.set_experiments(A), "마지막 A 복원")
	eq(snapshot(data), base_snap, "반복 전환 뒤 A 데이터 = 새 인스턴스")
	eq(battle_trace(data, [920, 921, 922, 923]), base_trace, "반복 전환 뒤 A 대표 전투 = 새 인스턴스")
	eq(six_turn(data, six), base_six, "반복 전환 뒤 A 6종 대표 턴 = 새 인스턴스")
	eq(JSON.stringify(data.exp_def), def_snap, "반복 전환 뒤 실험 정의 변형 없음")
	for id in six:
		check(not data.relic_by_id[id].has("aux"), "A 복원 뒤 %s 에 aux 없음" % id)
	eq(data.validate_relics(), [], "A 복원 뒤 validate_relics 오류 없음")


## 유물 6종을 모두 든 고정 손패 2턴의 이벤트 문자열 (변형 간 비교·복원 확인용).
func six_turn(d, relics: Array) -> String:
	var out: Array = []
	var r = RunState.new(d, 7, {"encounters": [{"id": "undead_knight", "tier": "normal"}], "relics": relics})
	r.state.player_hp = 100
	r.state.curse = 1
	for hand in [["fireball", "erosion", "gust", "heal", "bolt", "wave"], ["flare", "fireball", "heal", "bolt", "gust", "erosion"]]:
		if r.state.outcome != "ongoing":
			break
		r.state.hand = hand.duplicate()
		r.plan.clear()
		for i in 4:
			r.plan.add_card(i)
		out.append(JSON.stringify(r.execute()["events"]))
	return "|".join(out)
