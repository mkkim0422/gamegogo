extends Node
## 대표 전투(은발 마도사 vs 용암 골렘) 검증용 실행기. 실제 전투 화면·실제 판정 엔진을 그대로 쓴다.
## 사용: godot --path . --resolution 1280x720 res://scenes/slice.tscn -- --mode=<m> --out=<폴더>
##   --mode=ui      조작 화면 상태별 캡처 (빈 계획 / 선택·융합 / 실행 중 / 결과)
##   --mode=spell --spell=fireball     한 마법만 실행 (--write-movie 와 함께 쓰면 프레임 단위 검수용 영상)
##   --mode=battle  대표 전투 한 판을 끝까지 (--write-movie 와 함께: 실제 플레이 영상)
##   --mode=bench   효과 품질별 프레임 시간(평균·최악) 측정. 첫 사용 끊김 포함.
##   --mode=timing [--label=before|after] [--ids=a,b] [--shots=a,b]   (개발용, P1-01)
##       기본 카드 12종 + 융합 6종을 한 마법씩 새 전투에서 실행해 VFX 기준점 / 피해·회복 숫자 표시 / HP 표시 변경 시각을 잰다.
##       출력: <out>/timing_<label>.json, <out>/outliers.json (기본 out = captures/slice/timing)
##       --shots 는 표를 쓰지 않고, 고른 마법의 기준 프레임 직전·해당 프레임을 PNG 로 남긴다.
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
var out_set := false
var exit_code := 0
# ---- timing 모드 (P1-01)
const TM_THRESHOLD_US := 100000          # 0.100초. 반올림 전 마이크로초 정수로 비교한다.
const TM_SEED := 20261209                # 연출 난수(입자·균열 모양) 고정
const TM_PLAYER_HP := 70                 # 회복이 실제로 HP 를 올리도록 낮춰 둔다
const TM_TIMEOUT := 20.0
## 타이밍을 고친 마법 id -> 무엇을 고쳤는지. 수정 전 측정에서 0.100초 초과가 없으면 비워 둔다.
const TM_FIXES := {
	"wave": "spell_fx._wave: 명중 표시를 첫 물결 도착(0.30초) 타이머에 맞춤. 이전에는 0.07초×3 + 0.16초 순차 대기. 뒤 대기 0.24→0.31초로 전체 길이 유지",
}
var tm_label := "before"
var tm_ids: Array = []
var tm_shots: Array = []
var _tm_on := false
var _tm_events: Array = []
var _tm_action := -1
var _tm_target_id := ""
var _tm_target_action := -1
var _tm_ref_seen := false
var _tm_shots_on := false
var _tm_frame_tags: Array = []
var _tm_prev_img: Image
var _tm_shot_n := 0
var _tm_shot_files: Array = []
var _tm_shot_queue: Array = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
			out_set = true
		elif a.begins_with("--label="):
			tm_label = a.substr(8)
		elif a.begins_with("--ids="):
			tm_ids = Array(a.substr(6).split(",", false))
		elif a.begins_with("--shots="):
			tm_shots = Array(a.substr(8).split(",", false))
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
	if mode == "timing" and not out_set:
		out = "captures/slice/timing"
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


## timeout > 0 이면 그 시간(초) 안에 연출이 끝나지 않을 때 false 를 돌려준다 (timing 모드의 계측 오류 판정용).
func _play_turn(picks: Array, fuses: Array, think := 0.28, timeout := 0.0) -> bool:
	for i in picks:
		bt.on_card_pressed(i)
		await wait(think)
	for f in fuses:
		bt.on_fuse(f)
		await wait(think * 2.0)
	await wait(0.35)
	bt.on_execute()
	var t0 := Time.get_ticks_msec()
	while bt.busy:
		if timeout > 0.0 and float(Time.get_ticks_msec() - t0) > timeout * 1000.0:
			return false
		await get_tree().process_frame
	return true


