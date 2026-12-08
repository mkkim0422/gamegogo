extends SceneTree
## 헤드리스 자동 테스트.
## 실행: Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/test_runner.gd
## 종료 코드 0 = 전체 통과, 1 = 실패 있음.  인자 --sim=N 이면 자동 플레이 N회 밸런스 시뮬레이션 추가.

const GameData = preload("res://scripts/core/game_data.gd")
const BattleState = preload("res://scripts/core/battle_state.gd")
const TurnPlan = preload("res://scripts/core/turn_plan.gd")
const BattleEngine = preload("res://scripts/core/battle_engine.gd")
const RunState = preload("res://scripts/core/run_state.gd")
const AutoPlayer = preload("res://scripts/core/auto_player.gd")

var data
var passed := 0
var failed := 0
var failures: Array = []
var _cur := ""


func _init() -> void:
	data = GameData.new()
	data.load_all("res://", "tests/data_v02/data/")  # v0.2 고정 데이터로 회귀 검증
	var tests := [
		"t01_data_validation", "t02_deal_six_with_duplicates", "t03_seed_reproducibility",
		"t04_max_four_slots", "t05_fallback_guard", "t06_redeal_limit", "t07_adjacent_fusion",
		"t08_fusion_fires_on_second_slot", "t09_order_matters", "t10_weakness_multiplier",
		"t11_armor_and_expose", "t12_heal_cap", "t13_death_and_victory_stop",
		"t14_preview_equals_actual", "t15_hp_carry_over", "t16_restart",
		"t17_enemy_timeline_matches_execution", "t18_run_outcomes",
	]
	for t in tests:
		_cur = t
		var before := failed
		call(t)
		if failed == before:
			print("PASS  ", t)
	print("")
	print("RESULT: %d checks passed, %d failed" % [passed, failed])
	for f in failures:
		print("  FAIL ", f)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sim="):
			_simulate(int(a.substr(6)))
	quit(0 if failed == 0 else 1)


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		failures.append("%s: %s" % [_cur, msg])
		print("FAIL  %s: %s" % [_cur, msg])


func eq(a, b, msg: String) -> void:
	check(a == b, "%s (기대 %s, 실제 %s)" % [msg, str(b), str(a)])


func make_state(enemy_id: String, hand: Array, hp := 120):
	var e: Dictionary = data.enemy_by_id[enemy_id]
	var s = BattleState.new()
	s.player_max_hp = 120
	s.player_hp = hp
	s.enemy_id = enemy_id
	s.enemy_element = e["element"]
	s.enemy_hp = e["hp"]
	s.enemy_max_hp = e["hp"]
	s.enemy_armor = e["armor"]
	s.hand = hand
	s.redeals_left = 1
	return s


func plan_of(hand_or_guard: Array):
	var p = TurnPlan.new(4)
	for h in hand_or_guard:
		if h < 0:
			p.add_guard()
		else:
			p.add_card(h)
	return p


func player_events(r: Dictionary) -> Array:
	return r["events"].filter(func(e): return e["type"] == "player")


func enemy_events(r: Dictionary) -> Array:
	return r["events"].filter(func(e): return e["type"] == "enemy")


# ---------------------------------------------------------------- tests

func t01_data_validation() -> void:
	var errs: Array = data.validate()
	check(errs.is_empty(), "데이터 검증 오류: %s" % str(errs))
	eq(data.cards.size(), 12, "카드 종류")
	eq(data.fusions.size(), 6, "융합 레시피")
	eq(data.enemies.size(), 4, "적")
	check(not ("purify" in data.deal_pool), "정화는 배분 풀에서 제외")
	eq(data.deal_pool.size(), 11, "배분 풀 크기")


