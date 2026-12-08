extends Node
## 대표 전투(은발 마도사 vs 용암 골렘) 검증용 실행기. 실제 전투 화면·실제 판정 엔진을 그대로 쓴다.
## 사용: godot --path . --resolution 1280x720 res://scenes/slice.tscn -- --mode=<m> --out=<폴더>
##   --mode=ui      조작 화면 상태별 캡처 (빈 계획 / 선택·융합 / 실행 중 / 결과)
##   --mode=spell --spell=fireball     한 마법만 실행 (--write-movie 와 함께 쓰면 프레임 단위 검수용 영상)
##   --mode=battle  대표 전투 한 판을 끝까지 (--write-movie 와 함께: 실제 플레이 영상)
##   --mode=bench   효과 품질별 프레임 시간(평균·최악) 측정. 첫 사용 끊김 포함.
## 화면 연출은 판정에 관여하지 않는다. 손패만 고정해 같은 장면을 재현한다.

const GameData = preload("res://scripts/core/game_data.gd")
const RunState = preload("res://scripts/core/run_state.gd")
const Battle = preload("res://scripts/ui/battle_screen.gd")

var out := "captures/slice"
var mode := "ui"
var spell := "fireball"
var speed := 0
var enemy_id := "lava_golem"
var tier := "boss"
var scales := {}
var pres := {}
var tag := ""
var exp_cfg := {}
var recipe := "water_light"
var data
var run
var bt
var lines: Array = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--mode="):
			mode = a.substr(7)
		elif a.begins_with("--spell="):
			spell = a.substr(8)
		elif a.begins_with("--speed="):
			speed = int(a.substr(8))
		elif a.begins_with("--enemy="):
			enemy_id = a.substr(8)
			tier = "boss" if enemy_id == "lava_golem" else "normal"
		elif a.begins_with("--scale="):      # 주인공,일반,보스  예: --scale=0.75,0.8,0.85
			var v := a.substr(8).split(",")
			scales = {"player": float(v[0]), "normal": float(v[1]), "elite": float(v[1]), "boss": float(v[2])}
		elif a.begins_with("--power="):      # 기본,융합 이펙트 배율
			var v2 := a.substr(8).split(",")
			pres["vfx_power"] = {"basic": float(v2[0]), "fusion": float(v2[1])}
		elif a.begins_with("--recipe="):
			recipe = a.substr(9)
		elif a.begins_with("--tag="):
			tag = a.substr(6)
		elif a.begins_with("--pres="):       # 개발용: 연출 목록 덮어쓰기 JSON 파일
			var raw = JSON.parse_string(FileAccess.get_file_as_string(a.substr(7)))
			if raw is Dictionary:
				pres.merge(raw, true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out))
	_go.call_deferred()


func note(s: String) -> void:
	print(s)
	lines.append(s)


func wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func shot(name_: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://%s/%s.png" % [out, name_])


func _new_battle(settings := {}, enemy_hp := -1) -> void:
	if bt != null:
		bt.queue_free()
		await get_tree().process_frame
	data = GameData.new()
	data.load_all("res://")
	data.set_experiments(exp_cfg)
	run = RunState.new(data, 11, {"encounters": [{"id": enemy_id, "tier": tier}]})
	if enemy_hp > 0:
		run.state.enemy_hp = enemy_hp
	var st := {"quality": 2, "shake": true, "flash": true, "speed": speed}
	st.merge(settings, true)
	bt = Battle.new()
	bt.setup(data, run, "dungeon", {"no_auto_quality": true, "settings": st, "label": "7층 보스전" if tier == "boss" else "3층 전투", "gold": 92, "actor_scale": scales, "presentation": pres})
	add_child(bt)
	await wait(1.4)


func _set_hand(h: Array) -> void:
	run.state.hand = h
	run.plan.clear()
	bt.refresh()


func _play_turn(picks: Array, fuses: Array, think := 0.28) -> void:
	for i in picks:
		bt.on_card_pressed(i)
		await wait(think)
	for f in fuses:
		bt.on_fuse(f)
		await wait(think * 2.0)
	await wait(0.35)
	bt.on_execute()
	while bt.busy:
		await get_tree().process_frame


func _go() -> void:
	match mode:
		"ui": await _ui()
		"spell": await _spell()
		"battle": await _battle()
		"bench": await _bench()
		"comp": await _comp()
		"exp": await _exp()
	var f := FileAccess.open("res://%s/_slice_%s.txt" % [out, mode], FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(lines))
		f.close()
	get_tree().quit()


func _ui() -> void:
	await _new_battle()
	_set_hand(["fireball", "gust", "wall", "heal", "blade", "bolt"])
	await wait(0.3)
	await shot("ui_01_empty_plan")
	bt.on_card_pressed(0)
	bt.on_card_pressed(1)
	bt.on_card_pressed(2)
	bt.on_fuse(0)
	await wait(1.6)
	await shot("ui_02_selected_fused")
	bt.on_card_pressed(3)
	await wait(0.2)
	await shot("ui_03_full_plan")
	bt._toggle_preview()
	await wait(0.3)
	await shot("ui_03b_detail_preview")
	bt._toggle_preview()
	await wait(0.2)
	bt.on_execute()
	await wait(0.5)
	await shot("ui_04_executing_readonly")
	while bt.busy:
		await get_tree().process_frame
	await wait(0.8)
	await shot("ui_05_next_turn")
	# 약점 표시 확인: 간단 모드 칸의 '약점' 글자(잘림·겹침)와 상세 모드 비교
	var base_enemy := enemy_id
	var base_tier := tier
	# 용암 골렘(대지) ← 바람 공격이 약점
	await _weak_shots("ui_06_weak_golem", ["blade", "fireball", "wall", "blade", "heal", "bolt"], [0, 1, 2, 3], [])
	# 화염 짐승(불) ← 물 공격·물 융합(침식 붕괴: 가장 긴 글)이 약점, 침식(노출)은 표시 없음
	enemy_id = "flame_beast"
	tier = "normal"
	await _weak_shots("ui_07_weak_beast", ["wave", "rock", "erosion", "wave", "fireball", "wall"], [0, 1, 2, 3], [0])
	# 실험(융합 역할, 기본 꺼짐): 방해가 붙은 가장 긴 글 '피해 N · 방해 N · 약점'
	enemy_id = "abyss_wraith"
	exp_cfg = {"fusion_roles": true}
	await _weak_shots("ui_08_weak_wraith_exp", ["fireball", "gust", "fireball", "wall", "heal", "rock"], [0, 1, 2, 3], [0])
	exp_cfg = {}
	enemy_id = base_enemy
	tier = base_tier
	note("ui 캡처 5장 + 약점 표시 6장 저장")


func _weak_shots(name_: String, hand: Array, picks: Array, fuses: Array) -> void:
	await _new_battle()
	_set_hand(hand)
	for i in picks:
		bt.on_card_pressed(i)
	for f in fuses:
		bt.on_fuse(f)
	await wait(2.4)      # 융합 알림·배너가 사라진 뒤 찍는다
	var texts: Array = []
	for d in bt.slot_nodes:
		texts.append(d["val"].text)
	note("%s 간단 모드 칸 글: %s" % [name_, str(texts)])
	await shot(name_ + "_simple")
	bt._toggle_preview()
	await wait(0.3)
	await shot(name_ + "_detail")
	bt._toggle_preview()


func _spell() -> void:
	await _new_battle()
	var hands := {
		"fireball": [["fireball", "wave", "rock", "mark", "bolt", "purify"], [0], []],
		"blade": [["blade", "wave", "rock", "mark", "bolt", "purify"], [0], []],
		"wall": [["wall", "wave", "rock", "mark", "bolt", "purify"], [0], []],
		"heal": [["heal", "wave", "rock", "mark", "bolt", "purify"], [0], []],
		"fire_wind": [["fireball", "gust", "rock", "mark", "bolt", "purify"], [0, 1], [0]],
	}
	var h: Array = hands.get(spell, hands["fireball"])
	if spell == "heal":
		run.state.player_hp = 70
	_set_hand(h[0])
	await wait(0.5)
	await _play_turn(h[1], h[2])
	await wait(0.6)
	note("spell %s 완료" % spell)


func _battle() -> void:
	await _new_battle()
	# 1턴: 화염구 → 폭풍 칼날 → 대지 방벽 → 빛의 회복 (대표 4종을 개별로)
	# 2턴: 화염구+돌풍 = 화염 폭풍(융합), 대지 방벽, 화염구
	# 이후: 골렘이 쓰러질 때까지 (손패만 고정, 판정은 실제 엔진)
	var turns := [
		[["fireball", "blade", "wall", "heal", "wave", "bolt"], [0, 1, 2, 3], []],
		[["fireball", "gust", "wall", "fireball", "rock", "mark"], [0, 1, 2, 3], [0]],
		[["blade", "fireball", "gust", "heal", "erosion", "purify"], [0, 1, 2, 3], [1]],
		[["fireball", "gust", "blade", "wall", "wave", "bolt"], [0, 1, 2, 3], [0]],
		[["blade", "fireball", "gust", "blade", "heal", "rock"], [0, 1, 2, 3], [1]],
		[["fireball", "gust", "blade", "fireball", "wall", "bolt"], [0, 1, 2, 3], [0]],
	]
	var k := 0
	while run.state.outcome == "ongoing" and k < 12:
		var tdef: Array = turns[k % turns.size()]
		_set_hand(tdef[0])
		bt._deal_anim()
		await wait(1.1)
		var hp0: int = run.state.enemy_hp
		var pv: Dictionary = run.preview() if false else {}
		await _play_turn(tdef[1], tdef[2])
		note("턴 %d: 적 HP %d → %d, 내 HP %d, 결과 %s" % [k + 1, hp0, run.state.enemy_hp, run.state.player_hp, run.state.outcome])
		await wait(0.7)
		k += 1
	await wait(2.2)
	note("대표 전투 종료: %s (%d턴)" % [run.state.outcome, k])


func _bench() -> void:
	var names := ["끔", "낮음", "높음"]
	for q in [2, 1, 0]:
		await _new_battle({"quality": q})
		var idle: Array = []
		for i in 120:
			var t0 := Time.get_ticks_usec()
			await get_tree().process_frame
			idle.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		# 첫 사용(사전 로딩 검증): 전투 시작 직후 처음 쓰는 대표 5종
		var first: Array = []
		var rest: Array = []
		for rep in 2:
			for tdef in [[["fireball", "blade", "wall", "heal", "wave", "bolt"], [0, 1, 2, 3], []], [["fireball", "gust", "wall", "fireball", "rock", "mark"], [0, 1, 2, 3], [0]]]:
				run.state.player_hp = 120
				run.state.enemy_hp = 300
				_set_hand(tdef[0])
				for i in tdef[1]:
					bt.on_card_pressed(i)
				for f in tdef[2]:
					bt.on_fuse(f)
				bt.on_execute()
				var last := Time.get_ticks_usec()
				while bt.busy:
					await get_tree().process_frame
					var now := Time.get_ticks_usec()
					# 타격 정지(일부러 멈추는 연출)는 프레임 시간에 영향이 없다: 실제 시간으로 잰다
					(first if rep == 0 else rest).append(float(now - last) / 1000.0)
					last = now
				await wait(0.3)
		note("효과 %s | 대기 %s | 연출 첫 사용 %s | 연출 재사용 %s" % [names[q], _stat(idle), _stat(first), _stat(rest)])
	note("창 %s · vsync %s · 주사율 %.0f Hz · %s" % [str(get_window().size), str(DisplayServer.window_get_vsync_mode()), DisplayServer.screen_get_refresh_rate(), RenderingServer.get_video_adapter_name()])


func _stat(a: Array) -> String:
	if a.is_empty():
		return "-"
	var s := 0.0
	var worst := 0.0
	var over := 0
	for v in a:
		s += v
		worst = maxf(worst, v)
		if v > 25.0:
			over += 1
	var b := a.duplicate()
	b.sort()
	var p99: float = b[mini(b.size() - 1, int(b.size() * 0.99))]
	return "평균 %.2fms / 99%% %.1fms / 최악 %.1fms / 25ms 초과 %d프레임 (총 %d)" % [s / a.size(), p99, worst, over, a.size()]


## 구도 비교: 같은 장면(대기 → 화염 폭풍 융합 → 대지 방벽 → 화염구 → 적 공격)을 0.25초 간격으로 저장
func _comp() -> void:
	await _new_battle()
	_set_hand(["fireball", "gust", "wall", "fireball", "rock", "mark"])
	for i in [0, 1, 2, 3]:
		bt.on_card_pressed(i)
	bt.on_fuse(0)
	await wait(1.5)
	await shot("%s_00_idle" % tag)
	bt.on_execute()
	var k := 1
	while bt.busy and k < 60:
		await wait(0.22)
		await shot("%s_%02d" % [tag, k])
		k += 1
	note("comp %s: %d장, 주인공 키 %.0f 적 키 %.0f, 손 %s, 동작 %s / %s" % [tag, k, bt.player.height_px, bt.enemy.height_px, str(bt.player.hand()), str(bt.player.motion_status()), str(bt.enemy.motion_status())])


## 게임성 실험 화면 확인: 공명 표시, 신규 융합(임시 연출), 골렘 갑옷 균열 예고·발동·다음 턴 공격표
func _exp() -> void:
	exp_cfg = {"resonance": true, "recipe": recipe, "golem_break": true}
	await _new_battle({}, 160)
	run.state.player_hp = 80
	_set_hand(["flare", "fireball", "fireball", "flare", "wave", "heal"])
	bt._deal_anim()
	await wait(1.2)
	for i in [0, 1, 2, 3]:
		bt.on_card_pressed(i)
		await wait(0.35)
	await wait(1.6)
	await shot("exp_01_resonance_quad_break_preview")
	bt.on_execute()
	await wait(1.5)
	await shot("exp_02_resonance_hit")
	while bt.busy:
		await get_tree().process_frame
		if run.state.flags.has("break_turn") and not has_meta("b"):
			set_meta("b", true)
			await wait(0.25)
			await shot("exp_03_armor_break")
	await wait(0.8)
	var h2: Array = {"water_light": ["wave", "heal", "fireball", "gust", "rock", "bolt"], "dark_water": ["bolt", "wave", "blade", "wall", "rock", "heal"], "wind_dark": ["gust", "bolt", "wall", "blade", "rock", "heal"]}[recipe]
	_set_hand(h2)
	bt._deal_anim()
	await wait(1.2)
	for i in [0, 1, 2, 3]:
		bt.on_card_pressed(i)
		await wait(0.35)
	bt.on_fuse(0)
	await wait(1.8)
	await shot("exp_04_next_turn_boosted_attack_new_fusion")
	bt.on_execute()
	await wait(1.6)
	await shot("exp_05_new_fusion_cast")
	while bt.busy:
		await get_tree().process_frame
	await wait(0.5)
	await shot("exp_06_after")
	await wait(1.5)
	note("exp: 방어 %d, flags %s, 내 HP %d" % [run.state.enemy_armor, str(run.state.flags), run.state.player_hp])
