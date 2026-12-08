extends Control
## 전투 화면 (1920×1080 기준). 계산은 전부 core 모듈(RunState/BattleEngine)에 맡기고 표시·입력·연출만 한다.
## 예상 결과와 실제 실행은 같은 BattleEngine.resolve_turn 결과를 사용하며,
## 연출(1x/2x/즉시/중간 스킵)은 이미 확정된 이벤트를 재생만 하므로 결과에 영향을 주지 않는다.

signal finished(outcome: String)      # victory / defeat  (던전 모드)
signal pause_requested
signal turn_done(result: Dictionary)  # QA: 연출이 끝난 뒤 (결과는 실행 즉시 확정된 것)

const GameData = preload("res://scripts/core/game_data.gd")
const RunState = preload("res://scripts/core/run_state.gd")
const BattleEngine = preload("res://scripts/core/battle_engine.gd")
const TurnPlan = preload("res://scripts/core/turn_plan.gd")
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const CardView = preload("res://scripts/ui/card_view.gd")
const ActorView = preload("res://scripts/fx/actor_view.gd")
const SpellFx = preload("res://scripts/fx/spell_fx.gd")

const GROUND_Y := 560.0
const PLAYER_X := 540.0
const ENEMY_X := 1220.0
const SLOT_X0 := 300.0
const SLOT_STEP := 316.0
const SLOT_W := 260.0
const C := UiKit

var data
var run
var mode := "gauntlet"         # gauntlet(개발용 4연전) / dungeon(단일 전투)
var ctx: Dictionary = {}       # {settings:{shake,quality,speed}, gold, label}

# 노드
var world: Node2D
var tint_rect: ColorRect
var flash_rect: ColorRect
var player: ActorView
var enemy: ActorView
var fx: SpellFx
var float_layer: Control
var hud_battle: Label
var hud_turn: Label
var hud_fps: Label
var hud_gold: Label
var speed_btns: Array = []
var btn_quality: Button
var btn_pause: Button
var p_hp_bar: ProgressBar
var p_hp_ghost: ProgressBar
var p_hp_lbl: Label
var p_guard_lbl: Label
var p_preview_lbl: Label
var e_name_lbl: Label
var e_tag_lbl: Label
var e_elem_icon: TextureRect
var e_elem_lbl: Label
var e_weak_icon: TextureRect
var e_weak_lbl: Label
var e_hp_bar: ProgressBar
var e_hp_ghost: ProgressBar
var e_hp_lbl: Label
var e_armor_lbl: Label
var e_preview_lbl: Label
var e_status_box: Control
var relic_box: Control
var relic_icons: Dictionary = {}
var count_lbl: Label
var summary_lbl: RichTextLabel
var slot_nodes: Array = []
var fuse_btns: Array = []
var fusion_bands: Array = []
var cards: Array = []
var btn_guard: Button
var btn_cancel: Button
var btn_redeal: TextureButton
var redeal_lbl: Label
var btn_execute: TextureButton
var btn_ring: Button
var btn_hourglass: Button
var blocker: Control
var overlay: Control
var overlay_title: Label
var overlay_body: Label
var overlay_btn: Button
var toast_lbl: Label
var banner: Control
var banner_art: TextureRect
var banner_lbl: Label

# 상태
var busy := false
var speed_mode := 0          # 0 = 1x, 1 = 2x, 2 = 즉시
var _skip := false
var quality := 2
var shake_on := true
var _low_fps_time := 0.0
var _fps_acc := 0.0
var _tweens: Array = []
var _overlay_action := ""
var _pick_mode := ""         # "" / partial / keep
var fps_samples: Array = []
var _anchors: Dictionary = {}
var _shake_tw: Tween
var _built := false


func setup(game_data, session, mode_ := "gauntlet", ctx_ := {}) -> void:
	data = game_data
	run = session
	mode = mode_
	ctx = ctx_
	var st: Dictionary = ctx.get("settings", {})
	quality = int(st.get("quality", 2))
	shake_on = bool(st.get("shake", true))
	speed_mode = int(st.get("speed", 0))


func _ready() -> void:
	if data == null:   # 단독 실행 폴백 (개발용 4연전)
		data = GameData.new()
		data.load_all("res://")
		run = RunState.new(data)
	theme = C.theme()
	size = Vector2(1920, 1080)
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/actor_anchors.json"))
	if parsed is Dictionary:
		_anchors = parsed
	_build()
	_built = true
	_start_battle_visuals()
	refresh()
	_deal_anim()


# ================================================================ 빌드

func _build() -> void:
	world = Node2D.new()
	world.name = "World"
	add_child(world)
	var bg := Sprite2D.new()
	bg.name = "Background"
	bg.texture = C.tex(data.dungeon.get("region", {}).get("background", "assets/backgrounds/battle/bg_act01_cathedral.png"))
	bg.centered = false
	bg.position = Vector2(-40, -22)
	if bg.texture != null:
		bg.scale = Vector2(2000.0 / bg.texture.get_width(), 1125.0 / bg.texture.get_height())
	world.add_child(bg)
	tint_rect = ColorRect.new()
	tint_rect.color = Color(0, 0, 0, 0)
	tint_rect.position = Vector2(-60, -40)
	tint_rect.size = Vector2(2040, 1160)
	tint_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world.add_child(tint_rect)
	for x in [PLAYER_X, ENEMY_X]:
		var sh := C.panel(world, Rect2(x - 170, GROUND_Y - 16, 340, 30), C.sb(Color(0, 0, 0, 0.5), Color(0, 0, 0, 0), 0, 150))
		sh.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# 주인공: 자세 6종 (v11 정제 컷아웃). 대기는 고해상도 원본.
	player = ActorView.new()
	player.name = "Player"
	player.facing = 1.0
	player.height_px = 410.0
	player.position = Vector2(PLAYER_X, GROUND_Y)
	world.add_child(player)
	var a_hi: Dictionary = _anchors.get("player", {})
	var hi_h := float(a_hi.get("bottom", 1288)) - float(a_hi.get("top", 0))
	player.add_pose("idle", C.tex("assets/v11/actors/player.png"), a_hi, 410.0 / hi_h)
	var a_idle: Dictionary = _anchors.get("player_idle", {})
	var pose_scale := 410.0 / (float(a_idle.get("bottom", 466)) - float(a_idle.get("top", 4)))
	var adjust := {"cast": 0.0, "guard": 0.0, "hit": 0.0, "victory": 0.0, "defeat": 0.0}
	for pn in ["cast", "guard", "hit", "victory", "defeat"]:
		player.add_pose(pn, C.tex("assets/v11/actors/player_%s.png" % pn), _anchors.get("player_" + pn, {}), pose_scale, adjust[pn])

	enemy = ActorView.new()
	enemy.name = "Enemy"
	enemy.facing = -1.0
	enemy.position = Vector2(ENEMY_X, GROUND_Y)
	world.add_child(enemy)

	fx = SpellFx.new()
	fx.name = "SpellFx"
	fx.profiles = data.fx_profiles
	fx.ground_y = GROUND_Y
	world.add_child(fx)
	fx.shake.connect(_shake)
	fx.flash.connect(_flash)
	fx.hitstop.connect(_hitstop)
	fx.tint.connect(_tint)

	float_layer = Control.new()
	float_layer.name = "FloatText"
	float_layer.size = Vector2(1920, 1080)
	float_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(float_layer)

	_build_status_panels()
	var lower := C.panel(self, Rect2(0, 568, 1920, 512), C.sb(Color(C.C_BG.r, C.C_BG.g, C.C_BG.b, 0.94), C.C_GOLD, 0, 0))
	lower.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lower.name = "LowerBackdrop"
	var line := ColorRect.new()
	line.color = C.C_GOLD
	line.position = Vector2(0, 568)
	line.size = Vector2(1920, 2)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)
	_build_timeline()
	_build_hand()

	blocker = Control.new()
	blocker.name = "InputBlocker"
	blocker.position = Vector2(0, 566)
	blocker.size = Vector2(1920, 514)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	blocker.visible = false
	add_child(blocker)

	_build_hud()

	flash_rect = ColorRect.new()
	flash_rect.color = Color(1, 1, 1, 0)
	flash_rect.size = Vector2(1920, 1080)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash_rect)

	banner = Control.new()
	banner.name = "FusionBanner"
	banner.position = Vector2(660, 96)
	banner.size = Vector2(600, 150)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.modulate.a = 0.0
	add_child(banner)
	C.panel(banner, Rect2(0, 0, 600, 150), C.sb(Color(0.08, 0.05, 0.12, 0.92), C.C_PURPLE, 3, 10)).mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_art = C.image(banner, "", Rect2(8, 8, 224, 134), true)
	banner_art.clip_contents = true
	banner_lbl = C.serif(C.lbl(banner, "", 40, C.C_GOLD_HI, Vector2(244, 20), 348))
	C.lbl(banner, "융합 마법", 22, C.C_PURPLE, Vector2(246, 90), 340)

	toast_lbl = C.lbl(self, "", 28, C.C_TEXT, Vector2(460, 508), 1000, HORIZONTAL_ALIGNMENT_CENTER)
	toast_lbl.add_theme_constant_override("outline_size", 8)
	toast_lbl.modulate.a = 0.0
	_build_overlay()