func t02_deal_six_with_duplicates() -> void:
	var rs = RunState.new(data, 7)
	var dup_seen := false
	var purify_seen := false
	var all_valid := true
	for k in 2000:
		rs.deal()
		if rs.state.hand.size() != 6:
			eq(rs.state.hand.size(), 6, "손패 6장")
		var uniq := {}
		for id in rs.state.hand:
			uniq[id] = true
			if id == "purify":
				purify_seen = true
			if not data.card_by_id.has(id):
				all_valid = false
		if uniq.size() < 6:
			dup_seen = true
	check(dup_seen, "2000회 배분 중 중복 손패가 한 번 이상 나와야 함(복원추출)")
	check(not purify_seen, "정화가 배분되면 안 됨")
	check(all_valid, "배분 카드 id 유효")


func t03_seed_reproducibility() -> void:
	var a = RunState.new(data, 42)
	var b = RunState.new(data, 42)
	eq(a.state.hand, b.state.hand, "같은 시드 첫 손패")
	for k in 6:
		if a.state.outcome != "ongoing":
			break
		var pa = AutoPlayer.best_plan(data, a.state)
		var pb = AutoPlayer.best_plan(data, b.state)
		a.plan = pa
		b.plan = pb
		var ra = a.execute()
		var rb = b.execute()
		eq(ra["summary"], rb["summary"], "턴 %d 결과 재현" % k)
		eq(a.state.hand, b.state.hand, "턴 %d 이후 손패 재현" % k)
	var c = RunState.new(data, 43)
	check(c.state.hand != RunState.new(data, 42).state.hand, "다른 시드는 다른 배분(시드 42 vs 43)")
	# 재배분도 RNG 순서에 포함 → 재현
	var d1 = RunState.new(data, 99)
	var d2 = RunState.new(data, 99)
	d1.redeal()
	d2.redeal()
	eq(d1.state.hand, d2.state.hand, "재배분 후 손패 재현")


func t04_max_four_slots() -> void:
	var p = TurnPlan.new(4)
	for h in 4:
		eq(p.add_card(h), h, "카드 %d 배치" % h)
	eq(p.add_card(4), -1, "5번째 카드 거부")
	eq(p.add_guard(), -1, "슬롯 가득 차면 기본 방어도 거부")
	eq(p.filled_count(), 4, "최대 4슬롯")
	var q = TurnPlan.new(4)
	q.add_card(2)
	eq(q.add_card(2), -1, "같은 카드 두 번 배치 거부")
	check(q.remove_hand(2), "카드 빼기")
	eq(q.filled_count(), 0, "빼면 슬롯 비움")


func t05_fallback_guard() -> void:
	# 망자의 기사 턴0 패턴 [0,12,0,10]
	var s = make_state("undead_knight", ["fireball", "fireball", "fireball", "fireball", "fireball", "fireball"])
	var p = plan_of([-1, -1, -1, -1])
	eq(p.filled_count(), 4, "기본 방어 반복 4회 = 4슬롯 소비")
	var r := BattleEngine.resolve_turn(data, s, p)
	var pe := player_events(r)
	eq(pe[0]["guard_gain"], 10, "기본 방어 10")
	eq(r["summary"]["absorbed"], 22, "적 공격 12+10 모두 방어로 흡수")
	eq(r["final"].player_hp, 120, "HP 피해 없음")
	eq(r["final"].guard, 0, "턴 종료 시 방어 소멸")
	eq(r["summary"]["guard_left"], 18, "턴 종료 직전 남은 방어(40-22)")
	# 기본 방어 1개 + 카드
	var p2 = plan_of([0, -1])
	var r2 := BattleEngine.resolve_turn(data, s, p2)
	eq(enemy_events(r2)[1]["absorbed"], 10, "슬롯2 공격 12 중 10 흡수")
	eq(r2["final"].player_hp, 120 - 2 - 10, "남은 2 + 슬롯4 10 피해")


