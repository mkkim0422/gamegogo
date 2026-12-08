extends SceneTree
## 게임성 실험 자동 시뮬레이션 (안전성·밸런스 검사용 — 재미의 근거가 아니다).
## 실행: godot --headless --path . --script res://tests/sim_exp.gd -- --variant=A --policy=greedy --from=0 --to=200 --out=captures/sim
##   variant: A(현행) / B(공명) / C_water_light / C_dark_water / C_wind_dark / E(골렘 갑옷 균열)
##   policy : simple(앞의 4장, 가능한 융합) / greedy(피해 우선 탐색) / survival(피해 회피 우선 탐색)
## 같은 시드 = 같은 지도·같은 경로 선택·같은 보상 추첨. 달라지는 것은 실험 규칙뿐이다.
## P0-02 지표 계측(기본 꺼짐): --metrics=1 을 붙이면 각 회차 행에 "p0_02" 카운터가 추가되고,
##   같은 폴더에 <이름>.turns.jsonl(턴별 손패·제출 계획·대조 계획)과 <이름>.meta.json(카드·융합·적 id 목록)을 쓴다.
##   예: -- --variant=A --policy=greedy --from=0 --to=60 --out=captures/sim_p0_02/raw --metrics=1
##   계측은 상태를 읽기만 하고 회차·전투 RNG 를 쓰지 않는다 (정의: tests/sim_metrics_p0_02.gd).
## P0-03 감사 계측(기본 꺼짐, --metrics=1 과 함께만 동작): --audit=1 을 붙이면
##   턴 기록에 "state"(제출 직전 BattleState.to_dict), "fuse_opp"(TurnPlan.can_fuse 기준 합법 융합 id),
##   "exec"(실제 발동한 행동 [슬롯, 종류, id, 피해]), "after"(턴 뒤 전투 결과) 가 추가되고,
##   회차 행에 "p0_03"(보상 후보 제시·선택 횟수), meta 에 deal_pool·배분 제외 효과가 추가된다.
##   --audit 가 없으면 --metrics=1 의 출력 필드는 P0-02 와 같다 (정의: tests/sim_audit_p0_03.gd).
## P0-04 (--metrics=1 에 포함, 읽기 전용): 회차 행에 "p0_04" 가 추가된다 —
##   reward_screens / reward_offered / reward_taken (보상 화면의 후보 제시·선택. 자동 정책은 항상 첫 후보),
##   max_turn_heal (한 턴 summary.healed 의 최대), relic_triggers / aux_triggers (유물 id 별 기존 효과·보조 효과 발동 횟수).
##   meta 에 relic_ids(유물 30종 id), growth_relic_ids(성장 유물 정의 id) 가 추가된다. 기존 필드는 바뀌지 않는다.
##   variant D_relics_add = 추가형(growth_relics_add). 알 수 없는 variant·거부된 실험 설정은 종료 코드 1.
## P0-05: variant F_roles_6_4 = fusion_roles 와 같은 화염 폭풍(fire_wind) 피해 44 에 공격 감소만 6/4(일반·정예/보스).
##   data/experiments.json 은 바꾸지 않는다. 이 실행의 GameData 인스턴스 하나에서만 exp_def 값을 덮어쓴다(DEF_OVERRIDES, make_data).
##   덮어쓸 자리가 없거나 적용 뒤 실효 레시피가 기대와 다르면 종료 코드 1. --metrics=1 의 meta 에 "effective_fusions"(실효 레시피 수치),
##   "def_overrides"(이 변형이 덮어쓴 값. 없으면 {}) 가 추가된다. 회차 행·턴 기록의 필드는 바뀌지 않는다.
## P0-06: --reward-policy=first|random|build_fit (전투 정책 --policy 와 독립. 정의·적용 범위: tests/sim_reward_p0_06.gd).
##   생략하면 first 로 동작하고 파일명·JSONL 필드·meta 는 이전과 완전히 같다 (기존 호출 호환).
##   옵션을 명시하면 파일명이 <변형>__<전투 정책>__<보상 정책>__<from>_<to> 가 되고, 회차 행에 "reward_policy" 와
##   "p0_06"({"screens": [{"phase", "layer", "offered"(제시 순서 그대로), "taken", "slot", "applied"(정책 적용 화면인가)}], "errors": []}) 이 추가된다.
##   screens 에는 take_reward_relic() 이 성공한 선택만 들어간다. 실패는 errors 에만 남는다. meta 에는 reward_policy·적용 범위·build_fit 설정이 추가된다.
##   정책은 전투 보상(phase "reward")에만 적용한다. 시작 유물·보물은 기존대로 첫 후보. 알 수 없는 보상 정책은 종료 코드 1.
##   random 은 회차 시드로 초기화한 보상 선택 전용 RNG 만 쓴다 (GameRun.rng·전투 RNG 에 접근하지 않는다).

