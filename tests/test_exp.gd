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
			"e05_recipes", "e06_golem_break", "e07_preview_equals_actual", "e08_off_equals_baseline"]:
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
