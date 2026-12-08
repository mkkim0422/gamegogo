extends RefCounted
## P0-02 시뮬 지표 계측 (tests/sim_exp.gd 의 --metrics=1 에서만 사용. 게임 규칙·정책·RNG 를 건드리지 않는다).
## 모든 값은 정수 카운터로 남기고 비율은 집계 스크립트(automation/tools/aggregate_sim_p0_02.py)가 계산한다.
## 자동 정책의 선택을 세는 것이며 사람의 선택·재미의 근거가 아니다.
##
## 대조 적 규칙 (전략 변화율):
##  - 대조 적 = GameData.enemies 의 id 를 사전순 정렬한 목록에서 현재 적 위치 + 1 + (seq mod (n-1)) 번째 (순환).
##    seq 는 그 회차의 누적 제출 턴 번호(0부터). RNG 를 쓰지 않는다.
##  - 대조 상태 = 실제 상태의 copy() 에서 적 관련 값만 교체:
##    enemy_id / enemy_element = 대조 적, enemy_tier = 그대로,
##    enemy_max_hp = round(대조 적 hp * 정예 hp_mult), enemy_armor = 대조 적 armor + 정예 armor_bonus,
##    enemy_attack_bonus = 정예 attack_bonus (RunState._begin_battle 과 같은 식. 정예가 아니면 배율 1, 보정 0),
##    enemy_hp = max(1, ceil(대조 max_hp * 현재 hp / 현재 max_hp)) — 남은 체력 비율 유지,
##    flags = {} (적별 실험 상태, 예: 골렘 갑옷 균열은 새 전투처럼 초기화).
##  - 그대로 두는 것: 손패 순서, 플레이어 HP·방어, 턴, 유물·유물 사용 기록·강화, 남은 재배분,
##    노출·화상·저주(플레이어가 이미 걸어 둔 효과로 보고 양쪽에 같게 둔다).

const TurnPlan = preload("res://scripts/core/turn_plan.gd")
const AutoPlayer = preload("res://scripts/core/auto_player.gd")

const REASON_NO_SEARCH := "policy_without_search"
const SKIP_NO_CONTRAST := "no_contrast_enemy"
const SKIP_PLAN_NULL := "plan_unavailable"


static func new_counters(data, policy: String) -> Dictionary:
	var seen := {}
	var used := {}
	for c in data.cards:
		seen[c["id"]] = 0
		used[c["id"]] = 0
	var m := {
		"hand_seen": seen, "plan_cards": used,
		"fusion_recipes": {}, "fusion_total": 0,
		"turns_submitted": 0, "turns_with_fusion": 0,
		"guard_slots": 0, "empty_slots": 0,
		"strategy": null, "strategy_reason": "",
		"state_mutations": 0,
	}
	if policy_uses_search(policy):
		m["strategy"] = {"valid": 0, "changed": 0, "skipped": {}, "recompute_mismatch": 0}
	else:
		m["strategy_reason"] = REASON_NO_SEARCH
	return m


static func policy_uses_search(policy: String) -> bool:
	return policy != "simple"


## 정책의 계획 선택 (sim_exp._plan_for 가 그대로 이 함수를 쓴다 → 실제 제출과 대조 평가가 같은 경로).
static func plan_for_state(data, state, policy: String):
	if policy == "simple":
		var p = TurnPlan.new(4)
		for i in 4:
			p.add_card(i)
		p.fuse(0, data, state.hand)
		p.fuse(2, data, state.hand)
		return p
	if policy == "survival":
		return AutoPlayer.best_plan(data, state, 4, 3.0, 1.5)
	return AutoPlayer.best_plan(data, state)


## 레시피 id. 전투 엔진의 융합 이벤트 id 와 같은 규칙(a_b).
static func recipe_id(recipe: Dictionary) -> String:
	if recipe.is_empty():
		return ""
	return String(recipe["a"]) + "_" + String(recipe["b"])


## 기본 실험 설정으로 로드한 GameData.fusions 의 id (기존 6종). 호출 시점의 실험 설정과 무관하게 a_b 는 같다.
static func base_fusion_ids(data) -> Array:
	var out: Array = []
	for f in data.fusions:
		out.append(recipe_id(f))
	return out


## 제출 계획 기록: {"s": [["c", 손패 인덱스, 카드 id] | ["g"] | ["e"]], "f": [[시작 슬롯, 레시피 id]]}
static func plan_record(data, plan, hand: Array) -> Dictionary:
	var s: Array = []
	for sl in plan.slots:
		match sl["kind"]:
			TurnPlan.CARD:
				s.append(["c", int(sl["hand"]), String(hand[sl["hand"]])])
			TurnPlan.GUARD:
				s.append(["g"])
			_:
				s.append(["e"])
	var f: Array = []
	for i in plan.fusions:
		f.append([int(i), recipe_id(plan.fusion_recipe(i, data, hand))])
	return {"s": s, "f": f}