const GameData = preload("res://scripts/core/game_data.gd")
const GameRun = preload("res://scripts/core/game_run.gd")
const BattleEngine = preload("res://scripts/core/battle_engine.gd")
const AutoPlayer = preload("res://scripts/core/auto_player.gd")
const TurnPlan = preload("res://scripts/core/turn_plan.gd")
const Metrics = preload("res://tests/sim_metrics_p0_02.gd")
const Audit = preload("res://tests/sim_audit_p0_03.gd")
const RewardPolicy = preload("res://tests/sim_reward_p0_06.gd")

const VARIANTS := {
	"A": {},
	"B": {"resonance": true},
	"C_water_light": {"recipe": "water_light"},
	"C_dark_water": {"recipe": "dark_water"},
	"C_wind_dark": {"recipe": "wind_dark"},
	"E": {"golem_break": true},
	"F_roles": {"fusion_roles": true},
	"F_roles_6_4": {"fusion_roles": true},
	"D_relics": {"growth_relics": true},
	"D_relics_add": {"growth_relics_add": true},
	"D_rewards": {"growth_rewards": true},
	"D_combined": {"fusion_roles": true, "growth_relics": true, "growth_rewards": true},
	"G_card_roles": {"card_roles": true},
}

## 변형별 실험 정의 덮어쓰기 (실행용 GameData 인스턴스의 exp_def 에만 적용. JSON 파일은 그대로).
## {변형: {실험 키: {대상 id: {필드: 값}}}} — 대상과 필드는 exp_def 에 이미 있어야 한다 (새 필드를 만들지 않는다).
const DEF_OVERRIDES := {
	"F_roles_6_4": {"fusion_roles": {"fire_wind": {"attack_reduce": 6, "attack_reduce_boss": 4}}},
}
static var make_error := ""


## 변형 하나를 위한 새 GameData. 항상 새 인스턴스를 만들므로 다른 변형(A, F_roles)에 덮어쓴 값이 남지 않는다.
## 실패(알 수 없는 변형, 로드 실패, 덮어쓸 자리 없음, 실험 설정 거부, 적용 결과 불일치) 시 null + make_error.
static func make_data(variant: String):
	make_error = ""
	if not VARIANTS.has(variant):
		make_error = "unknown variant: " + variant
		return null
	var d = GameData.new()
	if not d.load_all("res://"):
		make_error = "data load failed: " + str(d.load_errors)
		return null
	var ov: Dictionary = DEF_OVERRIDES.get(variant, {})
	for exp_key in ov:
		if not (d.exp_def.get(exp_key) is Dictionary):
			make_error = "override target missing: exp_def.%s" % exp_key
			return null
		for target in ov[exp_key]:
			if not (d.exp_def[exp_key].get(target) is Dictionary):
				make_error = "override target missing: exp_def.%s.%s" % [exp_key, target]
				return null
			var def: Dictionary = d.exp_def[exp_key][target]
			for field in ov[exp_key][target]:
				if not def.has(field):
					make_error = "override field missing: exp_def.%s.%s.%s" % [exp_key, target, field]
					return null
				# 기존 값과 같은 숫자 형(JSON 에서 읽은 값은 float)으로 넣는다.
				var v = ov[exp_key][target][field]
				def[field] = float(v) if def[field] is float else int(v)
	if not d.set_experiments(VARIANTS[variant]):
		make_error = "experiment config rejected: " + d.exp_error
		return null
	# 적용 확인: 덮어쓴 값이 실효 레시피(fusions)에 그대로 들어갔는가.
	for exp_key in ov:
		if exp_key != "fusion_roles":
			continue
		for target in ov[exp_key]:
			var hit := false
			for f in d.fusions:
				if Metrics.recipe_id(f) != target:
					continue
				hit = true
				for field in ov[exp_key][target]:
					if not f.has(field) or int(f[field]) != int(ov[exp_key][target][field]):
						make_error = "override not effective: %s.%s" % [target, field]
						return null
			if not hit:
				make_error = "override recipe not loaded: " + target
				return null
	return d


