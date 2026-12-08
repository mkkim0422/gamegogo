extends Node
## 통합 QA: 실제 창에서 메인 씬을 마우스 클릭으로 조작하며 캡처·검증한다.
## 사용: godot --path . --resolution 1280x720 res://scenes/qa.tscn -- --out=captures/720p [--mode=flow|equiv|bench|movie]
## 저장은 user://qa_save/ 로 격리 (실제 플레이 저장을 건드리지 않음).

const Main = preload("res://scripts/main.gd")
const SaveManager = preload("res://scripts/core/save_manager.gd")
const RunState = preload("res://scripts/core/run_state.gd")
const Battle = preload("res://scripts/ui/battle_screen.gd")

var out := "captures/qa"
var mode := "flow"
var main: Control
var log_lines: Array = []
var passed := 0
var failed := 0
var peak_db := -200.0
var _sampling := true


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--mode="):
			mode = a.substr(7)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out))
	DirAccess.make_dir_recursive_absolute("user://qa_save/")
	_go.call_deferred()


func _process(_d: float) -> void:
	if _sampling:
		var m := AudioServer.get_bus_index("Master")
		peak_db = maxf(peak_db, maxf(AudioServer.get_bus_peak_volume_left_db(m, 0), AudioServer.get_bus_peak_volume_right_db(m, 0)))


func _new_main(clear := true) -> void:
	if main != null:
		main.queue_free()
		await get_tree().process_frame
	get_tree().paused = false
	var sm = SaveManager.new("user://qa_save/")
	if clear:
		sm.clear_run()
		var d := DirAccess.open("user://qa_save/")
		d.remove("elemental_meta.json")
		d.remove("elemental_meta.json.bak")
	main = Control.new()
	main.set_script(Main)
	main.name = "Main"
	add_child(main)
	# 저장 경로 격리 + 고정 시드
	main.saves = sm
	main.meta = sm.load_meta()
	main.fixed_seed = 7
	main.apply_settings()
	main.show_title()
	await wait(0.5)


func note(s: String) -> void:
	print(s)
	log_lines.append(s)


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		note("PASS  " + msg)
	else:
		failed += 1
		note("FAIL  " + msg)


func wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func shot(name_: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://%s/%s.png" % [out, name_])
	note("shot  " + name_)


func node(name_: String) -> Control:
	return main.find_child(name_, true, false) as Control


## 실제 마우스 이벤트로 클릭 (창 크기에 맞춰 좌표 변환)
func click(c: Control) -> void:
	if c == null:
		check(false, "클릭 대상 없음")
		return
	var k := float(get_window().size.x) / 1920.0
	var p := c.get_global_rect().get_center() * k
	var mm := InputEventMouseMotion.new()
	mm.position = p
	mm.global_position = p
	Input.parse_input_event(mm)
	await get_tree().process_frame
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = p
		ev.global_position = p
		Input.parse_input_event(ev)
		await get_tree().process_frame
	await get_tree().process_frame


func key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await get_tree().process_frame
	await get_tree().process_frame


func _go() -> void:
	var a = main_audio()
	if a != null:
		a.log_enabled = true
	match mode:
		"flow":
			await _flow()
		"equiv":
			await _equiv()
		"bench":
			await _bench()
		"movie":
			await _movie()
	_sampling = false
	note("")
	note("QA RESULT (%s, 창 %s): %d passed, %d failed" % [mode, str(get_window().size), passed, failed])
	note("오디오 마스터 버스 최대 피크: %.1f dB (0 dB 이상이면 클리핑)" % peak_db)
	if a != null:
		var uniq := {}
		for k in a.played_log:
			uniq[k] = int(uniq.get(k, 0)) + 1
		note("재생 요청된 소리 %d종: %s" % [uniq.size(), str(uniq)])
	var f := FileAccess.open("res://%s/_qa_%s.txt" % [out, mode], FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	f.close()
	get_tree().quit(0 if failed == 0 else 1)


func main_audio() -> Node:
	return get_tree().root.get_node_or_null("Audio")


func b() -> Control:
	return main.battle


## 전투를 빠르게 끝낸다 (QA 진행용): 적 HP 1 → 첫 피해 카드로 처치
func _win_battle_fast() -> void:
	b().on_speed(2)
	main.session.state.enemy_hp = 1
	main.session.state.hand = ["fireball", "heal", "heal", "heal", "heal", "heal"]
	b().refresh()
	await key(KEY_1)
	await key(KEY_SPACE)
	var t := 0.0
	while main.screen_name == "battle" and t < 6.0:
		await wait(0.1)
		t += 0.1


func _goto_type(want: Array) -> String:
	# 지도에서 원하는 유형을 우선 선택 (없으면 첫 칸)
	var av: Array = main.game.available_nodes()
	var pick: int = av[0]
	for i in av:
		if main.game.map["layers"][main.game.layer + 1][i]["type"] in want:
			pick = i
			break
	await click(node("Node_%d_%d" % [main.game.layer + 1, pick]))
	await wait(0.6)
	return main.game.current_node()["type"]


# ================================================================ 전체 흐름

func _flow() -> void:
	await _new_main()
	check(main.screen_name == "title", "타이틀 화면 표시")
	check(node("BtnContinue").disabled, "저장 없음 → 이어하기 비활성")
	await shot("01_title")
	main.open_settings()
	await wait(0.3)
	await shot("16_settings")
	var sl := node("Slider_bgm") as HSlider
	sl.value = 0.3
	await wait(0.2)
	check(absf(float(main.meta["settings"]["bgm"]) - 0.3) < 0.01, "BGM 음량 슬라이더 → 설정 반영")
	var a = main_audio()
	var db_low: float = AudioServer.get_bus_volume_db(AudioServer.get_bus_index("BGM"))
	sl.value = 0.7
	await wait(0.1)
	check(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("BGM")) > db_low, "BGM 버스 음량이 슬라이더를 따라감")
	check(AudioServer.get_bus_index("SFX") >= 0 and AudioServer.get_bus_index("BGM") >= 0, "Master/BGM/SFX 버스 존재")
	await click(node("BtnClose"))
	main.open_help()
	await wait(0.3)
	await shot("17_help")
	await key(KEY_ESCAPE)
	await wait(0.2)
	check(main.overlay == null, "Esc 로 도움말 닫기")

	await click(node("BtnNew"))
	await wait(0.6)
	check(main.screen_name == "dealer", "딜러의 방 진입")
	check(a.current_bgm() == "dealer", "딜러의 방 BGM")
	await shot("02_dealer_room")
	await click(node("BtnStart"))
	await wait(0.7)
	check(main.screen_name == "map", "던전 지도 진입")
	check(main.saves.has_run(), "던전 입장 시 자동 저장")
	await shot("03_map")

	# --- 첫 전투
	await click(node("Node_0_0"))
	await wait(0.35)
	check(main.screen_name == "battle", "전투 진입")
	await shot("04_card_deal")
	await wait(1.3)
	check(a.current_bgm() == "battle", "전투 BGM")
	var s = main.session
	s.state.hand = ["wave", "fireball", "gust", "rock", "heal", "bolt"]
	b().refresh()
	check(b().btn_execute.disabled, "빈 계획에서는 실행 버튼 비활성 (최소 1행동)")
	await key(KEY_SPACE)
	check(not b().busy, "빈 계획에서 Space 눌러도 실행 안 됨")
	await click(b().cards[0])
	check(s.plan.filled_count() == 1, "마우스 클릭으로 카드 선택")
	await key(KEY_2)
	await key(KEY_3)
	await key(KEY_4)
	check(s.plan.filled_count() == 4, "키보드 1~6 으로 카드 선택")
	await key(KEY_5)
	check(s.plan.filled_count() == 4, "5번째 카드는 들어가지 않음 (최대 4칸)")
	await click(b().fuse_btns[1])
	check(s.plan.is_fusion_start(1), "융합 버튼 클릭 → 융합")
	await wait(0.5)
	await shot("05_fusion_preview")
	var pv: Dictionary = s.preview()
	var hp0: int = s.state.player_hp
	await click(b().btn_execute)
	check(b().busy, "실행 버튼 클릭 → 실행 시작")
	# 입력 잠금: 실행 중 카드·키 입력이 계획을 바꾸지 않아야 한다
	var cnt: int = s.plan.filled_count()
	await click(b().cards[4])
	await key(KEY_G)
	await key(KEY_R)
	await key(KEY_SPACE)
	check(s.plan.filled_count() == cnt and s.state.redeals_left == 1, "실행 중 입력 잠금 (클릭·단축키 무시)")
	await wait(0.2)
	await shot("06_player_cast_motion")
	await wait(0.33)
	await shot("07_basic_spell_hit")
	var t := 0.0
	var got := {}
	while b() != null and b().busy and t < 14.0:
		await wait(0.05)
		t += 0.05
		if not got.has("fusion") and b().banner.modulate.a > 0.9 and b().fx.get_child_count() > 3:
			await wait(0.75)
			await shot("08_fusion_spell")
			got["fusion"] = true
		if not got.has("enemy") and b().player.pose in ["hit", "guard"] and b().enemy.sprite.position.x < -60:
			await shot("09_enemy_attack_player_hit")
			got["enemy"] = true
	check(got.has("fusion"), "융합 마법 연출 캡처")
	check(got.has("enemy"), "적 공격·주인공 피격 캡처")
	check(s.state.player_hp == int(pv["summary"]["player_hp_after"]), "화면 실행 후 내 HP = 예상 (%d)" % s.state.player_hp)
	check(s.state.enemy_hp == int(pv["summary"]["enemy_hp_after"]), "화면 실행 후 적 HP = 예상 (%d)" % s.state.enemy_hp)
	check(b().p_hp_lbl.text.begins_with(str(s.state.player_hp) + " "), "HP 바 표시 = 실제 HP")
	check(hp0 >= s.state.player_hp, "HP 변화 방향 정상")
	await wait(0.8)
	# 재배분 (키보드 R)
	var hand_before: Array = s.state.hand.duplicate()
	await key(KEY_R)
	check(s.state.redeals_left == 0, "R 키 재배분 → 남은 횟수 0")
	await key(KEY_R)
	check(s.state.redeals_left == 0 and not b().busy, "재배분 소진 후 R 무효")
	await key(KEY_G)
	check(s.plan.filled_count() == 1, "G 키 기본 방어")
	await key(KEY_BACKSPACE)
	check(s.plan.filled_count() == 0, "Backspace 선택 취소")
	# 일시정지
	await key(KEY_ESCAPE)
	await wait(0.3)
	check(main.overlay_name == "pause" and get_tree().paused, "Esc → 일시정지")
	await shot("15_pause")
	await click(node("BtnResume"))
	check(not get_tree().paused, "계속하기 → 재개")
	await _win_battle_fast()
	check(main.screen_name == "reward", "승리 → 보상 화면")
	check(main.game.pending["relic_choices"].size() == 3, "첫 승리 유물 3택")
	await wait(0.4)
	await shot("12_reward")
	var first_relic: String = main.game.pending["relic_choices"][0]
	await click(node("Take_" + first_relic))
	await wait(0.4)
	check(first_relic in main.game.relics, "유물 클릭 → 획득")
	await click(node("BtnLeave"))
	await wait(0.6)
	check(main.screen_name == "map", "보상 후 지도")

	# --- 저장 후 이어하기
	var snap := JSON.stringify(main.game.to_dict())
	await key(KEY_ESCAPE)
	await wait(0.2)
	await click(node("BtnToTitle"))
	await wait(0.5)
	check(main.screen_name == "title" and not node("BtnContinue").disabled, "타이틀로 → 이어하기 활성")
	await click(node("BtnContinue"))
	await wait(0.6)
	check(main.screen_name == "map" and JSON.stringify(main.game.to_dict()) == snap, "이어하기 → 같은 상태로 복귀")

	# --- 유물 발동 캡처: 화염 피해 유물을 쥐고 화염구 (QA 용으로 직접 지급)
	var fire_relic := "ember_shard"
	main.game.add_relic(fire_relic)
	var seen := {}
	var guard := 0
	while main.game.phase != "victory" and main.game.phase != "defeat" and guard < 12:
		guard += 1
		var want := ["shop"] if not seen.has("shop") else (["event", "treasure", "rest", "elite"])
		var ty: String = await _goto_type(want)
		seen[ty] = true
		match main.game.phase:
			"battle":
				await wait(1.2)
				b().on_speed(0)
				if ty == "boss":
					check(a.current_bgm() == "boss", "보스 BGM")
					check(b().e_tag_lbl.text == "보스", "보스 표시")
					await shot("13_boss_battle")
					# 보스 강공격 연출 확인: 방어 없이 한 턴
					main.session.state.hand = ["flare", "heal", "wall", "heal", "heal", "heal"]
					b().refresh()
					await key(KEY_1)
					await key(KEY_SPACE)
					var tt := 0.0
					var strong := false
					while b().busy and tt < 12.0:
						await wait(0.05)
						tt += 0.05
						if not strong and b().tint_rect.color.a > 0.4 and b().enemy.sprite.position.x < -100:
							await shot("13b_boss_strong_attack")
							strong = true
					check(strong, "보스 강공격 연출 캡처")
					await wait(0.8)
				elif not seen.has("relic_fx"):
					main.session.state.hand = ["fireball", "heal", "heal", "heal", "heal", "heal"]
					b().refresh()
					check(b().relic_icons.has(fire_relic), "전투 화면에 보유 유물 아이콘 표시")
					await key(KEY_1)
					var pv2: Dictionary = main.session.preview()
					var e0: Dictionary = {}
					for e in pv2["events"]:
						if e["type"] == "player" and e0.is_empty():
							e0 = e
					check(fire_relic in e0.get("relics", []), "유물이 미리보기에 반영")
					await key(KEY_SPACE)
					await wait(0.78)
					await shot("10_relic_trigger")
					seen["relic_fx"] = true
					while b().busy:
						await wait(0.1)
					await wait(0.6)
				if main.screen_name == "battle":
					await _win_battle_fast()
				if main.game.phase == "reward":
					await wait(0.3)
					var ch: Array = main.game.pending.get("relic_choices", [])
					if not ch.is_empty():
						await click(node("Take_" + ch[0]))
						await wait(0.3)
					await click(node("BtnLeave"))
					await wait(0.5)
			"shop":
				await wait(0.3)
				main.game.gold = 200
				main.show_shop()
				await wait(0.4)
				await shot("11_shop")
				var rid: String = main.game.pending["relics"][0]
				var g0: int = main.game.gold
				await click(node("Buy_" + rid))
				await wait(0.4)
				check(main.game.gold == g0 - main.game.price_of("relic", rid) or rid in main.game.relics, "상점 유물 클릭 구매")
				var cid: String = main.game.pending["upgrades"][0]
				await click(node("Up_" + cid))
				await wait(0.4)
				check(int(main.game.upgrades.get(cid, 0)) == 1, "상점 마법 강화 구매")
				await click(node("BuyRedeal"))
				await wait(0.4)
				check(main.game.redeal_charms == 1, "재배분 부적 구매")
				await shot("11b_shop_after_buy")
				await click(node("BtnLeave"))
				await wait(0.5)
			"rest":
				main.game.hp = 60
				main.show_rest()
				await wait(0.4)
				await shot("18_rest")
				await click(node("BtnRest"))
				await wait(0.4)
				check(main.game.hp == 60 + int(main.data.dungeon["rest"]["heal"]), "휴식 회복")
				check(a.current_bgm() == "rest", "휴식 BGM")
				await click(node("BtnLeave"))
				await wait(0.5)
			"event":
				await wait(0.3)
				await shot("19_event")
				var n: int = main.game.current_event()["choices"].size()
				await click(node("Choice_%d" % (n - 1)))
				await wait(0.4)
				check(main.game.pending.has("result"), "사건 선택 → 결과")
				await click(node("BtnLeave"))
				await wait(0.5)
			"treasure":
				await wait(0.3)
				await shot("20_treasure")
				await click(node("BtnLeave"))
				await wait(0.5)
	check(main.game.phase == "victory", "보스 처치 → 런 승리 (%s)" % main.game.phase)
	check(main.screen_name == "result", "승리 화면")
	check(int(main.meta["aether"]) > 0, "에테르 영구 적립 (%d)" % int(main.meta["aether"]))
	check(not main.saves.has_run(), "런 종료 → 런 저장 삭제")
	check(a.current_bgm() == "victory", "승리 BGM")
	await wait(0.5)
	await shot("14_victory")
	var ae: int = int(main.meta["aether"])

	# --- 패배 → 재시작
	await click(node("BtnRetry"))
	await wait(0.6)
	check(main.screen_name == "map" and main.game.hp == main.game.max_hp and main.game.relics.is_empty(), "다시 도전 → 새 런 (HP·유물 초기화)")
	check(int(main.meta["aether"]) == ae, "새 런에서도 에테르 유지")
	await click(node("Node_0_0"))
	await wait(1.5)
	b().on_speed(2)
	var guard2 := 0
	while main.screen_name == "battle" and guard2 < 20:
		guard2 += 1
		main.session.state.player_hp = 1
		b().refresh()
		await key(KEY_1)
		await key(KEY_SPACE)
		await wait(0.4)
	await wait(1.4)
	check(main.game.phase == "defeat" and main.screen_name == "result", "HP 0 → 패배 화면")
	await shot("15b_defeat")
	check(not main.saves.has_run(), "패배 → 런 저장 삭제")
	await click(node("BtnDealer"))
	await wait(0.5)
	check(main.screen_name == "dealer", "패배 후 딜러의 방으로")

	# --- 손상 저장 복구 (화면 경로)
	await click(node("BtnStart"))
	await wait(0.5)
	main.game.gold = 77
	main.saves.save_run(main.game)
	main.game.gold = 78
	main.saves.save_run(main.game)
	var f := FileAccess.open("user://qa_save/elemental_run.json", FileAccess.WRITE)
	f.store_string("{ broken")
	f.close()
	main.game = null
	main.show_title()
	await wait(0.4)
	await click(node("BtnContinue"))
	await wait(0.6)
	check(main.screen_name == "map" and main.game != null and main.game.gold == 77, "손상된 저장 → 백업으로 이어하기")
	await shot("21_recovered_save_notice")
	for n in ["elemental_run.json", "elemental_run.json.bak"]:
		var f2 := FileAccess.open("user://qa_save/" + n, FileAccess.WRITE)
		f2.store_string("zzz")
		f2.close()
	main.game = null
	main.show_title()
	await wait(0.4)
	await click(node("BtnContinue"))
	await wait(0.6)
	check(main.screen_name == "title" and main.game == null, "저장 전부 손상 → 크래시 없이 타이틀 + 안내")
	await shot("22_corrupt_save_notice")
	check(node("BtnContinue").disabled, "손상 저장 정리 후 이어하기 비활성")

	# --- 개발용 4연전 모드 유지
	main.start_dev_battle()
	await wait(1.4)
	check(main.screen_name == "battle" and b().mode == "gauntlet" and main.session.encounters.size() == 4, "개발용 4연전 모드 유지")
	await shot("23_dev_gauntlet")
	var sb = RunState.new(main.data, 7)
	var sa = RunState.new(main.data, 7)
	check(sa.state.hand == sb.state.hand, "개발 모드는 고정 시드 (같은 배분)")


# ================================================================ 1x / 2x / 즉시 / 중간 스킵 결과 동일성

func _run_battle_script(speed: int, skip_mid: bool) -> Dictionary:
	if main != null:
		main.queue_free()
		main = null
		await get_tree().process_frame
	var data = Main.GameData.new()
	data.load_all("res://")
	var relics: Array = []
	for r in data.relics:
		if r["hook"] in ["damage_bonus", "thorns", "end_turn_heal", "guard_bonus"] and relics.size() < 5:
			relics.append(r["id"])
	var run = RunState.new(data, 99, {"encounters": [{"id": "flame_beast", "tier": "elite"}], "relics": relics})
	var bt = Battle.new()
	bt.setup(data, run, "dungeon", {"no_auto_quality": true})
	add_child(bt)
	await wait(0.3)
	bt.on_speed(speed)
	var results: Array = []
	var shown: Array = []
	bt.turn_done.connect(func(res: Dictionary): results.append(JSON.stringify(res["events"])))
	var done := [false]
	bt.finished.connect(func(_o): done[0] = true)
	var turn := 0
	while run.state.outcome == "ongoing" and turn < 30:
		# 고정 스크립트: 앞에서부터 4장, 가능한 첫 융합
		for i in 4:
			bt.on_card_pressed(i)
		for i in 3:
			if run.plan.can_fuse(i, data, run.state.hand):
				bt.on_fuse(i)
				break
		bt.on_execute()
		if skip_mid:
			await wait(0.25 + 0.2 * (turn % 3))
			bt.request_skip()
		while bt.busy:
			await get_tree().process_frame
		shown.append("%s|%s" % [bt.p_hp_lbl.text, bt.e_hp_lbl.text])
		turn += 1
	var outd := {"events": results, "shown": shown, "hp": run.state.player_hp, "ehp": run.state.enemy_hp, "outcome": run.state.outcome, "turns": turn}
	bt.queue_free()
	await get_tree().process_frame
	return outd


func _equiv() -> void:
	var base: Dictionary = await _run_battle_script(2, false)
	note("기준(즉시): %d턴, 결과 %s, HP %d" % [base["turns"], base["outcome"], base["hp"]])
	check(base["outcome"] != "ongoing", "기준 전투가 끝까지 진행됨")
	for cfg in [["1x", 0, false], ["2x", 1, false], ["1x + 매 턴 중간 스킵", 0, true], ["2x + 매 턴 중간 스킵", 1, true]]:
		var r: Dictionary = await _run_battle_script(cfg[1], cfg[2])
		check(JSON.stringify(r["events"]) == JSON.stringify(base["events"]), "%s: 판정 이벤트가 즉시 모드와 동일 (턴 %d)" % [cfg[0], r["turns"]])
		check(r["events"].size() == r["turns"], "%s: 턴마다 결과 1회만 확정 (누락·중복 없음)" % cfg[0])
		check(r["hp"] == base["hp"] and r["ehp"] == base["ehp"] and r["outcome"] == base["outcome"], "%s: 최종 HP·승패 동일" % cfg[0])
		check(JSON.stringify(r["shown"]) == JSON.stringify(base["shown"]), "%s: 턴 종료 시 화면 HP 표시 동일" % cfg[0])


# ================================================================ FPS

func _bench() -> void:
	var data = Main.GameData.new()
	data.load_all("res://")
	for q in [2, 1, 0]:
		var run = RunState.new(data, 5, {"encounters": [{"id": "lava_golem", "tier": "boss"}]})
		var bt = Battle.new()
		bt.setup(data, run, "dungeon", {"no_auto_quality": true, "settings": {"quality": q, "shake": true, "speed": 0}})
		add_child(bt)
		await wait(1.5)
		var idle: Array = []
		var t0 := Time.get_ticks_usec()
		var f0 := Engine.get_frames_drawn()
		await wait(2.0)
		var idle_fps := float(Engine.get_frames_drawn() - f0) / (float(Time.get_ticks_usec() - t0) / 1e6)
		var fps_list: Array = []
		var worst := 9999.0
		for turn in 3:
			run.state.hand = ["fireball", "flare", "gust", "fireball", "wave", "rock"]
			run.state.player_hp = 120
			bt.refresh()
			for i in 4:
				bt.on_card_pressed(i)
			bt.on_fuse(0)
			bt.on_fuse(2)
			bt.on_execute()
			var t1 := Time.get_ticks_usec()
			var f1 := Engine.get_frames_drawn()
			var last := Time.get_ticks_usec()
			while bt.busy:
				await get_tree().process_frame
				var now := Time.get_ticks_usec()
				worst = minf(worst, 1e6 / maxf(1.0, float(now - last)))
				last = now
			fps_list.append(float(Engine.get_frames_drawn() - f1) / (float(Time.get_ticks_usec() - t1) / 1e6))
			if run.state.outcome != "ongoing":
				break
		var avg := 0.0
		for v in fps_list:
			avg += v
		avg /= maxf(1.0, fps_list.size())
		note("효과 품질 %s: 대기 %.1f fps / 융합 2회 턴 연출 평균 %.1f fps / 최저 순간 %.1f fps" % [["끔", "낮음", "높음"][q], idle_fps, avg, worst])
		bt.queue_free()
		await wait(0.3)
	note("창 %s, vsync %s, 화면 주사율 %.0f Hz" % [str(get_window().size), str(DisplayServer.window_get_vsync_mode()), DisplayServer.screen_get_refresh_rate()])


# ================================================================ 영상 (--write-movie 와 함께 실행)

func _movie() -> void:
	var data = Main.GameData.new()
	data.load_all("res://")
	var relics: Array = []
	for r in data.relics:
		if r["hook"] == "damage_bonus" and relics.size() < 2:
			relics.append(r["id"])
	var run = RunState.new(data, 3, {"encounters": [{"id": "lava_golem", "tier": "boss"}], "relics": relics})
	run.state.enemy_hp = 150
	var bt = Battle.new()
	bt.setup(data, run, "dungeon", {"no_auto_quality": true})
	add_child(bt)
	await get_tree().create_timer(1.6).timeout
	var hands := [["wave", "fireball", "gust", "rock", "heal", "bolt"], ["wall", "bolt", "fireball", "blade", "purify", "mark"], ["fireball", "flare", "wall", "heal", "erosion", "gust"]]
	var fuses := [[1], [1], [0, 2]]
	for k in 3:
		if run.state.outcome != "ongoing":
			break
		run.state.hand = hands[k]
		bt.refresh()
		bt._deal_anim()
		await get_tree().create_timer(1.2).timeout
		for i in 4:
			bt.on_card_pressed(i)
			await get_tree().create_timer(0.3).timeout
		for fi in fuses[k]:
			bt.on_fuse(fi)
			await get_tree().create_timer(0.7).timeout
		bt.on_execute()
		while bt.busy:
			await get_tree().process_frame
		await get_tree().create_timer(1.0).timeout
	await get_tree().create_timer(1.5).timeout
