extends SceneTree
## v1.0 통합 알파 자동 테스트 (신규 기능). 기존 1,110개 회귀는 tests/test_runner.gd (v0.2 고정 데이터) 가 담당.
## 실행: godot --headless --path . --script res://tests/test_v1.gd [-- --sim=N]

const GameData = preload("res://scripts/core/game_data.gd")
const BattleState = preload("res://scripts/core/battle_state.gd")
const TurnPlan = preload("res://scripts/core/turn_plan.gd")
const BattleEngine = preload("res://scripts/core/battle_engine.gd")
const RunState = preload("res://scripts/core/run_state.gd")
const AutoPlayer = preload("res://scripts/core/auto_player.gd")
const Dungeon = preload("res://scripts/core/dungeon.gd")
const GameRun = preload("res://scripts/core/game_run.gd")
const SaveManager = preload("res://scripts/core/save_manager.gd")

var data
var passed := 0
var failed := 0
var failures: Array = []
var _cur := ""
var rng := RandomNumberGenerator.new()


func _init() -> void:
	data = GameData.new()
	data.load_all("res://")
	rng.seed = 20261208
	for t in ["v01_data", "v02_cards_and_pool", "v03_fusions", "v04_weakness", "v05_status_burn", "v06_status_disrupt",
			"v07_status_fortify_curse", "v08_preview_equals_actual", "v09_block_move", "v10_relics_all_30",
			"v11_relic_limits", "v12_relic_deal_hooks", "v13_dungeon_maps", "v14_run_flow", "v15_shop",
			"v16_events_rest", "v17_save_roundtrip", "v18_save_corruption", "v19_elite_boss", "v20_no_softlock"]:
		_cur = t
		var before := failed
		call(t)
		print("%s  %s" % ["PASS" if failed == before else "FAIL", t])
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


func eq(a, b, msg: String) -> void:
	check(a == b, "%s (기대 %s, 실제 %s)" % [msg, str(b), str(a)])


func battle(enemy_id: String, hand: Array, opts := {}):
	var o := {"encounters": [{"id": enemy_id, "tier": opts.get("tier", "normal")}]}
	for k in opts.keys():
		if k != "tier":
			o[k] = opts[k]
	var r = RunState.new(data, 7, o)
	if not hand.is_empty():
		r.state.hand = hand.duplicate()
	return r


func plan_of(run, picks: Array, fuses: Array = []) -> void:
	run.plan.clear()
	for p in picks:
		if p < 0:
			run.plan.add_guard()
		else:
			run.plan.add_card(p)
	for f in fuses:
		run.plan.fuse(f, data, run.state.hand)


func random_plan(run) -> void:
	run.plan.clear()
	var idx := [0, 1, 2, 3, 4, 5]
	var n := rng.randi_range(1, 4)
	for k in n:
		if rng.randf() < 0.15:
			run.plan.add_guard()
		else:
			var j := rng.randi_range(0, idx.size() - 1)
			run.plan.add_card(idx[j])
			idx.remove_at(j)
	for i in 3:
		if rng.randf() < 0.6:
			run.plan.fuse(i, data, run.state.hand)


func pev(res: Dictionary, slot: int) -> Dictionary:
	for e in res["events"]:
		if e["type"] == "player" and e["slot"] == slot:
			return e
	return {}


func eev(res: Dictionary, slot: int) -> Dictionary:
	for e in res["events"]:
		if e["type"] == "enemy" and e["slot"] == slot:
			return e
	return {}


# ---------------------------------------------------------------- 데이터

func v01_data() -> void:
	eq(data.validate().size(), 0, "기본 데이터 검증 오류 없음: %s" % str(data.validate()))
	eq(data.validate_relics().size(), 0, "유물 데이터 검증 오류 없음: %s" % str(data.validate_relics()))
	eq(data.relics.size(), 30, "유물 30종")
	var ids := {}
	for r in data.relics:
		ids[r["id"]] = true
		for k in ["id", "ko", "en", "desc", "rarity", "price", "icon", "hook", "limit", "stackable", "source"]:
			check(r.has(k), "유물 %s 필드 %s" % [r.get("id", "?"), k])
		check(ResourceLoader.exists("res://" + r["icon"]), "유물 아이콘 존재 %s" % r["id"])
		check(int(r["price"]) > 0, "유물 가격 > 0 %s" % r["id"])
	eq(ids.size(), 30, "유물 id 중복 없음")
	for e in data.enemies:
		check(ResourceLoader.exists("res://" + e["art"]), "적 이미지 존재 %s" % e["id"])
	for k in data.fx_profiles.keys():
		check(ResourceLoader.exists(data.fx_profiles[k]["atlas"]), "FX 아틀라스 존재 %s" % k)
	var am = JSON.parse_string(FileAccess.get_file_as_string("res://data/audio_map.json"))
	for grp in ["bgm", "spell_sfx", "ui_sfx"]:
		for k in am[grp].keys():
			check(ResourceLoader.exists(am[grp][k]), "오디오 파일 존재 %s/%s" % [grp, k])
	for f in ["NotoSansKR-Regular.otf", "NotoSansKR-Bold.otf", "NotoSerifKR-Bold.otf", "OFL_LICENSE.txt"]:
		check(FileAccess.file_exists("res://assets/fonts/" + f), "폰트 파일 %s" % f)


func v02_cards_and_pool() -> void:
	eq(data.cards.size(), 12, "카드 12종")
	for c in data.cards:
		check(ResourceLoader.exists("res://" + c["art"]), "카드 일러스트 존재 %s" % c["id"])
		check(c["art"].begins_with("assets/cards/art/"), "카드 %s 가 실제 일러스트 경로 사용" % c["id"])
		check(data.fx_profiles.has(c["id"]), "카드 %s FX 프로필" % c["id"])
	eq(data.deal_pool.size(), 12, "배분 풀 12종 (정화 포함)")
	check("purify" in data.deal_pool, "정화가 배분 풀에 포함")
	var pc: Dictionary = data.card_by_id["purify"]
	eq(pc["effect"], "damage", "정화 = 피해 카드")
	eq(pc["element"], "light", "정화 = 빛 속성")
	var a = RunState.new(data, 99)
	var b = RunState.new(data, 99)
	eq(a.state.hand, b.state.hand, "같은 시드 = 같은 배분")
	eq(a.state.hand.size(), 6, "6장 배분")
	var seen := {}
	for s in 300:
		var r = RunState.new(data, s)
		for c in r.state.hand:
			seen[c] = true
	eq(seen.size(), 12, "300시드에서 12종 모두 등장")
	var r2 = battle("undead_knight", ["purify", "heal", "heal", "heal", "heal", "heal"])
	plan_of(r2, [0])
	var res: Dictionary = r2.preview()
	check(pev(res, 0)["weak"], "정화가 암흑 속성 적에게 약점")
	eq(pev(res, 0)["damage"], int(floor(int(pc["value"]) * float(data.rules["weakness_multiplier"]))), "정화 약점 피해 수치")


