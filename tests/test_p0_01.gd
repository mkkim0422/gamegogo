extends SceneTree
## P0-01: 예측 간단 모드 행동 칸의 '약점' 표시 검사.
## 실제 전투 화면(BattleScreen)을 SceneTree 에 올려 refresh() 뒤 칸 글자를 직접 읽는다.
const GameData = preload("res://scripts/core/game_data.gd")
const RunState = preload("res://scripts/core/run_state.gd")
const Battle = preload("res://scripts/ui/battle_screen.gd")
const C = preload("res://scripts/ui/ui_kit.gd")
const MARK := "약점"
var data
var bt
var run
var passed := 0
var failed := 0


func check(ok: bool, msg: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", msg)


func _initialize() -> void:
	_run_all.call_deferred()


func open_battle(enemy_id: String, hand: Array, tier := "normal", exps := {}) -> void:
	if bt != null:
		bt.queue_free()
		await process_frame
	data = GameData.new()
	check(data.load_all("res://"), "load data")
	data.set_experiments(exps)
	run = RunState.new(data, 7, {"encounters": [{"id": enemy_id, "tier": tier}]})
	bt = Battle.new()
	bt.setup(data, run, "dungeon", {"no_auto_quality": true, "settings": {"quality": 0, "shake": false, "flash": false, "speed": 0}})
	root.add_child(bt)
	await process_frame
	run.state.hand = hand.duplicate()
	run.plan.clear()
	bt.refresh()


func val(i: int) -> String:
	return bt.slot_nodes[i]["val"].text


func val_col(i: int) -> Color:
	return bt.slot_nodes[i]["val"].get_theme_color("font_color")


func hand_has_mark() -> bool:
	for cv in bt.cards:
		if MARK in cv._eff.text or MARK in cv._detail.text:
			return true
	return false


## 상세 모드 칸 글자의 기존 규칙: event_text(해당 칸 player 이벤트), 없으면 "처치 후 생략"
func detail_expected(i: int) -> String:
	var pv: Dictionary = run.preview()
	for ev in pv["events"]:
		if ev.get("slot", -1) == i and ev["type"] == "player":
			return bt.event_text(ev)
	return "처치 후 생략"


## 융합 첫 칸은 모드와 무관하게 "융합 대기 ▶" (기존 동작)
func is_hold(i: int) -> bool:
	return run.plan.is_fusion_start(i)


func check_detail_unchanged(label: String, slots: Array) -> void:
	check(not bt.detailed_preview, label + ": 기본은 간단 모드")
	var simple: Array = []
	for i in 4:
		simple.append(val(i))
	bt._toggle_preview()
	check(bt.detailed_preview, label + ": 상세 모드 전환")
	for i in slots:
		if is_hold(i):
			check(val(i) == "융합 대기 ▶", "%s: 상세 모드 융합 첫 칸 %d 그대로 ('%s')" % [label, i + 1, val(i)])
			continue
		check(val(i) == detail_expected(i), "%s: 상세 모드 칸 %d = event_text (실제 '%s' / 기대 '%s')" % [label, i + 1, val(i), detail_expected(i)])
	bt._toggle_preview()
	check(not bt.detailed_preview, label + ": 간단 모드 복귀")
	for i in 4:
		check(val(i) == simple[i], "%s: 간단 모드 복귀 후 칸 %d 동일" % [label, i + 1])


func text_width(s: String) -> float:
	var l: Label = bt.slot_nodes[0]["val"]
	return l.get_theme_font("font").get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x


func check_all_widths(label: String) -> void:
	var l: Label = bt.slot_nodes[0]["val"]
	var longest := ""
	var srcs: Array = data.cards.duplicate()
	srcs.append_array(data.fusions)
	for src in srcs:
		if not (src.get("effect", "") in ["damage", "expose_damage"]):
			continue
		# 약점 상대 원소를 찾아 실제 칸 글자 함수를 그대로 쓴다
		var enemy_el := ""
		for el in data.rules["weakness"].keys():
			if data.is_weak(String(src.get("element", "")), el):
				enemy_el = el
		var s: String = bt._simple_slot_text(src, enemy_el)
		check(s.ends_with(MARK), "%s: %s 약점 글자 생성 ('%s')" % [label, src["ko"], s])
		var w := text_width(s)
		check(w <= l.size.x, "%s: '%s' 폭 %.1f <= 칸 글자 폭 %.1f" % [label, s, w, l.size.x])
		if s.length() > longest.length():
			longest = s
	print("  [%s] 가장 긴 약점 칸 글자: '%s' 폭 %.1f / %.1f" % [label, longest, text_width(longest), l.size.x])


func _run_all() -> void:
	# 헤드리스에서는 재생을 시작한 소리가 끝나지 않아 종료 시 "resources still in use" ERROR 가 난다.
	# 이 테스트는 글자만 보므로 소리 목록을 비워 재생 자체를 막는다 (테스트 프로세스 안에서만, 파일은 그대로).
	var audio := root.get_node_or_null("Audio")
	if audio != null:
		audio._map = {}
	# --- A. 망령 기사(dark): 빛 공격은 약점, 불 공격·빛 회복·기본 방어는 아님
	await open_battle("undead_knight", ["purify", "fireball", "heal", "wall", "wave", "rock"])
	check(run.state.enemy_element == "dark", "undead_knight 는 dark")
	check(bt.slot_nodes[0]["val"].size.x == 206.0, "칸 글자 폭 206 유지")
	for i in 4:
		check(val(i) == "대기" and not (MARK in val(i)), "빈 칸 %d 은 '대기', 약점 없음" % (i + 1))
	run.plan.add_card(0)
	run.plan.add_card(1)
	run.plan.add_card(2)
	run.plan.add_guard()
	bt.refresh()
	check(val(0) == bt.effect_text(data.card_by_id["purify"]) + " · 약점", "purify 칸 = 기본 수치 + 약점 ('%s')" % val(0))
	check(MARK in val(0), "간단: dark 상대 purify(light 공격) 약점 표시")
	check(val_col(0) == C.C_GOLD_HI, "약점 칸 글자색 금색")
	check(val(1) == bt.effect_text(data.card_by_id["fireball"]), "간단: 비약점 fireball 은 기존 글자 그대로 ('%s')" % val(1))
	check(not (MARK in val(1)), "간단: dark 상대 fireball 약점 없음")
	check(val_col(1) == C.C_TEXT, "비약점 칸 글자색 기본")
	check(val(2) == bt.effect_text(data.card_by_id["heal"]) and not (MARK in val(2)), "간단: 약점 원소지만 회복(heal)은 약점 없음 ('%s')" % val(2))
	check(val(3) == "방어 %d" % int(data.rules["fallback_guard"]) and not (MARK in val(3)), "간단: 기본 방어 칸 약점 없음 ('%s')" % val(3))
	check(not hand_has_mark(), "손패 카드에는 약점 글자 없음 (A)")
	check(bt.cards[0]._eff.text == bt.effect_text(data.card_by_id["purify"]), "손패 purify 글자는 기본 수치 그대로")
	check_detail_unchanged("A", [0, 1, 2, 3])
	check(not hand_has_mark(), "상세 전환 뒤에도 손패 약점 글자 없음")

	# --- A2. 처치 후 미실행 칸: 약점이어도 흐린 색(C_DIM) 유지
	run.state.enemy_hp = 1
	run.plan.clear()
	run.plan.add_card(0)
	run.plan.add_card(4)
	bt.refresh()
	check(MARK in val(0) and val_col(0) == C.C_GOLD_HI, "처치하는 약점 칸은 금색")
	run.plan.clear()
	run.plan.add_card(1)
	run.plan.add_card(0)
	bt.refresh()
	check(MARK in val(1), "처치 후 칸도 글자는 약점 표시 ('%s')" % val(1))
	check(val_col(1) == C.C_DIM, "처치 후 미실행 약점 칸은 흐린 색 유지")
	check_detail_unchanged("A2", [0, 1])

	# --- B. 용암 골렘(earth, 보스): 바람 공격 약점. 나머지 빈 칸은 대기
	await open_battle("lava_golem", ["blade", "gust", "wall", "heal", "fireball", "bolt"], "boss")
	check(run.state.enemy_element == "earth", "lava_golem 은 earth")
	run.plan.add_card(0)
	run.plan.add_card(4)
	bt.refresh()
	check(MARK in val(0), "간단: earth 상대 blade(wind 공격) 약점 표시 ('%s')" % val(0))
	check(not (MARK in val(1)), "간단: earth 상대 fireball 약점 없음")
	check(val(2) == "대기" and val(3) == "대기", "남은 칸은 대기")
	check(not hand_has_mark(), "손패 카드에는 약점 글자 없음 (B)")
	check_detail_unchanged("B", [0, 1])

	# --- C. 화염 짐승(fire): 물 공격·물 융합(침식 붕괴) 약점, 물 노출(erosion)·융합 첫 칸은 아님
	await open_battle("flame_beast", ["wave", "rock", "erosion", "wave", "fireball", "wall"])
	check(run.state.enemy_element == "fire", "flame_beast 는 fire")
	run.plan.add_card(0)
	run.plan.add_card(1)
	run.plan.add_card(2)
	run.plan.add_card(3)
	check(run.plan.fuse(0, data, run.state.hand), "water|earth 융합")
	bt.refresh()
	var recipe: Dictionary = data.get_recipe("water", "earth")
	check(recipe.get("effect", "") == "expose_damage", "침식 붕괴는 expose_damage")
	check(val(0) == "융합 대기 ▶" and not (MARK in val(0)), "간단: 융합 첫 칸(fusion_hold) 약점 없음 ('%s')" % val(0))
	check(val(1) == bt.effect_text(recipe) + " 약점", "간단: 침식 붕괴 칸 = 기본 수치 + 약점 ('%s')" % val(1))
	check(val_col(1) == C.C_GOLD_HI, "약점 융합 칸 글자색 금색")
	check(val(2) == bt.effect_text(data.card_by_id["erosion"]) and not (MARK in val(2)), "간단: 약점 원소지만 노출(erosion)은 약점 없음 ('%s')" % val(2))
	check(MARK in val(3), "간단: fire 상대 wave(water 공격) 약점 표시 ('%s')" % val(3))
	check(not hand_has_mark(), "손패 카드에는 약점 글자 없음 (C)")
	check_detail_unchanged("C", [0, 1, 2, 3])
	check_all_widths("기본 데이터")

	# --- D. 실험(fusion_roles): '피해 44 · 방해 8 · 약점' 처럼 가장 긴 글자도 칸 폭 안
	await open_battle("abyss_wraith", ["fireball", "gust", "wall", "heal", "wave", "rock"], "normal", {"fusion_roles": true, "recipe": "wind_dark"})
	check(run.state.enemy_element == "wind", "abyss_wraith 는 wind")
	run.plan.add_card(0)
	run.plan.add_card(1)
	check(run.plan.fuse(0, data, run.state.hand), "fire|wind 융합")
	bt.refresh()
	check(val(1).contains("방해") and val(1).ends_with(" · 약점"), "실험: 화염 폭풍(방해 포함) 약점 표시 ('%s')" % val(1))
	check(text_width(val(1)) <= bt.slot_nodes[1]["val"].size.x, "실험: '%s' 폭 %.1f 이 칸 안" % [val(1), text_width(val(1))])
	check_all_widths("실험 데이터")
	check_detail_unchanged("D", [0, 1])
	data.set_experiments({})

	bt.queue_free()
	bt = null
	run = null
	data = null
	for i in 5:
		await process_frame
	print("RESULT: ", passed, " passed, ", failed, " failed")
	quit(0 if failed == 0 else 1)
