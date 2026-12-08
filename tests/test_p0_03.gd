extends SceneTree
## P0-03: 감사 계측·고정 상태 비교 도구(tests/sim_audit_p0_03.gd)의 소형 입력 검사.
## 실행: godot --headless --path . --script res://tests/test_p0_03.gd
const GameData = preload("res://scripts/core/game_data.gd")
const RunState = preload("res://scripts/core/run_state.gd")
const TurnPlan = preload("res://scripts/core/turn_plan.gd")
const BattleEngine = preload("res://scripts/core/battle_engine.gd")
const Metrics = preload("res://tests/sim_metrics_p0_02.gd")
const Audit = preload("res://tests/sim_audit_p0_03.gd")

var passed := 0
var failed := 0


func check(ok: bool, msg: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", msg)


func vec(ongoing: int, victory: int, loss: int, hp: int, ex := 0, burn := 0, curse := 0) -> Dictionary:
	return {"ongoing": ongoing, "victory": victory, "not_defeat": 1, "enemy_hp_loss": loss, "player_hp": hp, "expose_eff": ex, "burn": burn, "curse": curse}


func _init() -> void:
	var data = GameData.new()
	check(data.load_all("res://"), "데이터 로드")

	# --- A. 합법 융합 기회 = TurnPlan.can_fuse 기준, 순서쌍 구분, 같은 원소 두 장 필요
	check(Audit.fuse_opportunities(data, ["fireball", "gust", "wall", "heal", "erosion", "mark"]) == ["dark_fire", "earth_light", "fire_wind", "water_earth", "wind_fire"],
		"화·풍·토·빛·수·암 한 장씩: fire_fire 만 불가 (%s)" % str(Audit.fuse_opportunities(data, ["fireball", "gust", "wall", "heal", "erosion", "mark"])))
	check(Audit.fuse_opportunities(data, ["fireball", "flare", "wave", "wave", "heal", "heal"]) == ["fire_fire"], "화 두 장이면 fire_fire, 수+빛은 기본 규칙에 없다")
	check(Audit.fuse_opportunities(data, ["heal", "wall", "purify", "heal", "heal", "heal"]) == ["earth_light"], "토 → 빛 순서만 (빛 → 토 는 없다)")
	check(Audit.fuse_opportunities(data, ["wave", "wave", "heal", "heal", "bolt", "bolt"]).is_empty(), "기회 없음")
	data.set_experiments({"recipe": "water_light"})
	check(Audit.fuse_opportunities(data, ["wave", "wave", "heal", "heal", "bolt", "bolt"]) == ["water_light"], "실험 레시피가 켜지면 기회에 잡힌다")
	data.set_experiments({})

	# --- B. 실제 발동 기록: 융합은 두 번째 슬롯에서 1회, 처치 뒤 슬롯은 없음
	var r = RunState.new(data, 7, {"encounters": [{"id": "flame_beast", "tier": "normal"}]})
	r.state.hand = ["flare", "flare", "gust", "wall", "heal", "erosion"]
	r.plan.add_card(0)
	r.plan.add_card(1)
	r.plan.fuse(0, data, r.state.hand)
	r.plan.add_card(2)
	r.plan.add_guard()
	var res: Dictionary = BattleEngine.resolve_turn(data, r.state, r.plan)
	check(Audit.executed_actions(res) == [[1, "fusion", "fire_fire", 54], [2, "card", "gust", 16], [3, "guard", "", 0]], "발동 기록: %s" % str(Audit.executed_actions(res)))
	r.state.enemy_hp = 30
	var res2: Dictionary = BattleEngine.resolve_turn(data, r.state, r.plan)
	check(Audit.executed_actions(res2) == [[1, "fusion", "fire_fire", 54]] and res2["summary"]["outcome"] == "victory", "처치 뒤 슬롯은 발동 기록에 없다")

	# --- C. 상태·계획 복원 (JSON 왕복: 숫자가 float 로 바뀌어도 같은 상태)
	r.state.enemy_hp = 120
	r.state.upgrades = {"flare": 2}
	r.state.relics = ["stone_seal"]
	r.state.relic_used = {"stone_seal": true}
	r.state.flags = {"break_turn": 3}
	var d: Dictionary = JSON.parse_string(JSON.stringify(r.state.to_dict()))
	var back = Audit.state_from_dict(d)
	check(JSON.stringify(back.to_dict()) == JSON.stringify(r.state.to_dict()), "state_from_dict 왕복")
	check(back.enemy_hp is int and back.upgrades["flare"] is int and back.flags["break_turn"] is int, "복원한 수치는 정수")
	var rec: Dictionary = JSON.parse_string(JSON.stringify(Metrics.plan_record(data, r.plan, r.state.hand)))
	var p2 = Audit.plan_from_record(data, rec, back.hand)
	check(p2 != null and Metrics.signature(Metrics.plan_record(data, p2, back.hand)) == Metrics.signature(Metrics.plan_record(data, r.plan, r.state.hand)), "plan_from_record 왕복")
	check(JSON.stringify(BattleEngine.resolve_turn(data, back, p2)["summary"]) == JSON.stringify(BattleEngine.resolve_turn(data, r.state, r.plan)["summary"]), "복원한 상태·계획의 결과 = 원본")
	check(Audit.plan_from_record(data, {"s": [["c", 2, "gust"], ["c", 3, "wall"], ["e"], ["e"]], "f": [[0, "x"]]}, back.hand) == null, "불법 융합 기록은 null")

	# --- D. 합법성
	check(Audit.plan_legal(data, r.plan, r.state.hand), "실제 계획은 합법")
	var dup = TurnPlan.new(4)
	dup.slots[0] = {"kind": TurnPlan.CARD, "hand": 0}
	dup.slots[1] = {"kind": TurnPlan.CARD, "hand": 0}
	check(not Audit.plan_legal(data, dup, r.state.hand), "같은 손패 카드를 두 슬롯에 넣으면 불법")
	var badf = TurnPlan.new(4)
	badf.add_card(2)
	badf.add_card(3)
	badf.fusions = [0]
	check(not Audit.plan_legal(data, badf, r.state.hand), "레시피 없는 융합은 불법")
	check(not Audit.plan_legal(data, TurnPlan.new(5), r.state.hand), "슬롯 예산(4)과 다른 계획은 불법")
	var oob = TurnPlan.new(4)
	oob.slots[0] = {"kind": TurnPlan.CARD, "hand": 9}
	check(not Audit.plan_legal(data, oob, r.state.hand), "손패 범위를 벗어난 인덱스는 불법")

	# --- E. 우열 판정
	check(Audit.classify(vec(1, 0, 20, 50), vec(1, 0, 20, 50)) == "equal", "전부 같으면 equal")
	check(Audit.classify(vec(1, 0, 10, 50), vec(1, 0, 20, 50)) == "dominated", "한 축만 나쁘면 dominated")
	check(Audit.classify(vec(1, 0, 30, 50), vec(1, 0, 20, 50)) == "dominates", "한 축만 좋으면 dominates")
	check(Audit.classify(vec(1, 0, 10, 60), vec(1, 0, 20, 50)) == "tradeoff", "좋은 축과 나쁜 축이 함께면 tradeoff")
	check(Audit.classify(vec(1, 0, 10, 50, 6), vec(1, 0, 20, 50, 0)) == "tradeoff", "둘 다 진행 중이면 유효 노출도 축")
	check(Audit.classify(vec(1, 0, 10, 50, 0, 1), vec(0, 1, 20, 50)) == "dominated", "한쪽이 전투를 끝냈으면 상태 효과 축은 비교하지 않는다")
	check(Audit.classify(vec(0, 1, 20, 50), vec(1, 0, 10, 50, 0, 1)) == "dominates", "이긴 계획은 남은 화상이 없다고 상충이 되지 않는다")

	# --- F. 유효 노출: 방어 없는 적에서는 0, 방어 있는 적에서는 min(노출, 방어). 원본 상태 불변, 독립 평가
	var e1 = RunState.new(data, 7, {"encounters": [{"id": "flame_beast", "tier": "normal"}]})
	e1.state.hand = ["erosion", "wave", "rock", "wall", "heal", "mark"]
	var pa = TurnPlan.new(4)
	pa.add_guard()
	var pb = TurnPlan.new(4)
	pb.add_card(0)
	var before := JSON.stringify(e1.state.to_dict())
	var ev: Dictionary = Audit.evaluate_pair(data, e1.state, pa, pb)
	check(ev["state_unchanged"] and JSON.stringify(e1.state.to_dict()) == before, "평가가 원본 상태를 바꾸지 않는다")
	check(ev["b"]["expose_raw"] == 6 and ev["b"]["expose_eff"] == 0, "방어 0 인 적: 노출 6 이어도 유효 노출 0")
	check(ev["class_b_vs_a"] == "dominated", "방어 0 인 적 첫 턴: 침식 단독은 기본 방어 단독보다 열등 (%s)" % ev["class_b_vs_a"])
	var e2 = RunState.new(data, 7, {"encounters": [{"id": "lava_golem", "tier": "normal"}]})
	e2.state.hand = ["erosion", "mark", "rock", "wall", "heal", "wave"]
	var ev2: Dictionary = Audit.evaluate_pair(data, e2.state, pa, pb)
	check(ev2["b"]["expose_eff"] == 6 and ev2["class_b_vs_a"] == "tradeoff", "방어 8 인 골렘: 유효 노출 6, 기본 방어와 상충 (%s)" % ev2["class_b_vs_a"])
	var pm = TurnPlan.new(4)
	pm.add_card(1)
	var ev3: Dictionary = Audit.evaluate_pair(data, e2.state, pm, pb)
	check(ev3["a"]["expose_eff"] == 8 and ev3["class_b_vs_a"] == "dominated", "골렘: 침식 단독은 표식 단독(유효 노출 8 + 저주)보다 열등 (%s)" % ev3["class_b_vs_a"])
	data.set_experiments({"card_roles": true})
	var ev4: Dictionary = Audit.evaluate_pair(data, e1.state, pa, pb)
	check(ev4["b"]["enemy_hp_loss"] == 15 and ev4["class_b_vs_a"] == "tradeoff", "card_roles 켜면 같은 상태에서 상충으로 바뀐다 (%s)" % ev4["class_b_vs_a"])
	data.set_experiments({})
	check(Audit.evaluate_pair(data, e1.state, pa, pb)["class_b_vs_a"] == "dominated", "끄면 다시 열등")

	print("RESULT: ", passed, " passed, ", failed, " failed")
	quit(0 if failed == 0 else 1)
