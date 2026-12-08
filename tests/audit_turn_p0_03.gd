extends SceneTree
## P0-03: 고정 상태 단일 턴 계획 비교 (조건부 열등 관계 재현).
## sim_exp.gd --metrics=1 --audit=1 이 남긴 턴 기록(제출 직전 상태·손패·제출 계획)을 읽어,
## 같은 상태에서 "실제 제출 계획" 과 "한 군데만 바꾼 대체 계획" 을 BattleEngine.resolve_turn() 으로 평가한다.
## 점수(AutoPlayer.best_plan 의 가중합)는 쓰지 않고 결과 축별 우열(Audit.classify)만 본다.
##
## 실행: godot --headless --path . --script res://tests/audit_turn_p0_03.gd -- --src=A --policy=greedy --rules=A
##   --src   : 턴 기록을 만든 변형 (상태·손패·제출 계획의 출처)
##   --rules : 평가에 쓰는 규칙 (A = 현행, F_roles = fusion_roles, G_card_roles = card_roles). 상태·계획은 그대로 두고 규칙만 바꾼다.
##   --in / --out / --range : 기본 captures/sim_p0_03/raw, captures/sim_p0_03/turn_cmp, 0_60
## 출력: <out>/<src>__<policy>__rules_<rules>.json (집계), .examples.jsonl (사례 로그)
##
## 비교 종류 (전부 "대체 계획 vs 실제 계획". dominated = 대체 계획이 모든 축에서 같거나 나쁘고 한 축 이상 나쁨):
##  sub      손패에 있었지만 제출하지 않은 카드 X 를, 실제 계획의 융합되지 않은 슬롯 1칸(카드 Y / 기본 방어 / 빈 칸)에 대신 넣는다.
##  guard    실제 계획에서 개별 사용한 카드 X 의 슬롯을 기본 방어로 바꾼다.
##  unfuse   실제 계획의 융합 F 를 풀어 같은 두 장을 같은 슬롯에서 개별 사용한다.
##  reverse  실제 계획의 융합 F 의 두 슬롯 순서를 바꿔 다른 레시피 F' 가 되면 그것과 비교한다.
##  force    손패로 합법(TurnPlan.can_fuse)이지만 제출하지 않은 융합 F 를 슬롯 (i, i+1) 에 넣은 계획들 중 가장 나은 판정.

const GameData = preload("res://scripts/core/game_data.gd")
const BattleEngine = preload("res://scripts/core/battle_engine.gd")
const BattleState = preload("res://scripts/core/battle_state.gd")
const TurnPlan = preload("res://scripts/core/turn_plan.gd")
const Metrics = preload("res://tests/sim_metrics_p0_02.gd")
const Audit = preload("res://tests/sim_audit_p0_03.gd")

const RULES := {"A": {}, "F_roles": {"fusion_roles": true}, "G_card_roles": {"card_roles": true}}
const CLASSES := ["dominated", "equal", "tradeoff", "dominates"]
const EXAMPLES_PER_KEY := 2

var data
var out := {}
var examples: Array = []
var example_count := {}
var cur_row: Dictionary = {}
var cur_state
var unchanged_fail := 0
var illegal_pairs := 0
var pair_count := 0