func v03_fusions() -> void:
	eq(data.fusions.size(), 6, "융합 6종")
	var elem_card := {"fire": "fireball", "water": "wave", "earth": "rock", "wind": "gust", "light": "heal", "dark": "bolt"}
	for f in data.fusions:
		# 융합 데이터의 키는 a / b 이고 id 는 "a_b" 로 조합된다 (v1.0 테스트는 없는 키 id/first/second 를 읽다가
		# 첫 줄에서 중단돼 이 묶음이 사실상 실행되지 않았다 — v1.1 에서 발견해 수정)
		var a: String = f["a"]
		var b: String = f["b"]
		var fid := "%s_%s" % [a, b]
		check(ResourceLoader.exists("res://" + String(f.get("art", "assets/cards/fusion/%s.png" % fid))), "융합 이미지 존재 %s" % fid)
		check(data.fx_profiles.has(fid), "융합 FX 프로필 %s" % fid)
		var r = battle("lava_golem", [elem_card[a], elem_card[b] if a != b else "flare", "heal", "heal", "heal", "heal"])
		plan_of(r, [0, 1], [0])
		check(r.plan.is_fusion_start(0), "융합 성립 %s" % fid)
		var res: Dictionary = r.preview()
		eq(pev(res, 0)["kind"], "fusion_hold", "%s 앞 칸은 대기" % fid)
		eq(pev(res, 1)["kind"], "fusion", "%s 뒤 칸에서 발동" % fid)
		eq(pev(res, 1)["id"], fid, "%s 이벤트 id" % fid)
		eq(pev(res, 1)["name"], f["ko"], "%s 이벤트 이름" % fid)
	check(data.get_recipe("fire", "wind")["ko"] != data.get_recipe("wind", "fire")["ko"], "화+풍 ≠ 풍+화")
	check(data.get_recipe("water", "light").is_empty(), "미지원 조합은 융합 불가")


func v04_weakness() -> void:
	for e in data.enemies:
		var wk: String = data.weakness_of(e["element"])
		check(wk != "", "적 %s 약점 존재" % e["id"])
		var d: Dictionary = BattleEngine.calc_damage(data, 20, wk, e["element"], 0, 0)
		eq(d["damage"], 25, "약점 125%% (%s)" % e["id"])
		for el in GameData.ELEMENTS:
			var d2: Dictionary = BattleEngine.calc_damage(data, 20, el, e["element"], 0, 0)
			check(d2["damage"] >= 20, "완전 면역 없음 %s←%s" % [e["id"], el])


func v05_status_burn() -> void:
	var cfg: Dictionary = data.statuses()["burn"]
	var r = battle("lava_golem", ["fireball", "flare", "fireball", "flare", "heal", "heal"])
	plan_of(r, [0])
	var res: Dictionary = r.preview()
	eq(pev(res, 0)["burn"], 1, "화염 명중 → 화상 1")
	var burn_ev := {}
	for e in res["events"]:
		if e["type"] == "burn":
			burn_ev = e
	check(not burn_ev.is_empty(), "턴 종료 화상 피해 이벤트")
	eq(burn_ev.get("damage", -1), int(cfg["damage_per_stack"]), "화상 피해 = 중첩×수치")
	eq(res["final"].burn, 0, "화상 1 → 턴 종료 후 0")
	plan_of(r, [0, 1, 2, 3])
	res = r.preview()
	eq(pev(res, 3)["burn"], int(cfg["max_stacks"]), "4연속 화염 → 최대 중첩에서 멈춤")
	eq(res["summary"]["extra_damage"], int(cfg["max_stacks"]) * int(cfg["damage_per_stack"]), "추가 피해 합계 = 화상")
	for t in 20:
		r.state.hand = ["fireball", "flare", "fireball", "flare", "heal", "heal"]
		plan_of(r, [0, 1, 2, 3])
		var rr: Dictionary = r.preview()
		check(rr["final"].burn <= int(cfg["max_stacks"]), "화상 상한 (턴 %d)" % t)
		if rr["final"].outcome != "ongoing":
			break
		r.state = rr["final"]
		r.state.player_hp = 120


func v06_status_disrupt() -> void:
	var cfg: Dictionary = data.statuses()["disrupt"]
	var r = battle("undead_knight", ["gust", "blade", "heal", "heal", "heal", "heal"])
	var row: Array = r.enemy_row()
	var slot := -1
	for i in 4:
		if int(row[i]) > 0:
			slot = i
			break
	check(slot >= 0, "공격 칸 존재")
	r.plan.clear()
	for i in slot:
		r.plan.add_guard()
	r.plan.add_card(0)
	var res: Dictionary = r.preview()
	var ee := eev(res, slot)
	eq(ee["disrupted"], int(cfg["reduction"]), "풍 명중 → 같은 칸 적 공격 감소")
	eq(ee["attack_eff"], int(row[slot]) - int(cfg["reduction"]), "감소된 공격 수치가 이벤트에 반영 (타임라인 표시용)")
	r.plan.clear()
	r.plan.add_card(0)
	r.plan.add_card(1)
	r.plan.add_guard()
	r.plan.add_guard()
	res = r.preview()
	var n := 0
	for e in res["events"]:
		if e["type"] == "enemy" and e["disrupted"] > 0:
			n += 1
	check(n <= int(cfg["max_per_turn"]), "방해 턴당 %d회 제한 (실제 %d)" % [cfg["max_per_turn"], n])
	var rb = battle("lava_golem", ["gust", "blade", "gust", "blade", "heal", "heal"], {"tier": "boss"})
	for t in 6:
		rb.state.hand = ["gust", "blade", "gust", "blade", "heal", "heal"]
		plan_of(rb, [0, 1, 2, 3])
		var rr: Dictionary = rb.preview()
		var total_atk := 0
		var total_eff := 0
		for e in rr["events"]:
			if e["type"] == "enemy":
				total_atk += int(e["attack"])
				total_eff += int(e["attack_eff"])
				check(e["disrupted"] <= int(cfg["boss_reduction"]), "보스 방해 감소량 상한")
		if total_atk > 0:
			check(total_eff > 0, "보스는 방해로 완전 무력화되지 않음 (턴 %d)" % t)
		if rr["final"].outcome != "ongoing":
			break
		rb.state = rr["final"]
		rb.state.player_hp = 120


