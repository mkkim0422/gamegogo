extends RefCounted
## 탐욕적 자동 플레이어 (개발용): 캡처 자동화와 밸런스 시뮬레이션에만 사용.
## 가능한 계획을 전부 resolve_turn 으로 평가 → 실제 규칙과 같은 계산.
## 빈 슬롯(대기)은 기본 방어보다 항상 나쁘거나 같으므로 후보에서 뺀다.

const TurnPlan = preload("res://scripts/core/turn_plan.gd")
const BattleEngine = preload("res://scripts/core/battle_engine.gd")

const FUSION_SETS := [[], [0], [1], [2], [0, 2]]


static func best_plan(data, state, slot_count := 4, w_taken := 1.3, w_healed := 0.8):
	var best = null
	var best_score := -INF
	var seen := {}
	var choices: Array = [-1]  # -1 = 기본 방어
	for h in state.hand.size():
		choices.append(h)
	var stack: Array = [[]]
	var seqs: Array = []
	while not stack.is_empty():
		var cur: Array = stack.pop_back()
		if cur.size() == slot_count:
			seqs.append(cur)
			continue
		for c in choices:
			if c >= 0 and c in cur:
				continue
			var nxt := cur.duplicate()
			nxt.append(c)
			stack.append(nxt)
	for seq in seqs:
		var key := ""
		for c in seq:
			key += ("G" if c < 0 else String(state.hand[c])) + ","
		if seen.has(key):
			continue
		seen[key] = true
		for fs in FUSION_SETS:
			var p = TurnPlan.new(slot_count)
			for c in seq:
				if c < 0:
					p.add_guard()
				else:
					p.add_card(c)
			var ok := true
			for f in fs:
				if not p.fuse(f, data, state.hand):
					ok = false
					break
			if not ok:
				continue
			var r := BattleEngine.resolve_turn(data, state, p)
			var sm: Dictionary = r["summary"]
			var score := float(sm["dealt"]) - w_taken * float(sm["taken"]) + w_healed * float(sm["healed"])
			if sm["outcome"] == "victory":
				score += 10000.0 + sm["player_hp_after"] * 10.0
			elif sm["outcome"] == "defeat":
				score -= 10000.0
			if score > best_score:
				best_score = score
				best = p
	return best