func t06_redeal_limit() -> void:
	var rs = RunState.new(data, 5)
	rs.plan.add_card(0)
	rs.plan.add_guard()
	check(rs.redeal(), "첫 무료 재배분 성공")
	eq(rs.state.redeals_left, 0, "재배분 잔여 0")
	eq(rs.plan.filled_count(), 0, "재배분은 선택 전체 초기화")
	eq(rs.state.hand.size(), 6, "6장 새로 배분")
	check(not rs.redeal(), "두 번째 재배분 거부")
	# 다음 턴에도 회복되지 않음
	rs.plan = AutoPlayer.best_plan(data, rs.state)
	rs.execute()
	if rs.state.outcome == "ongoing":
		eq(rs.state.redeals_left, 0, "턴이 바뀌어도 전투당 1회 유지")
	# 다음 전투에서 초기화
	rs.state.enemy_hp = 1
	rs.plan.clear()
	rs.plan.add_card(_first_damage_hand(rs.state.hand))
	rs.execute()
	eq(rs.state.outcome, "victory", "강제 승리")
	check(rs.advance_battle(), "다음 전투 진입")
	eq(rs.state.redeals_left, 1, "다음 전투에서 재배분 1회 초기화")


func _first_damage_hand(hand: Array) -> int:
	for i in hand.size():
		if data.card_by_id[hand[i]]["effect"] == "damage":
			return i
	return 0


func t07_adjacent_fusion() -> void:
	var hand := ["fireball", "gust", "wave", "rock", "fireball", "heal"]
	var p = plan_of([0, 1])
	check(p.can_fuse(0, data, hand), "화+풍 인접 융합 가능")
	eq(p.fusion_recipe(0, data, hand).get("ko", ""), "화염 폭풍", "화→풍 = 화염 폭풍")
	check(p.fuse(0, data, hand), "융합 성공")
	p.add_card(4)  # slot2 fireball
	check(not p.fuse(1, data, hand), "이미 묶인 슬롯 중복 융합 금지")
	check(not p.can_swap(1, 2), "융합된 슬롯 순서 변경 금지")
	check(p.unfuse(1), "두 번째 슬롯으로도 해제 가능")
	eq(p.fusions.size(), 0, "해제 후 융합 없음")
	# 순서 반대 = 다른 레시피
	var q = plan_of([1, 0])
	eq(q.fusion_recipe(0, data, hand).get("ko", ""), "집중 화염", "풍→화 = 집중 화염")
	# 비인접(사이에 방어)
	var r = plan_of([0, -1, 1])
	check(not r.can_fuse(0, data, hand), "카드+기본방어 융합 불가")
	check(not r.can_fuse(1, data, hand), "기본방어+카드 융합 불가")
	check(not r.fuse(2, data, hand), "빈 슬롯과 융합 불가")
	# 미지원 레시피
	var u = plan_of([2, 3])  # water, earth → 침식 붕괴(지원)
	check(u.can_fuse(0, data, hand), "수→토 지원")
	var v = plan_of([3, 2])  # earth, water → 미지원
	check(not v.can_fuse(0, data, hand), "토→수 미지원 레시피 거부")
	# 미지원이면 개별 사용
	var s = make_state("undead_knight", hand)
	var rr := BattleEngine.resolve_turn(data, s, v)
	eq(player_events(rr)[0]["kind"], "card", "미지원 조합은 개별 발동")
	# 3번째 범위 밖
	var w = plan_of([0, 1, 4, 5])
	check(not w.fuse(3, data, hand), "마지막 슬롯 뒤로 융합 불가")
	# 카드 빼면 융합 해제
	var x = plan_of([0, 1])
	x.fuse(0, data, hand)
	x.remove_slot(0)
	eq(x.fusions.size(), 0, "융합 카드 제거 시 융합 해제")


