extends Control
## 개발용: 전투 화면을 실제 창에서 조작하고 캡처한다.  사용: godot --path . res://scenes/dev_capture.tscn -- --out=DIR [--set=phase1|fx|motion]
const Battle = preload("res://scripts/ui/battle_screen.gd")
const GameData = preload("res://scripts/core/game_data.gd")
const RunState = preload("res://scripts/core/run_state.gd")

var out := "captures/dev"
var which := "phase1"
var b
var data


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--set="):
			which = a.substr(6)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out))
	data = GameData.new()
	data.load_all("res://")
	_run.call_deferred()


func _new_battle(hand: Array, opts := {}) -> void:
	if b != null:
		b.queue_free()
		await get_tree().process_frame
	var run = RunState.new(data, 42, opts)
	if not hand.is_empty():
		run.state.hand = hand
	b = Battle.new()
	b.setup(data, run, "gauntlet", {"no_auto_quality": true})
	add_child(b)
	await get_tree().create_timer(1.0).timeout


func shot(name_: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://%s/%s.png" % [out, name_])
	print("shot ", name_)


func wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func _run() -> void:
	match which:
		"phase1":
			await _phase1()
		"fx":
			await _fx()
		"fus":
			await _fx(true)
		"motion":
			await _motion()
	get_tree().quit()


func _phase1() -> void:
	await _new_battle([])
	b._deal_anim()
	await wait(0.33)
	await shot("01_deal_anim")
	await wait(1.2)
	await shot("02_hand")
	await _new_battle(["fireball", "gust", "wave", "rock", "heal", "bolt"])
	b.on_card_pressed(0)
	b.on_card_pressed(1)
	b.on_card_pressed(2)
	b.on_card_pressed(3)
	await wait(0.3)
	await shot("03_selected_full")
	b.on_fuse(0)
	await wait(0.4)
	await shot("04_fusion_preview")
	b._on_move(0, 1)
	await wait(1.6)
	await shot("05_fusion_block_moved")
	b.on_execute()
	await wait(0.9)
	await shot("06_exec_a")
	await wait(0.6)
	await shot("06_exec_b")
	await wait(0.6)
	await shot("06_exec_c")
	await wait(0.7)
	await shot("06_exec_d")
	await wait(0.7)
	await shot("06_exec_e")


func _one(key_hand: Array, picks: Array, fuse: int, name_: String, times: Array, opts := {}) -> void:
	await _new_battle(key_hand, opts)
	for p in picks:
		if p < 0:
			b.on_guard()
		else:
			b.on_card_pressed(p)
	if fuse >= 0:
		b.on_fuse(fuse)
	await wait(0.2)
	b.on_execute()
	var acc := 0.0
	var k := 0
	for t in times:
		await wait(t - acc)
		acc = t
		await shot("%s_%d" % [name_, k])
		k += 1
	while b.busy:
		await wait(0.1)


func _fx(fus_only := false) -> void:
	var fill := ["heal", "heal", "heal", "heal", "heal"]
	for id in (["wall", "rock"] if fus_only else ["fireball", "flare", "wave", "erosion", "wall", "rock", "gust", "blade", "heal", "purify", "mark", "bolt"]):
		await _one([id] + fill, [0], -1, "fx_" + id, [0.42, 0.62, 0.8], {"player_hp": 70})
	var fus := {"fire_wind": ["fireball", "gust"], "wind_fire": ["gust", "fireball"], "water_earth": ["wave", "rock"],
		"dark_fire": ["bolt", "fireball"], "fire_fire": ["fireball", "flare"], "earth_light": ["wall", "heal"]}
	for k in fus.keys():
		await _one(fus[k] + ["heal", "heal", "heal", "heal"], [0, 1], 0, "fus_" + k, [1.5, 1.8, 2.05, 2.3], {"player_hp": 70})


func _motion() -> void:
	# 주인공 자세 정렬 확인: 6자세를 같은 위치에 차례로
	await _new_battle([])
	for pn in ["idle", "cast", "guard", "hit", "victory", "defeat"]:
		b.player.set_pose(pn, true)
		await wait(0.25)
		await shot("pose_" + pn)
	b.player.set_pose("idle", true)
	# 적 4종 공격/피격
	for i in 4:
		var e: String = data.rules["encounters"][i]
		await _one(["heal", "fireball", "heal", "heal", "heal", "heal"], [1], -1, "enemy_%s" % e, [0.75, 1.2, 1.45, 1.6],
			{"encounters": [{"id": e, "tier": "boss" if i == 3 else "normal"}]})
