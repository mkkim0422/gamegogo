extends RefCounted
## P0-03 감사용 추가 계측과 고정 상태 계획 비교 도구 (tests/sim_exp.gd --audit=1, tests/audit_turn_p0_03.gd 가 사용).
## 게임 규칙·정책·RNG 를 건드리지 않는다. 상태는 읽기만 하고, 평가는 항상 독립 복사본에서 한다.
## 자동 정책의 선택을 세는 것이며 사람의 선택·재미의 근거가 아니다.

const TurnPlan = preload("res://scripts/core/turn_plan.gd")
const BattleEngine = preload("res://scripts/core/battle_engine.gd")
const BattleState = preload("res://scripts/core/battle_state.gd")
const Metrics = preload("res://tests/sim_metrics_p0_02.gd")

## 우열 비교에 쓰는 결과 축. 값이 클수록 좋게 부호를 맞춘다 (outcome_vector 참고).
## expose_eff = min(노출, 적 고정 방어): 엔진은 max(0, 방어 - 노출) 만 쓰므로 방어를 넘는 노출은 효과가 없다.
## expose_eff·burn·curse(STATUS_DIMS)는 다음 턴으로 이어질 때만 의미가 있다. 전투가 이번 턴에 끝난 쪽은 0 으로 두고,
## 두 계획 중 하나라도 전투를 끝냈으면 이 세 축은 비교하지 않는다 (이긴 계획이 "남은 화상이 없어서" 상충으로 분류되는 것을 막는다).
const STATUS_DIMS := ["expose_eff", "burn", "curse"]
const DIMS := ["victory", "not_defeat", "enemy_hp_loss", "player_hp", "expose_eff", "burn", "curse"]


## 이 손패에서 합법인 융합 레시피 id 목록 (정렬, 중복 없음).
## 판정은 TurnPlan.can_fuse(): 서로 다른 손패 두 장을 슬롯 0·1 에 순서대로 놓았을 때 융합 가능한가.
static func fuse_opportunities(data, hand: Array) -> Array:
	var found := {}
	for i in hand.size():
		for j in hand.size():
			if i == j:
				continue
			var p = TurnPlan.new(4)
			p.add_card(i)
			p.add_card(j)
			if p.can_fuse(0, data, hand):
				found[Metrics.recipe_id(p.fusion_recipe(0, data, hand))] = true
	var out: Array = found.keys()
	out.sort()
	return out


## 실행 결과에서 실제로 발동한 플레이어 행동: [[슬롯, 종류(card|fusion|guard), id, 피해]].
## 융합은 두 번째 슬롯에서 1회만 나온다. 전투가 먼저 끝나 실행되지 않은 슬롯은 나오지 않는다.
static func executed_actions(res: Dictionary) -> Array:
	var out: Array = []
	for e in res["events"]:
		if e["type"] == "player" and e["kind"] in ["card", "fusion", "guard"]:
			out.append([int(e["slot"]), String(e["kind"]), String(e["id"]), int(e["damage"])])
	return out


# ---------------------------------------------------------------- 턴 기록 → 상태·계획 복원

## to_dict() 기록(JSON 을 거쳐 숫자가 float 가 된 것 포함)에서 BattleState 복원.
static func state_from_dict(d: Dictionary):
	var s = BattleState.new()
	for k in s.to_dict().keys():
		if not d.has(k):
			continue
		var cur = s.get(k)
		var v = d[k]
		if cur is int:
			s.set(k, int(v))
		elif cur is Dictionary:
			var nd := {}
			for kk in v.keys():
				nd[kk] = int(v[kk]) if (v[kk] is float or v[kk] is int) else v[kk]
			s.set(k, nd)
		elif cur is Array:
			s.set(k, v.duplicate())
		else:
			s.set(k, v)
	return s


## 계획 기록({"s": [...], "f": [...]}) → TurnPlan. 융합이 현재 규칙에서 불법이면 null.
static func plan_from_record(data, rec: Dictionary, hand: Array):
	var p = TurnPlan.new(rec["s"].size())
	for i in rec["s"].size():
		var sl: Array = rec["s"][i]
		if sl[0] == "c":
			p.slots[i] = {"kind": TurnPlan.CARD, "hand": int(sl[1])}
		elif sl[0] == "g":
			p.slots[i] = {"kind": TurnPlan.GUARD, "hand": -1}
	for f in rec["f"]:
		if not p.fuse(int(f[0]), data, hand):
			return null
	return p