func _go() -> void:
	match mode:
		"ui": await _ui()
		"spell": await _spell()
		"battle": await _battle()
		"bench": await _bench()
		"comp": await _comp()
		"exp": await _exp()
		"timing":
			await _timing()
			# 끝내기 전에 전투 화면과 잡아 둔 프레임을 놓아 준다 (종료 시 "resources still in use" 방지)
			_tm_events.clear()
			_tm_prev_img = null
			if RenderingServer.frame_post_draw.is_connected(_tm_post_draw):
				RenderingServer.frame_post_draw.disconnect(_tm_post_draw)
			if bt != null:
				bt.queue_free()
				bt = null
			await wait(0.6)
	var log_name := mode
	if mode == "timing":      # 전·후·부분·캡처 실행이 서로의 기록을 덮어쓰지 않게
		log_name = "timing_%s%s" % ["shots_" if not tm_shots.is_empty() else ("partial_" if not tm_ids.is_empty() else ""), tm_label]
	var f := FileAccess.open("res://%s/_slice_%s.txt" % [out, log_name], FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(lines))
		f.close()
	get_tree().quit(exit_code)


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


# ================================================================ timing 모드 (P1-01, 개발용)
# 한 마법씩 새 전투에서 실행하고, 그 행동의 연출 시작을 원점으로
#   VFX 기준점(spell_fx 의 _tp, ref) / 명중 콜백(on_impact) / 피해·회복 숫자 표시(float_text) / HP 표시 변경(_set_bar)
# 을 같은 시계(Time.get_ticks_usec)와 같은 프레임 번호(Engine.get_process_frames)로 찍는다.
# 판정에는 관여하지 않는다. 계측 콜백은 이 모드에서만 연결한다.

func _tm_probe(kind: String, info: Dictionary) -> void:
	if not _tm_on:
		return
	var e := info.duplicate()
	e["k"] = kind
	e["us"] = Time.get_ticks_usec()
	e["frame"] = Engine.get_process_frames()
	if kind == "action":
		_tm_action = int(info["index"])
		if _tm_target_action < 0 and info["type"] == "player" and info["id"] == _tm_target_id and info["kind"] in ["card", "fusion"]:
			_tm_target_action = _tm_action
	e["action"] = _tm_action
	_tm_events.append(e)
	if _tm_shots_on and _tm_action == _tm_target_action and _tm_target_action >= 0:
		if kind == "vfx" and info["ref"] and not _tm_ref_seen:
			_tm_ref_seen = true
			_tm_frame_tags.append("vfx")
		elif kind == "number" and info["kind"] != "":
			_tm_frame_tags.append("number")
		elif kind == "hp":
			_tm_frame_tags.append("hp")


## --shots: 그려진 프레임을 매번 받아 두었다가, 기준점·숫자·HP 가 찍힌 프레임과 그 직전 프레임을 저장한다.
func _tm_post_draw() -> void:
	if not _tm_shots_on:
		return
	var img := get_viewport().get_texture().get_image()
	if not _tm_frame_tags.is_empty():
		# 저장은 턴이 끝난 뒤에 한다 (PNG 저장이 수백 ms 걸려 연출 중에 하면 프레임이 멈춘다)
		_tm_shot_n += 1
		var base := "shot_%s_%s_%02d" % [tm_label, _tm_target_id, _tm_shot_n]
		if _tm_prev_img != null:
			_tm_shot_queue.append(["%s_a_prev_frame.png" % base, _tm_prev_img])
		_tm_shot_queue.append(["%s_b_%s.png" % [base, "+".join(_tm_frame_tags)], img])
		_tm_frame_tags.clear()
	_tm_prev_img = img


func _tm_flush_shots() -> void:
	for q in _tm_shot_queue:
		q[1].save_png("res://%s/%s" % [out, q[0]])
		_tm_shot_files.append(q[0])
	_tm_shot_queue.clear()
	_tm_prev_img = null