## 실효 레시피 수치 (meta 기록·검사용): {레시피 id: {"ko", "value", "attack_reduce"(없으면 null), "attack_reduce_boss"(없으면 null)}}
static func effective_fusions(d) -> Dictionary:
	var out := {}
	for f in d.fusions:
		out[Metrics.recipe_id(f)] = {"ko": String(f.get("ko", "")), "value": int(f["value"]),
			"attack_reduce": int(f["attack_reduce"]) if f.has("attack_reduce") else null,
			"attack_reduce_boss": int(f["attack_reduce_boss"]) if f.has("attack_reduce_boss") else null}
	return out


var data
var metrics_on := false
var audit_on := false
var turn_log: FileAccess = null
var cur_variant := ""
var reward_explicit := false   # --reward-policy 를 명시했는가 (명시했을 때만 P0-06 필드·파일명을 쓴다)


func _init() -> void:
	var variant := "A"
	var policy := "greedy"
	var s0 := 0
	var s1 := 200
	var out := "captures/sim"
	var reward_policy := RewardPolicy.DEFAULT_POLICY
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--variant="): variant = a.substr(10)
		elif a.begins_with("--policy="): policy = a.substr(9)
		elif a.begins_with("--from="): s0 = int(a.substr(7))
		elif a.begins_with("--to="): s1 = int(a.substr(5))
		elif a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--metrics="): metrics_on = a.substr(10) in ["1", "true", "on"]
		elif a.begins_with("--audit="): audit_on = a.substr(8) in ["1", "true", "on"]
		elif a.begins_with("--reward-policy="):
			reward_policy = a.substr(16)
			reward_explicit = true
	audit_on = audit_on and metrics_on
	if not RewardPolicy.is_valid(reward_policy):
		print("unknown reward policy: %s (first|random|build_fit)" % reward_policy)
		quit(1)
		return
	data = make_data(variant)   # 변형마다 새 인스턴스 (덮어쓰기 포함). 실패하면 실행하지 않는다.
	if data == null:
		print(make_error)
		quit(1)
		return
	var base_fusions: Array = Metrics.base_fusion_ids(data)   # 기존 융합 id (a_b 는 실험 설정과 무관하게 같다)
	cur_variant = variant
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out))
	var stem := "res://%s/%s__%s__%d_%d" % [out, variant, policy, s0, s1]
	if reward_explicit:
		stem = "res://%s/%s__%s__%s__%d_%d" % [out, variant, policy, reward_policy, s0, s1]
	var f := FileAccess.open(stem + ".jsonl", FileAccess.WRITE)
	if metrics_on:
		var card_ids: Array = []
		for c in data.cards:
			card_ids.append(c["id"])
		var enemy_ids: Array = []
		for e in data.enemies:
			enemy_ids.append(e["id"])
		enemy_ids.sort()
		var mf := FileAccess.open(stem + ".meta.json", FileAccess.WRITE)
		var meta := {"variant": variant, "policy": policy, "from": s0, "to": s1,
			"card_ids": card_ids, "base_fusion_ids": base_fusions, "enemy_ids_sorted": enemy_ids,
			"experiments": data.exp, "strategy_search": Metrics.policy_uses_search(policy)}
		var relic_ids: Array = []
		for rl in data.relics:
			relic_ids.append(rl["id"])
		meta["relic_ids"] = relic_ids
		meta["growth_relic_ids"] = data.exp_def.get("growth_relics", {}).keys()
		meta["effective_fusions"] = effective_fusions(data)
		meta["def_overrides"] = DEF_OVERRIDES.get(variant, {})
		if reward_explicit:
			meta["reward_policy"] = reward_policy
			meta["reward_policy_scope"] = {"applied_phases": RewardPolicy.APPLIED_PHASES, "first_candidate_phases": ["start_relic", "treasure"],
				"not_taken_phases": ["victory"], "rng": "RandomNumberGenerator seed = run_seed * 104729 + 6007 (reward choice only)"}
			meta["build_fit_config"] = RewardPolicy.config_of(data)
		if audit_on:
			var card_info := {}
			for c in data.cards:
				card_info[c["id"]] = {"element": c["element"], "effect": c["effect"], "value": int(c["value"])}
				if c.has("expose"):
					card_info[c["id"]]["expose"] = int(c["expose"])
			var pairs := {}
			for fu in data.fusions:
				pairs[Metrics.recipe_id(fu)] = {"a": fu["a"], "b": fu["b"], "element": fu["element"], "effect": fu["effect"], "value": int(fu["value"])}
			meta["audit"] = true
			meta["deal_pool"] = data.deal_pool.duplicate()
			meta["deal_excluded_effects"] = Array(GameData.DEAL_EXCLUDED_EFFECTS)
			meta["card_info"] = card_info
			meta["fusion_pairs"] = pairs
		mf.store_string(JSON.stringify(meta, " "))
		mf.close()
		turn_log = FileAccess.open(stem + ".turns.jsonl", FileAccess.WRITE)
	for sd in range(s0, s1):
		var t0 := Time.get_ticks_msec()
		var r := _run(sd, policy, reward_policy)
		r["variant"] = variant
		r["policy"] = policy
		r["seed"] = sd
		if reward_explicit:
			r["reward_policy"] = reward_policy
		r["ms"] = Time.get_ticks_msec() - t0
		f.store_line(JSON.stringify(r))
	f.close()
	if turn_log != null:
		turn_log.close()
	quit(0)