func t08_fusion_fires_on_second_slot() -> void:
	# 화염 포식자(화) 턴0 [10,0,18,0], 화+풍 = 화염 폭풍 46 (화 속성, 약점 아님)
	var hand := ["fireball", "gust", "wave", "rock", "fireball", "heal"]
	var s = make_state("flame_beast", hand)
	var p = plan_of([0, 1])
	p.fuse(0, data, hand)
	var r := BattleEngine.resolve_turn(data, s, p)
	var ev: Array = r["events"]
	eq(ev[0]["type"], "player", "1: 플레이어")
	eq(ev[0]["kind"], "fusion_hold", "첫 슬롯은 융합 대기(발동 없음)")
	eq(ev[0]["damage"], 0, "첫 슬롯 피해 0")
	eq(ev[0]["enemy_hp"], 125, "첫 슬롯 후 적 HP 그대로")
	eq(ev[1]["type"], "enemy", "2: 첫 슬롯 적 공격 발생")
	eq(ev[1]["attack"], 10, "첫 슬롯 적 공격 10")
	eq(ev[1]["player_hp"], 110, "플레이어 110")
	eq(ev[2]["kind"], "fusion", "두 번째 슬롯에서 융합 발동")
	eq(ev[2]["damage"], 46, "화염 폭풍 46")
	eq(ev[2]["enemy_hp"], 79, "적 125-46")


func t09_order_matters() -> void:
	# 망자의 기사 [0,12,0,10]
	var hand := ["wall", "fireball", "gust", "rock", "fireball", "heal"]
	var s = make_state("undead_knight", hand)
	var late := BattleEngine.resolve_turn(data, s, plan_of([1, 2, 3, 0]))
	var early := BattleEngine.resolve_turn(data, s, plan_of([0, 1, 2, 3]))
	eq(late["final"].player_hp, 108, "방벽을 마지막에: 슬롯2 공격 12 피격")
	eq(early["final"].player_hp, 120, "방벽을 먼저: 전부 흡수")
	eq(late["final"].enemy_hp, early["final"].enemy_hp, "적에게 준 피해는 동일")
	check(late["summary"] != early["summary"], "순서에 따라 결과 차이")
	# 융합 순서 차이: 화→풍 46 vs 풍→화 50 (적 망자의 기사: 암흑, 화 약점 아님)
	var h2 := ["fireball", "gust", "wave", "rock", "fireball", "heal"]
	var s2 = make_state("undead_knight", h2)
	var a = plan_of([0, 1])
	a.fuse(0, data, h2)
	var b = plan_of([1, 0])
	b.fuse(0, data, h2)
	eq(BattleEngine.resolve_turn(data, s2, a)["summary"]["dealt"], 46, "화→풍 화염 폭풍 46")
	eq(BattleEngine.resolve_turn(data, s2, b)["summary"]["dealt"], 50, "풍→화 집중 화염 50")


func t10_weakness_multiplier() -> void:
	eq(BattleEngine.calc_damage(data, 20, "fire", "wind", 0, 0)["damage"], 25, "화염구 vs 풍 속성 = 25")
	eq(BattleEngine.calc_damage(data, 18, "water", "fire", 0, 0)["damage"], 22, "물의 파동 vs 화 = floor(22.5)")
	eq(BattleEngine.calc_damage(data, 23, "wind", "earth", 8, 0)["damage"], 20, "폭풍 칼날 vs 용암 골렘 = floor(28.75)-8")
	eq(BattleEngine.calc_damage(data, 22, "earth", "dark", 0, 0)["damage"], 22, "약점 아니면 배율 없음")
	check(BattleEngine.calc_damage(data, 20, "fire", "wind", 0, 0)["weak"], "약점 플래그")
	# 약점은 보너스만: 불리 원소 감소 없음
	eq(BattleEngine.calc_damage(data, 20, "fire", "fire", 0, 0)["damage"], 20, "같은 원소 감소 없음")
	# 실제 전투 경로
	var s = make_state("abyss_wraith", ["fireball", "gust", "wave", "rock", "fireball", "heal"])
	var r := BattleEngine.resolve_turn(data, s, plan_of([0]))
	eq(player_events(r)[0]["damage"], 25, "resolve 경로 약점 적용")
	check(player_events(r)[0]["weak"], "resolve 경로 약점 플래그")