## 실험을 모두 끈 GameData 에서 대상 18종과 손패 배치를 만든다.
func _tm_targets() -> Array:
	var d = GameData.new()
	d.load_all("res://")
	d.set_experiments({})
	var first_of := {}
	var all_ids: Array = []
	for c in d.cards:
		all_ids.append(String(c["id"]))
		if not first_of.has(c["element"]):
			first_of[c["element"]] = String(c["id"])
	var res: Array = []
	for c in d.cards:
		var hand: Array = [String(c["id"])]
		for o in all_ids:
			if hand.size() < 6 and o != c["id"]:
				hand.append(o)
		res.append({"id": String(c["id"]), "type": "card", "name": String(c["ko"]), "hand": hand, "picks": [0], "fuses": []})
	for f in d.fusions:
		var fid := String(f.get("id", "%s_%s" % [f["a"], f["b"]]))
		var hand2: Array = [first_of[f["a"]], first_of[f["b"]]]     # 레시피의 a → b 순서로 인접 칸에
		for o in all_ids:
			if hand2.size() < 6 and not (o in hand2):
				hand2.append(o)
		res.append({"id": fid, "type": "fusion", "name": String(f["ko"]), "hand": hand2, "picks": [0, 1], "fuses": [0]})
	return res


func _tm_exp_state() -> Dictionary:
	var d = GameData.new()
	d.load_all("res://")
	d.set_experiments({})
	var o := {}
	for k in d.exp_def.get("default", {}).keys():
		o[k] = d.exp_on(k) if typeof(d.exp_def["default"][k]) == TYPE_BOOL else d.exp_def["default"][k]
	return o


func _tm_hp_of(label_text: String) -> int:
	return int(label_text.split(" / ")[0])


func _tm_mark(e: Dictionary, origin_us: int, origin_frame: int) -> Dictionary:
	var us := int(e["us"]) - origin_us
	return {"t_us": us, "t": float(us) / 1000000.0, "frame": int(e["frame"]) - origin_frame, "frame_abs": int(e["frame"])}