func _build_hud() -> void:
	var st := C.sb(Color(0.06, 0.05, 0.08, 0.94), C.C_GOLD, 0, 0)
	st.border_width_bottom = 2
	var hud := C.panel(self, Rect2(0, 0, 1920, 70), st)
	hud.name = "HUD"
	C.serif(C.lbl(hud, "ELEMENTAL", 36, C.C_GOLD, Vector2(26, 8)))
	hud_battle = C.lbl(hud, "", 26, C.C_TEXT, Vector2(290, 16), 560)
	hud_turn = C.lbl(hud, "", 26, C.C_TEXT, Vector2(860, 16), 120)
	hud_gold = C.lbl(hud, "", 24, C.C_GOLD_HI, Vector2(980, 18), 150)
	hud_fps = C.lbl(hud, "", 18, C.C_DIM, Vector2(1130, 24), 90)
	C.lbl(hud, "속도", 22, C.C_DIM, Vector2(1226, 20))
	var names := ["1x", "2x", "즉시"]
	for i in 3:
		speed_btns.append(C.btn(hud, names[i], Rect2(1280 + i * 78, 12, 72, 46), on_speed.bind(i), 20))
	btn_quality = C.btn(hud, "", Rect2(1528, 12, 176, 46), _on_quality, 20)
	btn_pause = C.btn(hud, "일시정지 (Esc)", Rect2(1714, 12, 190, 46), func(): pause_requested.emit(), 20)


func _build_status_panels() -> void:
	var pp := C.panel(self, Rect2(24, 84, 370, 140))
	pp.name = "PlayerStatus"
	C.bold(C.lbl(pp, "은발의 마도사", 24, C.C_GOLD, Vector2(16, 6)))
	p_hp_ghost = C.bar(pp, Rect2(16, 46, 338, 34), Color(1.0, 0.9, 0.6))
	p_hp_bar = C.bar(pp, Rect2(16, 46, 338, 34), C.C_RED)
	p_hp_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	p_hp_lbl = C.bold(C.lbl(p_hp_bar, "", 23, Color.WHITE, Vector2(0, -1), 338, HORIZONTAL_ALIGNMENT_CENTER))
	p_hp_lbl.add_theme_constant_override("outline_size", 6)
	C.image(pp, "assets/icons/interface/guard.png", Rect2(14, 90, 40, 40))
	p_guard_lbl = C.bold(C.lbl(pp, "", 24, C.C_BLUE, Vector2(58, 92), 110))
	p_preview_lbl = C.lbl(pp, "", 23, C.C_TEXT, Vector2(160, 93), 194, HORIZONTAL_ALIGNMENT_RIGHT)
	relic_box = Control.new()
	relic_box.name = "Relics"
	relic_box.position = Vector2(24, 232)
	relic_box.size = Vector2(370, 110)
	add_child(relic_box)

	var ep := C.panel(self, Rect2(1500, 84, 400, 262))
	ep.name = "EnemyStatus"
	e_name_lbl = C.bold(C.lbl(ep, "", 28, C.C_TEXT, Vector2(16, 6), 280))
	e_tag_lbl = C.bold(C.lbl(ep, "", 22, C.C_RED, Vector2(296, 10), 90, HORIZONTAL_ALIGNMENT_RIGHT))
	e_hp_ghost = C.bar(ep, Rect2(16, 48, 368, 34), Color(1.0, 0.9, 0.6))
	e_hp_bar = C.bar(ep, Rect2(16, 48, 368, 34), C.C_RED)
	e_hp_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	e_hp_lbl = C.bold(C.lbl(e_hp_bar, "", 23, Color.WHITE, Vector2(0, -1), 368, HORIZONTAL_ALIGNMENT_CENTER))
	e_hp_lbl.add_theme_constant_override("outline_size", 6)
	e_elem_icon = C.image(ep, "", Rect2(14, 88, 44, 44))
	e_elem_lbl = C.lbl(ep, "", 23, C.C_TEXT, Vector2(62, 93), 130)
	e_weak_icon = C.image(ep, "", Rect2(196, 88, 44, 44))
	e_weak_lbl = C.bold(C.lbl(ep, "", 23, C.C_GOLD_HI, Vector2(244, 93), 150))
	e_armor_lbl = C.lbl(ep, "", 22, C.C_TEXT, Vector2(16, 138), 370)
	e_status_box = Control.new()
	e_status_box.position = Vector2(14, 172)
	e_status_box.size = Vector2(372, 46)
	ep.add_child(e_status_box)
	e_preview_lbl = C.lbl(ep, "", 22, C.C_TEXT, Vector2(16, 224), 370)