## 비교용 서명: 슬롯 순서 + 카드 id / 기본 방어 / 빈 슬롯 + 융합 시작 위치·레시피 id. 손패 인덱스는 넣지 않는다.
static func signature(rec: Dictionary) -> String:
	var parts: Array = []
	for sl in rec["s"]:
		parts.append("c:" + String(sl[2]) if sl[0] == "c" else String(sl[0]))
	var fs: Array = []
	for f in rec["f"]:
		fs.append("%d:%s" % [int(f[0]), String(f[1])])
	return ",".join(parts) + "|" + ",".join(fs)


static func contrast_enemy_id(data, current_id: String, seq: int) -> String:
	var ids: Array = []
	for e in data.enemies:
		ids.append(String(e["id"]))
	ids.sort()
	var at := ids.find(current_id)
	if ids.size() < 2 or at < 0:
		return ""
	return ids[(at + 1 + posmod(seq, ids.size() - 1)) % ids.size()]


static func make_contrast_state(data, state, enemy_id: String):
	var c = state.copy()
	var enemy: Dictionary = data.enemy_by_id[enemy_id]
	c.enemy_id = enemy["id"]
	c.enemy_element = enemy["element"]
	var hp_mult := 1.0
	c.enemy_attack_bonus = 0
	c.enemy_armor = 0
	if c.enemy_tier == "elite":
		var el: Dictionary = data.dungeon.get("elite", {})
		hp_mult = float(el.get("hp_mult", 1.0))
		c.enemy_attack_bonus = int(el.get("attack_bonus", 0))
		c.enemy_armor = int(el.get("armor_bonus", 0))
	c.enemy_max_hp = int(round(int(enemy["hp"]) * hp_mult))
	c.enemy_armor += int(enemy["armor"])
	var cur_max: int = maxi(1, int(state.enemy_max_hp))
	c.enemy_hp = clampi(int(ceil(float(c.enemy_max_hp) * float(state.enemy_hp) / float(cur_max))), 1, c.enemy_max_hp)
	c.flags = {}
	return c


## 제출 직전 한 턴 계측. state 는 실제 전투 상태(읽기만 한다), plan 은 실제 제출 계획.
## 반환: 턴 기록(턴 로그용). m 의 카운터를 갱신한다.
static func record_turn(m: Dictionary, data, state, plan, policy: String, seq: int) -> Dictionary:
	var before := JSON.stringify(state.to_dict())
	var hand: Array = state.hand
	var rec := plan_record(data, plan, hand)
	for id in hand:
		m["hand_seen"][id] = int(m["hand_seen"].get(id, 0)) + 1
	for sl in rec["s"]:
		match sl[0]:
			"c":
				m["plan_cards"][sl[2]] = int(m["plan_cards"].get(sl[2], 0)) + 1
			"g":
				m["guard_slots"] += 1
			_:
				m["empty_slots"] += 1
	for f in rec["f"]:
		m["fusion_recipes"][f[1]] = int(m["fusion_recipes"].get(f[1], 0)) + 1
		m["fusion_total"] += 1
	m["turns_submitted"] += 1
	if not rec["f"].is_empty():
		m["turns_with_fusion"] += 1
	var row := {"turn": int(state.turn), "seq": seq, "enemy": String(state.enemy_id), "tier": String(state.enemy_tier),
		"hand": hand.duplicate(), "plan": rec, "contrast_enemy": "", "contrast_plan": null, "skip": ""}
	if m["strategy"] != null:
		var sg: Dictionary = m["strategy"]
		var cid := contrast_enemy_id(data, state.enemy_id, seq)
		row["contrast_enemy"] = cid
		var skip := ""
		if cid == "":
			skip = SKIP_NO_CONTRAST
		else:
			# 양쪽 모두 독립 복사본에서 같은 정책 함수로 다시 구한다 (같은 탐색 순서·점수·동점 처리).
			var mine = plan_for_state(data, state.copy(), policy)
			var theirs = plan_for_state(data, make_contrast_state(data, state, cid), policy)
			if mine == null or theirs == null:
				skip = SKIP_PLAN_NULL
			else:
				var mine_sig := signature(plan_record(data, mine, hand))
				var their_rec := plan_record(data, theirs, hand)
				if mine_sig != signature(rec):
					# 빈 계획 보정(기본 방어 1칸) 외에는 0이어야 한다. 보고용 점검 값.
					sg["recompute_mismatch"] += 1
				row["contrast_plan"] = their_rec
				sg["valid"] += 1
				if signature(their_rec) != signature(rec):
					sg["changed"] += 1
		if skip != "":
			row["skip"] = skip
			sg["skipped"][skip] = int(sg["skipped"].get(skip, 0)) + 1
	else:
		row["skip"] = String(m["strategy_reason"])
	if JSON.stringify(state.to_dict()) != before:
		m["state_mutations"] += 1
	return row