func v07_status_fortify_curse() -> void:
	var st: Dictionary = data.statuses()
	var r = battle("undead_knight", ["rock", "mark", "bolt", "fireball", "heal", "heal"])
	plan_of(r, [0])
	var res: Dictionary = r.preview()
	eq(pev(res, 0)["fortify"], int(st["fortify"]["guard"]), "지 공격 명중 → 견고 방어")
	plan_of(r, [1, 3])
	res = r.preview()
	check(pev(res, 0)["curse"] > 0, "암흑 표식 → 저주 부여")
	eq(pev(res, 1)["curse_bonus"], int(st["curse"]["bonus_damage"]), "저주 → 다음 피해 증가")
	check(pev(res, 1)["curse"] < pev(res, 0)["curse"], "저주는 피해 때 소모")
	check(res["final"].curse <= int(st["curse"]["max_stacks"]), "저주 상한")
	var old: int = int(st["fortify"]["guard"])
	st["fortify"]["guard"] = old + 5
	plan_of(r, [0])
	eq(pev(r.preview(), 0)["fortify"], old + 5, "견고 수치가 데이터에서 옴 (하드코딩 아님)")
	st["fortify"]["guard"] = old


func v08_preview_equals_actual() -> void:
	var all_relics: Array = []
	for rr in data.relics:
		if rr["hook"] != "instant_heal":
			all_relics.append(rr["id"])
	for s in 60:
		var uniq := {}
		for k in 5:
			uniq[all_relics[rng.randi_range(0, all_relics.size() - 1)]] = true
		var en: Dictionary = data.enemies[s % data.enemies.size()]
		var run = RunState.new(data, s, {"encounters": [{"id": en["id"], "tier": ["normal", "elite", "boss"][s % 3]}],
			"relics": uniq.keys(), "upgrades": {"fireball": 1, "wall": 2}})
		for t in 12:
			if run.state.outcome != "ongoing":
				break
			random_plan(run)
			if run.plan.filled_count() == 0:
				run.plan.add_guard()
			var before := JSON.stringify(run.state.to_dict())
			var pv: Dictionary = run.preview()
			var pv2: Dictionary = run.preview()
			eq(JSON.stringify(pv["events"]), JSON.stringify(pv2["events"]), "미리보기 반복 호출 동일")
			eq(JSON.stringify(run.state.to_dict()), before, "미리보기가 상태를 바꾸지 않음")
			var ex: Dictionary = run.execute()
			eq(JSON.stringify(ex["summary"]), JSON.stringify(pv["summary"]), "예상 = 실제 요약 (시드 %d 턴 %d)" % [s, t])
			eq(JSON.stringify(ex["events"]), JSON.stringify(pv["events"]), "예상 = 실제 이벤트 (시드 %d 턴 %d)" % [s, t])
			eq(ex["final"].player_hp, pv["summary"]["player_hp_after"], "실행 후 HP = 예상 HP")
			eq(ex["final"].enemy_hp, pv["summary"]["enemy_hp_after"], "실행 후 적 HP = 예상")


func v09_block_move() -> void:
	var r = battle("undead_knight", ["fireball", "gust", "wave", "rock", "heal", "bolt"])
	plan_of(r, [0, 1, 2, 3], [0])
	check(r.plan.is_fusion_start(0), "0-1 융합")
	check(not r.plan.can_swap(0, 1), "기존 swap 은 융합 칸 불가 (회귀 유지)")
	check(r.plan.can_move_unit(0, 1), "묶음 오른쪽 이동 가능")
	check(r.plan.move_unit(0, 1), "묶음 이동 실행")
	check(r.plan.is_fusion_start(1), "융합이 1-2 로 이동")
	eq(r.plan.slots[0]["hand"], 2, "뒤 카드가 앞으로")
	eq(r.plan.slots[1]["hand"], 0, "융합 앞 카드 유지")
	eq(r.plan.slots[2]["hand"], 1, "융합 뒤 카드 유지")
	check(r.plan.move_unit(2, 1), "묶음의 뒤 칸을 잡아도 묶음째 이동")
	check(r.plan.is_fusion_start(2), "융합이 2-3 으로")
	check(not r.plan.can_move_unit(2, 1), "끝에서는 더 못 감")
	var res: Dictionary = r.preview()
	eq(pev(res, 3)["kind"], "fusion", "이동 후에도 융합 발동")
	eq(pev(res, 3)["id"], "fire_wind", "이동 후 같은 융합")
	var r2 = battle("undead_knight", ["fireball", "gust", "wave", "rock", "heal", "bolt"])
	plan_of(r2, [0, 1, 2, 3], [0, 2])
	eq(r2.plan.fusions.size(), 2, "융합 2개")
	check(r2.plan.move_unit(0, 1), "묶음끼리 교환")
	eq(r2.plan.slots[0]["hand"], 2, "교환 후 순서")
	eq(r2.plan.fusions, [0, 2], "교환 후 융합 위치 유지")
	eq(pev(r2.preview(), 1)["id"], "water_earth", "교환 후 첫 융합 = 수+지")


# ---------------------------------------------------------------- 유물

func _engine_hooks() -> Array:
	return ["damage_bonus", "weak_mult", "damage_extra_mult", "expose_bonus", "guard_bonus", "heal_bonus",
		"reduce_hp_damage", "thorns", "end_turn_heal", "victory_heal"]


## 유물 1개만 든 상태로 무작위 전투를 돌려 (1) 발동 기록 (2) 결과 차이 (3) 턴/전투당 발동 횟수 를 센다
func _relic_probe(id: String) -> Dictionary:
	var triggered := 0
	var differs := 0
	var max_turn := 0
	var max_battle := 0
	for s in 48:
		var en: Dictionary = data.enemies[s % data.enemies.size()]
		var run = RunState.new(data, 1000 + s, {"encounters": [{"id": en["id"], "tier": "normal"}], "relics": [id], "player_hp": 60})
		var battle_count := 0
		for t in 14:
			if run.state.outcome != "ongoing":
				break
			random_plan(run)
			if run.plan.filled_count() == 0:
				run.plan.add_guard()
			var base = run.state.copy()
			base.relics = []
			base.relic_used = {}
			var res0: Dictionary = BattleEngine.resolve_turn(data, base, run.plan)
			var res: Dictionary = run.execute()
			var n := 0
			for e in res["events"]:
				for x in e.get("relics", []):
					if x == id:
						n += 1
			triggered += n
			battle_count += n
			max_turn = maxi(max_turn, n)
			if n > 0 and JSON.stringify(res["summary"]) != JSON.stringify(res0["summary"]):
				differs += 1
		max_battle = maxi(max_battle, battle_count)
	return {"triggered": triggered, "differs": differs, "max_turn": max_turn, "max_battle": max_battle}