## 계획 합법성: 슬롯 수 = 규칙의 슬롯 예산, 손패 인덱스 범위·중복 없음, 융합은 겹치지 않고 can_fuse 기준으로 가능.
static func plan_legal(data, plan, hand: Array) -> bool:
	if plan.slot_count != int(data.rules["slots"]) or plan.slots.size() != plan.slot_count:
		return false
	var used := {}
	for sl in plan.slots:
		if sl["kind"] == TurnPlan.CARD:
			var h := int(sl["hand"])
			if h < 0 or h >= hand.size() or used.has(h):
				return false
			used[h] = true
	var chk = plan.copy()
	chk.fusions = []
	for f in plan.fusions:
		if not chk.fuse(int(f), data, hand):
			return false
	return true


# ---------------------------------------------------------------- 결과 벡터와 우열 판정

static func outcome_vector(res: Dictionary) -> Dictionary:
	var sm: Dictionary = res["summary"]
	var fin = res["final"]
	var going: bool = sm["outcome"] == "ongoing"
	return {
		"ongoing": 1 if going else 0,
		"victory": 1 if sm["outcome"] == "victory" else 0,
		"not_defeat": 0 if sm["outcome"] == "defeat" else 1,
		"enemy_hp_loss": int(sm["enemy_hp_before"]) - int(sm["enemy_hp_after"]),
		"player_hp": int(sm["player_hp_after"]),
		"expose_eff": mini(int(fin.expose), int(fin.enemy_armor)) if going else 0,
		"burn": int(fin.burn) if going else 0, "curse": int(fin.curse) if going else 0,
	}


## 비교 로그용 상세: 결과 벡터 + 판정에 쓰지 않는 참고 값(남은 방어는 턴 종료에 사라진다).
static func outcome_detail(res: Dictionary) -> Dictionary:
	var sm: Dictionary = res["summary"]
	var d := outcome_vector(res)
	d["outcome"] = sm["outcome"]
	d["expose_raw"] = int(res["final"].expose)
	d["enemy_hp_after"] = int(sm["enemy_hp_after"])
	d["player_hp_change"] = int(sm["player_hp_after"]) - int(sm["player_hp_before"])
	d["dealt"] = int(sm["dealt"])
	d["taken"] = int(sm["taken"])
	d["healed"] = int(sm["healed"])
	d["guard_gained"] = int(sm["guard_gained"])
	d["guard_left_unused"] = int(sm["guard_left"])
	d["extra_damage"] = int(sm["extra_damage"])
	return d


## 후보(cand) 를 기준(ref) 과 비교. 모든 축에서 ref 이상이고 한 축 이상에서 크면 "dominates",
## 모든 축에서 ref 이하이고 한 축 이상에서 작으면 "dominated", 전부 같으면 "equal", 섞이면 "tradeoff".
static func classify(cand: Dictionary, ref: Dictionary) -> String:
	var better := 0
	var worse := 0
	var both_going: bool = int(cand["ongoing"]) == 1 and int(ref["ongoing"]) == 1
	for k in DIMS:
		if k in STATUS_DIMS and not both_going:
			continue
		if int(cand[k]) > int(ref[k]):
			better += 1
		elif int(cand[k]) < int(ref[k]):
			worse += 1
	if better == 0 and worse == 0:
		return "equal"
	if worse == 0:
		return "dominates"
	if better == 0:
		return "dominated"
	return "tradeoff"


## 두 계획을 같은 상태의 독립 복사본에서 평가. 원본 상태가 바뀌지 않았는지도 함께 돌려준다.
static func evaluate_pair(data, state, plan_a, plan_b) -> Dictionary:
	var before := JSON.stringify(state.to_dict())
	var ra: Dictionary = BattleEngine.resolve_turn(data, state.copy(), plan_a)
	var rb: Dictionary = BattleEngine.resolve_turn(data, state.copy(), plan_b)
	return {"a": outcome_detail(ra), "b": outcome_detail(rb),
		"class_b_vs_a": classify(outcome_vector(rb), outcome_vector(ra)),
		"state_unchanged": JSON.stringify(state.to_dict()) == before}