func t11_armor_and_expose() -> void:
	# 용암 골렘(토, 고정방어 8) 턴0 [0,12,0,30]
	var hand := ["fireball", "mark", "erosion", "erosion", "wave", "rock"]
	var s = make_state("lava_golem", hand)
	eq(player_events(BattleEngine.resolve_turn(data, s, plan_of([0])))[0]["damage"], 12, "고정 방어 8: 20→12")
	var r1 := BattleEngine.resolve_turn(data, s, plan_of([1, 0]))
	eq(player_events(r1)[1]["damage"], 20, "노출 8 → 방어 무시 20")
	var r2 := BattleEngine.resolve_turn(data, s, plan_of([2, 1, 0]))
	eq(r2["final"].expose, 8, "노출 6 후 8 → 8")
	var r3 := BattleEngine.resolve_turn(data, s, plan_of([1, 2, 0]))
	eq(r3["final"].expose, 8, "노출 8 후 6 → 최대값 8 유지")
	var r4 := BattleEngine.resolve_turn(data, s, plan_of([2, 3, 0]))
	eq(r4["final"].expose, 6, "노출 6+6 중첩 없음 → 6")
	eq(player_events(r4)[2]["damage"], 18, "노출 6: 방어 2 → 20-2")
	# 노출은 다음 턴에도 지속
	var s2 = r1["final"]
	s2.hand = hand
	var r5 := BattleEngine.resolve_turn(data, s2, plan_of([0]))
	eq(player_events(r5)[0]["damage"], 20, "다음 턴에도 노출 유지")
	# expose_damage: 수+토 침식 붕괴 32, 노출 8 먼저
	var h3 := ["wave", "rock", "fireball", "fireball", "fireball", "fireball"]
	var s3 = make_state("lava_golem", h3)
	var p = plan_of([0, 1])
	check(p.fuse(0, data, h3), "침식 붕괴 융합")
	var r6 := BattleEngine.resolve_turn(data, s3, p)
	eq(player_events(r6)[1]["damage"], 32, "노출 먼저 적용 → 32 전부")
	eq(r6["final"].expose, 8, "침식 붕괴 노출 8")
	# 노출 > 방어여도 피해 증가는 없음(방어 0까지만)
	var s4 = make_state("undead_knight", hand)
	var r7 := BattleEngine.resolve_turn(data, s4, plan_of([1, 0]))
	eq(player_events(r7)[1]["damage"], 20, "방어 0 적에게 노출은 추가 피해 없음")


func t12_heal_cap() -> void:
	var hand := ["heal", "wall", "fireball", "fireball", "heal", "fireball"]
	var s = make_state("abyss_wraith", hand, 115)  # [0,0,25,0]
	var r := BattleEngine.resolve_turn(data, s, plan_of([0]))
	eq(player_events(r)[0]["heal"], 5, "115+16 → 120 상한, 실제 회복 5")
	eq(player_events(r)[0]["player_hp"], 120, "회복 직후 최대 HP 초과 없음")
	eq(r["final"].player_hp, 95, "이후 슬롯3 공격 25 반영")
	var s2 = make_state("abyss_wraith", hand, 50)
	eq(player_events(BattleEngine.resolve_turn(data, s2, plan_of([0])))[0]["heal"], 16, "여유 있으면 16 전부")
	# 성역(토+빛) 방어 36 + 회복 12
	var p = plan_of([1, 0])
	check(p.fuse(0, data, hand), "토→빛 성역")
	var s3 = make_state("abyss_wraith", hand, 110)
	var r3 := BattleEngine.resolve_turn(data, s3, p)
	eq(player_events(r3)[1]["guard_gain"], 36, "성역 방어 36")
	eq(player_events(r3)[1]["heal"], 10, "성역 회복 12 → 상한 10")


