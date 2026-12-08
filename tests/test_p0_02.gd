extends SceneTree
## P0-02: 시뮬 지표 계측(tests/sim_metrics_p0_02.gd)의 소형 입력 검사.
## sim_exp.gd --metrics=1 이 쓰는 것과 같은 함수(record_turn 등)를 손으로 만든 손패·계획에 돌려 기대값과 비교한다.
## 실행: godot --headless --path . --script res://tests/test_p0_02.gd
const GameData = preload("res://scripts/core/game_data.gd")
const RunState = preload("res://scripts/core/run_state.gd")
const TurnPlan = preload("res://scripts/core/turn_plan.gd")
const AutoPlayer = preload("res://scripts/core/auto_player.gd")
const Metrics = preload("res://tests/sim_metrics_p0_02.gd")

var passed := 0
var failed := 0


func check(ok: bool, msg: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", msg)


func _init() -> void:
	var data = GameData.new()
	check(data.load_all("res://"), "데이터 로드")

	# --- A. id 목록: 카드 12종 전부 0건으로 시작, 기존 융합 6종
	var m: Dictionary = Metrics.new_counters(data, "greedy")
	check(m["hand_seen"].size() == 12 and m["plan_cards"].size() == 12, "카드 12종 카운터 (%d)" % m["hand_seen"].size())
	var base: Array = Metrics.base_fusion_ids(data)
	check(base == ["fire_wind", "wind_fire", "water_earth", "dark_fire", "fire_fire", "earth_light"], "기존 융합 6종 id: %s" % str(base))
	data.set_experiments({"recipe": "water_light", "fusion_roles": true})
	check(Metrics.base_fusion_ids(data) == base, "실험을 켜도 기존 융합 id 목록은 같다")
	data.set_experiments({})

	# --- B. 중복 카드 + 융합 재료 + 기본 방어 + 빈 슬롯 (탐색 없는 정책 → 전략은 null)
	var run = RunState.new(data, 7, {"encounters": [{"id": "flame_beast", "tier": "normal"}]})
	run.state.hand = ["flare", "flare", "gust", "wall", "heal", "erosion"]
	var p = TurnPlan.new(4)
	p.add_card(0)
	p.add_card(1)
	check(p.fuse(0, data, run.state.hand), "flare+flare 융합 가능")
	p.add_guard()
	var ms: Dictionary = Metrics.new_counters(data, "simple")
	var row: Dictionary = Metrics.record_turn(ms, data, run.state, p, "simple", 0)
	check(ms["hand_seen"]["flare"] == 2 and ms["plan_cards"]["flare"] == 2, "같은 id 두 장(융합 재료)은 각각 센다")
	check(ms["hand_seen"]["gust"] == 1 and ms["plan_cards"]["gust"] == 0, "손패에만 있던 카드는 출현 1, 제출 0")
	check(ms["hand_seen"]["fireball"] == 0 and ms["plan_cards"]["fireball"] == 0, "배분되지 않은 카드는 0건으로 남는다")
	var used := 0
	for k in ms["plan_cards"].keys():
		used += int(ms["plan_cards"][k])
	check(used == 2 and ms["guard_slots"] == 1 and ms["empty_slots"] == 1, "기본 방어·빈 슬롯은 카드 건수에서 제외 (카드 %d)" % used)
	check(ms["fusion_total"] == 1 and ms["fusion_recipes"] == {"fire_fire": 1}, "융합 1회 = fire_fire")
	check(ms["turns_submitted"] == 1 and ms["turns_with_fusion"] == 1, "제출 턴 1, 융합 있는 턴 1")
	check(ms["strategy"] == null and ms["strategy_reason"] == "policy_without_search" and row["skip"] == "policy_without_search", "simple 정책은 전략 변화율 null + 사유")
	check(row["plan"] == {"s": [["c", 0, "flare"], ["c", 1, "flare"], ["g"], ["e"]], "f": [[0, "fire_fire"]]}, "턴 기록의 계획: %s" % str(row["plan"]))
	var p2 = TurnPlan.new(4)
	p2.add_guard()
	Metrics.record_turn(ms, data, run.state, p2, "simple", 1)
	check(ms["turns_submitted"] == 2 and ms["turns_with_fusion"] == 1 and ms["hand_seen"]["flare"] == 4, "융합 없는 턴: 제출 턴만 증가, 손패 출현은 누적")

	# --- C. 계획 비교 서명
	var hand: Array = ["flare", "flare", "gust", "fireball", "heal", "erosion"]
	var a = TurnPlan.new(4)
	a.add_card(0)
	a.add_card(1)
	var b = TurnPlan.new(4)
	b.add_card(1)
	b.add_card(0)
	check(Metrics.signature(Metrics.plan_record(data, a, hand)) == Metrics.signature(Metrics.plan_record(data, b, hand)), "같은 id 카드의 손패 인덱스 교환 = 같은 계획")
	var c = a.copy()
	check(c.fuse(0, data, hand), "융합 추가")
	check(Metrics.signature(Metrics.plan_record(data, a, hand)) != Metrics.signature(Metrics.plan_record(data, c, hand)), "융합만 달라진 계획 = 다른 계획")
	var d = TurnPlan.new(4)
	d.add_card(0)
	d.add_card(2)
	var e = TurnPlan.new(4)
	e.add_card(2)
	e.add_card(0)
	check(Metrics.signature(Metrics.plan_record(data, d, hand)) != Metrics.signature(Metrics.plan_record(data, e, hand)), "슬롯 순서가 다르면 다른 계획")
	var g1 = TurnPlan.new(4)
	g1.add_guard()
	check(Metrics.signature(Metrics.plan_record(data, g1, hand)) == "g,e,e,e|" and Metrics.signature(Metrics.plan_record(data, TurnPlan.new(4), hand)) == "e,e,e,e|", "기본 방어와 빈 슬롯 구분")

	# --- D. 대조 적 선택: id 정렬 + 고정 순환, RNG 없음
	check(Metrics.contrast_enemy_id(data, "flame_beast", 0) == "lava_golem", "flame_beast seq0 → lava_golem")
	check(Metrics.contrast_enemy_id(data, "flame_beast", 1) == "undead_knight", "flame_beast seq1 → undead_knight")
	check(Metrics.contrast_enemy_id(data, "flame_beast", 2) == "abyss_wraith", "flame_beast seq2 → abyss_wraith")
	check(Metrics.contrast_enemy_id(data, "flame_beast", 3) == "lava_golem", "flame_beast seq3 → 순환")
	var never_same := true
	for en in data.enemies:
		for q in 12:
			var cid: String = Metrics.contrast_enemy_id(data, en["id"], q)
			if cid == en["id"] or not data.enemy_by_id.has(cid):
				never_same = false
	check(never_same, "대조 적은 항상 현재 적과 다른 실제 적")
	check(Metrics.contrast_enemy_id(data, "no_such_enemy", 0) == "", "목록에 없는 적이면 빈 값 (평가 불가)")

	# --- E. 대조 상태 구성: 정예 초기화 규칙, 체력 비율 유지, 실험 플래그 초기화, 원본 불변
	var er = RunState.new(data, 11, {"encounters": [{"id": "flame_beast", "tier": "elite"}], "player_hp": 77, "relics": ["stone_seal"], "upgrades": {"flare": 2}})
	var st = er.state
	st.enemy_hp = int(st.enemy_max_hp / 2)
	st.turn = 2
	st.guard = 5
	st.expose = 3
	st.flags = {"break_turn": 9}
	var before := JSON.stringify(st.to_dict())
	var cs = Metrics.make_contrast_state(data, st, "lava_golem")
	var ref = RunState.new(data, 1, {"encounters": [{"id": "lava_golem", "tier": "elite"}]}).state
	check(cs.enemy_id == "lava_golem" and cs.enemy_element == "earth" and cs.enemy_tier == "elite", "대조 적 id·원소·등급")
	check(cs.enemy_max_hp == ref.enemy_max_hp and cs.enemy_armor == ref.enemy_armor and cs.enemy_attack_bonus == ref.enemy_attack_bonus,
		"최대 HP·방어·공격 보정이 전투 초기화와 같다 (%d/%d/%d)" % [cs.enemy_max_hp, cs.enemy_armor, cs.enemy_attack_bonus])
	check(cs.enemy_max_hp == 390 and cs.enemy_armor == 11 and cs.enemy_attack_bonus == 4, "정예 용암 골렘 = HP 390, 방어 11, 공격 +4")
	check(cs.enemy_hp == int(ceil(390.0 * st.enemy_hp / st.enemy_max_hp)), "남은 체력 비율 유지 (%d)" % cs.enemy_hp)
	check(cs.flags.is_empty(), "적별 실험 플래그 초기화")
	check(cs.hand == st.hand and cs.player_hp == 77 and cs.guard == 5 and cs.turn == 2 and cs.relics == ["stone_seal"] and cs.upgrades == {"flare": 2} and cs.expose == 3,
		"손패·플레이어 HP·방어·턴·유물·강화·노출 유지")
	check(JSON.stringify(st.to_dict()) == before, "실제 상태는 바뀌지 않는다")
	var cn = Metrics.make_contrast_state(data, RunState.new(data, 3, {"encounters": [{"id": "lava_golem", "tier": "boss"}]}).state, "undead_knight")
	check(cn.enemy_max_hp == 155 and cn.enemy_hp == 155 and cn.enemy_armor == 0 and cn.enemy_attack_bonus == 0 and cn.enemy_tier == "boss", "정예가 아니면 배율 1·보정 0, 골렘 방어는 따라가지 않는다")

	# --- F. 탐색 정책의 실제 계측 경로: 유효 비교 1건, 변경 여부 = 독립 계산과 일치, 상태·RNG 불변
	for policy in ["greedy", "survival"]:
		var changed_total := 0
		for sd in [3, 4, 5, 6]:
			var r2 = RunState.new(data, sd, {"encounters": [{"id": "flame_beast", "tier": "normal"}]})
			var plan = Metrics.plan_for_state(data, r2.state, policy)
			var mm: Dictionary = Metrics.new_counters(data, policy)
			var s_before := JSON.stringify(r2.state.to_dict())
			var rng_before: int = r2.rng.state
			var tr: Dictionary = Metrics.record_turn(mm, data, r2.state, plan, policy, sd)
			var sg: Dictionary = mm["strategy"]
			var cid2: String = Metrics.contrast_enemy_id(data, "flame_beast", sd)
			var w_taken := 3.0 if policy == "survival" else 1.3
			var w_heal := 1.5 if policy == "survival" else 0.8
			var other = AutoPlayer.best_plan(data, Metrics.make_contrast_state(data, r2.state, cid2), 4, w_taken, w_heal)
			var expect := 0 if Metrics.signature(Metrics.plan_record(data, other, r2.state.hand)) == Metrics.signature(Metrics.plan_record(data, plan, r2.state.hand)) else 1
			check(sg["valid"] == 1 and sg["changed"] == expect and sg["skipped"].is_empty(), "%s 시드 %d: 유효 1, 변경 %d (계측 %d)" % [policy, sd, expect, sg["changed"]])
			check(sg["recompute_mismatch"] == 0 and mm["state_mutations"] == 0, "%s 시드 %d: 재계산 일치, 상태 변경 0" % [policy, sd])
			check(JSON.stringify(r2.state.to_dict()) == s_before and r2.rng.state == rng_before, "%s 시드 %d: 실제 상태·전투 RNG 불변" % [policy, sd])
			check(tr["contrast_enemy"] == cid2 and tr["contrast_plan"] != null and tr["hand"] == r2.state.hand, "%s 시드 %d: 턴 기록 내용" % [policy, sd])
			var seen := 0
			for k in mm["hand_seen"].keys():
				seen += int(mm["hand_seen"][k])
				check(int(mm["plan_cards"][k]) <= int(mm["hand_seen"][k]), "%s 시드 %d: %s 제출 ≤ 출현" % [policy, sd, k])
			check(seen == r2.state.hand.size(), "%s 시드 %d: 손패 출현 합 = 손패 장수" % [policy, sd])
			changed_total += int(sg["changed"])
		print("INFO: %s 시드 3~6 첫 턴 대조에서 계획이 달라진 수 = %d / 4" % [policy, changed_total])

	# --- G. 같은 적을 대조로 주면(가상) 계획이 같아야 한다 = 비교가 적 차이만 본다
	var r3 = RunState.new(data, 9, {"encounters": [{"id": "abyss_wraith", "tier": "normal"}]})
	var same = Metrics.make_contrast_state(data, r3.state, "abyss_wraith")
	check(JSON.stringify(same.to_dict()) == JSON.stringify(r3.state.to_dict()), "같은 적으로 대조 상태를 만들면 원본과 같다 (새 전투 기준)")
	check(Metrics.signature(Metrics.plan_record(data, AutoPlayer.best_plan(data, same), r3.state.hand)) == Metrics.signature(Metrics.plan_record(data, AutoPlayer.best_plan(data, r3.state), r3.state.hand)), "같은 상태면 같은 계획 (동점 처리 결정적)")

	print("RESULT: ", passed, " passed, ", failed, " failed")
	quit(0 if failed == 0 else 1)