func _plan_for(s, policy: String):
	# 정책 본문은 Metrics.plan_for_state 로 옮겼다 (내용 동일). 대조 평가가 같은 함수를 쓰게 하기 위함.
	return Metrics.plan_for_state(data, s.state, policy)


func _bump(d: Dictionary, k: String, n := 1) -> void:
	d[k] = int(d.get(k, 0)) + n


## P0-03: 보상 화면 1회의 후보 제시·선택 기록.
## P0-06: a 에 "screens" 가 있으면(P0-06 기록) 카운터 대신 화면 1개의 제시 순서·획득 id·칸 번호를 남긴다 (info = phase·layer·slot·applied).
func _note_reward(a: Dictionary, offered: Array, taken: String, info: Dictionary = {}) -> void:
	if a.has("screens"):
		var rec := {"offered": offered.duplicate(), "taken": taken}
		rec.merge(info)
		a["screens"].append(rec)
		return
	a["reward_screens"] += 1
	for id in offered:
		_bump(a["reward_offered"], id)
	_bump(a["reward_taken"], taken)


## 보상 화면 1개 처리: 정책으로 칸을 고르고 기존 GameRun.take_reward_relic() 으로 적용한다. 후보가 없으면 아무것도 하지 않는다(난수도 뽑지 않는다).
## 전투 보상(phase "reward")에만 reward_policy 를 적용하고, 시작 유물·보물은 기존대로 첫 후보.
func _take_reward(g, st: Dictionary, reward_policy: String, reward_rng: RandomNumberGenerator, reward_cfg: Dictionary) -> void:
	var ch: Array = g.pending.get("relic_choices", [])
	if ch.is_empty():
		return
	var applied: bool = String(g.phase) in RewardPolicy.APPLIED_PHASES
	var slot := 0
	if applied:
		slot = RewardPolicy.choose_for_run(reward_policy, g, reward_rng, reward_cfg)
	var offered: Array = ch.duplicate()   # take_reward_relic 이 pending 후보를 비우므로 먼저 복사 (순서 그대로)
	var info := {"phase": String(g.phase), "layer": int(g.layer), "slot": slot, "applied": applied}
	if slot < 0 or slot >= offered.size():
		if st.has("p0_06"):
			st["p0_06"]["errors"].append({"phase": info["phase"], "layer": info["layer"], "offered": offered, "slot": slot, "reason": "bad_slot"})
		return
	var id: String = offered[slot]
	if audit_on:
		_note_reward(st["p0_03"], offered, id)
	if metrics_on:
		_note_reward(st["p0_04"], offered, id)
	var ok: bool = g.take_reward_relic(id)
	if st.has("p0_06"):
		if ok:
			_note_reward(st["p0_06"], offered, id, info)
		else:
			st["p0_06"]["errors"].append({"phase": info["phase"], "layer": info["layer"], "offered": offered, "slot": slot, "taken": id, "reason": "take_failed"})