func t13_death_and_victory_stop() -> void:
	var hand := ["fireball", "fireball", "fireball", "fireball", "heal", "wall"]
	var s = make_state("undead_knight", hand)
	s.enemy_hp = 10
	var r := BattleEngine.resolve_turn(data, s, plan_of([0, 1, 2, 3]))
	eq(r["events"].size(), 2, "처치 후 이벤트 중단 (플레이어, 승리)")
	eq(r["events"][1]["type"], "victory", "승리 이벤트")
	eq(r["final"].outcome, "victory", "승리 상태")
	eq(enemy_events(r).size(), 0, "적 사망 후 적 행동 없음")
	eq(r["final"].turn, 0, "승리 시 턴 진행 없음")
	# 사망: HP 5, 슬롯2 공격 12
	var s2 = make_state("undead_knight", hand, 5)
	s2.enemy_hp = 999
	var r2 := BattleEngine.resolve_turn(data, s2, plan_of([0, 1, 2, 3]))
	eq(r2["final"].outcome, "defeat", "패배")
	eq(r2["final"].player_hp, 0, "HP 0 하한")
	eq(r2["events"].back()["type"], "defeat", "패배 이벤트로 끝")
	eq(r2["events"].back()["slot"], 1, "슬롯2에서 사망")
	eq(player_events(r2).size(), 2, "사망 이후 플레이어 행동 없음")


func t14_preview_equals_actual() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var compared := 0
	for sd in range(1, 41):
		var rs = RunState.new(data, sd)
		for turn_i in 30:
			if rs.run_outcome != "ongoing":
				break
			if rs.state.outcome == "victory":
				rs.advance_battle()
			# 무작위 계획 (방어/카드/빈칸/융합 섞기)
			rs.plan.clear()
			var order := range(6)
			for k in range(5, 0, -1):  # 시드 고정 셔플 (테스트 결정성)
				var j := rng.randi_range(0, k)
				var tmp = order[k]
				order[k] = order[j]
				order[j] = tmp
			for k in 4:
				var roll := rng.randi_range(0, 9)
				if roll < 2:
					rs.plan.add_guard()
				elif roll < 8:
					rs.plan.add_card(order[k])
			for f in 3:
				if rng.randf() < 0.5:
					rs.plan.fuse(f, data, rs.state.hand)
			var pv := rs.preview()
			var pv_final: Dictionary = pv["final"].to_dict()
			var act := rs.execute()
			check(act["events"] == pv["events"], "seed %d 이벤트 일치" % sd)
			# 실제 상태(손패 재배분 제외) == 미리보기
			var real: Dictionary = rs.state.to_dict()
			real.erase("hand")
			pv_final.erase("hand")
			check(real == pv_final, "seed %d 턴 %d preview != actual: %s vs %s" % [sd, turn_i, str(pv_final), str(real)])
			compared += 1
	check(compared > 200, "비교 턴 수 충분 (%d)" % compared)
	print("      preview=actual 비교 턴 수: ", compared)


func t15_hp_carry_over() -> void:
	var rs = RunState.new(data, 11)
	rs.state.player_hp = 77
	rs.state.enemy_hp = 1
	rs.plan.add_card(_first_damage_hand(rs.state.hand))
	rs.execute()
	eq(rs.state.outcome, "victory", "승리")
	eq(rs.run_outcome, "ongoing", "런 계속")
	var hp: int = rs.state.player_hp
	rs.state.expose = 8
	check(rs.advance_battle(), "다음 전투")
	eq(rs.battle_index, 1, "전투 2")
	eq(rs.state.player_hp, hp, "HP 이월")
	eq(rs.state.player_max_hp, 120, "최대 HP 유지")
	eq(rs.state.enemy_id, "abyss_wraith", "encounters 순서")
	eq(rs.state.enemy_hp, 105, "적 HP 초기화")
	eq(rs.state.expose, 0, "노출은 전투마다 초기화")
	eq(rs.state.turn, 0, "턴 초기화")
	eq(rs.state.hand.size(), 6, "새 손패")


