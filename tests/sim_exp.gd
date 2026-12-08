extends SceneTree
## 게임성 실험 자동 시뮬레이션 (안전성·밸런스 검사용 — 재미의 근거가 아니다).
## 실행: godot --headless --path . --script res://tests/sim_exp.gd -- --variant=A --policy=greedy --from=0 --to=200 --out=captures/sim
##   variant: A(현행) / B(공명) / C_water_light / C_dark_water / C_wind_dark / E(골렘 갑옷 균열)
##   policy : simple(앞의 4장, 가능한 융합) / greedy(피해 우선 탐색) / survival(피해 회피 우선 탐색)
## 같은 시드 = 같은 지도·같은 경로 선택·같은 보상 추첨. 달라지는 것은 실험 규칙뿐이다.

const GameData = preload("res://scripts/core/game_data.gd")
const GameRun = preload("res://scripts/core/game_run.gd")
const BattleEngine = preload("res://scripts/core/battle_engine.gd")
const AutoPlayer = preload("res://scripts/core/auto_player.gd")
const TurnPlan = preload("res://scripts/core/turn_plan.gd")

const VARIANTS := {
	"A": {},
	"B": {"resonance": true},
	"C_water_light": {"recipe": "water_light"},
	"C_dark_water": {"recipe": "dark_water"},
	"C_wind_dark": {"recipe": "wind_dark"},
	"E": {"golem_break": true},
	"F_roles": {"fusion_roles": true},
	"D_relics": {"growth_relics": true},
	"D_rewards": {"growth_rewards": true},
	"D_combined": {"fusion_roles": true, "growth_relics": true, "growth_rewards": true},
}

var data


func _init() -> void:
	var variant := "A"
	var policy := "greedy"
	var s0 := 0
	var s1 := 200
	var out := "captures/sim"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--variant="): variant = a.substr(10)
		elif a.begins_with("--policy="): policy = a.substr(9)
		elif a.begins_with("--from="): s0 = int(a.substr(7))
		elif a.begins_with("--to="): s1 = int(a.substr(5))
		elif a.begins_with("--out="): out = a.substr(6)
	data = GameData.new()
	data.load_all("res://")
	data.set_experiments(VARIANTS.get(variant, {}))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out))
	var f := FileAccess.open("res://%s/%s__%s__%d_%d.jsonl" % [out, variant, policy, s0, s1], FileAccess.WRITE)
	for sd in range(s0, s1):
		var t0 := Time.get_ticks_msec()
		var r := _run(sd, policy)
		r["variant"] = variant
		r["policy"] = policy
		r["seed"] = sd
		r["ms"] = Time.get_ticks_msec() - t0
		f.store_line(JSON.stringify(r))
	f.close()
	quit(0)


func _plan_for(s, policy: String):
	if policy == "simple":
		var p = TurnPlan.new(4)
		for i in 4:
			p.add_card(i)
		p.fuse(0, data, s.state.hand)
		p.fuse(2, data, s.state.hand)
		return p
	if policy == "survival":
		return AutoPlayer.best_plan(data, s.state, 4, 3.0, 1.5)
	return AutoPlayer.best_plan(data, s.state)


func _bump(d: Dictionary, k: String, n := 1) -> void:
	d[k] = int(d.get(k, 0)) + n


func _run(seed_in: int, policy: String) -> Dictionary:
	var g = GameRun.new(data)
	g.start(seed_in, {})
	var pick := RandomNumberGenerator.new()
	pick.seed = seed_in * 7919 + 13
	var st := {"turns": 0, "battles": 0, "cards": {}, "fusions": {}, "reso": {}, "reso_turns": {}, "ind_actions": 0, "fusion_actions": 0,
		"guard_actions": 0, "new_opp": 0, "new_used": 0, "dealt": 0, "taken": 0, "healed": 0, "guard_gained": 0,
		"break": 0, "boss_reached": 0, "boss_turns": 0, "death_enemy": "", "death_floor": -1, "max_hit": 0}
	var rec: Dictionary = {}
	for r in data.exp_def.get("recipes", []):
		if r["id"] == data.exp["recipe"]:
			rec = r
	var guard := 0
	while not (g.phase in ["victory", "defeat"]) and guard < 300:
		guard += 1
		match g.phase:
			"start_relic":
				g.take_reward_relic(g.pending["relic_choices"][0])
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
					var rs: Dictionary = BattleEngine.resonance_of(data, s.plan, s.state.hand)
					if not rs.is_empty():
						_bump(st["reso_turns"], rs["type"])
					var res: Dictionary = s.execute()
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
				var ch: Array = g.pending.get("relic_choices", [])
				if not ch.is_empty():
					g.take_reward_relic(ch[0])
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