func _run(seed_in: int, policy: String, reward_policy: String = RewardPolicy.DEFAULT_POLICY) -> Dictionary:
	var g = GameRun.new(data)
	g.start(seed_in, {})
	var pick := RandomNumberGenerator.new()
	pick.seed = seed_in * 7919 + 13
	var reward_rng: RandomNumberGenerator = RewardPolicy.make_rng(seed_in)   # 보상 선택 전용 (회차마다 새로 초기화)
	var reward_cfg: Dictionary = RewardPolicy.config_of(data)
	var st := {"turns": 0, "battles": 0, "cards": {}, "fusions": {}, "reso": {}, "reso_turns": {}, "ind_actions": 0, "fusion_actions": 0,
		"guard_actions": 0, "new_opp": 0, "new_used": 0, "dealt": 0, "taken": 0, "healed": 0, "guard_gained": 0,
		"break": 0, "boss_reached": 0, "boss_turns": 0, "death_enemy": "", "death_floor": -1, "max_hit": 0}
	if reward_explicit:
		st["p0_06"] = {"screens": [], "errors": []}
	var m: Dictionary = {}
	var seq := 0
	var battle_no := 0
	if metrics_on:
		m = Metrics.new_counters(data, policy)
		st["p0_02"] = m
		st["p0_04"] = {"reward_offered": {}, "reward_taken": {}, "reward_screens": 0, "max_turn_heal": 0, "relic_triggers": {}, "aux_triggers": {}}
		if audit_on:
			st["p0_03"] = {"reward_offered": {}, "reward_taken": {}, "reward_screens": 0}
	var rec: Dictionary = {}
	for r in data.exp_def.get("recipes", []):
		if r["id"] == data.exp["recipe"]:
			rec = r
	var guard := 0
	while not (g.phase in ["victory", "defeat"]) and guard < 300:
		guard += 1
		match g.phase:
			"start_relic":
				_take_reward(g, st, reward_policy, reward_rng, reward_cfg)
				g.leave_node()
			"map":
				var av: Array = g.available_nodes()
				if av.is_empty():
					break
				g.enter(av[pick.randi_range(0, av.size() - 1)])
			"battle":
				var s = g.make_battle()
				var boss: bool = s.state.enemy_tier == "boss"
				if boss:
					st["boss_reached"] = 1
				var t := 0
				battle_no += 1
				while s.state.outcome == "ongoing" and t < 60:
					if not rec.is_empty():
						var ia := -1
						var ok := false
						for i in s.state.hand.size():
							if data.card_by_id[s.state.hand[i]]["element"] == rec["a"]:
								ia = i
								for j in s.state.hand.size():
									if j != i and data.card_by_id[s.state.hand[j]]["element"] == rec["b"]:
										ok = true
						if ok and ia >= 0:
							st["new_opp"] += 1
					s.plan = _plan_for(s, policy)
					if s.plan.filled_count() == 0:
						s.plan.add_guard()
					var row: Dictionary = {}
					if metrics_on:
						# 제출 직전의 최종 손패·계획 (이 시뮬은 재배분을 쓰지 않는다. 쓰더라도 이 시점은 재배분 후다).
						row = Metrics.record_turn(m, data, s.state, s.plan, policy, seq)
						row["variant"] = cur_variant
						row["policy"] = policy
						row["seed"] = seed_in
						row["battle"] = battle_no
						if audit_on:
							row["state"] = s.state.to_dict()
							row["fuse_opp"] = Audit.fuse_opportunities(data, s.state.hand)
						seq += 1
					var rs: Dictionary = BattleEngine.resonance_of(data, s.plan, s.state.hand)
					if not rs.is_empty():
						_bump(st["reso_turns"], rs["type"])
					var res: Dictionary = s.execute()
					if metrics_on:
						if audit_on:
							row["exec"] = Audit.executed_actions(res)
							row["after"] = String(res["summary"]["outcome"])
						turn_log.store_line(JSON.stringify(row))
					if metrics_on:
						st["p0_04"]["max_turn_heal"] = maxi(int(st["p0_04"]["max_turn_heal"]), int(res["summary"]["healed"]))
						for e in res["events"]:
							for id in e.get("relics", []):
								_bump(st["p0_04"]["relic_triggers"], id)
							for id in e.get("aux_relics", []):
								_bump(st["p0_04"]["aux_triggers"], id)
					for e in res["events"]:
						if e["type"] == "player":
							match e["kind"]:
								"card":
									st["ind_actions"] += 1
									_bump(st["cards"], e["id"])
								"fusion":
									st["fusion_actions"] += 1
									_bump(st["fusions"], e["id"])
									if not rec.is_empty() and e["id"] == rec["id"]:
										st["new_used"] += 1
								"guard":
									st["guard_actions"] += 1
							if e.has("resonance"):
								_bump(st["reso"], e["resonance"]["type"])
							st["max_hit"] = maxi(st["max_hit"], int(e["damage"]))
						elif e["type"] == "armor_break":
							st["break"] += 1
					var sm: Dictionary = res["summary"]
					st["dealt"] += int(sm["dealt"])
					st["taken"] += int(sm["taken"])
					st["healed"] += int(sm["healed"])
					st["guard_gained"] += int(sm["guard_gained"])
					t += 1
				st["turns"] += t
				if boss:
					st["boss_turns"] = t
				if s.state.outcome == "ongoing":
					st["outcome"] = "timeout"
					return st
				if s.state.outcome == "defeat":
					st["death_enemy"] = s.state.enemy_id
					st["death_floor"] = g.layer
				else:
					st["battles"] += 1
				g.finish_battle(s)
			"reward", "treasure":
				_take_reward(g, st, reward_policy, reward_rng, reward_cfg)
				g.leave_node()
			"shop":
				if g.hp < 70:
					g.buy("heal")
				for id in g.pending["relics"]:
					g.buy("relic", id)
				for id in g.pending["upgrades"]:
					g.buy("upgrade", id)
				g.leave_node()
			"rest":
				g.do_rest()
				g.leave_node()
			"event":
				var e2: Dictionary = g.current_event()
				for i in range(e2["choices"].size() - 1, -1, -1):
					if g.can_choose(i):
						g.choose_event(i)
						break
				g.leave_node()
	st["outcome"] = g.phase
	st["hp_end"] = g.hp
	st["relics"] = g.relics.size()
	st["relic_ids"] = g.relics.duplicate()
	return st