func _init() -> void:
	var src := "A"
	var policy := "greedy"
	var rules := "A"
	var in_dir := "captures/sim_p0_03/raw"
	var out_dir := "captures/sim_p0_03/turn_cmp"
	var rng := "0_60"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--src="): src = a.substr(6)
		elif a.begins_with("--policy="): policy = a.substr(9)
		elif a.begins_with("--rules="): rules = a.substr(8)
		elif a.begins_with("--in="): in_dir = a.substr(5)
		elif a.begins_with("--out="): out_dir = a.substr(6)
		elif a.begins_with("--range="): rng = a.substr(8)
	if not RULES.has(rules):
		print("ERROR: unknown rules ", rules)
		quit(2)
		return
	data = GameData.new()
	data.load_all("res://")
	data.set_experiments(RULES[rules])
	var path := "res://%s/%s__%s__%s.turns.jsonl" % [in_dir, src, policy, rng]
	if not FileAccess.file_exists(path):
		print("ERROR: no input ", path)
		quit(2)
		return
	out = {"task": "P0-03", "src_variant": src, "policy": policy, "rules": rules, "experiments": data.exp,
		"input": path.replace("res://", ""), "dims": Array(Audit.DIMS),
		"note": "대체 계획 vs 실제 제출 계획. 자동 정책이 고른 계획이 기준이므로 선택 편향이 있다 (탐색 정책은 가중합 점수 최대 계획을 냈다).",
		"copy_scope": _copy_scope_check(),
		"turns": 0, "turns_without_state": 0, "actual_illegal": 0,
		"replay": {"checked": 0, "match": 0, "mismatch": 0, "applies": src == rules},
		"cards": {}, "fusions": {}, "reverse": {}}
	for c in data.cards:
		out["cards"][c["id"]] = {"unpicked_in_hand": 0, "sub_pairs": 0, "sub": _zero(), "sub_turn_best": _zero(),
			"sub_vs": {}, "sub_by_enemy": {}, "sub_by_cond": {}, "picked_individual": 0, "guard_instead": _zero(), "guard_by_cond": {}}
	for fid in Metrics.base_fusion_ids(data):
		out["fusions"][fid] = {"in_plan": 0, "unfuse_instead": _zero(), "opp_not_in_plan": 0, "force_best": _zero(), "force_by_enemy": {}, "force_candidates": 0}
	var f := FileAccess.open(path, FileAccess.READ)
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line == "":
			continue
		var row: Dictionary = JSON.parse_string(line)
		out["turns"] += 1
		if not row.has("state"):
			out["turns_without_state"] += 1
			continue
		_turn(row, src == rules)
	f.close()
	out["pairs_evaluated"] = pair_count
	out["pairs_illegal_skipped"] = illegal_pairs
	out["state_changed_by_evaluation"] = unchanged_fail
	out["examples_logged"] = examples.size()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out_dir))
	var stem := "res://%s/%s__%s__rules_%s" % [out_dir, src, policy, rules]
	var jf := FileAccess.open(stem + ".json", FileAccess.WRITE)
	jf.store_string(JSON.stringify(out, " ", true))
	jf.close()
	var ef := FileAccess.open(stem + ".examples.jsonl", FileAccess.WRITE)
	for e in examples:
		ef.store_line(JSON.stringify(e))
	ef.close()
	print("turn_cmp %s/%s rules=%s turns=%d pairs=%d illegal_skipped=%d replay_match=%d mismatch=%d state_changed=%d copy_scope_ok=%s" % [
		src, policy, rules, out["turns"], pair_count, illegal_pairs, out["replay"]["match"], out["replay"]["mismatch"], unchanged_fail, str(out["copy_scope"]["ok"])])
	var bad: bool = unchanged_fail > 0 or not out["copy_scope"]["ok"] or (src == rules and out["replay"]["mismatch"] > 0) or out["turns_without_state"] > 0
	quit(1 if bad else 0)


func _zero() -> Dictionary:
	return {"dominated": 0, "equal": 0, "tradeoff": 0, "dominates": 0}


func _tally(d: Dictionary, key: String, cls: String) -> void:
	if not d.has(key):
		d[key] = _zero()
	d[key][cls] += 1


## BattleState.copy() 의 복사 범위 확인: 스크립트 변수 전부가 to_dict() 에 있고, 복사본의 배열·사전을 바꿔도 원본이 그대로인가.
func _copy_scope_check() -> Dictionary:
	var s = BattleState.new()
	var vars: Array = []
	for p in s.get_script().get_script_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			vars.append(String(p["name"]))
	vars.sort()
	var keys: Array = s.to_dict().keys()
	keys.sort()
	var missing: Array = []
	for v in vars:
		if not (v in keys):
			missing.append(v)
	s.hand = ["wave", "rock"]
	s.relics = ["stone_seal"]
	s.relic_used = {"x": true}
	s.upgrades = {"wave": 2}
	s.flags = {"break_turn": 3}
	s.player_hp = 50
	var before := JSON.stringify(s.to_dict())
	var c = s.copy()
	var same_values := JSON.stringify(c.to_dict()) == before
	c.hand.append("heal")
	c.relics.append("lantern")
	c.relic_used["y"] = true
	c.upgrades["wave"] = 9
	c.flags["break_turn"] = 7
	c.player_hp = 1
	var independent := JSON.stringify(s.to_dict()) == before
	return {"script_vars": vars, "to_dict_keys": keys, "vars_missing_from_copy": missing,
		"copy_equals_original": same_values, "original_unchanged_after_mutating_copy": independent,
		"container_values": "손패·유물은 문자열 배열, relic_used/upgrades/flags 는 값이 bool·정수인 1단 사전 → 얕은 duplicate() 로 독립",
		"ok": missing.is_empty() and vars.size() == keys.size() and same_values and independent}


func _slot_label(plan, hand: Array, i: int) -> String:
	var sl: Dictionary = plan.slots[i]
	if sl["kind"] == TurnPlan.CARD:
		return String(hand[sl["hand"]])
	return "(guard)" if sl["kind"] == TurnPlan.GUARD else "(empty)"