func v10_relics_all_30() -> void:
	var covered := 0
	for r in data.relics:
		var id: String = r["id"]
		var hook: String = r["hook"]
		if id == "moon_pendant":
			# 1지역에는 암흑이 약점인 적이 없다 → 획득 풀에서 제외되어 있는지 + 약점표를 임시로 바꿔 hook 동작 확인
			check(not r.get("available", true), "moon_pendant 는 1지역 획득 풀에서 제외")
			var gg = GameRun.new(data)
			gg.start(1)
			check(not ("moon_pendant" in gg.roll_relics(40)), "제외 유물은 보상·상점에 나오지 않음")
			var wk: Dictionary = data.rules["weakness"]
			var saved: Dictionary = wk.duplicate(true)
			for kk in wk.keys():
				wk[kk] = "dark"
			var rr = battle("undead_knight", ["bolt", "heal", "heal", "heal", "heal", "heal"], {"relics": [id]})
			plan_of(rr, [0])
			var e1: Dictionary = pev(rr.preview(), 0)
			for kk in saved.keys():
				wk[kk] = saved[kk]
			check(id in e1["relics"], "moon_pendant hook 동작 (약점표 임시 변경)")
			eq(e1["damage"], int(floor(int(data.card_by_id["bolt"]["value"]) * float(r["amount"]))), "moon_pendant 배율 적용")
			covered += 1
		elif id == "linked_rings":
			var r0 = battle("lava_golem", ["fireball", "gust", "wave", "rock", "heal", "heal"])
			plan_of(r0, [0, 1, 2, 3], [0, 2])
			var r1 = battle("lava_golem", ["fireball", "gust", "wave", "rock", "heal", "heal"], {"relics": [id]})
			plan_of(r1, [0, 1, 2, 3], [0, 2])
			var a0: Dictionary = pev(r0.preview(), 3)
			var a1: Dictionary = pev(r1.preview(), 3)
			check(id in a1["relics"], "linked_rings: 두 번째 융합에서 발동")
			check(not (id in pev(r1.preview(), 1)["relics"]), "linked_rings: 첫 융합에서는 미발동")
			eq(a1["damage"], a0["damage"] + int(r["amount"]), "linked_rings: 두 번째 융합 피해 +%d" % int(r["amount"]))
			covered += 1
		elif id == "abyss_mirror":
			var m0 = battle("lava_golem", ["bolt", "fireball", "bolt", "fireball", "heal", "heal"])
			plan_of(m0, [0, 1, 2, 3], [0, 2])
			var m1 = battle("lava_golem", ["bolt", "fireball", "bolt", "fireball", "heal", "heal"], {"relics": [id]})
			plan_of(m1, [0, 1, 2, 3], [0, 2])
			var b0: Dictionary = pev(m0.preview(), 1)
			var res1: Dictionary = m1.preview()
			eq(b0["element"], "dark", "흑염은 암흑 융합")
			check(id in pev(res1, 1)["relics"], "abyss_mirror: 첫 암흑 융합에서 발동")
			eq(pev(res1, 1)["damage"], b0["damage"] + int(floor(b0["damage"] * float(r["amount"]))), "abyss_mirror: 피해 50%% 추가")
			check(not (id in pev(res1, 3)["relics"]), "abyss_mirror: 전투당 1회 (두 번째 융합 미발동)")
			covered += 1
		elif hook in _engine_hooks():
			var p := _relic_probe(id)
			check(p["triggered"] > 0, "유물 %s(%s) 발동 기록 있음" % [id, hook])
			check(p["differs"] > 0, "유물 %s(%s) 발동 시 결과가 달라짐" % [id, hook])
			match r.get("limit", "none"):
				"turn":
					check(p["max_turn"] <= 1, "유물 %s 턴당 1회 제한 (최대 %d)" % [id, p["max_turn"]])
				"battle":
					check(p["max_battle"] <= 1, "유물 %s 전투당 1회 제한 (최대 %d)" % [id, p["max_battle"]])
			covered += 1
		elif hook in ["deal_force_last", "deal_weight", "redeal_bonus", "partial_redeal", "keep_card", "victory_gold", "instant_heal"]:
			covered += 1   # v12 에서 개별 검증
		else:
			check(false, "유물 %s 의 hook %s 를 처리하는 코드가 없음" % [id, hook])
	eq(covered, 30, "30종 모두 처리 경로 있음")
	var a = battle("undead_knight", ["fireball", "gust", "wave", "rock", "heal", "bolt"])
	plan_of(a, [0, 1, 2, 3])
	var b = battle("undead_knight", ["fireball", "gust", "wave", "rock", "heal", "bolt"], {"relics": []})
	plan_of(b, [0, 1, 2, 3])
	eq(JSON.stringify(a.preview()["summary"]), JSON.stringify(b.preview()["summary"]), "유물 없음 = 기본 결과")
	var g = GameRun.new(data)
	g.start(5)
	var some := ""
	for r in data.relics:
		if r["hook"] != "instant_heal":
			some = r["id"]
			break
	check(g.add_relic(some), "유물 획득")
	check(not g.add_relic(some), "같은 유물 중복 획득 불가")
	eq(g.relics.size(), 1, "보유 1개 유지")
	check(not g.add_relic("없는유물"), "없는 유물 획득 불가")


func v11_relic_limits() -> void:
	# 추가 피해(가시·화상)는 유물을 다시 발동시키지 않는다 → 30종 전부 들고도 유한하게 끝남
	var all: Array = []
	for r in data.relics:
		if r["hook"] != "instant_heal":
			all.append(r["id"])
	for s in 20:
		var run = RunState.new(data, s, {"encounters": [{"id": "lava_golem", "tier": "boss"}], "relics": all})
		var turns := 0
		var used_battle := {}
		while run.state.outcome == "ongoing" and turns < 80:
			random_plan(run)
			if run.plan.filled_count() == 0:
				run.plan.add_guard()
			var res: Dictionary = run.execute()
			check(res["events"].size() <= 16, "턴 이벤트 수 유한 (%d)" % res["events"].size())
			var used_turn := {}
			for e in res["events"]:
				for x in e.get("relics", []):
					used_turn[x] = int(used_turn.get(x, 0)) + 1
					used_battle[x] = int(used_battle.get(x, 0)) + 1
			for x in used_turn.keys():
				if data.relic_by_id[x].get("limit", "none") == "turn":
					check(used_turn[x] <= 1, "전 유물 보유 중에도 %s 턴당 1회" % x)
			turns += 1
		for x in used_battle.keys():
			if data.relic_by_id[x].get("limit", "none") == "battle":
				check(used_battle[x] <= 1, "전 유물 보유 중에도 %s 전투당 1회" % x)
		check(turns < 80, "전 유물 보유 전투가 80턴 안에 종료 (시드 %d)" % s)