func _tm_measure(tg: Dictionary) -> Dictionary:
	var row := {"id": tg["id"], "type": tg["type"], "name": tg["name"], "errors": []}
	var errs: Array = row["errors"]
	exp_cfg = {}
	seed(TM_SEED)
	await _new_battle()
	run.state.player_hp = TM_PLAYER_HP
	_set_hand(tg["hand"])
	await wait(0.4)
	row["fixture"] = {"enemy": enemy_id, "tier": tier, "enemy_hp_start": run.state.enemy_hp, "enemy_armor": run.state.enemy_armor,
		"player_hp_start": run.state.player_hp, "player_max_hp": run.state.player_max_hp, "hand": tg["hand"], "picks": tg["picks"], "fuses": tg["fuses"],
		"run_seed": 11, "vfx_seed": TM_SEED, "shown_player_hp": bt.p_hp_lbl.text, "shown_enemy_hp": bt.e_hp_lbl.text}
	_tm_events = []
	_tm_action = -1
	_tm_target_id = tg["id"]
	_tm_target_action = -1
	_tm_ref_seen = false
	_tm_frame_tags.clear()
	_tm_prev_img = null
	bt.timing_probe = _tm_probe          # 계측 연결은 timing 모드에서만
	bt.fx.probe = _tm_probe
	var res := [null]
	bt.turn_done.connect(func(r): res[0] = r, CONNECT_ONE_SHOT)
	seed(TM_SEED)
	_tm_on = true
	var done: bool = await _play_turn(tg["picks"], tg["fuses"], 0.28, TM_TIMEOUT)
	await wait(0.3)
	_tm_on = false
	bt.timing_probe = Callable()
	bt.fx.probe = Callable()
	if not done:
		errs.append("타임아웃: %.0f초 안에 턴 연출이 끝나지 않음" % TM_TIMEOUT)
		return row
	if res[0] == null:
		errs.append("턴이 실행되지 않음 (turn_done 없음)")
		return row
	# 대상 행동의 확정 이벤트 (엔진 결과. 표시와 대조만 한다)
	var ev := {}
	var n_ev := 0
	for e in res[0]["events"]:
		if e["type"] == "player" and String(e.get("id", "")) == tg["id"] and e["kind"] in ["card", "fusion"]:
			ev = e
			n_ev += 1
	if n_ev != 1 or _tm_target_action < 0:
		errs.append("대상 행동을 찾지 못함 (엔진 이벤트 %d개, 연출 시작 표시 %s)" % [n_ev, "있음" if _tm_target_action >= 0 else "없음"])
		return row
	if (tg["type"] == "fusion") != (ev["kind"] == "fusion"):
		errs.append("행동 종류 불일치: %s" % ev["kind"])
	var eff := String(ev["effect"])
	row["effect"] = eff
	row["engine"] = {"damage": int(ev.get("damage", 0)), "heal": int(ev.get("heal", 0)), "guard_gain": int(ev.get("guard_gain", 0)),
		"enemy_hp_after": int(ev["enemy_hp"]), "player_hp_after": int(ev["player_hp"]), "weak": bool(ev.get("weak", false))}
	var origin_us := 0
	var origin_frame := 0
	var mine: Array = []
	for e in _tm_events:
		if e["action"] != _tm_target_action:
			continue
		if e["k"] == "action":
			origin_us = int(e["us"])
			origin_frame = int(e["frame"])
		else:
			mine.append(e)
	row["origin"] = {"what": "battle_screen._animate 가 이 행동의 연출을 시작한 순간", "frame_abs": origin_frame, "action_index": _tm_target_action}
	# --- 연출 경로
	var paths: Array = mine.filter(func(e): return e["k"] == "path")
	if paths.size() != 1 or String(paths[0]["key"]) != tg["id"]:
		errs.append("연출 경로 기록 %d개 (1개여야 함)" % paths.size())
	else:
		row["vfx_path"] = paths[0]["path"]
		row["vfx_dir"] = paths[0]["dir"]
	# --- VFX 기준점 (ref 표시 중 첫 번째) 과 참고용 표시 전체
	var vfx := {}
	var marks: Array = []
	for e in mine:
		if e["k"] != "vfx":
			continue
		var m := _tm_mark(e, origin_us, origin_frame)
		m["fn"] = e["fn"]
		m["point"] = e["point"]
		m["is_reference"] = false
		if e["ref"] and vfx.is_empty():
			vfx = m
			m["is_reference"] = true
		marks.append(m)
	if vfx.is_empty():
		errs.append("VFX 기준점을 잡지 못함")
	else:
		row["vfx_fn"] = vfx["fn"]
		row["vfx_reference_point"] = vfx["point"]
	row["vfx"] = vfx if not vfx.is_empty() else null
	row["vfx_marks"] = marks
	# --- 명중 콜백 (VFX 기준점과 따로 찍는다)
	var imps: Array = mine.filter(func(e): return e["k"] == "on_impact")
	if imps.size() != 1:
		errs.append("on_impact 호출 %d회 (1회여야 함)" % imps.size())
		row["on_impact"] = null
	else:
		row["on_impact"] = _tm_mark(imps[0], origin_us, origin_frame)
	# --- 숫자 표시 / HP 표시
	var exp_dmg := eff == "damage" or eff == "expose_damage"
	var exp_heal := eff == "heal" or eff == "guard_heal"
	if exp_dmg and int(ev["damage"]) <= 0:
		errs.append("픽스처 오류: 공격인데 피해 0")
	if exp_dmg and int(ev["enemy_hp"]) <= 0:
		errs.append("픽스처 오류: 대상이 쓰러짐")
	if exp_heal and int(ev["heal"]) <= 0:
		errs.append("픽스처 오류: 회복인데 회복량 0")
	var want_kind := "enemy_damage" if exp_dmg else ("player_heal" if exp_heal else "")
	var want_target := "enemy" if exp_dmg else ("player" if exp_heal else "")
	var nums: Array = mine.filter(func(e): return e["k"] == "number" and e["kind"] != "")
	var hps: Array = mine.filter(func(e): return e["k"] == "hp")
	var aux: Array = []
	for e in mine:
		if e["k"] == "number" and e["kind"] == "":
			var a := _tm_mark(e, origin_us, origin_frame)
			a["text"] = e["text"]
			aux.append(a)
	row["aux_texts"] = aux
	row["number"] = null
	row["hp"] = null
	if want_kind == "":
		var why := "방어 효과만 있는 마법" if eff == "guard" else ("상태 부여(%s)만 있는 마법" % eff)
		row["number_null_reason"] = "%s: 피해·회복 숫자가 뜨지 않는다 (다른 글자는 aux_texts 에 기록)" % why
		row["hp_null_reason"] = "%s: 아군·적 HP 표시값이 바뀌지 않는다" % why
		if not nums.is_empty():
			errs.append("예상 밖의 피해·회복 숫자 %d개" % nums.size())
		if not hps.is_empty():
			errs.append("예상 밖의 HP 표시 변경 %d회" % hps.size())
	else:
		if nums.size() != 1 or nums[0]["kind"] != want_kind:
			errs.append("피해·회복 숫자 %d개 (종류 %s 1개여야 함): %s" % [nums.size(), want_kind, str(nums.map(func(e): return e["kind"]))])
		else:
			var nm := _tm_mark(nums[0], origin_us, origin_frame)
			nm["kind"] = want_kind
			nm["target"] = want_target
			nm["text"] = nums[0]["text"]
			row["number"] = nm
		if hps.size() != 1 or hps[0]["target"] != want_target:
			errs.append("HP 표시 변경 %d회 (%s 1회여야 함): %s" % [hps.size(), want_target, str(hps.map(func(e): return e["target"]))])
		else:
			var h: Dictionary = hps[0]
			var hm := _tm_mark(h, origin_us, origin_frame)
			var b := _tm_hp_of(h["label_before"])
			var a2 := _tm_hp_of(h["label_after"])
			hm["target"] = want_target
			hm["source"] = "HP 라벨 표시값 변경 (battle_screen._set_bar)"
			hm["hp_before"] = b
			hm["hp_after"] = a2
			hm["label_before"] = h["label_before"]
			hm["label_after"] = h["label_after"]
			hm["bar_changed_in_same_call"] = h["bar_same_call"]
			row["hp"] = hm
			if exp_dmg and (b - a2 != int(ev["damage"]) or a2 != int(ev["enemy_hp"])):
				errs.append("표시 HP %d→%d 가 엔진 결과(피해 %d, 적 HP %d)와 다름" % [b, a2, ev["damage"], ev["enemy_hp"]])
			if exp_heal and (a2 - b != int(ev["heal"]) or a2 <= b):
				errs.append("표시 HP %d→%d 가 엔진 결과(회복 %d)와 다름" % [b, a2, ev["heal"]])
	# --- 간격 (양수 = UI 가 VFX 뒤에 따라옴). 마이크로초 정수가 원본, 초 값은 그것을 나눈 것.
	var v_ok := not vfx.is_empty()
	row["gap_number_minus_vfx_us"] = (int(row["number"]["t_us"]) - int(vfx["t_us"])) if v_ok and row["number"] != null else null
	row["gap_hp_minus_vfx_us"] = (int(row["hp"]["t_us"]) - int(vfx["t_us"])) if v_ok and row["hp"] != null else null
	row["gap_on_impact_minus_vfx_us"] = (int(row["on_impact"]["t_us"]) - int(vfx["t_us"])) if v_ok and row["on_impact"] != null else null
	for k in ["gap_number_minus_vfx", "gap_hp_minus_vfx", "gap_on_impact_minus_vfx"]:
		row[k] = (float(row[k + "_us"]) / 1000000.0) if row[k + "_us"] != null else null
	row["gap_number_minus_vfx_frames"] = (int(row["number"]["frame"]) - int(vfx["frame"])) if v_ok and row["number"] != null else null
	row["gap_hp_minus_vfx_frames"] = (int(row["hp"]["frame"]) - int(vfx["frame"])) if v_ok and row["hp"] != null else null
	for m in marks:
		m["number_minus_this_us"] = (int(row["number"]["t_us"]) - int(m["t_us"])) if row["number"] != null else null
		m["hp_minus_this_us"] = (int(row["hp"]["t_us"]) - int(m["t_us"])) if row["hp"] != null else null
	return row