func t16_restart() -> void:
	var rs = RunState.new(data, 42)
	var first_hand: Array = rs.state.hand.duplicate()
	rs.state.player_hp = 1
	rs.state.enemy_hp = 999
	rs.plan.clear()
	rs.execute()
	eq(rs.run_outcome, "defeat", "패배")
	rs.restart()
	eq(rs.run_outcome, "ongoing", "재시작 후 진행")
	eq(rs.battle_index, 0, "전투 1부터")
	eq(rs.state.player_hp, 120, "HP 120")
	eq(rs.state.redeals_left, 1, "재배분 1")
	eq(rs.state.enemy_id, "undead_knight", "첫 적")
	eq(rs.plan.filled_count(), 0, "선택 초기화")
	eq(rs.seed_value, 43, "재시작 시드 = 기본+재시작 횟수")
	rs.start(42)
	eq(rs.state.hand, first_hand, "같은 시드로 다시 시작하면 같은 배분")


func t17_enemy_timeline_matches_execution() -> void:
	for eid in data.enemy_by_id.keys():
		var s = make_state(eid, ["wall", "wall", "wall", "wall", "wall", "wall"], 120)
		s.enemy_hp = 9999
		for t in 4:
			s.turn = t
			var row := BattleEngine.enemy_actions(data, eid, t)
			var r := BattleEngine.resolve_turn(data, s, plan_of([-1, -1, -1, -1]))
			var atks := enemy_events(r).map(func(e): return e["attack"])
			eq(atks, row, "%s 턴%d 타임라인=실행" % [eid, t])
			eq(row, data.enemy_by_id[eid]["pattern"][t % 2], "%s 패턴 순환" % eid)


func t18_run_outcomes() -> void:
	var rs = RunState.new(data, 3)
	for i in 4:
		rs.state.enemy_hp = 1
		rs.plan.clear()
		rs.plan.add_card(_first_damage_hand(rs.state.hand))
		rs.execute()
		eq(rs.state.outcome, "victory", "전투 %d 승리" % (i + 1))
		if i < 3:
			eq(rs.run_outcome, "ongoing", "중간 전투 후 런 진행")
			check(rs.advance_battle(), "다음 전투")
	eq(rs.battle_index, 3, "보스전")
	eq(rs.state.enemy_id, "lava_golem", "보스 = 용암 골렘")
	eq(rs.run_outcome, "victory", "4승 = 최종 승리")
	check(not rs.advance_battle(), "최종 승리 후 진행 없음")


# ---------------------------------------------------------------- simulation (정보용)

func _simulate(n: int) -> void:
	print("")
	print("SIM: 탐욕 자동 플레이 %d회 (시드 1..%d)" % [n, n])
	var wins := 0
	var reached := [0, 0, 0, 0]
	var hp_after := [[], [], [], []]
	var turns := [[], [], [], []]
	var t0 := Time.get_ticks_msec()
	for sd in range(1, n + 1):
		var rs = RunState.new(data, sd)
		var tcount := 0
		while rs.run_outcome == "ongoing" and tcount < 200:
			rs.plan = AutoPlayer.best_plan(data, rs.state)
			var bi: int = rs.battle_index
			rs.execute()
			tcount += 1
			if rs.state.outcome == "victory":
				hp_after[bi].append(rs.state.player_hp)
				turns[bi].append(rs.state.turn + 1)
				reached[bi] += 1
				rs.advance_battle()
		if rs.run_outcome == "victory":
			wins += 1
	for i in 4:
		var avg_hp := 0.0
		var avg_t := 0.0
		if hp_after[i].size() > 0:
			avg_hp = hp_after[i].reduce(func(a, b): return a + b, 0) / float(hp_after[i].size())
			avg_t = turns[i].reduce(func(a, b): return a + b, 0) / float(turns[i].size())
		print("  전투 %d (%s): 승리 %d/%d, 승리 후 평균 HP %.1f, 평균 턴 %.1f" % [i + 1, data.rules["encounters"][i], reached[i], n, avg_hp, avg_t])
	print("  최종 승리 %d/%d  (%.1fs)" % [wins, n, (Time.get_ticks_msec() - t0) / 1000.0])