## 두 계획의 합법성 확인 후 독립 복사본에서 평가. 불법이면 "" 를 돌려준다.
func _compare(actual, cand, kind: String, key: String, info: Dictionary) -> String:
	var hand: Array = cur_state.hand
	if not Audit.plan_legal(data, actual, hand) or not Audit.plan_legal(data, cand, hand):
		illegal_pairs += 1
		return ""
	var r: Dictionary = Audit.evaluate_pair(data, cur_state, actual, cand)
	pair_count += 1
	if not r["state_unchanged"]:
		unchanged_fail += 1
	var cls: String = r["class_b_vs_a"]
	var ek := kind + "|" + key + "|" + cls
	var n := int(example_count.get(ek, 0))
	if n < EXAMPLES_PER_KEY:
		example_count[ek] = n + 1
		var st: Dictionary = cur_state.to_dict()
		examples.append({"kind": kind, "key": key, "class_alt_vs_actual": cls, "info": info,
			"src_variant": out["src_variant"], "policy": out["policy"], "rules": out["rules"],
			"seed": int(cur_row["seed"]), "battle": int(cur_row["battle"]), "seq": int(cur_row["seq"]),
			"both_legal": true, "slot_budget": int(data.rules["slots"]),
			"state": {"hand": st["hand"], "enemy_id": st["enemy_id"], "enemy_tier": st["enemy_tier"], "enemy_element": st["enemy_element"],
				"enemy_hp": st["enemy_hp"], "enemy_armor": st["enemy_armor"], "enemy_attack_bonus": st["enemy_attack_bonus"],
				"enemy_row": BattleEngine.enemy_row_for(data, cur_state),
				"player_hp": st["player_hp"], "player_max_hp": st["player_max_hp"], "guard": st["guard"], "turn": st["turn"],
				"expose": st["expose"], "burn": st["burn"], "curse": st["curse"], "relics": st["relics"], "upgrades": st["upgrades"]},
			"actual_plan": Metrics.plan_record(data, actual, hand), "alt_plan": Metrics.plan_record(data, cand, hand),
			"actual_result": r["a"], "alt_result": r["b"]})
	return cls


func _best(a: String, b: String) -> String:
	if a == "":
		return b
	return a if CLASSES.find(a) >= CLASSES.find(b) else b