func _tm_over(row: Dictionary) -> bool:
	for k in ["gap_number_minus_vfx_us", "gap_hp_minus_vfx_us"]:
		if row.get(k) != null and absf(float(row[k])) > float(TM_THRESHOLD_US):
			return true
	return false


func _tm_gaps(row: Dictionary) -> Dictionary:
	var n = row.get("gap_number_minus_vfx_us")
	var h = row.get("gap_hp_minus_vfx_us")
	return {"gap_number_minus_vfx_us": int(n) if n != null else null, "gap_hp_minus_vfx_us": int(h) if h != null else null,
		"gap_number_minus_vfx": row.get("gap_number_minus_vfx"), "gap_hp_minus_vfx": row.get("gap_hp_minus_vfx")}


func _tm_write(name_: String, d: Dictionary) -> void:
	var f := FileAccess.open("res://%s/%s" % [out, name_], FileAccess.WRITE)
	f.store_string(JSON.stringify(d, "  ", false))
	f.close()


func _timing() -> void:
	speed = 0                 # 1x
	pres = {}                 # 기본 프레젠테이션
	scales = {}
	enemy_id = "lava_golem"
	tier = "boss"
	var all: Array = _tm_targets()
	var targets: Array = all
	var shots_only := not tm_shots.is_empty()
	if shots_only:
		targets = all.filter(func(t): return t["id"] in tm_shots)
		RenderingServer.frame_post_draw.connect(_tm_post_draw)
	elif not tm_ids.is_empty():
		targets = all.filter(func(t): return t["id"] in tm_ids)
	var rows: Array = []
	var n_err := 0
	for tg in targets:
		_tm_shots_on = shots_only
		_tm_shot_n = 0
		var row: Dictionary = await _tm_measure(tg)
		_tm_shots_on = false
		_tm_flush_shots()
		rows.append(row)
		if not row["errors"].is_empty():
			n_err += 1
			note("계측 오류 %s: %s" % [tg["id"], str(row["errors"])])
		else:
			note("%-12s %-7s %-8s %-24s vfx %.4f(f%d) 숫자 %s HP %s | 숫자-VFX %s  HP-VFX %s" % [tg["id"], tg["type"], row["vfx_path"], row["vfx_reference_point"],
				row["vfx"]["t"], row["vfx"]["frame"],
				("%.4f(f%d)" % [row["number"]["t"], row["number"]["frame"]]) if row["number"] != null else "null",
				("%.4f(f%d)" % [row["hp"]["t"], row["hp"]["frame"]]) if row["hp"] != null else "null",
				("%+.6f" % row["gap_number_minus_vfx"]) if row["gap_number_minus_vfx"] != null else "null",
				("%+.6f" % row["gap_hp_minus_vfx"]) if row["gap_hp_minus_vfx"] != null else "null"])
	var cond := {"speed": "1x (speed_mode %d)" % bt.speed_mode, "quality": bt.quality, "presentation": "기본 (assets/renewal/presentation.json, 덮어쓰기 없음)",
		"experiments": _tm_exp_state(), "run_seed": 11, "vfx_seed": TM_SEED,
		"window": [get_window().size.x, get_window().size.y], "vsync_mode": DisplayServer.window_get_vsync_mode(),
		"screen_refresh_hz": DisplayServer.screen_get_refresh_rate(), "adapter": RenderingServer.get_video_adapter_name(),
		"display_driver": DisplayServer.get_name(), "rendering_method": String(ProjectSettings.get_setting("rendering/renderer/rendering_method", "")),
		"engine": Engine.get_version_info()["string"],
		"clock": "Time.get_ticks_usec (단조 시계), 프레임 = Engine.get_process_frames. 세 지점 모두 같은 콜백에서 찍는다",
		"origin": "대상 행동의 연출 시작 (battle_screen._animate)", "threshold_sec": 0.1, "threshold_us": TM_THRESHOLD_US,
		"sign": "간격 = 숫자(또는 HP 표시) 시각 − VFX 기준점 시각. 양수 = UI 가 뒤따름"}
	if DisplayServer.get_name() == "headless":
		n_err += 1
		note("계측 오류: headless 에서는 실제 렌더링이 없다. 창을 띄워 실행할 것")
	if shots_only:
		_tm_write("shots_%s.json" % tm_label, {"task": "P1-01", "label": tm_label, "conditions": cond, "files": _tm_shot_files, "rows": rows})
		note("shots: PNG %d장 (%s)" % [_tm_shot_files.size(), ", ".join(_tm_shot_files)])
		exit_code = 1 if n_err > 0 else 0
		return
	var ids: Array = rows.map(func(r): return r["id"])
	var doc := {"task": "P1-01", "label": tm_label, "generated": Time.get_datetime_string_from_system(), "conditions": cond,
		"count": rows.size(), "ids": ids, "instrumentation_errors": n_err, "fixes_in_this_build": TM_FIXES, "rows": rows}
	if not tm_ids.is_empty():
		_tm_write("timing_partial.json", doc)
		note("부분 측정(%d종) → timing_partial.json (전후 표는 쓰지 않음)" % rows.size())
		exit_code = 1 if n_err > 0 else 0
		return
	_tm_write("timing_%s.json" % tm_label, doc)
	# --- 초과 목록: 수정 전 표가 기준
	var before_rows: Array = rows
	var after_by := {}
	if tm_label != "before":
		var raw = JSON.parse_string(FileAccess.get_file_as_string("res://%s/timing_before.json" % out))
		if not (raw is Dictionary):
			n_err += 1
			note("계측 오류: timing_before.json 을 읽지 못함 (먼저 --label=before 로 실행)")
			exit_code = 1
			return
		before_rows = raw["rows"]
		for r in rows:
			after_by[r["id"]] = r
	var outl: Array = []
	var pre: Array = []
	for r in before_rows:
		for m in r.get("vfx_marks", []):
			if not m["is_reference"]:
				for k in ["number_minus_this_us", "hp_minus_this_us"]:
					if m.get(k) != null and absf(float(m[k])) > float(TM_THRESHOLD_US):
						pre.append({"id": r["id"], "point": m["point"], "which": k, "us": int(m[k])})
		if not _tm_over(r):
			continue
		var o := {"id": r["id"], "type": r["type"], "vfx_reference_point": r.get("vfx_reference_point"), "before": _tm_gaps(r),
			"fixed": TM_FIXES.has(r["id"]), "fix": TM_FIXES.get(r["id"], ""), "after": null, "still_over": null, "reason": ""}
		if after_by.has(r["id"]):
			o["after"] = _tm_gaps(after_by[r["id"]])
			o["still_over"] = _tm_over(after_by[r["id"]])
		if not o["fixed"]:
			o["reason"] = "수정하지 않음 (사유는 docs/DEV_REPORT.md 13절)"
		outl.append(o)
	var new_over: Array = []
	for id in after_by.keys():
		if _tm_over(after_by[id]) and not outl.any(func(o): return o["id"] == id):
			new_over.append(id)
	_tm_write("outliers.json", {"task": "P1-01", "threshold_sec": 0.1, "threshold_us": TM_THRESHOLD_US,
		"rule": "수정 전 표에서 abs(숫자−VFX) 또는 abs(HP 표시−VFX) 가 0.100초를 넘는 마법 (반올림 전 마이크로초 값으로 비교)",
		"before_file": "timing_before.json", "after_file": "timing_after.json" if tm_label != "before" else null,
		"outlier_ids": outl.map(func(o): return o["id"]), "outliers": outl, "fixed_ids": TM_FIXES.keys(),
		"over_in_after_but_not_before": new_over,
		"reference_only_pre_beats_over_threshold": pre,
		"note_pre_beats": "기준점이 아닌 선행 박자(예고·응축·지속 구간)와 숫자·HP 사이의 간격이다. 초과 판정에는 쓰지 않았고 사람 확인용으로 남긴다"})
	note("timing %s: %d종, 계측 오류 %d, 초과(수정 전 기준) %d종 %s" % [tm_label, rows.size(), n_err, outl.size(), str(outl.map(func(o): return o["id"]))])
	exit_code = 1 if n_err > 0 else 0