func v12_relic_deal_hooks() -> void:
	for r in data.relics:
		var id: String = r["id"]
		match r["hook"]:
			"deal_force_last":
				var need: Dictionary = r["when"]
				var ok := 0
				for s in 60:
					var run = RunState.new(data, s, {"relics": [id]})
					var found := false
					for c in run.state.hand:
						if RunState._card_matches(data.card_by_id[c], need):
							found = true
					if found:
						ok += 1
				eq(ok, 60, "유물 %s: 첫 배분에 조건 카드 보장" % id)
			"deal_weight":
				var need2: Dictionary = r["when"]
				var with := 0
				var without := 0
				for s in 400:
					var a = RunState.new(data, s, {"relics": [id]})
					var b = RunState.new(data, s)
					for c in a.state.hand:
						if RunState._card_matches(data.card_by_id[c], need2):
							with += 1
					for c in b.state.hand:
						if RunState._card_matches(data.card_by_id[c], need2):
							without += 1
				check(with > without, "유물 %s: 조건 카드 배분 빈도 증가 (%d > %d)" % [id, with, without])
			"redeal_bonus":
				var a2 = RunState.new(data, 1, {"relics": [id]})
				var b2 = RunState.new(data, 1)
				eq(a2.state.redeals_left, b2.state.redeals_left + int(r["amount"]), "유물 %s: 재배분 횟수 증가" % id)
			"partial_redeal":
				var run2 = RunState.new(data, 3, {"relics": [id]})
				check(run2.can_partial_redeal(), "유물 %s: 부분 재배분 가능" % id)
				run2.plan.add_card(0)
				check(not run2.partial_redeal(0), "선택한 카드는 교체 불가")
				var keep: Array = run2.state.hand.duplicate()
				check(run2.partial_redeal(5), "미선택 카드 교체")
				for i in 5:
					eq(run2.state.hand[i], keep[i], "나머지 카드 유지 %d" % i)
				eq(run2.plan.filled_count(), 1, "선택 유지")
				check(not run2.can_partial_redeal(), "전투당 1회")
				check(not RunState.new(data, 3).can_partial_redeal(), "유물 없으면 불가")
			"keep_card":
				var run3 = RunState.new(data, 4, {"relics": [id]})
				var kept: String = run3.state.hand[2]
				check(run3.keep_card(2), "카드 보관")
				check(not run3.can_keep_card(), "전투당 1회")
				run3.plan.add_guard()
				run3.execute()
				if run3.state.outcome == "ongoing":
					eq(run3.state.hand[5], kept, "보관 카드가 다음 배분 마지막 칸")
			"victory_gold":
				var run4 = RunState.new(data, 5, {"encounters": [{"id": "undead_knight", "tier": "normal"}], "relics": [id]})
				run4.state.enemy_hp = 1
				run4.state.hand = ["fireball", "heal", "heal", "heal", "heal", "heal"]
				run4.plan.add_card(0)
				run4.execute()
				eq(run4.state.outcome, "victory", "처치")
				eq(run4.gold_earned, int(r["amount"]), "유물 %s: 승리 골드" % id)
			"instant_heal":
				var g = GameRun.new(data)
				g.start(1)
				g.hp = 50
				check(g.add_relic(id), "소모품 사용")
				eq(g.hp, mini(g.max_hp, 50 + int(r["amount"])), "유물 %s: 즉시 회복" % id)
				check(not (id in g.relics), "소모품은 보유 목록에 남지 않음")


# ---------------------------------------------------------------- 던전 / 런

func v13_dungeon_maps() -> void:
	var types := {}
	for s in 300:
		var m: Dictionary = Dungeon.generate(data, s)
		var errs: Array = Dungeon.validate(m)
		eq(errs.size(), 0, "지도 검증 시드 %d: %s" % [s, str(errs)])
		eq(m["layers"].size(), data.dungeon["layers"].size(), "층 수")
		for layer in m["layers"]:
			for n in layer:
				types[n["type"]] = true
				if n["type"] in ["battle", "elite", "boss"]:
					check(data.enemy_by_id.has(n["enemy"]), "전투 노드에 적 지정")
		eq(JSON.stringify(m), JSON.stringify(Dungeon.generate(data, s)), "같은 시드 = 같은 지도")
	for t in ["battle", "elite", "shop", "rest", "treasure", "event", "boss"]:
		check(types.has(t), "노드 유형 %s 등장" % t)


func _auto_run(seed_in: int, policy: String, meta := {}) -> Dictionary:
	var g = GameRun.new(data)
	g.start(seed_in, meta)
	var guard := 0
	var turns_total := 0
	var visited: Array = []
	while not (g.phase in ["victory", "defeat"]) and guard < 200:
		guard += 1
		match g.phase:
			"start_relic":
				g.take_reward_relic(g.pending["relic_choices"][0])
				g.leave_node()
			"map":
				var av: Array = g.available_nodes()
				if av.is_empty():
					break
				g.enter(av[rng.randi_range(0, av.size() - 1)])
				visited.append(g.current_node()["type"])
			"battle":
				var s = g.make_battle()
				var t := 0
				while s.state.outcome == "ongoing" and t < 60:
					if policy == "greedy":
						s.plan = AutoPlayer.best_plan(data, s.state)
					else:
						s.plan.clear()
						for i in 4:
							s.plan.add_card(i)
					if s.plan.filled_count() == 0:
						s.plan.add_guard()
					s.execute()
					t += 1
				turns_total += t
				if s.state.outcome == "ongoing":
					return {"outcome": "timeout", "g": g, "visited": visited, "turns": turns_total}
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
				var e: Dictionary = g.current_event()
				for i in range(e["choices"].size() - 1, -1, -1):
					if g.can_choose(i):
						g.choose_event(i)
						break
				g.leave_node()
	return {"outcome": g.phase, "g": g, "visited": visited, "turns": turns_total}