func _build_timeline() -> void:
	var tl := Control.new()
	tl.name = "Timeline"
	tl.size = Vector2(1920, 1080)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tl)
	C.bold(C.lbl(tl, "행동 순서", 28, C.C_GOLD, Vector2(30, 578)))
	count_lbl = C.lbl(tl, "", 23, C.C_TEXT, Vector2(30, 618), 250)
	C.lbl(tl, "각 칸: 내 행동 → 적 행동", 20, C.C_DIM, Vector2(30, 654), 262)
	C.lbl(tl, "융합: 인접 2장, 뒤 칸 발동", 20, C.C_DIM, Vector2(30, 682), 262)
	C.lbl(tl, "◀ ▶ 는 묶음째 이동", 20, C.C_DIM, Vector2(30, 710), 262)
	for i in 3:
		var bx := SLOT_X0 + i * SLOT_STEP - 8
		var band := Control.new()
		band.position = Vector2(bx, 614)
		band.size = Vector2(SLOT_W * 2 + (SLOT_STEP - SLOT_W) + 16, 98)
		band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		band.visible = false
		band.clip_contents = true
		tl.add_child(band)
		var art := C.image(band, "", Rect2(0, 0, band.size.x, band.size.y), true)
		art.modulate = Color(1, 1, 1, 0.55)
		band.set_meta("art", art)
		C.panel(band, Rect2(0, 0, band.size.x, band.size.y), C.sb(Color(0.2, 0.1, 0.35, 0.35), C.C_PURPLE, 3, 10)).mouse_filter = Control.MOUSE_FILTER_IGNORE
		fusion_bands.append(band)
	for i in 4:
		var x := SLOT_X0 + i * SLOT_STEP
		var d := {}
		d["intent"] = C.panel(tl, Rect2(x, 576, SLOT_W, 38), C.sb(Color(0.12, 0.1, 0.13, 0.95), C.C_DIM, 1, 6))
		d["num"] = C.bold(C.lbl(d["intent"], str(i + 1), 23, C.C_GOLD, Vector2(8, 2)))
		d["atk_icon"] = C.image(d["intent"], "assets/icons/interface/attack.png", Rect2(28, 3, 32, 32))
		d["atk"] = C.bold(C.lbl(d["intent"], "", 23, C.C_TEXT, Vector2(62, 2), 100))
		d["atk_pv"] = C.lbl(d["intent"], "", 21, C.C_TEXT, Vector2(134, 4), 120, HORIZONTAL_ALIGNMENT_RIGHT)
		d["box"] = C.panel(tl, Rect2(x, 620, SLOT_W, 86), C.sb(Color(0.16, 0.14, 0.2, 0.9), C.C_GOLD.darkened(0.3), 2, 8))
		d["icon"] = C.image(d["box"], "", Rect2(8, 9, 68, 68), true)
		d["icon"].clip_contents = true
		d["name"] = C.bold(C.lbl(d["box"], "", 23, C.C_TEXT, Vector2(84, 8), 170))
		d["val"] = C.lbl(d["box"], "", 21, C.C_TEXT, Vector2(84, 44), 172)
		d["left"] = C.btn(tl, "◀", Rect2(x, 710, 58, 32), _on_move.bind(i, -1), 18)
		d["remove"] = C.btn(tl, "빼기", Rect2(x + 64, 710, 132, 32), _on_slot_remove.bind(i), 19)
		d["right"] = C.btn(tl, "▶", Rect2(x + 202, 710, 58, 32), _on_move.bind(i, 1), 18)
		slot_nodes.append(d)
	for i in 3:
		var fxp := SLOT_X0 + i * SLOT_STEP + SLOT_W + 3
		var b := C.btn(tl, "융합", Rect2(fxp, 634, SLOT_STEP - SLOT_W - 6, 58), on_fuse.bind(i), 18, C.C_PURPLE)
		b.visible = false
		fuse_btns.append(b)
	var sp := C.panel(tl, Rect2(1560, 576, 340, 166), C.sb(Color(0.1, 0.09, 0.12, 0.95), C.C_GOLD, 2, 10))
	sp.name = "PreviewSummary"
	summary_lbl = RichTextLabel.new()
	summary_lbl.bbcode_enabled = true
	summary_lbl.scroll_active = false
	summary_lbl.position = Vector2(14, 6)
	summary_lbl.size = Vector2(318, 158)
	summary_lbl.add_theme_font_size_override("normal_font_size", 21)
	summary_lbl.add_theme_font_override("bold_font", C.font_bold)
	summary_lbl.add_theme_font_size_override("bold_font_size", 22)
	summary_lbl.add_theme_color_override("default_color", C.C_TEXT)
	summary_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp.add_child(summary_lbl)


func _build_hand() -> void:
	var hand := Control.new()
	hand.name = "Hand"
	hand.size = Vector2(1920, 1080)
	hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hand)
	C.bold(C.lbl(hand, "딜러가 배분한 카드 — 6장 중 최대 4장 (클릭: 넣기 / 다시 클릭: 빼기)", 21, C.C_GOLD, Vector2(34, 746)))
	for i in 6:
		var cv := CardView.new()
		cv.index = i
		cv.home = Vector2(30 + i * 216, 782)
		cv.position = cv.home
		cv.pressed.connect(on_card_pressed.bind(i))
		hand.add_child(cv)
		cards.append(cv)
	btn_guard = C.btn(hand, "기본 방어 (+%d)" % int(data.rules["fallback_guard"]), Rect2(1340, 780, 270, 70), on_guard, 24, C.C_BLUE)
	btn_cancel = C.btn(hand, "선택 취소", Rect2(1340, 858, 270, 58), on_cancel, 22)
	btn_redeal = TextureButton.new()
	btn_redeal.name = "RedealButton"
	btn_redeal.texture_normal = C.tex("assets/ui/redeal_button.png")
	btn_redeal.ignore_texture_size = true
	btn_redeal.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	btn_redeal.position = Vector2(1336, 922)
	btn_redeal.size = Vector2(278, 112)
	btn_redeal.focus_mode = Control.FOCUS_NONE
	btn_redeal.pressed.connect(on_redeal)
	hand.add_child(btn_redeal)
	redeal_lbl = C.lbl(btn_redeal, "", 21, C.C_TEXT, Vector2(74, 0), 192, HORIZONTAL_ALIGNMENT_CENTER)
	redeal_lbl.size.y = 112
	redeal_lbl.clip_text = false
	redeal_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	btn_ring = C.btn(hand, "반지: 1장 교체", Rect2(1340, 1038, 132, 36), _on_pick.bind("partial"), 17, C.C_PURPLE)
	btn_hourglass = C.btn(hand, "모래시계: 보관", Rect2(1478, 1038, 132, 36), _on_pick.bind("keep"), 17, C.C_PURPLE)
	btn_execute = TextureButton.new()
	btn_execute.name = "ExecuteButton"
	btn_execute.texture_normal = C.tex("assets/ui/execute_button.png")
	btn_execute.ignore_texture_size = true
	btn_execute.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	btn_execute.position = Vector2(1620, 800)
	btn_execute.size = Vector2(290, 158)
	btn_execute.focus_mode = Control.FOCUS_NONE
	btn_execute.pressed.connect(on_execute)
	hand.add_child(btn_execute)
	var el := C.serif(C.lbl(btn_execute, "전투 실행", 34, Color("#FFF1CF"), Vector2(0, 54), 290, HORIZONTAL_ALIGNMENT_CENTER))
	el.add_theme_constant_override("outline_size", 8)
	var keys := C.lbl(hand, "Space 실행 · 1~6 카드 · G 방어\nR 재배분 · Backspace 취소 · Esc 정지", 18, C.C_DIM, Vector2(1616, 972), 300, HORIZONTAL_ALIGNMENT_CENTER)
	keys.size.y = 64
	keys.clip_text = false