func _turn(row: Dictionary, check_replay: bool) -> void:
	cur_row = row
	cur_state = Audit.state_from_dict(row["state"])
	var state = cur_state
	var hand: Array = state.hand
	var actual = Audit.plan_from_record(data, row["plan"], hand)
	if actual == null or not Audit.plan_legal(data, actual, hand):
		out["actual_illegal"] += 1
		return
	if check_replay:
		out["replay"]["checked"] += 1
		var res: Dictionary = BattleEngine.resolve_turn(data, state.copy(), actual)
		var got := JSON.stringify(Audit.executed_actions(res))
		var want_arr: Array = []
		for e in row.get("exec", []):
			want_arr.append([int(e[0]), String(e[1]), String(e[2]), int(e[3])])
		if got == JSON.stringify(want_arr) and String(res["summary"]["outcome"]) == String(row.get("after", "")):
			out["replay"]["match"] += 1
		else:
			out["replay"]["mismatch"] += 1
	var enemy_key := "%s|%s" % [state.enemy_id, state.enemy_tier]
	var armored := "armor>expose" if state.enemy_armor > state.expose else "armor<=expose"

	# --- sub: 제출하지 않은 손패 카드 X 를 융합되지 않은 슬롯 1칸에 대신 넣는다
	for h in hand.size():
		if actual.is_hand_used(h):
			continue
		var x: String = hand[h]
		var cx: Dictionary = out["cards"][x]
		cx["unpicked_in_hand"] += 1
		var cond := "%s,%s" % [armored, "x_weak" if data.is_weak(data.card_by_id[x]["element"], state.enemy_element) else "x_not_weak"]
		var best := ""
		for i in actual.slot_count:
			if actual.fusion_at(i) >= 0:
				continue
			var y := _slot_label(actual, hand, i)
			if y == x:
				continue
			var cand = actual.copy()
			cand.slots[i] = {"kind": TurnPlan.CARD, "hand": h}
			var cls := _compare(actual, cand, "sub", x + ">" + y, {"x": x, "replaces": y, "slot": i, "cond": cond})
			if cls == "":
				continue
			cx["sub_pairs"] += 1
			cx["sub"][cls] += 1
			_tally(cx["sub_vs"], y, cls)
			_tally(cx["sub_by_enemy"], enemy_key, cls)
			_tally(cx["sub_by_cond"], cond, cls)
			best = _best(best, cls)
		if best != "":
			cx["sub_turn_best"][best] += 1

	# --- guard: 개별 사용한 카드 X 의 슬롯을 기본 방어로
	for i in actual.slot_count:
		if actual.slots[i]["kind"] != TurnPlan.CARD or actual.fusion_at(i) >= 0:
			continue
		var x2: String = hand[actual.slots[i]["hand"]]
		var cand2 = actual.copy()
		cand2.slots[i] = {"kind": TurnPlan.GUARD, "hand": -1}
		var cls2 := _compare(actual, cand2, "guard", x2, {"x": x2, "slot": i, "cond": armored})
		if cls2 == "":
			continue
		out["cards"][x2]["picked_individual"] += 1
		out["cards"][x2]["guard_instead"][cls2] += 1
		_tally(out["cards"][x2]["guard_by_cond"], armored, cls2)

	# --- unfuse / reverse: 제출한 융합
	var in_plan := {}
	for f0 in actual.fusions:
		var fid := Metrics.recipe_id(actual.fusion_recipe(f0, data, hand))
		in_plan[fid] = true
		if not out["fusions"].has(fid):
			continue
		out["fusions"][fid]["in_plan"] += 1
		var un = actual.copy()
		un.unfuse(f0)
		var cls3 := _compare(actual, un, "unfuse", fid, {"fusion": fid, "slot": f0})
		if cls3 != "":
			out["fusions"][fid]["unfuse_instead"][cls3] += 1
		var rv = actual.copy()
		rv.unfuse(f0)
		var t = rv.slots[f0]
		rv.slots[f0] = rv.slots[f0 + 1]
		rv.slots[f0 + 1] = t
		if rv.fuse(f0, data, hand):
			var rid := Metrics.recipe_id(rv.fusion_recipe(f0, data, hand))
			if rid != fid:
				var cls4 := _compare(actual, rv, "reverse", fid + ">" + rid, {"from": fid, "to": rid, "slot": f0, "enemy": enemy_key})
				if cls4 != "":
					_tally(out["reverse"], fid + ">" + rid, cls4)

	# --- force: 합법이지만 제출하지 않은 융합 F 를 넣은 계획
	for fid2 in Audit.fuse_opportunities(data, hand):
		if in_plan.has(fid2) or not out["fusions"].has(fid2):
			continue
		var fo: Dictionary = out["fusions"][fid2]
		fo["opp_not_in_plan"] += 1
		var best2 := ""
		var seen_pairs := {}
		for ha in hand.size():
			for hb in hand.size():
				if ha == hb:
					continue
				var pk := "%s>%s" % [hand[ha], hand[hb]]
				if seen_pairs.has(pk):
					continue
				var probe = TurnPlan.new(actual.slot_count)
				probe.add_card(ha)
				probe.add_card(hb)
				if not probe.can_fuse(0, data, hand) or Metrics.recipe_id(probe.fusion_recipe(0, data, hand)) != fid2:
					continue
				seen_pairs[pk] = true
				for i2 in actual.slot_count - 1:
					var cand3 = _force_plan(actual, hand, ha, hb, i2)
					if cand3 == null:
						continue
					fo["force_candidates"] += 1
					var cls5 := _compare(actual, cand3, "force", fid2, {"fusion": fid2, "cards": pk, "slot": i2, "enemy": enemy_key})
					if cls5 != "":
						best2 = _best(best2, cls5)
		if best2 != "":
			fo["force_best"][best2] += 1
			_tally(fo["force_by_enemy"], enemy_key, best2)


## 실제 계획의 슬롯 (i, i+1) 에 손패 ha, hb 를 넣고 융합한 계획.
## 밀려난 카드는 ha/hb 가 있던 다른 슬롯으로 옮기고(없으면 기본 방어), 겹치지 않는 기존 융합은 가능하면 유지한다.
func _force_plan(actual, hand: Array, ha: int, hb: int, i: int):
	var cand = actual.copy()
	cand.fusions = []
	var displaced: Array = []
	for k in [i, i + 1]:
		var sl: Dictionary = cand.slots[k]
		if sl["kind"] == TurnPlan.CARD and sl["hand"] != ha and sl["hand"] != hb:
			displaced.append(int(sl["hand"]))
	cand.slots[i] = {"kind": TurnPlan.CARD, "hand": ha}
	cand.slots[i + 1] = {"kind": TurnPlan.CARD, "hand": hb}
	for k in cand.slot_count:
		if k == i or k == i + 1:
			continue
		var sl2: Dictionary = cand.slots[k]
		if sl2["kind"] == TurnPlan.CARD and (sl2["hand"] == ha or sl2["hand"] == hb):
			if displaced.is_empty():
				cand.slots[k] = {"kind": TurnPlan.GUARD, "hand": -1}
			else:
				cand.slots[k] = {"kind": TurnPlan.CARD, "hand": displaced.pop_front()}
	if not cand.fuse(i, data, hand):
		return null
	for f0 in actual.fusions:
		if f0 == i - 1 or f0 == i or f0 == i + 1:
			continue
		cand.fuse(f0, data, hand)
	return cand