func v14_run_flow() -> void:
	var wins := 0
	var outcomes := {}
	for s in 40:
		var r := _auto_run(s, "greedy")
		outcomes[r["outcome"]] = int(outcomes.get(r["outcome"], 0)) + 1
		check(r["outcome"] in ["victory", "defeat"], "런이 승리/패배로 끝남 (시드 %d → %s)" % [s, r["outcome"]])
		var g = r["g"]
		check(g.hp >= 0 and g.hp <= g.max_hp, "HP 범위")
		check(g.gold >= 0, "골드 음수 아님")
		var uniq := {}
		for id in g.relics:
			uniq[id] = true
		eq(uniq.size(), g.relics.size(), "보유 유물 중복 없음")
		if r["outcome"] == "victory":
			wins += 1
			eq(g.layer, data.dungeon["layers"].size() - 1, "승리 = 보스 층 도달")
			eq(r["visited"][-1], "boss", "마지막 노드 = 보스")
			check(g.aether_earned > 0, "승리 시 에테르 획득")
		eq(r["visited"].size(), g.path.size(), "경로 기록 일치")
	check(wins > 0, "자동 플레이로 승리 가능한 런 존재 (%d/40)" % wins)
	print("    (정보) 탐욕 자동 플레이 40회 결과: %s" % str(outcomes))
	var g2 = GameRun.new(data)
	g2.start(11)
	eq(g2.gold, int(data.dungeon["start_gold"]), "시작 골드")
	check(not g2.enter(99), "없는 노드 진입 불가")
	check(g2.enter(0), "첫 노드 진입")
	eq(g2.phase, "battle", "첫 노드 = 전투")
	var s2 = g2.make_battle()
	s2.state.enemy_hp = 1
	s2.state.hand = ["fireball", "heal", "heal", "heal", "heal", "heal"]
	s2.plan.add_card(0)
	s2.execute()
	var gold0: int = g2.gold
	g2.finish_battle(s2)
	eq(g2.phase, "reward", "승리 → 보상")
	check(g2.gold > gold0, "골드 보상")
	eq(g2.pending["relic_choices"].size(), 3, "첫 승리 유물 3택")
	check(not g2.take_reward_relic("없는유물"), "후보 밖 유물 선택 불가")
	check(g2.take_reward_relic(g2.pending["relic_choices"][1]), "유물 선택")
	eq(g2.relics.size(), 1, "유물 1개 보유")
	check(not g2.take_reward_relic(g2.relics[0]), "보상 유물은 1개만")
	g2.leave_node()
	eq(g2.phase, "map", "지도로 복귀")
	check(g2.available_nodes().size() >= 1, "다음 노드 선택 가능")
	g2.enter(g2.available_nodes()[0])
	if g2.phase == "battle":
		eq(g2.make_battle().state.relics, g2.relics, "유물이 전투에 전달")
	var g3 = GameRun.new(data)
	g3.start(12)
	g3.enter(0)
	var s3 = g3.make_battle()
	var tries := 0
	while s3.state.outcome == "ongoing" and tries < 30:
		s3.state.player_hp = 1
		s3.plan.clear()
		s3.plan.add_card(0)
		s3.execute()
		tries += 1
	eq(s3.state.outcome, "defeat", "HP 1 로 버티면 패배")
	g3.finish_battle(s3)
	eq(g3.phase, "defeat", "패배 처리")
	eq(g3.available_nodes().size(), 0, "패배 후 진행 불가")
	var g4 = GameRun.new(data)
	g4.start(13, {"unlocks": ["deep_pockets", "dealer_favor"]})
	eq(g4.gold, int(data.dungeon["start_gold"]) + 30, "해금: 시작 골드 +30")
	eq(g4.phase, "start_relic", "해금: 시작 유물 선택")
	eq(g4.pending["relic_choices"].size(), 3, "시작 유물 3택")


func _shop_run():
	for s in 200:
		var g = GameRun.new(data)
		g.start(s)
		var n := 0
		while g.phase == "map" and n < 10:
			n += 1
			var av: Array = g.available_nodes()
			if av.is_empty():
				break
			var pick: int = av[0]
			for i in av:
				if g.map["layers"][g.layer + 1][i]["type"] == "shop":
					pick = i
			g.enter(pick)
			if g.phase == "shop":
				return g
			g.phase = "map"     # 테스트용 강제 진행
			g.pending = {}
	return null


func v15_shop() -> void:
	var g = _shop_run()
	check(g != null, "상점 도달")
	if g == null:
		return
	var cfg: Dictionary = data.dungeon["shop"]
	eq(g.pending["relics"].size(), int(cfg["relic_slots"]), "유물 진열 수")
	eq(g.pending["upgrades"].size(), int(cfg["upgrade_offers"]), "강화 진열 수")
	g.gold = 0
	var rid: String = g.pending["relics"][0]
	check(not g.buy("relic", rid), "골드 부족 → 구매 불가")
	g.gold = 1000
	var price: int = g.price_of("relic", rid)
	check(g.buy("relic", rid), "유물 구매")
	eq(g.gold, 1000 - price, "가격만큼 골드 차감")
	check(rid in g.relics, "구매 유물 보유")
	check(not g.buy("relic", rid), "같은 유물 재구매 불가")
	g.hp = 50
	check(g.buy("heal"), "회복 구매")
	eq(g.hp, 50 + int(cfg["heal_amount"]), "회복량")
	check(not g.buy("heal"), "회복은 상점당 1회")
	var cid: String = g.pending["upgrades"][0]
	check(g.buy("upgrade", cid), "마법 강화 구매")
	eq(int(g.upgrades[cid]), 1, "강화 단계 1")
	check(not g.buy("upgrade", cid), "같은 진열은 1회")
	check(not g.buy("upgrade", "없는카드"), "진열에 없는 카드 강화 불가")
	var run = RunState.new(data, 1, {"encounters": [{"id": "lava_golem", "tier": "normal"}], "upgrades": g.upgrades.duplicate()})
	run.state.hand = [cid, "heal", "heal", "heal", "heal", "heal"]
	run.state.player_hp = 60
	run.plan.add_card(0)
	var run0 = RunState.new(data, 1, {"encounters": [{"id": "lava_golem", "tier": "normal"}]})
	run0.state.hand = [cid, "heal", "heal", "heal", "heal", "heal"]
	run0.state.player_hp = 60
	run0.plan.add_card(0)
	check(JSON.stringify(run.preview()["summary"]) != JSON.stringify(run0.preview()["summary"]), "강화가 미리보기 결과에 반영 (%s)" % cid)
	var c0: int = g.redeal_charms
	check(g.buy("redeal"), "재배분 부적 구매")
	eq(g.redeal_charms, c0 + 1, "재배분 +1")
	g.buy("redeal")
	g.buy("redeal")
	check(g.redeal_charms <= int(cfg["redeal_charm_max"]), "재배분 부적 상한 유지")
	var b = RunState.new(data, 1, {"extra_redeals": g.redeal_charms})
	eq(b.state.redeals_left, int(data.rules["free_redeal_per_battle"]) + g.redeal_charms, "부적이 전투 재배분에 반영")
	check(not g.has_method("remove_card"), "카드 제거 기능 없음")
	g.leave_node()
	eq(g.phase, "map", "상점 나가기")