func _build_overlay() -> void:
	overlay = Control.new()
	overlay.name = "ResultOverlay"
	overlay.size = Vector2(1920, 1080)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	add_child(overlay)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.size = Vector2(1920, 1080)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(dim)
	C.panel(overlay, Rect2(580, 270, 760, 494), C.sb(Color(0.09, 0.07, 0.12, 0.97), C.C_GOLD, 3, 14))
	overlay_title = C.serif(C.lbl(overlay, "", 60, C.C_GOLD, Vector2(580, 320), 760, HORIZONTAL_ALIGNMENT_CENTER))
	overlay_title.add_theme_constant_override("outline_size", 10)
	overlay_body = C.text(overlay, "", 26, Rect2(640, 440, 640, 170), C.C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	overlay_btn = C.btn(overlay, "", Rect2(790, 640, 340, 80), _on_overlay_button, 28)


# ================================================================ 갱신

func _start_battle_visuals() -> void:
	var e: Dictionary = run.enemy()
	var a: Dictionary = _anchors.get(e["id"], {})
	var tex: Texture2D = C.tex(e["art"])
	var tier: String = run.state.enemy_tier
	var target_h := 450.0 if tier == "boss" else (410.0 if tier == "elite" else 380.0)
	var content_h := float(a.get("bottom", tex.get_height())) - float(a.get("top", 0))
	enemy.poses.clear()
	enemy.pose = ""
	enemy.height_px = target_h
	enemy.floaty = e["id"] == "abyss_wraith"
	enemy.add_pose("idle", tex, a, target_h / content_h)
	enemy.appear()
	enemy.sprite.self_modulate = Color(1.0, 0.8, 0.8) if tier == "elite" else Color.WHITE
	player.dead = false
	player.reset_visual()
	player.sprite.modulate = Color.WHITE
	player.set_pose("idle", true)
	set_player_bars(run.state.player_hp, 0, true)
	set_enemy_bar(run.state.enemy_hp, true)
	var tag: String = {"boss": "보스전", "elite": "정예 전투"}.get(tier, "일반 전투")
	toast("%s — %s" % [tag, e["ko"]], 2.0)
	C.bgm("boss" if tier == "boss" else "battle")
	_build_relic_icons()


func _build_relic_icons() -> void:
	for c in relic_box.get_children():
		c.queue_free()
	relic_icons.clear()
	var i := 0
	for id in run.state.relics:
		var r: Dictionary = data.relic_by_id.get(id, {})
		if r.is_empty():
			continue
		var p := C.panel(relic_box, Rect2((i % 7) * 52, int(i / 7.0) * 52, 48, 48), C.sb(Color(0.05, 0.04, 0.07, 0.9), C.C_GOLD if r["rarity"] == "common" else C.C_PURPLE, 2, 6))
		p.tooltip_text = "%s\n%s" % [r["ko"], r["desc"]]
		p.clip_contents = true
		C.image(p, r["icon"], Rect2(3, 3, 42, 42), true)
		p.pivot_offset = Vector2(24, 24)
		relic_icons[id] = p
		i += 1


func refresh() -> void:
	if not _built:
		return
	var st = run.state
	var e: Dictionary = run.enemy()
	var tier: String = st.enemy_tier
	if mode == "gauntlet":
		hud_battle.text = "개발 모드 %d / %d  ·  %s" % [run.battle_index + 1, run.encounters.size(), e["ko"]]
	else:
		hud_battle.text = "%s  ·  %s" % [ctx.get("label", "전투"), e["ko"]]
	hud_turn.text = "턴 %d" % (st.turn + 1)
	hud_gold.text = ("골드 %d" % int(ctx.get("gold", 0))) if mode == "dungeon" else ""
	for i in 3:
		C.set_toggle(speed_btns[i], i == speed_mode)
	btn_quality.text = "효과: " + ["끔", "낮음", "높음"][quality]

	set_player_bars(st.player_hp, 0, true)
	set_enemy_bar(st.enemy_hp, true)
	e_name_lbl.text = e["ko"]
	e_tag_lbl.text = {"boss": "보스", "elite": "정예"}.get(tier, "")
	var el: String = e["element"]
	e_elem_icon.texture = C.tex("assets/icons/elements/%s.png" % el)
	e_elem_lbl.text = "%s 속성" % GameData.ELEMENT_KO[el]
	e_elem_lbl.add_theme_color_override("font_color", GameData.ELEMENT_COLOR[el].lightened(0.25))
	var wk: String = data.weakness_of(el)
	e_weak_icon.texture = C.tex("assets/icons/elements/%s.png" % wk)
	e_weak_lbl.text = "약점 %s ×%s" % [GameData.ELEMENT_KO[wk], str(data.rules["weakness_multiplier"])]
	_set_armor_text(st.expose)
	_set_status_icons(st.burn, st.curse, st.expose)

	var pv: Dictionary = run.preview()
	var sm: Dictionary = pv["summary"]
	var row: Array = run.enemy_row()
	var plan = run.plan
	var filled: int = plan.filled_count()
	count_lbl.text = "선택 %d / %d" % [filled, plan.slot_count]
	for i in plan.slot_count:
		_refresh_slot(i, pv, row)
	for i in 3:
		var b: Button = fuse_btns[i]
		var band: Control = fusion_bands[i]
		band.visible = plan.is_fusion_start(i)
		if plan.is_fusion_start(i):
			b.visible = true
			b.text = "해제"
			var rc: Dictionary = plan.fusion_recipe(i, data, st.hand)
			band.get_meta("art").texture = C.tex(rc.get("art", ""))
		elif plan.can_fuse(i, data, st.hand):
			b.visible = true
			b.text = "융합"
			var r: Dictionary = plan.fusion_recipe(i, data, st.hand)
			b.tooltip_text = "%s: %s" % [r["ko"], effect_text(r)]
		else:
			b.visible = false
	for i in cards.size():
		_refresh_card(i)

	btn_guard.disabled = plan.first_empty() < 0
	btn_cancel.disabled = filled == 0
	btn_redeal.disabled = st.redeals_left <= 0
	btn_redeal.modulate = Color(0.55, 0.55, 0.55) if btn_redeal.disabled else Color.WHITE
	redeal_lbl.text = ("카드 재배분\n(무료 %d회 남음)" % st.redeals_left) if st.redeals_left > 0 else "재배분\n(이번 전투 소진)"
	btn_execute.disabled = filled == 0
	btn_execute.modulate = Color(0.6, 0.6, 0.6) if btn_execute.disabled else Color.WHITE
	btn_ring.visible = run.has_relic_hook("partial_redeal") != ""
	btn_ring.disabled = not run.can_partial_redeal()
	btn_hourglass.visible = run.has_relic_hook("keep_card") != ""
	btn_hourglass.disabled = not run.can_keep_card()
	C.set_toggle(btn_ring, _pick_mode == "partial")
	C.set_toggle(btn_hourglass, _pick_mode == "keep")

	var php_after: int = sm["player_hp_after"]
	var ehp_after: int = sm["enemy_hp_after"]
	p_preview_lbl.text = ("예상 HP %d" % php_after) if filled > 0 else ""
	p_preview_lbl.add_theme_color_override("font_color", C.C_RED if php_after < st.player_hp else C.C_GREEN)
	e_preview_lbl.text = ("예상 HP %d → %d" % [st.enemy_hp, ehp_after]) if filled > 0 else "카드를 골라 행동을 계획하세요"
	e_preview_lbl.add_theme_color_override("font_color", C.C_GOLD_HI if filled > 0 else C.C_DIM)
	var t := "[b]예상 결과[/b]\n"
	t += "내 HP %d → [color=%s]%d[/color]" % [sm["player_hp_before"], "#E0574C" if php_after < sm["player_hp_before"] else "#73C978", php_after]
	if sm["absorbed"] > 0:
		t += "  [color=#78AEE6](막음 %d)[/color]" % sm["absorbed"]
	t += "\n적 HP %d → [color=#EACB72]%d[/color]  (피해 %d" % [sm["enemy_hp_before"], ehp_after, sm["dealt"]]
	t += ("+%d)\n" % sm["extra_damage"]) if int(sm.get("extra_damage", 0)) > 0 else ")\n"
	match sm["outcome"]:
		"victory":
			t += "[color=#EACB72][b]적 처치 예상![/b][/color]"
		"defeat":
			t += "[color=#E0574C][b]사망 위험! 순서를 바꾸세요[/b][/color]"
		_:
			if _pick_mode != "":
				t += "[color=#B58AF0]대상 카드를 클릭하세요[/color]"
			elif filled == 0:
				t += "[color=#9A9082]카드를 고르면 즉시 계산[/color]"
			else:
				t += "[color=#9A9082]방어는 턴 종료 시 소멸[/color]"
	summary_lbl.text = t


func _set_armor_text(expose: int) -> void:
	var st = run.state
	e_armor_lbl.text = "고정 방어 %d − 노출 %d = 실효 %d" % [st.enemy_armor, expose, maxi(0, st.enemy_armor - expose)]


func _set_status_icons(burn: int, curse: int, expose: int) -> void:
	for c in e_status_box.get_children():
		c.queue_free()
	var sts: Dictionary = data.statuses()
	var items: Array = []
	if burn > 0:
		items.append(["burn", burn, sts.get("burn", {})])
	if curse > 0:
		items.append(["curse", curse, sts.get("curse", {})])
	if expose > 0:
		items.append(["expose", expose, {"ko": "노출", "icon": "assets/icons/status/wet.png", "desc": "적 고정 방어를 그만큼 무시. 전투 동안 유지."}])
	var x := 0.0
	for it in items:
		var cfg: Dictionary = it[2]
		var p := C.panel(e_status_box, Rect2(x, 0, 116, 46), C.sb(Color(0.05, 0.04, 0.07, 0.9), C.C_GOLD.darkened(0.3), 1, 6))
		p.tooltip_text = "%s %d\n%s" % [cfg.get("ko", it[0]), it[1], cfg.get("desc", "")]
		C.image(p, cfg.get("icon", ""), Rect2(2, 2, 46, 42))
		C.bold(C.lbl(p, "%s %d" % [cfg.get("ko", ""), it[1]], 19, C.C_TEXT, Vector2(48, 9), 66))
		x += 122.0


func _refresh_slot(i: int, pv: Dictionary, row: Array) -> void:
	var d: Dictionary = slot_nodes[i]
	var plan = run.plan
	var st = run.state
	var pe: Dictionary = {}
	var ee: Dictionary = {}
	for ev in pv["events"]:
		if ev.get("slot", -1) == i:
			if ev["type"] == "player":
				pe = ev
			elif ev["type"] == "enemy":
				ee = ev
	var atk: int = int(row[i])
	var intent: Panel = d["intent"]
	d["atk_icon"].visible = atk > 0
	d["atk"].position.x = 62 if atk > 0 else 36
	if atk > 0:
		var eff_atk: int = int(ee.get("attack_eff", atk))
		d["atk"].text = ("%d→%d" % [atk, eff_atk]) if eff_atk != atk else str(atk)
		d["atk"].add_theme_color_override("font_color", Color("#FF9A8A"))
		intent.add_theme_stylebox_override("panel", C.sb(Color(0.34, 0.08, 0.07, 0.95), C.C_RED, 2, 6))
	else:
		d["atk"].text = "대기"
		d["atk"].add_theme_color_override("font_color", C.C_DIM)
		intent.add_theme_stylebox_override("panel", C.sb(Color(0.12, 0.1, 0.13, 0.95), Color(0.3, 0.28, 0.32), 1, 6))
	var apv: Label = d["atk_pv"]
	if plan.filled_count() == 0 or atk == 0:
		apv.text = ""
	elif ee.is_empty():
		apv.text = "처치로 취소"
		apv.add_theme_color_override("font_color", C.C_GOLD_HI)
	elif ee["hp_loss"] == 0:
		apv.text = "전부 막음"
		apv.add_theme_color_override("font_color", C.C_BLUE)
	else:
		apv.text = "HP -%d" % ee["hp_loss"]
		apv.add_theme_color_override("font_color", Color("#FF9A8A"))

	var act: Dictionary = BattleEngine.describe_slot(data, plan, st.hand, i)
	var name_l: Label = d["name"]
	var val_l: Label = d["val"]
	var icon: TextureRect = d["icon"]
	var border := C.C_GOLD.darkened(0.3)
	match act["kind"]:
		"wait":
			icon.texture = null
			name_l.text = "비어 있음"
			name_l.add_theme_color_override("font_color", C.C_DIM)
			val_l.text = "대기"
			val_l.add_theme_color_override("font_color", C.C_DIM)
			border = Color(0.3, 0.28, 0.32)
		"guard":
			icon.texture = C.tex("assets/icons/interface/guard.png")
			name_l.text = "기본 방어"
			name_l.add_theme_color_override("font_color", C.C_BLUE)
			val_l.text = event_text(pe) if not pe.is_empty() else "처치 후 생략"
			val_l.add_theme_color_override("font_color", C.C_BLUE)
			border = C.C_BLUE
		"fusion_hold":
			var c: Dictionary = data.card_by_id[st.hand[plan.slots[i]["hand"]]]
			icon.texture = C.tex(c["art"])
			name_l.text = c["ko"]
			name_l.add_theme_color_override("font_color", GameData.ELEMENT_COLOR[c["element"]].lightened(0.3))
			val_l.text = "융합 대기 ▶"
			val_l.add_theme_color_override("font_color", C.C_PURPLE)
			border = C.C_PURPLE
		_:
			var src: Dictionary = act["src"]
			var elc: Color = GameData.ELEMENT_COLOR.get(src.get("element", ""), C.C_TEXT)
			icon.texture = C.tex(src.get("art", ""))
			name_l.text = src["ko"]
			name_l.add_theme_color_override("font_color", elc.lightened(0.3))
			val_l.text = event_text(pe) if not pe.is_empty() else "처치 후 생략"
			val_l.add_theme_color_override("font_color", C.C_TEXT if not pe.is_empty() else C.C_DIM)
			border = C.C_PURPLE if act["kind"] == "fusion" else elc
	d["box"].add_theme_stylebox_override("panel", C.sb(Color(0.16, 0.14, 0.2, 0.86), border, 2, 8))
	d["remove"].disabled = plan.slots[i]["kind"] == TurnPlan.EMPTY
	d["left"].disabled = not plan.can_move_unit(i, -1)
	d["right"].disabled = not plan.can_move_unit(i, 1)


func _refresh_card(i: int) -> void:
	var cv: CardView = cards[i]
	var st = run.state
	var c: Dictionary = data.card_by_id[st.hand[i]]
	var el: String = c["element"]
	var up := int(st.upgrades.get(c["id"], 0))
	cv.set_card(c, up)
	var val: int = int(c["value"]) + up
	var det := ""
	var det_col := C.C_DIM
	match c["effect"]:
		"damage":
			var dm: Dictionary = BattleEngine.calc_damage(data, val, el, st.enemy_element, st.enemy_armor, st.expose)
			det = "적에게 %d" % dm["damage"]
			if dm["weak"]:
				det += " · 약점"
				det_col = C.C_GOLD_HI
		"expose":
			det = "적 방어 -%d" % val
		"guard":
			det = "이번 턴만"
		"heal":
			det = "최대 HP까지"
	var sts: Dictionary = data.statuses()
	for sn in sts.keys():
		if sts[sn].get("element", "") == el and c["effect"] in sts[sn].get("on", []):
			det += (" · " if det != "" else "") + String(sts[sn]["ko"])
	cv.set_texts(effect_text(c, up), det, det_col)
	var slot: int = run.plan.slot_of_hand(i)
	var fused: bool = slot >= 0 and run.plan.fusion_at(slot) >= 0
	var off: bool = slot < 0 and run.plan.first_empty() < 0 and _pick_mode == ""
	cv.set_state(slot, fused, off, "융합" if fused else "")


func effect_text(src: Dictionary, up := 0) -> String:
	match src.get("effect", ""):
		"damage":
			return "피해 %d" % (int(src["value"]) + up)
		"expose":
			return "노출 %d" % (int(src["value"]) + up)
		"guard":
			return "방어 %d" % (int(src["value"]) + up)
		"heal":
			return "회복 %d" % (int(src["value"]) + up)
		"cleanse":
			return "정화"
		"expose_damage":
			return "노출 %d 후 피해 %d" % [src["expose"], src["value"]]
		"guard_heal":
			return "방어 %d · 회복 %d" % [src["value"], src["heal"]]
	return ""


func event_text(ev: Dictionary) -> String:
	var parts: Array = []
	if ev["expose_set"] >= 0:
		parts.append("노출 %d" % ev["expose_set"])
	if ev["effect"] == "damage" or ev["effect"] == "expose_damage":
		parts.append("피해 %d%s" % [ev["damage"], " 약점" if ev["weak"] else ""])
	var gg: int = int(ev["guard_gain"]) + int(ev.get("fortify", 0))
	if gg > 0:
		parts.append("방어 +%d" % gg)
	if ev["effect"] == "heal" or ev["effect"] == "guard_heal":
		parts.append("회복 +%d" % ev["heal"])
	if ev["no_effect"]:
		parts.append("효과 없음")
	return " · ".join(parts)


func set_player_bars(hp: int, guard: int, instant := false) -> void:
	_set_bar(p_hp_bar, p_hp_ghost, p_hp_lbl, hp, run.state.player_max_hp, instant)
	p_guard_lbl.text = "방어 %d" % guard


func set_enemy_bar(hp: int, instant := false) -> void:
	_set_bar(e_hp_bar, e_hp_ghost, e_hp_lbl, hp, run.state.enemy_max_hp, instant)


## 동적 HP 바: 본체는 즉시, 잔상(밝은 띠)은 늦게 따라온다.
func _set_bar(bar: ProgressBar, ghost: ProgressBar, lbl: Label, hp: int, mx: int, instant: bool) -> void:
	bar.max_value = mx
	ghost.max_value = mx
	lbl.text = "%d / %d" % [hp, mx]
	if instant or _skip:
		bar.value = hp
		ghost.value = hp
		return
	if hp >= bar.value:
		ghost.value = hp
		_tw().tween_property(bar, "value", float(hp), 0.25)
	else:
		bar.value = hp
		var t := _tw()
		t.tween_interval(0.25)
		t.tween_property(ghost, "value", float(hp), 0.35)


# ================================================================ 입력

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		pause_requested.emit()
		get_viewport().set_input_as_handled()
		return
	if busy or overlay.visible:
		return
	match event.keycode:
		KEY_SPACE, KEY_ENTER:
			on_execute()
		KEY_BACKSPACE:
			on_cancel()
		KEY_G:
			on_guard()
		KEY_R:
			on_redeal()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
			on_card_pressed(event.keycode - KEY_1)


func on_card_pressed(i: int) -> void:
	if busy:
		return
	if _pick_mode != "":
		var ok: bool = run.partial_redeal(i) if _pick_mode == "partial" else run.keep_card(i)
		if ok:
			C.sfx("redeal")
			toast("운명의 반지: 카드 1장을 다시 뽑았습니다" if _pick_mode == "partial" else "모래시계: 이 카드는 다음 배분의 마지막 칸에 옵니다", 1.8)
			_pulse_relic("fate_ring" if _pick_mode == "partial" else "hourglass")
			_pick_mode = ""
		else:
			toast("선택하지 않은 카드만 고를 수 있습니다", 1.4)
		refresh()
		return
	if run.plan.is_hand_used(i):
		run.plan.remove_hand(i)
		C.sfx("card_cancel")
	elif run.plan.add_card(i) < 0:
		toast("4칸이 모두 찼습니다. 칸의 '빼기'로 비우세요", 1.6)
		C.sfx("warning")
		return
	else:
		C.sfx("card_select")
	refresh()


func on_guard() -> void:
	if busy:
		return
	if run.plan.add_guard() < 0:
		toast("4칸이 모두 찼습니다", 1.4)
		return
	C.sfx("guard")
	refresh()


func on_cancel() -> void:
	if busy:
		return
	_pick_mode = ""
	run.plan.clear()
	C.sfx("card_cancel")
	refresh()


func on_redeal() -> void:
	if busy:
		return
	if not run.redeal():
		toast("이번 전투의 무료 재배분을 모두 썼습니다", 1.6)
		return
	C.sfx("redeal")
	refresh()
	_deal_anim()
	toast("딜러가 6장을 새로 배분했습니다", 1.4)


func _on_pick(kind: String) -> void:
	if busy:
		return
	_pick_mode = "" if _pick_mode == kind else kind
	refresh()


func _on_slot_remove(i: int) -> void:
	if busy:
		return
	run.plan.remove_slot(i)
	C.sfx("card_cancel")
	refresh()


func _on_move(i: int, dir: int) -> void:
	if busy:
		return
	if run.plan.move_unit(i, dir):
		C.sfx("card_select")
		refresh()


func on_fuse(i: int) -> void:
	if busy:
		return
	if run.plan.is_fusion_start(i):
		run.plan.unfuse(i)
		C.sfx("card_cancel")
	elif run.plan.fuse(i, data, run.state.hand):
		var r: Dictionary = run.plan.fusion_recipe(i, data, run.state.hand)
		C.sfx("card_fuse")
		toast("융합: %s — %s (칸 %d에서 발동)" % [r["ko"], effect_text(r), i + 2], 1.8)
		_show_banner(r, 1.2)
	refresh()


func on_speed(m: int) -> void:
	speed_mode = m
	if busy and m == 2:
		request_skip()
	for i in 3:
		C.set_toggle(speed_btns[i], i == speed_mode)
	if ctx.has("settings"):
		ctx["settings"]["speed"] = m


## 실행 중 남은 연출 생략 (결과는 이미 확정되어 있다)
func request_skip() -> void:
	_skip = true
	Engine.time_scale = 1.0
	fx.cancel()
	for t in _tweens:
		if t and t.is_valid():
			t.kill()
	_tweens.clear()
	for c in float_layer.get_children():
		c.queue_free()


func _on_quality() -> void:
	quality = (quality + 2) % 3
	_low_fps_time = 0.0
	btn_quality.text = "효과: " + ["끔", "낮음", "높음"][quality]
	if ctx.has("settings"):
		ctx["settings"]["quality"] = quality


func restart_gauntlet() -> void:
	run.restart()
	overlay.visible = false
	_start_battle_visuals()
	refresh()
	_deal_anim()


func _on_overlay_button() -> void:
	overlay.visible = false
	if _overlay_action == "next":
		run.advance_battle()
		_start_battle_visuals()
		refresh()
		_deal_anim()
	else:
		restart_gauntlet()


# ================================================================ 실행 / 연출

func _spd() -> float:
	return 2.0 if speed_mode == 1 else 1.0


func on_execute() -> void:
	if busy or overlay.visible or run.plan.filled_count() == 0:
		return
	_pick_mode = ""
	var result: Dictionary = run.execute()   # 미리보기와 같은 resolve_turn 결과 (여기서 판정 확정)
	busy = true
	_skip = speed_mode == 2
	blocker.visible = true
	fx.speed = _spd()
	fx.quality = quality
	player.speed = _spd()
	enemy.speed = _spd()
	await _animate(result)
	Engine.time_scale = 1.0
	for t in _tweens:
		if t and t.is_valid():
			t.kill()
	_tweens.clear()
	fx.cancel()
	tint_rect.color.a = 0.0
	flash_rect.color.a = 0.0
	world.position = Vector2.ZERO
	busy = false
	blocker.visible = false
	var final_state = result["final"]
	enemy.reset_visual(final_state.outcome == "victory")
	if final_state.outcome != "defeat":
		player.reset_visual()
		if final_state.outcome == "ongoing":
			player.set_pose("idle")
	turn_done.emit(result)
	match final_state.outcome:
		"ongoing":
			refresh()
			_deal_anim()
		"victory":
			enemy.dead = true
			player.set_pose("victory")
			refresh()
			if mode == "dungeon":
				await get_tree().create_timer(0.7, false).timeout
				finished.emit("victory")
			else:
				_show_result()
		"defeat":
			if not player.dead:
				player.defeat()
			refresh()
			if mode == "dungeon":
				await get_tree().create_timer(0.9, false).timeout
				finished.emit("defeat")
			else:
				_show_result()


func _animate(result: Dictionary) -> void:
	for ev in result["events"]:
		if _skip:
			break
		match ev["type"]:
			"player":
				_highlight_slot(ev["slot"])
				await _anim_player(ev)
				if not _skip:
					set_player_bars(ev["player_hp"], ev["guard"])
					set_enemy_bar(ev["enemy_hp"])
			"enemy":
				await _anim_enemy(ev)
			"burn":
				C.sfx("fireball")
				enemy.stagger(0.5, Color(1.0, 0.5, 0.2))
				fx._sparks(enemy.center(), Color(1.0, 0.5, 0.2), 0.7, true, 24)
				float_text("화상 -%d" % ev["damage"], enemy.center() + Vector2(0, -150), Color(1.0, 0.6, 0.3), 40)
				set_enemy_bar(ev["enemy_hp"])
				_set_status_icons(ev["burn"], run.state.curse, run.state.expose)
				await _w(0.45)
			"turn_heal":
				_relic_fx(ev["relics"], player.head())
				float_text("회복 +%d" % ev["heal"], player.center() + Vector2(0, -200), C.C_GREEN, 36)
				set_player_bars(ev["player_hp"], 0)
				await _w(0.4)
			"victory":
				C.sfx("enemy_death")
				enemy.die()
				fx._sparks(enemy.center(), C.C_GOLD_HI, 1.6, true, 60)
				_shake(8.0)
				await _w(0.6)
				player.victory()
				C.bgm("victory")
				if int(ev.get("heal", 0)) > 0:
					_relic_fx(ev["relics"], player.head())
					float_text("회복 +%d" % ev["heal"], player.center() + Vector2(0, -200), C.C_GREEN, 36)
					set_player_bars(run.state.player_hp, 0)
				await _w(0.8)
			"defeat":
				C.sfx("defeat")
				player.defeat()
				_tint(Color(0.3, 0.0, 0.0), 0.4, 1.0)
				await _w(0.9)


func _anim_player(ev: Dictionary) -> void:
	var col: Color = GameData.ELEMENT_COLOR.get(ev["element"], C.C_BLUE)
	var kind: String = ev["kind"]
	if kind == "wait":
		float_text("대기", player.head() + Vector2(0, 40), C.C_DIM, 30)
		await _w(0.28)
		return
	if kind == "fusion_hold":
		C.sfx("card_fuse")
		player.cast_prepare(C.C_PURPLE)
		fx._ring(player.hand(), C.C_PURPLE, 14.0, 0.4, 3.0)
		fx._sparks(player.hand(), C.C_PURPLE, 0.5, true, 16)
		float_text("융합 준비", player.head() + Vector2(0, 20), C.C_PURPLE, 34)
		await _w(0.45)
		return
	var eff: String = ev["effect"]
	var self_target := eff == "guard" or eff == "heal" or eff == "guard_heal"
	var key: String = String(ev["id"]) if kind != "guard" else "guard"
	var applied := [false]
	var impact := func():
		applied[0] = true
		_apply_player_impact(ev, col)
	if kind == "fusion":
		_show_banner({"ko": ev["name"], "art": "assets/cards/fusion/%s.png" % ev["id"]}, 1.0)
		C.sfx("card_fuse")
		await _w(0.22)
	if _skip:
		return
	if self_target and eff != "heal":
		player.guard_pose(col)
	else:
		player.cast_prepare(col)
		await _w(0.15)
		if _skip:
			return
		player.cast_release()
	C.sfx(key)
	await fx.play(key, player.hand(), enemy.center(), player.center(), impact)
	if _skip:
		return
	if not applied[0]:
		_apply_player_impact(ev, col)
	await _w(0.16)


## 명중 시점의 화면 표시 (수치는 이벤트에 이미 확정된 값)
func _apply_player_impact(ev: Dictionary, col: Color) -> void:
	var ec := enemy.center()
	var pc := player.center()
	var is_fusion: bool = ev["kind"] == "fusion"
	var eff: String = ev["effect"]
	_relic_fx(ev.get("relics", []), player.head())
	if ev["expose_set"] >= 0:
		float_text("노출 %d" % ev["expose_set"], ec + Vector2(-130, -190), C.C_PURPLE, 32)
		_set_armor_text(int(ev.get("expose", ev["expose_set"])))
	if eff == "damage" or eff == "expose_damage":
		C.sfx("impact")
		enemy.stagger(1.6 if is_fusion else 1.0, col.lightened(0.5))
		float_text("-%d" % ev["damage"], ec + Vector2(0, -120), C.C_GOLD_HI if ev["weak"] else Color.WHITE, 78 if is_fusion else 58)
		if ev["weak"]:
			C.sfx("weakness")
			float_text("약점!", ec + Vector2(130, -210), C.C_GOLD_HI, 40)
			fx._ring(ec, C.C_GOLD_HI, 260.0, 0.4, 14.0)
			_flash(C.C_GOLD_HI, 0.18)
		if ev["armor_block"] > 0:
			float_text("방어 -%d" % ev["armor_block"], ec + Vector2(-140, -60), C.C_DIM, 26)
		if int(ev.get("curse_bonus", 0)) > 0:
			float_text("저주 +%d" % ev["curse_bonus"], ec + Vector2(150, -100), C.C_PURPLE, 28)
		set_enemy_bar(ev["enemy_hp"])
	var y := -40.0
	for sname in ev.get("status", []):
		if sname == "fortify":
			continue
		var cfg: Dictionary = data.statuses().get(sname, {})
		float_text(String(cfg.get("ko", sname)), ec + Vector2(-150, y), GameData.ELEMENT_COLOR.get(cfg.get("element", ""), C.C_TEXT).lightened(0.3), 30)
		y += 40.0
	_set_status_icons(int(ev.get("burn", 0)), int(ev.get("curse", 0)), int(ev.get("expose", 0)))
	var gg: int = int(ev["guard_gain"]) + int(ev.get("fortify", 0))
	if gg > 0:
		C.sfx("guard")
		float_text("방어 +%d" % gg, pc + Vector2(0, -180), C.C_BLUE, 40)
	if eff == "heal" or eff == "guard_heal":
		float_text("회복 +%d" % ev["heal"], pc + Vector2(0, -240), C.C_GREEN, 40)
	if ev["no_effect"]:
		float_text("효과 없음", pc + Vector2(0, -180), C.C_DIM, 30)
	set_player_bars(ev["player_hp"], ev["guard"])


func _anim_enemy(ev: Dictionary) -> void:
	var pc := player.center()
	var ec := enemy.center()
	if ev["attack"] <= 0:
		float_text("적 대기", ec + Vector2(190, 40), C.C_DIM, 28)
		await _w(0.26)
		return
	var boss: bool = run.state.enemy_tier == "boss"
	var strong: bool = boss and ev["attack"] >= 20
	if strong:
		# 보스 강공격: 화면이 어두워지고 경고 후 긴 준비 동작
		C.sfx("warning")
		_tint(Color(0.35, 0.02, 0.0), 0.5, 1.1)
		float_text("강공격!", ec + Vector2(0, -260), C.C_RED, 52)
		enemy.windup(true)
		await _w(0.55)
	else:
		enemy.windup(false)
		await _w(0.26)
	if _skip:
		return
	if ev["disrupted"] > 0:
		float_text("방해 -%d" % ev["disrupted"], ec + Vector2(-120, -200), GameData.ELEMENT_COLOR["wind"].lightened(0.3), 32)
	C.sfx("enemy_attack")
	enemy.strike(strong)
	await _w(0.1)
	if _skip:
		return
	var blocked: bool = ev["hp_loss"] == 0
	player.hit(blocked)
	C.sfx("guard" if blocked else "impact")
	_relic_fx(ev.get("relics", []), player.head())
	fx._sparks(pc + Vector2(60, -30), C.C_BLUE if blocked else C.C_RED, 1.4 if strong else 0.8, false, 26)
	fx._ring(pc + Vector2(40, 0), C.C_BLUE if blocked else C.C_RED, 220.0 if strong else 130.0, 0.3, 10.0)
	if ev["absorbed"] > 0:
		fx._dome(Vector2(player.position.x, GROUND_Y), Color(0.55, 0.75, 1.0), 170.0, 0.35)
		float_text("막음 %d" % ev["absorbed"], pc + Vector2(-90, -210), C.C_BLUE, 34)
	if ev["hp_loss"] > 0:
		float_text("-%d" % ev["hp_loss"], pc + Vector2(40, -150), C.C_RED, 70 if strong else 56)
		_flash(C.C_RED, 0.22 if strong else 0.12)
	_shake(16.0 if strong else (6.0 if not blocked else 3.0))
	_hitstop(0.1 if strong else 0.05)
	set_player_bars(ev["player_hp"], ev["guard"])
	if int(ev.get("thorns", 0)) > 0:
		enemy.stagger(0.6, C.C_GREEN)
		float_text("가시 -%d" % ev["thorns"], ec + Vector2(0, -160), C.C_GREEN, 34)
		set_enemy_bar(ev["enemy_hp"])
	await _w(0.5)


func _relic_fx(ids: Array, pos: Vector2) -> void:
	var y := 0.0
	for id in ids:
		var r: Dictionary = data.relic_by_id.get(id, {})
		if r.is_empty():
			continue
		_pulse_relic(id)
		float_text("◆ " + String(r["ko"]), pos + Vector2(-170, -30 + y), C.C_GOLD_HI, 26)
		y -= 34.0
	if not ids.is_empty():
		C.sfx("reward")


func _pulse_relic(id: String) -> void:
	if not relic_icons.has(id):
		return
	var p: Control = relic_icons[id]
	p.scale = Vector2(1.7, 1.7)
	p.modulate = Color(2.0, 1.8, 1.2)
	var t := create_tween().set_parallel()
	t.tween_property(p, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(p, "modulate", Color.WHITE, 0.45)


func _show_banner(recipe: Dictionary, hold: float) -> void:
	banner_art.texture = C.tex(recipe.get("art", ""))
	banner_lbl.text = recipe.get("ko", "")
	banner.position.y = 70
	var t := create_tween()
	t.set_speed_scale(_spd())
	t.tween_property(banner, "modulate:a", 1.0, 0.12)
	t.parallel().tween_property(banner, "position:y", 96.0, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(hold)
	t.tween_property(banner, "modulate:a", 0.0, 0.25)


func _show_result() -> void:
	var st = run.state
	var e: Dictionary = run.enemy()
	overlay.visible = true
	overlay.modulate.a = 0.0
	create_tween().tween_property(overlay, "modulate:a", 1.0, 0.35)
	if run.run_outcome == "victory":
		overlay_title.text = "4연전 돌파!"
		overlay_title.add_theme_color_override("font_color", C.C_GOLD)
		overlay_body.text = "개발용 연속 전투를 모두 이겼습니다.\n남은 HP %d / %d" % [st.player_hp, st.player_max_hp]
		overlay_btn.text = "다시 시작"
		_overlay_action = "restart"
	elif run.run_outcome == "defeat":
		overlay_title.text = "패배"
		overlay_title.add_theme_color_override("font_color", C.C_RED)
		overlay_body.text = "전투 %d / %d — %s 에게 쓰러졌습니다.\n순서와 방어 배치를 바꿔 다시 도전하세요." % [run.battle_index + 1, run.encounters.size(), e["ko"]]
		overlay_btn.text = "다시 시작"
		_overlay_action = "restart"
	else:
		var nxt: Dictionary = data.enemy_by_id[run.encounters[run.battle_index + 1]["id"]]
		overlay_title.text = "승리!"
		overlay_title.add_theme_color_override("font_color", C.C_GOLD)
		overlay_body.text = "%s 처치.\n남은 HP %d / %d (다음 전투로 이월)\n다음 상대: %s" % [e["ko"], st.player_hp, st.player_max_hp, nxt["ko"]]
		overlay_btn.text = "다음 전투"
		_overlay_action = "next"


# ================================================================ 연출 도우미

func _tw() -> Tween:
	var t := create_tween()
	t.set_speed_scale(_spd())
	_tweens.append(t)
	return t


func _w(t: float) -> void:
	if _skip:
		return
	await get_tree().create_timer(t / _spd(), false).timeout


func _highlight_slot(i: int) -> void:
	slot_nodes[i]["box"].add_theme_stylebox_override("panel", C.sb(Color(0.3, 0.24, 0.12, 0.95), C.C_GOLD_HI, 4, 8))


func _shake(px: float) -> void:
	if not shake_on or _skip or px <= 0.0:
		return
	if _shake_tw != null and _shake_tw.is_valid():
		_shake_tw.kill()
	_shake_tw = create_tween()
	var n := 5
	for k in n:
		var amp := px * (1.0 - k / float(n))
		_shake_tw.tween_property(world, "position", Vector2(randf_range(-amp, amp), randf_range(-amp, amp) * 0.6), 0.035)
	_shake_tw.tween_property(world, "position", Vector2.ZERO, 0.04)


func _flash(col: Color, strength: float) -> void:
	if _skip or quality == 0:
		return
	flash_rect.color = Color(col.r, col.g, col.b, clampf(strength, 0.0, 0.6))
	create_tween().tween_property(flash_rect, "color:a", 0.0, 0.22)


func _tint(col: Color, strength: float, sec: float) -> void:
	if _skip:
		return
	var t := _tw()
	t.tween_property(tint_rect, "color", Color(col.r, col.g, col.b, strength), 0.12)
	t.tween_interval(sec * 0.6)
	t.tween_property(tint_rect, "color:a", 0.0, sec * 0.4)


## 짧은 타격 정지 (판정과 무관, 화면만 멈춤)
func _hitstop(sec: float) -> void:
	if _skip or sec <= 0.0 or quality == 0:
		return
	Engine.time_scale = 0.05
	await get_tree().create_timer(sec / _spd(), true, false, true).timeout
	Engine.time_scale = 1.0


func float_text(txt: String, pos: Vector2, col: Color, fsize: int) -> void:
	if _skip:
		return
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", C.font_bold)
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	l.add_theme_constant_override("outline_size", 10)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(480, fsize * 1.5)
	l.position = pos - Vector2(240, 0)
	l.pivot_offset = l.size * 0.5
	l.scale = Vector2(1.5, 1.5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	float_layer.add_child(l)
	var tw := create_tween()
	tw.set_speed_scale(_spd())
	tw.tween_property(l, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "position:y", l.position.y - 76, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.5)
	tw.tween_callback(l.queue_free)


func _deal_anim() -> void:
	for i in cards.size():
		var cv: CardView = cards[i]
		if speed_mode == 2:
			cv.show_face()
		else:
			cv.deal_in(0.07 * i, Vector2(1700, 760))


func toast(msg: String, dur: float) -> void:
	toast_lbl.text = msg
	toast_lbl.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(dur)
	tw.tween_property(toast_lbl, "modulate:a", 0.0, 0.4)


func _process(delta: float) -> void:
	if hud_fps == null:
		return
	var fps := Engine.get_frames_per_second()
	_fps_acc += delta
	if _fps_acc >= 0.5:
		_fps_acc = 0.0
		hud_fps.text = "%d FPS" % fps
		fps_samples.append(fps)
	# 저사양 보호: 높음에서 3초 이상 50fps 미만이면 효과 품질 자동 하향
	if quality == 2 and fps > 0 and fps < 50 and not ctx.get("no_auto_quality", false):
		_low_fps_time += delta
		if _low_fps_time > 3.0:
			quality = 1
			_low_fps_time = 0.0
			btn_quality.text = "효과: 낮음"
			toast("프레임 저하로 효과 품질을 낮췄습니다", 2.0)
	else:
		_low_fps_time = 0.0
