extends SceneTree
## P0-05: 시뮬 변형 F_roles_6_4 (화염 폭풍 피해 44, 공격 감소 6/4) 의 설정·격리·실효 수치 검사와
## 동시 기회 분류(tests/sim_opp_p0_05.gd)의 소형 입력 검사.
## 실행: godot --headless --path . --script res://tests/test_p0_05.gd
const GameData = preload("res://scripts/core/game_data.gd")
const RunState = preload("res://scripts/core/run_state.gd")
const BattleEngine = preload("res://scripts/core/battle_engine.gd")
const Sim = preload("res://tests/sim_exp.gd")
const Opp = preload("res://tests/sim_opp_p0_05.gd")

var passed := 0
var failed := 0


func check(ok: bool, msg: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", msg)


## 화염 폭풍 1회를 고정 상태에서 실행한 플레이어 융합 이벤트. tier: normal / elite / boss
func storm_event(data, tier: String) -> Dictionary:
	var r = RunState.new(data, 7, {"encounters": [{"id": "undead_knight", "tier": tier}]})
	r.state.hand = ["fireball", "gust", "wall", "heal", "wave", "rock"]
	r.plan.add_card(0)
	r.plan.add_card(1)
	r.plan.fuse(0, data, r.state.hand)
	r.plan.add_guard()
	r.plan.add_guard()
	var res: Dictionary = BattleEngine.resolve_turn(data, r.state, r.plan)
	for e in res["events"]:
		if e["type"] == "player" and e["kind"] == "fusion":
			return e
	return {}


func _init() -> void:
	var file_before := FileAccess.get_file_as_string("res://data/experiments.json")

	# --- A. 변형 정의: 신규 변형은 fusion_roles 만 켠다. 기존 정의는 그대로
	check(Sim.VARIANTS.has("F_roles_6_4") and Sim.VARIANTS["F_roles_6_4"] == {"fusion_roles": true}, "F_roles_6_4 = fusion_roles 만 켬")
	check(Sim.VARIANTS["A"] == {} and Sim.VARIANTS["F_roles"] == {"fusion_roles": true}, "A·F_roles 변형 정의 불변")
	check(Sim.DEF_OVERRIDES.keys() == ["F_roles_6_4"], "덮어쓰기는 F_roles_6_4 하나뿐")
	check(Sim.DEF_OVERRIDES["F_roles_6_4"] == {"fusion_roles": {"fire_wind": {"attack_reduce": 6, "attack_reduce_boss": 4}}},
		"덮어쓰는 필드는 attack_reduce·attack_reduce_boss 둘뿐")

	# --- B. 실효 레시피: 피해는 두 실험 모두 44, 감소만 8/6 과 6/4. A 는 46·감소 없음
	var d64 = Sim.make_data("F_roles_6_4")
	check(d64 != null and Sim.make_error == "", "F_roles_6_4 생성 (%s)" % Sim.make_error)
	var d86 = Sim.make_data("F_roles")
	var da = Sim.make_data("A")
	check(d86 != null and da != null, "F_roles·A 생성")
	var e64: Dictionary = Sim.effective_fusions(d64)
	var e86: Dictionary = Sim.effective_fusions(d86)
	var ea: Dictionary = Sim.effective_fusions(da)
	check(e64["fire_wind"]["value"] == 44 and e64["fire_wind"]["attack_reduce"] == 6 and e64["fire_wind"]["attack_reduce_boss"] == 4, "6/4: 피해 44, 감소 6/4 (%s)" % str(e64["fire_wind"]))
	check(e86["fire_wind"]["value"] == 44 and e86["fire_wind"]["attack_reduce"] == 8 and e86["fire_wind"]["attack_reduce_boss"] == 6, "8/6: 피해 44, 감소 8/6 (%s)" % str(e86["fire_wind"]))
	check(ea["fire_wind"]["value"] == 46 and ea["fire_wind"]["attack_reduce"] == null and ea["fire_wind"]["attack_reduce_boss"] == null, "A: 피해 46, 감소 없음 (%s)" % str(ea["fire_wind"]))
	check(ea["fire_wind"]["ko"] == "화염 폭풍" and ea["wind_fire"]["ko"] == "집중 화염", "로드된 레시피 이름으로 id 확인: fire_wind = 화염 폭풍, wind_fire = 집중 화염")
	# 두 실험의 차이는 fire_wind 의 감소 두 필드뿐
	var diff: Array = []
	for i in d64.fusions.size():
		var f6: Dictionary = d64.fusions[i]
		var f8: Dictionary = d86.fusions[i]
		for k in f6.keys() + f8.keys():
			if f6.get(k) != f8.get(k) and not ("%s.%s" % [Sim.Metrics.recipe_id(f6), k] in diff):
				diff.append("%s.%s" % [Sim.Metrics.recipe_id(f6), k])
	diff.sort()
	check(diff == ["fire_wind.attack_reduce", "fire_wind.attack_reduce_boss"], "8/6 과 6/4 의 레시피 차이는 감소 두 필드뿐 (%s)" % str(diff))
	for id in ea.keys():
		if id != "fire_wind":
			check(e64[id] == ea[id] and e86[id] == ea[id], "다른 융합 %s 은 세 변형에서 같다" % id)
	check(JSON.stringify(d64.cards) == JSON.stringify(da.cards) and JSON.stringify(d64.relics) == JSON.stringify(da.relics)
		and JSON.stringify(d64.enemies) == JSON.stringify(da.enemies) and JSON.stringify(d64.rules) == JSON.stringify(da.rules),
		"6/4 변형의 카드·유물·적·규칙은 A 와 같다")
	check(d64.exp == d86.exp and d64.exp["fusion_roles"] == true and da.exp["fusion_roles"] == false, "실험 플래그: 6/4 = 8/6 (fusion_roles 만 켬), A 는 꺼짐")

	# --- C. 격리: 6/4 인스턴스에 덮어쓴 값이 다른 인스턴스·JSON 파일에 남지 않는다
	check(int(d64.exp_def["fusion_roles"]["fire_wind"]["attack_reduce"]) == 6, "6/4 인스턴스의 exp_def 만 6")
	check(int(d86.exp_def["fusion_roles"]["fire_wind"]["attack_reduce"]) == 8 and int(d86.exp_def["fusion_roles"]["fire_wind"]["attack_reduce_boss"]) == 6, "먼저 6/4 를 만든 뒤의 F_roles 인스턴스 exp_def 는 8/6")
	check(int(da.exp_def["fusion_roles"]["fire_wind"]["attack_reduce"]) == 8, "A 인스턴스 exp_def 도 JSON 값 8")
	var fresh = GameData.new()
	fresh.load_all("res://")
	check(JSON.stringify(fresh.exp_def) == JSON.stringify(da.exp_def) and JSON.stringify(fresh.exp_def) == JSON.stringify(d86.exp_def), "A·F_roles 의 exp_def = 새로 로드한 exp_def")
	check(JSON.stringify(fresh.fusions) == JSON.stringify(da.fusions), "A 의 실효 레시피 = 기본 로드")
	fresh.set_experiments({"fusion_roles": true})
	check(JSON.stringify(fresh.fusions) == JSON.stringify(d86.fusions), "F_roles 의 실효 레시피 = 기본 로드 + fusion_roles")
	check(fresh.exp_def["default"]["fusion_roles"] == false, "experiments.json default.fusion_roles = false")
	check(int(fresh.exp_def["fusion_roles"]["fire_wind"]["value"]) == 44 and int(fresh.exp_def["fusion_roles"]["fire_wind"]["attack_reduce"]) == 8
		and int(fresh.exp_def["fusion_roles"]["fire_wind"]["attack_reduce_boss"]) == 6, "JSON 의 기존 8/6 정의 불변")
	# 같은 인스턴스에서 실험을 껐다 켜도 6/4 가 유지되고, 끄면 A 와 같다
	d64.set_experiments({})
	check(JSON.stringify(d64.fusions) == JSON.stringify(da.fusions), "6/4 인스턴스도 실험을 끄면 A 레시피")
	d64.set_experiments({"fusion_roles": true})
	check(Sim.effective_fusions(d64) == e64, "다시 켜면 6/4")

	# --- D. 실패 시 실행 중단용 null
	check(Sim.make_data("NOPE") == null and Sim.make_error.begins_with("unknown variant"), "알 수 없는 변형은 null + 사유")
	check(Sim.make_data("A") != null and Sim.make_error == "", "성공하면 사유가 비워진다")

	# --- E. 전투 엔진에서의 실제 감소량 (일반·정예 = attack_reduce, 보스 = attack_reduce_boss)
	for tier in ["normal", "elite", "boss"]:
		var ev6: Dictionary = storm_event(d64, tier)
		var ev8: Dictionary = storm_event(d86, tier)
		var eva: Dictionary = storm_event(da, tier)
		var want6 := 4 if tier == "boss" else 6
		var want8 := 6 if tier == "boss" else 8
		check(ev6.get("id", "") == "fire_wind" and int(ev6.get("attack_reduce", 0)) == want6, "%s: 6/4 의 감소 %d (%s)" % [tier, want6, str(ev6.get("attack_reduce"))])
		check(int(ev8.get("attack_reduce", 0)) == want8, "%s: 8/6 의 감소 %d" % [tier, want8])
		check(not eva.has("attack_reduce"), "%s: A 는 감소 없음" % tier)
		check(int(ev6["damage"]) == int(ev8["damage"]), "%s: 두 실험의 화염 폭풍 피해는 같다 (%d / %d)" % [tier, int(ev6["damage"]), int(ev8["damage"])])

	# --- F. 동시 기회 분류 (Audit.fuse_opportunities + 제출 계획 기록)
	var hand_fw := ["fireball", "gust", "wall", "heal", "wave", "rock"]
	check(Opp.classify(da, hand_fw, {"s": [], "f": [[0, "fire_wind"]]}) == "storm_only", "화염 폭풍만 선택")
	check(Opp.classify(da, hand_fw, {"s": [], "f": [[0, "wind_fire"]]}) == "focus_only", "집중 화염만 선택")
	check(Opp.classify(da, hand_fw, {"s": [], "f": [[0, "fire_wind"], [2, "wind_fire"]]}) == "both", "둘 다 선택")
	check(Opp.classify(da, hand_fw, {"s": [], "f": [[0, "earth_light"]]}) == "neither", "둘 다 가능하지만 다른 융합만 선택 = 미선택")
	check(Opp.classify(da, hand_fw, {"s": [], "f": []}) == "neither", "융합 없음 = 미선택")
	check(Opp.classify(da, ["fireball", "flare", "wall", "heal", "wave", "rock"], {"s": [], "f": [[0, "fire_fire"]]}) == "", "풍 카드가 없으면 동시 기회가 아니다")
	check(Opp.classify(da, ["gust", "blade", "wall", "heal", "wave", "rock"], {"s": [], "f": []}) == "", "화 카드가 없으면 동시 기회가 아니다")
	check(Opp.both_in_one_plan(da, ["fireball", "flare", "gust", "blade", "wave", "rock"]), "화 2장 + 풍 2장: 한 계획에 둘 다 넣을 수 있다")
	check(not Opp.both_in_one_plan(da, hand_fw), "화 1장 + 풍 1장: 한 계획에는 하나만")
	var acc := Opp.new_bucket()
	Opp.add(acc, da, hand_fw, {"s": [], "f": [[0, "fire_wind"]]})
	Opp.add(acc, da, hand_fw, {"s": [], "f": [[0, "wind_fire"]]})
	Opp.add(acc, da, hand_fw, {"s": [], "f": []})
	Opp.add(acc, da, ["fireball", "flare", "gust", "blade", "wave", "rock"], {"s": [], "f": [[0, "fire_wind"], [2, "wind_fire"]]})
	Opp.add(acc, da, ["wave", "wave", "heal", "heal", "bolt", "bolt"], {"s": [], "f": []})
	check(acc["turns"] == 5 and acc["opp"] == 4 and acc["both"] == 1 and acc["storm_only"] == 1 and acc["focus_only"] == 1 and acc["neither"] == 1,
		"누적: 턴 5, 동시 기회 4 = 1 + 1 + 1 + 1 (%s)" % str(acc))
	check(acc["opp"] == acc["both"] + acc["storm_only"] + acc["focus_only"] + acc["neither"], "분모 = 네 칸의 합")
	check(acc["storm_planned"] == 2 and acc["focus_planned"] == 2 and acc["opp_two_pairs"] == 1 and acc["one_sided"] == 0, "계획에 넣은 턴 수·두 쌍 가능 턴 수")

	check(FileAccess.get_file_as_string("res://data/experiments.json") == file_before, "data/experiments.json 파일 불변")
	print("RESULT: ", passed, " passed, ", failed, " failed")
	quit(0 if failed == 0 else 1)