func v16_events_rest() -> void:
	for e in data.dungeon["events"]:
		check(e["choices"].size() >= 2, "이벤트 %s 선택지 2개 이상" % e["id"])
		for i in e["choices"].size():
			var g2 = GameRun.new(data)
			g2.start(3)
			g2.phase = "event"
			g2.pending = {"event": e["id"]}
			g2.hp = 60
			g2.gold = 100
			check(g2.can_choose(i), "이벤트 %s 선택 %d 가능" % [e["id"], i])
			var txt: String = g2.choose_event(i)
			check(txt != "", "이벤트 결과 문구")
			check(g2.hp > 0 and g2.hp <= g2.max_hp, "이벤트 후 HP 범위")
			check(g2.gold >= 0, "이벤트 후 골드 ≥ 0")
			check(not g2.can_choose(0), "이벤트는 한 번만 선택")
		var g = GameRun.new(data)
		g.start(3)
		g.phase = "event"
		g.pending = {"event": e["id"]}
		g.hp = 1
		g.gold = 0
		var any_ok := false
		for i in e["choices"].size():
			var c: Dictionary = e["choices"][i]
			if int(c.get("hp", 0)) < 0 or int(c.get("gold", 0)) < 0:
				check(not g.can_choose(i), "자원 부족 시 선택 불가 %s/%d" % [e["id"], i])
			if g.can_choose(i):
				any_ok = true
		check(any_ok, "이벤트 %s: 자원이 없어도 고를 수 있는 선택지 존재 (막힘 없음)" % e["id"])
	var gr = GameRun.new(data)
	gr.start(3)
	gr.phase = "rest"
	gr.pending = {"heal": int(data.dungeon["rest"]["heal"])}
	gr.hp = 50
	eq(gr.do_rest(), int(data.dungeon["rest"]["heal"]), "휴식 회복량")
	eq(gr.do_rest(), 0, "휴식은 1회")
	gr.hp = gr.max_hp - 3
	gr.pending = {"heal": 30}
	eq(gr.do_rest(), 3, "최대 HP 초과 없음")


func v17_save_roundtrip() -> void:
	var dir := "user://test_save/"
	DirAccess.make_dir_recursive_absolute(dir)
	var sm = SaveManager.new(dir)
	sm.clear_run()
	check(not sm.has_run(), "초기: 런 저장 없음")
	var g = GameRun.new(data)
	g.start(77)
	g.enter(0)
	var s = g.make_battle()
	s.state.enemy_hp = 1
	s.state.hand = ["fireball", "heal", "heal", "heal", "heal", "heal"]
	s.plan.add_card(0)
	s.execute()
	g.finish_battle(s)
	g.take_reward_relic(g.pending["relic_choices"][0])
	g.leave_node()
	g.upgrades["fireball"] = 1
	g.gold = 123
	g.hp = 77
	check(sm.save_run(g), "런 저장")
	check(sm.has_run(), "런 저장 존재")
	var g2 = GameRun.new(data)
	check(sm.load_run(g2), "런 불러오기")
	eq(JSON.stringify(g2.to_dict()), JSON.stringify(g.to_dict()), "저장 → 불러오기 완전 일치")
	eq(JSON.stringify(g2.map), JSON.stringify(g.map), "지도 복원")
	eq(g2.available_nodes(), g.available_nodes(), "이어하기 후 같은 선택지")
	var nx: int = g.available_nodes()[0]
	g.enter(nx)
	g2.enter(nx)
	eq(JSON.stringify(g2.pending), JSON.stringify(g.pending), "이어하기 후 다음 노드 내용 동일 (난수 흐름 유지)")
	if g.phase == "battle":
		eq(g2.make_battle().state.hand, g.make_battle().state.hand, "이어하기 후 전투 배분 동일")
	var m: Dictionary = SaveManager.default_meta()
	m["aether"] = 12
	m["unlocks"] = ["deep_pockets"]
	m["settings"]["bgm"] = 0.3
	m["settings"]["quality"] = 1
	check(sm.save_meta(m), "메타 저장")
	var m2: Dictionary = sm.load_meta()
	eq(int(m2["aether"]), 12, "에테르 복원")
	eq(m2["unlocks"], ["deep_pockets"], "해금 복원")
	eq(float(m2["settings"]["bgm"]), 0.3, "설정 복원")
	eq(int(m2["settings"]["quality"]), 1, "효과 품질 복원")
	sm.clear_run()
	check(not sm.has_run(), "런 삭제")
	eq(int(sm.load_meta()["aether"]), 12, "런 삭제가 메타(에테르)에 영향 없음")
	check(SaveManager.RUN_PATH.find("elemental") >= 0 and SaveManager.META_PATH.find("elemental") >= 0, "저장 파일명이 ELEMENTAL 전용")
	check(OS.get_user_data_dir().find("Aether Plaza") < 0, "저장 폴더가 Aether Plaza 와 분리: %s" % OS.get_user_data_dir())


func v18_save_corruption() -> void:
	var dir := "user://test_save/"
	DirAccess.make_dir_recursive_absolute(dir)
	var sm = SaveManager.new(dir)
	sm.clear_run()
	var g = GameRun.new(data)
	g.start(5)
	g.gold = 55
	sm.save_run(g)
	g.gold = 66
	sm.save_run(g)       # 이제 .bak = 55, 본 = 66
	for bad in ["", "{not json", "[1,2,3]", "garbage\tbytes"]:
		var f := FileAccess.open(dir + "elemental_run.json", FileAccess.WRITE)
		f.store_string(bad)
		f.close()
		var g2 = GameRun.new(data)
		check(sm.load_run(g2), "손상 저장 → 백업으로 복구 (%s)" % bad.left(8))
		eq(g2.gold, 55, "백업 내용 복원")
		eq(sm.last_recovery, "bak", "복구 경로 표시")
	for n in ["elemental_run.json", "elemental_run.json.bak"]:
		var f2 := FileAccess.open(dir + n, FileAccess.WRITE)
		f2.store_string("xx")
		f2.close()
	var g3 = GameRun.new(data)
	check(not sm.load_run(g3), "전부 손상 → 불러오기 실패 (새 게임으로 안내, 크래시 없음)")
	eq(sm.last_recovery, "reset", "초기화 표시")
	var f3 := FileAccess.open(dir + "elemental_meta.json", FileAccess.WRITE)
	f3.store_string("{{{{")
	f3.close()
	DirAccess.open(dir).remove("elemental_meta.json.bak")
	var m: Dictionary = sm.load_meta()
	eq(int(m["aether"]), 0, "메타 손상 → 기본값")
	check(m["settings"].has("bgm"), "기본 설정 유지")
	var gd: Dictionary = g.to_dict()
	check(not GameRun.new(data).from_dict({"seed": 1}), "필드 누락 저장은 거부")
	gd["hp"] = 99999
	gd["gold"] = -50
	gd["relics"] = ["없는유물", data.relics[0]["id"], data.relics[0]["id"]]
	var g4 = GameRun.new(data)
	check(g4.from_dict(gd), "이상값 저장도 불러오되")
	check(g4.hp <= g4.max_hp, "HP 상한 보정")
	eq(g4.gold, 0, "골드 음수 보정")
	eq(g4.relics.size(), 1, "없는 유물·중복 제거")
	gd["layer"] = 99
	check(not GameRun.new(data).from_dict(gd), "지도 밖 위치는 거부")
	gd["layer"] = -1
	gd["phase"] = "이상한단계"
	check(not GameRun.new(data).from_dict(gd), "알 수 없는 단계는 거부")
	sm.clear_run()


func v19_elite_boss() -> void:
	var cfg: Dictionary = data.dungeon["elite"]
	var n = battle("flame_beast", [])
	var e = battle("flame_beast", [], {"tier": "elite"})
	eq(e.state.enemy_max_hp, int(round(n.state.enemy_max_hp * float(cfg["hp_mult"]))), "정예 HP 배율")
	eq(e.state.enemy_armor, n.state.enemy_armor + int(cfg["armor_bonus"]), "정예 방어 보너스")
	var rn: Array = n.enemy_row()
	var re: Array = e.enemy_row()
	for i in 4:
		if int(rn[i]) > 0:
			eq(int(re[i]), int(rn[i]) + int(cfg["attack_bonus"]), "정예 공격 보너스 칸 %d" % i)
		else:
			eq(int(re[i]), 0, "대기 칸은 그대로")
	var b = battle("lava_golem", [], {"tier": "boss"})
	check(b.is_boss(), "보스 판정")
	eq(e.state.enemy_tier, "elite", "정예 등급 기록")
	var k = battle("undead_knight", ["fireball", "heal", "heal", "heal", "heal", "heal"])
	k.state.enemy_hp = 1
	plan_of(k, [0])
	var res: Dictionary = k.preview()
	for ev in res["events"]:
		check(ev["type"] != "enemy", "처치 후 적 공격 없음")
	eq(res["final"].outcome, "victory", "처치 = 승리")


func v20_no_softlock() -> void:
	for s in 200:
		var run = RunState.new(data, s)
		check(not run.can_execute(), "빈 계획 실행 불가 (최소 1행동)")
		check(run.plan.add_guard() >= 0, "기본 방어는 항상 가능")
		check(run.can_execute(), "1행동이면 실행 가능")
	var r = RunState.new(data, 1)
	r.plan.add_card(0)
	var n := 0
	while r.redeal():
		n += 1
		eq(r.plan.filled_count(), 0, "재배분 시 선택 초기화")
	eq(n, int(data.rules["free_redeal_per_battle"]), "무료 재배분 횟수")
	check(not r.redeal(), "소진 후 재배분 불가 (재배분 반복 불가)")
	var g = RunState.new(data, 2, {"encounters": [{"id": "undead_knight", "tier": "normal"}]})
	var hp0: int = g.state.enemy_hp
	var t := 0
	while g.state.outcome == "ongoing" and t < 80:
		g.plan.clear()
		for i in 4:
			g.plan.add_guard()
		g.execute()
		t += 1
	eq(g.state.enemy_hp, hp0, "방어만 하면 적 HP 불변")
	var en: Dictionary = data.rules["enrage"]
	eq(BattleEngine.enrage_bonus(data, int(en["start_turn"]) - 2), 0, "격노 시작 전 보정 0")
	eq(BattleEngine.enrage_bonus(data, int(en["start_turn"]) - 1), int(en["per_turn"]), "격노 시작 턴 +per_turn")
	var er = RunState.new(data, 2, {"encounters": [{"id": "undead_knight", "tier": "normal"}]})
	er.state.turn = int(en["start_turn"]) + 3
	var base_row: Array = BattleEngine.enemy_actions(data, "undead_knight", er.state.turn)
	var row: Array = er.enemy_row()
	for i in 4:
		eq(int(row[i]), (int(base_row[i]) + BattleEngine.enrage_bonus(data, er.state.turn)) if int(base_row[i]) > 0 else 0, "격노가 공개 타임라인에 반영 칸 %d" % i)
	eq(g.state.outcome, "defeat", "방어만 반복하면 결국 패배 (%d턴, HP %d)" % [t, g.state.player_hp])


# ---------------------------------------------------------------- 밸런스 시뮬레이션 (정보용, 합격 기준 아님)

func _simulate(n: int) -> void:
	print("")
	print("== 던전 자동 플레이 %d회 (정보용. 자동 승률은 사람 난이도를 확정하지 않음) ==" % n)
	for policy in ["greedy", "naive"]:
		var wins := 0
		var hp_sum := 0
		var turns := 0
		var relic_sum := 0
		var deaths := {}
		for s in n:
			var r := _auto_run(5000 + s, policy)
			var g = r["g"]
			turns += int(r["turns"])
			relic_sum += g.relics.size()
			if r["outcome"] == "victory":
				wins += 1
				hp_sum += g.hp
			else:
				var k := "%d층 %s" % [g.layer + 1, g.current_node().get("enemy", "?")]
				deaths[k] = int(deaths.get(k, 0)) + 1
		print("%s: 승률 %.1f%%  평균 총 턴 %.1f  승리 시 평균 HP %.1f  평균 유물 %.1f" % [policy, 100.0 * wins / n, float(turns) / n, float(hp_sum) / maxi(1, wins), float(relic_sum) / n])
		print("   패배 위치: %s" % str(deaths))
	for e in data.enemies:
		for tier in ["normal", "elite", "boss"]:
			if (tier == "boss") != (e["id"] == "lava_golem"):
				continue
			var tt := 0
			var w := 0
			var hpl := 0
			var fus := 0
			var acts := 0
			for s in 100:
				var run = RunState.new(data, 9000 + s, {"encounters": [{"id": e["id"], "tier": tier}]})
				var t := 0
				while run.state.outcome == "ongoing" and t < 60:
					run.plan = AutoPlayer.best_plan(data, run.state)
					if run.plan.filled_count() == 0:
						run.plan.add_guard()
					fus += run.plan.fusions.size()
					acts += run.plan.filled_count() - run.plan.fusions.size()
					run.execute()
					t += 1
				tt += t
				if run.state.outcome == "victory":
					w += 1
					hpl += 120 - run.state.player_hp
			print("  %s(%s): 탐욕 평균 %.1f턴, 승률 %d%%, 승리 시 평균 피해 %.1f, 행동 중 융합 비율 %.0f%%" % [e["ko"], tier, tt / 100.0, w, float(hpl) / maxi(1, w), 100.0 * fus / maxi(1, acts)])
