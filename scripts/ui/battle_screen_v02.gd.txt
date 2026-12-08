extends Control
## 전투 화면 (1920×1080 기준, canvas_items 스트레치).
## 계산은 전부 core 모듈(RunState/BattleEngine)에 맡기고, 여기서는 표시·입력·연출만 한다.
## 예상 결과와 실제 실행은 같은 BattleEngine.resolve_turn 결과를 사용한다.

const GameData = preload("res://scripts/core/game_data.gd")
const RunState = preload("res://scripts/core/run_state.gd")
const BattleEngine = preload("res://scripts/core/battle_engine.gd")
const TurnPlan = preload("res://scripts/core/turn_plan.gd")
const AutoPlayer = preload("res://scripts/core/auto_player.gd")

const C_BG := Color("#141218")
const C_PANEL := Color("#25212D")
const C_GOLD := Color("#B49A65")
const C_TEXT := Color("#E8DFCD")
const C_DIM := Color("#8F8676")
const C_RED := Color("#E0574C")
const C_GREEN := Color("#73C978")
const C_BLUE := Color("#78AEE6")
const C_PURPLE := Color("#B58AF0")

const GROUND_Y := 560.0
const PLAYER_CX := 560.0
const ENEMY_CX := 1300.0
const SLOT_X0 := 300.0
const SLOT_STEP := 316.0
const SLOT_W := 260.0
const CARD_W := 200.0
const CARD_H := 258.0

var data
var run
var _font: SystemFont
var _font_bold: SystemFont
var _tex_cache := {}

# 노드
var bg: TextureRect
var stage: Control
var player_spr: TextureRect
var enemy_spr: TextureRect
var fx_layer: Control
var hud_battle: Label
var hud_turn: Label
var hud_fps: Label
var speed_btns: Array = []
var btn_quality: Button
var btn_restart: Button
var p_hp_bar: ProgressBar
var p_hp_lbl: Label
var p_guard_lbl: Label
var p_preview_lbl: Label
var e_name_lbl: Label
var e_tag_lbl: Label
var e_elem_lbl: Label
var e_hp_bar: ProgressBar
var e_hp_lbl: Label
var e_armor_lbl: Label
var e_weak_lbl: Label
var e_preview_lbl: Label
var count_lbl: Label
var summary_lbl: RichTextLabel
var slot_nodes: Array = []
var fuse_btns: Array = []
var fusion_bands: Array = []
var card_nodes: Array = []
var btn_guard: Button
var btn_cancel: Button
var btn_redeal: TextureButton
var redeal_lbl: Label
var btn_execute: TextureButton
var execute_lbl: Label
var blocker: Control
var overlay: Control
var overlay_title: Label
var overlay_body: Label
var overlay_btn: Button
var toast_lbl: Label

# 상태
var _busy := false
var _speed_mode := 0          # 0 = 1x, 1 = 2x, 2 = 즉시(스킵)
var _skip := false
var _quality := 2             # 2 높음, 1 낮음, 0 끔
var _low_fps_time := 0.0
var _fps_acc := 0.0
var _tweens: Array = []
var _idle_tweens: Array = []
var _overlay_action := ""
var _capture_dir := ""
var _fps_samples: Array = []


func _ready() -> void:
	data = GameData.new()
	data.load_all("res://")
	var errs: Array = data.validate()
	_setup_theme()
	if not errs.is_empty():
		_show_fatal("데이터 오류:\n" + "\n".join(errs))
		return
	run = RunState.new(data)
	_build()
	_start_battle_visuals()
	_refresh()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--capture="):
			_capture_dir = a.substr(10)
		if a.begins_with("--bench="):
			_run_bench.call_deferred(a.substr(8))
	if _capture_dir != "":
		_run_capture.call_deferred()


# ================================================================ 빌드

func _setup_theme() -> void:
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Malgun Gothic", "Apple SD Gothic Neo", "Noto Sans CJK KR", "Noto Sans KR", "sans-serif"])
	_font_bold = SystemFont.new()
	_font_bold.font_names = _font.font_names
	_font_bold.font_weight = 700
	var t := Theme.new()
	t.default_font = _font
	t.default_font_size = 22
	theme = t


func _build() -> void:
	# 배경 (독립 노드)
	bg = TextureRect.new()
	bg.name = "Background"
	bg.texture = _tex("assets/backgrounds/battle/bg_act01_cathedral.png")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.position = Vector2.ZERO
	bg.size = Vector2(1920, 1080)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	stage = Control.new()
	stage.name = "Stage"
	stage.position = Vector2(0, 70)
	stage.size = Vector2(1920, 500)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)
	_shadow(PLAYER_CX, 300.0)
	_shadow(ENEMY_CX, 380.0)

	# 주인공 (독립 노드) — idle 1장 + Tween 연출 (포즈 시트는 미정제라 사용 안 함)
	player_spr = TextureRect.new()
	player_spr.name = "Player"
	player_spr.texture = _tex("assets/characters/player/player_idle.png")
	player_spr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	player_spr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var ph := 410.0
	var pw := ph * 1199.0 / 1312.0
	player_spr.size = Vector2(pw, ph)
	player_spr.position = Vector2(PLAYER_CX - pw * 0.5, GROUND_Y - ph)
	player_spr.pivot_offset = Vector2(pw * 0.5, ph)
	player_spr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(player_spr)

	# 적 (독립 노드)
	enemy_spr = TextureRect.new()
	enemy_spr.name = "Enemy"
	enemy_spr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	enemy_spr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	enemy_spr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(enemy_spr)

	_build_status_panels()
	_build_lower_panels()
	_build_timeline()
	_build_hand()

	fx_layer = Control.new()
	fx_layer.name = "FX"
	fx_layer.size = Vector2(1920, 1080)
	fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fx_layer)

	# 실행 중 입력 잠금
	blocker = Control.new()
	blocker.name = "InputBlocker"
	blocker.position = Vector2(0, 566)
	blocker.size = Vector2(1920, 514)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	blocker.visible = false
	add_child(blocker)

	_build_hud()

	toast_lbl = _lbl(self, "", 28, C_TEXT, Vector2(460, 500), 1000, HORIZONTAL_ALIGNMENT_CENTER)
	toast_lbl.add_theme_constant_override("outline_size", 8)
	toast_lbl.modulate.a = 0.0

	_build_overlay()


func _shadow(cx: float, w: float) -> void:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.5)
	sb.set_corner_radius_all(int(w * 0.5))
	p.add_theme_stylebox_override("panel", sb)
	p.position = Vector2(cx - w * 0.5, GROUND_Y - 16)
	p.size = Vector2(w, 30)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(p)


func _build_hud() -> void:
	var hud := Panel.new()
	hud.name = "HUD"
	var sb := _sb(Color(0.06, 0.05, 0.08, 0.92), C_GOLD, 0, 0)
	sb.border_width_bottom = 2
	hud.add_theme_stylebox_override("panel", sb)
	hud.position = Vector2.ZERO
	hud.size = Vector2(1920, 70)
	add_child(hud)
	var title := _lbl(hud, "ELEMENTAL", 36, C_GOLD, Vector2(28, 10))
	title.add_theme_font_override("font", _font_bold)
	hud_battle = _lbl(hud, "", 26, C_TEXT, Vector2(300, 18), 620)
	hud_turn = _lbl(hud, "", 26, C_TEXT, Vector2(930, 18), 160)
	hud_fps = _lbl(hud, "", 18, C_DIM, Vector2(1100, 24), 110)
	_lbl(hud, "속도", 22, C_DIM, Vector2(1222, 22))
	var names := ["1x", "2x", "즉시"]
	for i in 3:
		var b := _btn(hud, names[i], Rect2(1272 + i * 78, 12, 72, 46), _on_speed.bind(i), 20)
		speed_btns.append(b)
	btn_quality = _btn(hud, "", Rect2(1520, 12, 180, 46), _on_quality, 20)
	btn_restart = _btn(hud, "처음부터", Rect2(1712, 12, 190, 46), _on_restart_pressed, 20)


func _build_status_panels() -> void:
	# 주인공 상태 (좌상단)
	var pp := _panel(self, Rect2(24, 84, 350, 136), _sb(Color(0.08, 0.07, 0.1, 0.82), C_GOLD, 2, 10))
	pp.name = "PlayerStatus"
	var n := _lbl(pp, "은발의 마도사", 24, C_GOLD, Vector2(16, 8))
	n.add_theme_font_override("font", _font_bold)
	p_hp_bar = _bar(pp, Rect2(16, 46, 318, 32), C_RED)
	p_hp_lbl = _lbl(p_hp_bar, "", 22, Color.WHITE, Vector2(0, 0), 318, HORIZONTAL_ALIGNMENT_CENTER)
	p_hp_lbl.add_theme_constant_override("outline_size", 6)
	p_guard_lbl = _lbl(pp, "", 22, C_BLUE, Vector2(16, 90))
	p_preview_lbl = _lbl(pp, "", 22, C_TEXT, Vector2(150, 90), 184, HORIZONTAL_ALIGNMENT_RIGHT)

	# 적 상태 (우상단)
	var ep := _panel(self, Rect2(1560, 84, 340, 210), _sb(Color(0.08, 0.07, 0.1, 0.82), C_GOLD, 2, 10))
	ep.name = "EnemyStatus"
	e_name_lbl = _lbl(ep, "", 26, C_TEXT, Vector2(16, 8), 230)
	e_name_lbl.add_theme_font_override("font", _font_bold)
	e_tag_lbl = _lbl(ep, "", 20, C_RED, Vector2(240, 12), 84, HORIZONTAL_ALIGNMENT_RIGHT)
	e_elem_lbl = _lbl(ep, "", 22, C_TEXT, Vector2(16, 44), 310)
	e_hp_bar = _bar(ep, Rect2(16, 80, 308, 32), C_RED)
	e_hp_lbl = _lbl(e_hp_bar, "", 22, Color.WHITE, Vector2.ZERO, 308, HORIZONTAL_ALIGNMENT_CENTER)
	e_hp_lbl.add_theme_constant_override("outline_size", 6)
	e_armor_lbl = _lbl(ep, "", 20, C_TEXT, Vector2(16, 120), 310)
	e_weak_lbl = _lbl(ep, "", 21, C_TEXT, Vector2(16, 148), 310)
	e_preview_lbl = _lbl(ep, "", 21, C_TEXT, Vector2(16, 176), 310)


func _build_lower_panels() -> void:
	var lower := Panel.new()
	lower.name = "LowerBackdrop"
	lower.add_theme_stylebox_override("panel", _sb(Color(C_BG.r, C_BG.g, C_BG.b, 0.93), C_GOLD, 0, 0))
	lower.position = Vector2(0, 568)
	lower.size = Vector2(1920, 512)
	lower.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lower)
	var line := ColorRect.new()
	line.color = C_GOLD
	line.position = Vector2(0, 568)
	line.size = Vector2(1920, 2)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)


func _build_timeline() -> void:
	var tl := Control.new()
	tl.name = "Timeline"
	tl.position = Vector2.ZERO
	tl.size = Vector2(1920, 1080)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tl)
	var h := _lbl(tl, "행동 순서", 28, C_GOLD, Vector2(30, 580))
	h.add_theme_font_override("font", _font_bold)
	count_lbl = _lbl(tl, "", 22, C_TEXT, Vector2(30, 618), 250)
	_lbl(tl, "각 칸: 내 행동 → 적 행동", 20, C_DIM, Vector2(30, 654), 260)
	_lbl(tl, "융합: 인접 2장, 뒤 칸 발동", 20, C_DIM, Vector2(30, 680), 260)
	_lbl(tl, "빈 칸은 대기", 20, C_DIM, Vector2(30, 706), 260)

	for i in 3:
		var x := SLOT_X0 + i * SLOT_STEP - 8
		var band := _panel(tl, Rect2(x, 616, SLOT_W * 2 + (SLOT_STEP - SLOT_W) + 16, 98), _sb(Color(0.35, 0.2, 0.55, 0.35), C_PURPLE, 3, 12))
		band.visible = false
		band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fusion_bands.append(band)

	for i in 4:
		var x := SLOT_X0 + i * SLOT_STEP
		var d := {}
		d["intent"] = _panel(tl, Rect2(x, 578, SLOT_W, 36), _sb(Color(0.12, 0.1, 0.13, 0.95), C_DIM, 1, 6))
		d["num"] = _lbl(d["intent"], str(i + 1), 22, C_GOLD, Vector2(10, 2))
		d["num"].add_theme_font_override("font", _font_bold)
		d["atk"] = _lbl(d["intent"], "", 21, C_TEXT, Vector2(36, 3), 120)
		d["atk_pv"] = _lbl(d["intent"], "", 19, C_TEXT, Vector2(130, 5), 120, HORIZONTAL_ALIGNMENT_RIGHT)
		d["box"] = _panel(tl, Rect2(x, 620, SLOT_W, 86), _sb(Color(0.16, 0.14, 0.2, 0.97), C_GOLD.darkened(0.3), 2, 8))
		d["icon"] = TextureRect.new()
		d["icon"].expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		d["icon"].stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		d["icon"].position = Vector2(8, 11)
		d["icon"].size = Vector2(64, 64)
		d["icon"].mouse_filter = Control.MOUSE_FILTER_IGNORE
		d["box"].add_child(d["icon"])
		d["name"] = _lbl(d["box"], "", 22, C_TEXT, Vector2(80, 10), 172)
		d["val"] = _lbl(d["box"], "", 20, C_TEXT, Vector2(80, 46), 172)
		d["left"] = _btn(tl, "◀", Rect2(x, 710, 58, 32), _on_move.bind(i, -1), 18)
		d["remove"] = _btn(tl, "빼기", Rect2(x + 64, 710, 132, 32), _on_slot_remove.bind(i), 18)
		d["right"] = _btn(tl, "▶", Rect2(x + 202, 710, 58, 32), _on_move.bind(i, 1), 18)
		slot_nodes.append(d)

	for i in 3:
		var x := SLOT_X0 + i * SLOT_STEP + SLOT_W + 3
		var b := _btn(tl, "융합", Rect2(x, 634, SLOT_STEP - SLOT_W - 6, 58), _on_fuse.bind(i), 17, C_PURPLE)
		b.visible = false
		fuse_btns.append(b)

	var sp := _panel(tl, Rect2(1560, 578, 340, 164), _sb(Color(0.1, 0.09, 0.12, 0.95), C_GOLD, 2, 10))
	sp.name = "PreviewSummary"
	summary_lbl = RichTextLabel.new()
	summary_lbl.bbcode_enabled = true
	summary_lbl.scroll_active = false
	summary_lbl.position = Vector2(14, 8)
	summary_lbl.size = Vector2(316, 152)
	summary_lbl.add_theme_font_size_override("normal_font_size", 20)
	summary_lbl.add_theme_font_override("bold_font", _font_bold)
	summary_lbl.add_theme_font_size_override("bold_font_size", 22)
	summary_lbl.add_theme_color_override("default_color", C_TEXT)
	summary_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp.add_child(summary_lbl)


func _build_hand() -> void:
	var hand := Control.new()
	hand.name = "Hand"
	hand.size = Vector2(1920, 1080)
	hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hand)
	var hl := _lbl(hand, "딜러가 배분한 카드 — 6장 중 최대 4장 (클릭: 넣기 / 다시 클릭: 빼기)", 22, C_GOLD, Vector2(40, 752))
	hl.add_theme_font_override("font", _font_bold)
	for i in 6:
		card_nodes.append(_make_card(hand, i, Vector2(40 + i * 214, 790)))

	btn_guard = _btn(hand, "기본 방어 (+10)", Rect2(1340, 772, 254, 80), _on_guard, 24, C_BLUE)
	btn_cancel = _btn(hand, "선택 취소", Rect2(1340, 864, 254, 70), _on_cancel, 22)

	btn_redeal = TextureButton.new()
	btn_redeal.name = "RedealButton"
	btn_redeal.texture_normal = _tex("assets/ui/redeal_button.png")
	btn_redeal.ignore_texture_size = true
	btn_redeal.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	btn_redeal.position = Vector2(1336, 946)
	btn_redeal.size = Vector2(262, 106)
	btn_redeal.focus_mode = Control.FOCUS_NONE
	btn_redeal.pressed.connect(_on_redeal)
	hand.add_child(btn_redeal)
	redeal_lbl = _lbl(btn_redeal, "", 20, C_TEXT, Vector2(70, 0), 180, HORIZONTAL_ALIGNMENT_CENTER)
	redeal_lbl.size.y = 106
	redeal_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	btn_execute = TextureButton.new()
	btn_execute.name = "ExecuteButton"
	btn_execute.texture_normal = _tex("assets/ui/execute_button.png")
	btn_execute.ignore_texture_size = true
	btn_execute.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	btn_execute.position = Vector2(1606, 806)
	btn_execute.size = Vector2(296, 160)
	btn_execute.focus_mode = Control.FOCUS_NONE
	btn_execute.pressed.connect(_on_execute)
	hand.add_child(btn_execute)
	execute_lbl = _lbl(btn_execute, "전투 실행", 34, Color("#FFF1CF"), Vector2(0, 58), 296, HORIZONTAL_ALIGNMENT_CENTER)
	execute_lbl.add_theme_font_override("font", _font_bold)
	execute_lbl.add_theme_constant_override("outline_size", 8)
	var keys := _lbl(hand, "Space 실행 · 1~6 카드
G 방어 · R 재배분 · Esc 취소", 18, C_DIM, Vector2(1606, 972), 296, HORIZONTAL_ALIGNMENT_CENTER)
	keys.size.y = 60
	keys.clip_text = false


func _make_card(parent: Control, i: int, pos: Vector2) -> Dictionary:
	var d := {}
	var b := Button.new()
	b.name = "Card%d" % i
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.position = pos
	b.size = Vector2(CARD_W, CARD_H)
	b.pivot_offset = Vector2(CARD_W, CARD_H) * 0.5
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.pressed.connect(_on_card_pressed.bind(i))
	b.mouse_entered.connect(_on_card_hover.bind(i, true))
	b.mouse_exited.connect(_on_card_hover.bind(i, false))
	parent.add_child(b)
	d["root"] = b
	d["home"] = pos
	var frame := TextureRect.new()
	frame.texture = _tex("assets/ui/card_common.png")
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.size = Vector2(CARD_W, CARD_H)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(frame)
	d["glow"] = _panel(b, Rect2(20, 32, CARD_W - 40, 112), _sb(Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), 0, 8))
	d["glow"].mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.position = Vector2(58, 38)
	icon.size = Vector2(84, 84)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(icon)
	d["icon"] = icon
	d["elem"] = _lbl(b, "", 19, C_TEXT, Vector2(20, 118), CARD_W - 40, HORIZONTAL_ALIGNMENT_CENTER)
	d["name"] = _lbl(b, "", 24, C_TEXT, Vector2(16, 146), CARD_W - 32, HORIZONTAL_ALIGNMENT_CENTER)
	d["name"].add_theme_font_override("font", _font_bold)
	d["eff"] = _lbl(b, "", 21, C_TEXT, Vector2(16, 178), CARD_W - 32, HORIZONTAL_ALIGNMENT_CENTER)
	d["detail"] = _lbl(b, "", 19, C_DIM, Vector2(18, 205), CARD_W - 40, HORIZONTAL_ALIGNMENT_CENTER)
	var badge := _panel(b, Rect2(CARD_W - 54, 6, 46, 46), _sb(Color("#3A2A10"), Color("#F2D48C"), 3, 23))
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d["badge"] = badge
	d["badge_lbl"] = _lbl(badge, "", 24, Color("#F2D48C"), Vector2(0, 4), 46, HORIZONTAL_ALIGNMENT_CENTER)
	d["badge_lbl"].add_theme_font_override("font", _font_bold)
	return d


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
	var panel := TextureRect.new()
	panel.texture = _tex("assets/ui/large_panel.png")
	panel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	panel.stretch_mode = TextureRect.STRETCH_SCALE
	panel.position = Vector2(580, 260)
	panel.size = Vector2(760, 514)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(panel)
	overlay_title = _lbl(overlay, "", 60, C_GOLD, Vector2(580, 345), 760, HORIZONTAL_ALIGNMENT_CENTER)
	overlay_title.add_theme_font_override("font", _font_bold)
	overlay_title.add_theme_constant_override("outline_size", 10)
	overlay_body = _lbl(overlay, "", 26, C_TEXT, Vector2(640, 440), 640, HORIZONTAL_ALIGNMENT_CENTER)
	overlay_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	overlay_body.size.y = 170
	overlay_btn = _btn(overlay, "", Rect2(790, 630, 340, 80), _on_overlay_button, 28)


# ================================================================ 갱신

func _start_battle_visuals() -> void:
	var e: Dictionary = run.enemy()
	var tex: Texture2D = _tex(e["art"])
	enemy_spr.texture = tex
	var target_h := 450.0 if run.is_last_battle() else 380.0
	var w := target_h * tex.get_width() / float(tex.get_height())
	if w > 560.0:
		w = 560.0
		target_h = w * tex.get_height() / float(tex.get_width())
	enemy_spr.size = Vector2(w, target_h)
	enemy_spr.position = Vector2(ENEMY_CX - w * 0.5, GROUND_Y - target_h)
	enemy_spr.pivot_offset = Vector2(w * 0.5, target_h)
	enemy_spr.modulate = Color(1, 1, 1, 0)
	enemy_spr.scale = Vector2.ONE
	player_spr.modulate = Color.WHITE
	var tw := create_tween()
	tw.tween_property(enemy_spr, "modulate", Color.WHITE, 0.5)
	_start_idle()
	_set_player_bars(run.state.player_hp, 0)
	_set_enemy_bar(run.state.enemy_hp)
	var tag := "보스전" if run.is_last_battle() else "일반 전투"
	_toast("전투 %d / %d · %s — %s" % [run.battle_index + 1, data.encounter_count(), tag, e["ko"]], 2.2)


func _start_idle() -> void:
	for t in _idle_tweens:
		if t and t.is_valid():
			t.kill()
	_idle_tweens.clear()
	player_spr.scale = Vector2.ONE
	enemy_spr.scale = Vector2.ONE
	for spr in [player_spr, enemy_spr]:
		var t := create_tween().set_loops()
		t.tween_property(spr, "scale", Vector2(1.0, 1.015), 1.5).set_trans(Tween.TRANS_SINE)
		t.tween_property(spr, "scale", Vector2.ONE, 1.5).set_trans(Tween.TRANS_SINE)
		_idle_tweens.append(t)


func _refresh() -> void:
	var st = run.state
	var e: Dictionary = run.enemy()
	var last: bool = run.is_last_battle()
	hud_battle.text = "전투 %d / %d  ·  %s%s" % [run.battle_index + 1, data.encounter_count(), e["ko"], "  (보스)" if last else ""]
	hud_turn.text = "턴 %d" % (st.turn + 1)
	for i in 3:
		_set_toggle(speed_btns[i], i == _speed_mode)
	btn_quality.text = "효과: " + ["끔", "낮음", "높음"][_quality]

	_set_player_bars(st.player_hp, 0)
	_set_enemy_bar(st.enemy_hp)
	e_name_lbl.text = e["ko"]
	e_tag_lbl.text = "보스" if last else ""
	var el: String = e["element"]
	e_elem_lbl.text = "속성: " + GameData.ELEMENT_KO[el]
	e_elem_lbl.add_theme_color_override("font_color", GameData.ELEMENT_COLOR[el])
	var eff_armor := maxi(0, st.enemy_armor - st.expose)
	e_armor_lbl.text = "고정 방어 %d − 노출 %d = 실효 %d" % [st.enemy_armor, st.expose, eff_armor]
	var wk: String = data.weakness_of(el)
	e_weak_lbl.text = "약점: %s 공격 ×%s" % [GameData.ELEMENT_KO.get(wk, "-"), str(data.rules["weakness_multiplier"])]
	e_weak_lbl.add_theme_color_override("font_color", GameData.ELEMENT_COLOR.get(wk, C_TEXT))

	var pv: Dictionary = run.preview()
	var sm: Dictionary = pv["summary"]
	var row: Array = run.enemy_row()
	var plan = run.plan
	count_lbl.text = "선택 %d / %d" % [plan.filled_count(), plan.slot_count]

	for i in plan.slot_count:
		_refresh_slot(i, pv, row)
	for i in 3:
		var b: Button = fuse_btns[i]
		fusion_bands[i].visible = plan.is_fusion_start(i)
		if plan.is_fusion_start(i):
			b.visible = true
			b.text = "해제"
			b.tooltip_text = "융합 해제"
		elif plan.can_fuse(i, data, st.hand):
			b.visible = true
			b.text = "융합"
			var r: Dictionary = plan.fusion_recipe(i, data, st.hand)
			b.tooltip_text = "%s: %s" % [r["ko"], _effect_text(r)]
		else:
			b.visible = false

	for i in card_nodes.size():
		_refresh_card(i)

	btn_guard.disabled = plan.first_empty() < 0
	btn_cancel.disabled = plan.filled_count() == 0
	btn_redeal.disabled = st.redeals_left <= 0
	btn_redeal.modulate = Color(0.55, 0.55, 0.55) if btn_redeal.disabled else Color.WHITE
	redeal_lbl.text = "카드 재배분\n(무료 %d회 남음)" % st.redeals_left if st.redeals_left > 0 else "재배분\n(이번 전투 사용함)"
	btn_execute.disabled = plan.filled_count() == 0
	btn_execute.modulate = Color(0.6, 0.6, 0.6) if btn_execute.disabled else Color.WHITE

	# 예상 결과
	var php_after: int = sm["player_hp_after"]
	var ehp_after: int = sm["enemy_hp_after"]
	p_preview_lbl.text = "예상 %d" % php_after if plan.filled_count() > 0 else ""
	p_preview_lbl.add_theme_color_override("font_color", C_RED if php_after < st.player_hp else C_GREEN)
	e_preview_lbl.text = "예상 HP %d → %d" % [st.enemy_hp, ehp_after] if plan.filled_count() > 0 else "카드를 골라 행동을 계획하세요"
	e_preview_lbl.add_theme_color_override("font_color", C_GOLD if plan.filled_count() > 0 else C_DIM)
	var t := "[b]예상 결과[/b]\n"
	t += "내 HP %d → [color=%s]%d[/color]" % [sm["player_hp_before"], "#E0574C" if php_after < sm["player_hp_before"] else "#73C978", php_after]
	if sm["absorbed"] > 0:
		t += "  [color=#78AEE6](막음 %d)[/color]" % sm["absorbed"]
	t += "\n적 HP %d → [color=#EACB72]%d[/color]  (피해 %d)\n" % [sm["enemy_hp_before"], ehp_after, sm["dealt"]]
	match sm["outcome"]:
		"victory":
			t += "[color=#EACB72][b]적 처치 예상![/b][/color]"
		"defeat":
			t += "[color=#E0574C][b]사망 위험! 순서를 바꾸세요[/b][/color]"
		_:
			if plan.filled_count() == 0:
				t += "[color=#8F8676]카드를 고르면 즉시 계산[/color]"
			else:
				t += "[color=#8F8676]방어는 턴 종료 시 소멸[/color]"
	summary_lbl.text = t


func _refresh_slot(i: int, pv: Dictionary, row: Array) -> void:
	var d: Dictionary = slot_nodes[i]
	var plan = run.plan
	var st = run.state
	var pe: Dictionary = {}
	var ee: Dictionary = {}
	for ev in pv["events"]:
		if ev["slot"] == i:
			if ev["type"] == "player":
				pe = ev
			elif ev["type"] == "enemy":
				ee = ev
	# 적 행동 (같은 BattleEngine.enemy_actions 사용)
	var atk: int = int(row[i])
	var intent: Panel = d["intent"]
	if atk > 0:
		d["atk"].text = "공격 %d" % atk
		d["atk"].add_theme_color_override("font_color", Color("#FF8A7A"))
		intent.add_theme_stylebox_override("panel", _sb(Color(0.32, 0.08, 0.07, 0.95), C_RED, 2, 6))
	else:
		d["atk"].text = "적 대기"
		d["atk"].add_theme_color_override("font_color", C_DIM)
		intent.add_theme_stylebox_override("panel", _sb(Color(0.12, 0.1, 0.13, 0.95), Color(0.3, 0.28, 0.32), 1, 6))
	var apv: Label = d["atk_pv"]
	if plan.filled_count() == 0 or atk == 0:
		apv.text = ""
	elif ee.is_empty():
		apv.text = "처치로 생략"
		apv.add_theme_color_override("font_color", C_GOLD)
	elif ee["hp_loss"] == 0:
		apv.text = "전부 막음"
		apv.add_theme_color_override("font_color", C_BLUE)
	else:
		apv.text = "HP -%d" % ee["hp_loss"]
		apv.add_theme_color_override("font_color", Color("#FF8A7A"))

	# 내 행동
	var act: Dictionary = BattleEngine.describe_slot(data, plan, st.hand, i)
	var box: Panel = d["box"]
	var icon: TextureRect = d["icon"]
	var name_l: Label = d["name"]
	var val_l: Label = d["val"]
	var border := C_GOLD.darkened(0.3)
	match act["kind"]:
		"wait":
			icon.texture = null
			name_l.text = "비어 있음"
			name_l.add_theme_color_override("font_color", C_DIM)
			val_l.text = "대기"
			val_l.add_theme_color_override("font_color", C_DIM)
			border = Color(0.3, 0.28, 0.32)
		"guard":
			icon.texture = _tex("assets/icons/interface/guard.png")
			name_l.text = "기본 방어"
			name_l.add_theme_color_override("font_color", C_BLUE)
			val_l.text = "방어 +%d" % int(data.rules["fallback_guard"])
			val_l.add_theme_color_override("font_color", C_BLUE)
			border = C_BLUE
		"fusion_hold":
			var c: Dictionary = data.card_by_id[st.hand[plan.slots[i]["hand"]]]
			icon.texture = _tex(c["art"])
			name_l.text = c["ko"]
			name_l.add_theme_color_override("font_color", GameData.ELEMENT_COLOR[c["element"]])
			val_l.text = "융합 대기 ▶"
			val_l.add_theme_color_override("font_color", C_PURPLE)
			border = C_PURPLE
		_:
			var src: Dictionary = act["src"]
			var elc: Color = GameData.ELEMENT_COLOR.get(src["element"], C_TEXT)
			icon.texture = _tex(src["art"]) if src.has("art") else _tex("assets/icons/interface/fusion.png")
			name_l.text = src["ko"]
			name_l.add_theme_color_override("font_color", elc)
			val_l.text = _event_text(pe) if not pe.is_empty() else "처치 후 생략"
			val_l.add_theme_color_override("font_color", C_TEXT if not pe.is_empty() else C_DIM)
			border = C_PURPLE if act["kind"] == "fusion" else elc
	box.add_theme_stylebox_override("panel", _sb(Color(0.16, 0.14, 0.2, 0.97), border, 2, 8))
	d["remove"].disabled = plan.slots[i]["kind"] == TurnPlan.EMPTY
	d["left"].disabled = not plan.can_swap(i, i - 1)
	d["right"].disabled = not plan.can_swap(i, i + 1)


func _refresh_card(i: int) -> void:
	var d: Dictionary = card_nodes[i]
	var st = run.state
	var c: Dictionary = data.card_by_id[st.hand[i]]
	var el: String = c["element"]
	var col: Color = GameData.ELEMENT_COLOR[el]
	d["elem"].text = GameData.ELEMENT_KO[el]
	d["elem"].add_theme_color_override("font_color", col)
	d["icon"].texture = _tex(c["art"])
	d["name"].text = c["ko"]
	d["eff"].text = _effect_text(c)
	d["glow"].add_theme_stylebox_override("panel", _sb(Color(col.r, col.g, col.b, 0.16), Color(0, 0, 0, 0), 0, 10))
	var det := ""
	var det_col := C_DIM
	match c["effect"]:
		"damage":
			var dm := BattleEngine.calc_damage(data, c["value"], el, st.enemy_element, st.enemy_armor, st.expose)
			det = "적에게 %d" % dm["damage"]
			if dm["weak"]:
				det += " · 약점"
				det_col = C_GOLD
		"expose":
			det = "적 방어 -%d" % c["value"]
		"guard":
			det = "이번 턴만"
		"heal":
			det = "최대 HP까지"
	d["detail"].text = det
	d["detail"].add_theme_color_override("font_color", det_col)
	var slot: int = run.plan.slot_of_hand(i)
	d["badge"].visible = slot >= 0
	d["badge_lbl"].text = str(slot + 1)
	d["root"].modulate = Color(0.5, 0.5, 0.55) if slot >= 0 else Color.WHITE
	d["root"].position = d["home"]


func _effect_text(src: Dictionary) -> String:
	match src.get("effect", ""):
		"damage":
			return "피해 %d" % src["value"]
		"expose":
			return "노출 %d" % src["value"]
		"guard":
			return "방어 %d" % src["value"]
		"heal":
			return "회복 %d" % src["value"]
		"cleanse":
			return "정화 (현재 효과 없음)"
		"expose_damage":
			return "노출 %d 후 피해 %d" % [src["expose"], src["value"]]
		"guard_heal":
			return "방어 %d · 회복 %d" % [src["value"], src["heal"]]
	return ""


func _event_text(ev: Dictionary) -> String:
	var parts: Array = []
	if ev["expose_set"] >= 0:
		parts.append("노출 %d" % ev["expose_set"])
	if ev["effect"] == "damage" or ev["effect"] == "expose_damage":
		parts.append("피해 %d%s" % [ev["damage"], " 약점" if ev["weak"] else ""])
	if ev["guard_gain"] > 0:
		parts.append("방어 +%d" % ev["guard_gain"])
	if ev["effect"] == "heal" or ev["effect"] == "guard_heal":
		parts.append("회복 +%d" % ev["heal"])
	if ev["no_effect"]:
		parts.append("효과 없음")
	return " · ".join(parts)


func _set_player_bars(hp: int, guard: int) -> void:
	p_hp_bar.max_value = run.state.player_max_hp
	p_hp_bar.value = hp
	p_hp_lbl.text = "%d / %d" % [hp, run.state.player_max_hp]
	p_guard_lbl.text = "방어 %d" % guard


func _set_enemy_bar(hp: int) -> void:
	e_hp_bar.max_value = run.state.enemy_max_hp
	e_hp_bar.value = hp
	e_hp_lbl.text = "%d / %d" % [hp, run.state.enemy_max_hp]


# ================================================================ 입력

func _unhandled_input(event: InputEvent) -> void:
	if _busy or overlay.visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE, KEY_ENTER:
			_on_execute()
		KEY_ESCAPE:
			_on_cancel()
		KEY_G:
			_on_guard()
		KEY_R:
			_on_redeal()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
			_on_card_pressed(event.keycode - KEY_1)


func _on_card_pressed(i: int) -> void:
	if _busy:
		return
	if run.plan.is_hand_used(i):
		run.plan.remove_hand(i)
	elif run.plan.add_card(i) < 0:
		_toast("4칸이 모두 찼습니다. 칸의 '빼기'로 비우세요", 1.6)
		return
	_refresh()
	_pulse(card_nodes[i]["root"])


func _on_card_hover(i: int, on: bool) -> void:
	if _busy:
		return
	var d: Dictionary = card_nodes[i]
	var tw := create_tween()
	tw.tween_property(d["root"], "position", d["home"] + (Vector2(0, -14) if on else Vector2.ZERO), 0.1)


func _on_guard() -> void:
	if _busy:
		return
	if run.plan.add_guard() < 0:
		_toast("4칸이 모두 찼습니다", 1.4)
		return
	_refresh()


func _on_cancel() -> void:
	if _busy:
		return
	run.plan.clear()
	_refresh()


func _on_redeal() -> void:
	if _busy:
		return
	if not run.redeal():
		_toast("무료 재배분은 전투당 1회입니다", 1.6)
		return
	_refresh()
	_deal_anim()
	_toast("딜러가 6장을 새로 배분했습니다", 1.4)


func _on_slot_remove(i: int) -> void:
	if _busy:
		return
	run.plan.remove_slot(i)
	_refresh()


func _on_move(i: int, dir: int) -> void:
	if _busy:
		return
	if run.plan.swap(i, i + dir):
		_refresh()
	elif run.plan.fusion_at(i) >= 0:
		_toast("융합된 칸은 먼저 해제해야 순서를 바꿀 수 있습니다", 1.8)


func _on_fuse(i: int) -> void:
	if _busy:
		return
	if run.plan.is_fusion_start(i):
		run.plan.unfuse(i)
	elif run.plan.fuse(i, data, run.state.hand):
		var r: Dictionary = run.plan.fusion_recipe(i, data, run.state.hand)
		_toast("융합: %s — %s (칸 %d에서 발동)" % [r["ko"], _effect_text(r), i + 2], 1.8)
	_refresh()


func _on_speed(mode: int) -> void:
	_speed_mode = mode
	if _busy and mode == 2:
		_skip = true
		for t in _tweens:
			if t and t.is_valid():
				t.kill()
		_tweens.clear()
	for i in 3:
		_set_toggle(speed_btns[i], i == _speed_mode)


func _on_quality() -> void:
	_quality = (_quality + 2) % 3
	_low_fps_time = 0.0
	btn_quality.text = "효과: " + ["끔", "낮음", "높음"][_quality]


func _on_restart_pressed() -> void:
	if _busy:
		return
	run.restart()
	overlay.visible = false
	_start_battle_visuals()
	_refresh()
	_deal_anim()


func _on_overlay_button() -> void:
	overlay.visible = false
	if _overlay_action == "next":
		run.advance_battle()
		_start_battle_visuals()
		_refresh()
		_deal_anim()
	else:
		_on_restart_pressed()


# ================================================================ 실행 / 연출

func _on_execute() -> void:
	if _busy or overlay.visible or run.plan.filled_count() == 0:
		return
	var before = run.state.copy()
	var result: Dictionary = run.execute()   # 미리보기와 같은 resolve_turn 결과
	_busy = true
	_skip = _speed_mode == 2
	blocker.visible = true
	btn_restart.disabled = true
	for d in card_nodes:
		var tw := _tw()
		tw.tween_property(d["root"], "modulate:a", 0.0, 0.25)
	await _animate(result, before)
	for t in _tweens:
		if t and t.is_valid():
			t.kill()
	_tweens.clear()
	_busy = false
	blocker.visible = false
	btn_restart.disabled = false
	_clear_slot_highlight()
	var final_state = result["final"]
	match final_state.outcome:
		"ongoing":
			_refresh()
			_deal_anim()
		"victory":
			enemy_spr.modulate = Color(1, 1, 1, 0)
			_refresh()
			_show_result()
		"defeat":
			player_spr.modulate = Color(0.35, 0.3, 0.4, 0.8)
			_refresh()
			_show_result()


func _animate(result: Dictionary, before) -> void:
	var guard := 0
	for ev in result["events"]:
		if _skip:
			break
		match ev["type"]:
			"player":
				_highlight_slot(ev["slot"])
				await _anim_player(ev)
				guard = ev["guard"]
				_set_player_bars(ev["player_hp"], guard)
			"enemy":
				await _anim_enemy(ev)
				guard = ev["guard"]
			"victory":
				await _anim_death(enemy_spr)
			"defeat":
				await _anim_death(player_spr)
	if before == null:
		return


func _anim_player(ev: Dictionary) -> void:
	var pc := _center(player_spr)
	var ec := _center(enemy_spr)
	var col: Color = GameData.ELEMENT_COLOR.get(ev["element"], C_BLUE)
	match ev["kind"]:
		"wait":
			_float_text("대기", pc + Vector2(0, -120), C_DIM, 30)
			await _w(0.3)
			return
		"fusion_hold":
			_float_text("융합 준비", pc + Vector2(0, -150), C_PURPLE, 34)
			_flash(player_spr, Color(1.3, 1.0, 1.6))
			_burst(pc + Vector2(60, -60), C_PURPLE, 0.5)
			await _w(0.45)
			return
	var is_fusion: bool = ev["kind"] == "fusion"
	_lunge(player_spr, Vector2(40, 0))
	if is_fusion:
		_float_text(ev["name"] + "!", pc + Vector2(140, -230), C_PURPLE, 44)
	var eff: String = ev["effect"]
	if eff == "damage" or eff == "expose_damage" or eff == "expose":
		await _projectile(pc + Vector2(120, -80), ec, col, is_fusion)
		if _skip:
			return
		if ev["expose_set"] >= 0:
			_float_text("노출 %d" % ev["expose_set"], ec + Vector2(-90, -170), C_PURPLE, 30)
		if eff != "expose":
			_flash(enemy_spr, Color(2.2, 2.2, 2.2))
			_shake(enemy_spr, 14.0 if is_fusion else 8.0)
			_burst(ec, col, 1.0 if is_fusion else 0.6)
			var txt := "-%d" % ev["damage"]
			_float_text(txt, ec + Vector2(0, -120), Color.WHITE if not ev["weak"] else C_GOLD, 64 if is_fusion else 52)
			if ev["weak"]:
				_float_text("약점!", ec + Vector2(110, -200), C_GOLD, 32)
			if ev["armor_block"] > 0:
				_float_text("방어 -%d" % ev["armor_block"], ec + Vector2(-120, -60), C_DIM, 24)
			_tween_bar(e_hp_bar, ev["enemy_hp"], e_hp_lbl, run.state.enemy_max_hp)
		_refresh_enemy_armor_text(ev["expose"])
	if ev["guard_gain"] > 0:
		_flash(player_spr, Color(0.8, 1.2, 2.0))
		_float_text("방어 +%d" % ev["guard_gain"], pc + Vector2(0, -170), C_BLUE, 38)
		_burst(pc, C_BLUE, 0.4)
	if ev["heal"] > 0 or eff == "heal" or eff == "guard_heal":
		_flash(player_spr, Color(0.9, 1.8, 0.9))
		_float_text("회복 +%d" % ev["heal"], pc + Vector2(0, -220), C_GREEN, 38)
		_tween_bar(p_hp_bar, ev["player_hp"], p_hp_lbl, run.state.player_max_hp)
	if ev["no_effect"]:
		_float_text("효과 없음", pc + Vector2(0, -170), C_DIM, 30)
	p_guard_lbl.text = "방어 %d" % ev["guard"]
	await _w(0.45)


func _anim_enemy(ev: Dictionary) -> void:
	var pc := _center(player_spr)
	var ec := _center(enemy_spr)
	if ev["attack"] <= 0:
		_float_text("적 대기", ec + Vector2(150, -250), C_DIM, 28)
		await _w(0.3)
		return
	_lunge(enemy_spr, Vector2(-90, 0))
	await _w(0.18)
	if _skip:
		return
	_flash(player_spr, Color(2.0, 0.6, 0.6) if ev["hp_loss"] > 0 else Color(0.8, 1.2, 2.0))
	_shake(player_spr, 10.0 if ev["hp_loss"] > 0 else 4.0)
	_burst(pc + Vector2(40, -40), C_RED if ev["hp_loss"] > 0 else C_BLUE, 0.5)
	if ev["absorbed"] > 0:
		_float_text("막음 %d" % ev["absorbed"], pc + Vector2(-80, -200), C_BLUE, 32)
	if ev["hp_loss"] > 0:
		_float_text("-%d" % ev["hp_loss"], pc + Vector2(40, -140), C_RED, 54)
	_tween_bar(p_hp_bar, ev["player_hp"], p_hp_lbl, run.state.player_max_hp)
	p_guard_lbl.text = "방어 %d" % ev["guard"]
	await _w(0.5)


func _anim_death(spr: Control) -> void:
	_burst(_center(spr), C_GOLD, 1.2)
	var tw := _tw()
	tw.tween_property(spr, "modulate", Color(1, 0.5, 0.5, 0.0), 0.7)
	await _w(0.8)


func _refresh_enemy_armor_text(expose: int) -> void:
	var st = run.state
	e_armor_lbl.text = "고정 방어 %d − 노출 %d = 실효 %d" % [st.enemy_armor, expose, maxi(0, st.enemy_armor - expose)]


func _show_result() -> void:
	var st = run.state
	var e: Dictionary = run.enemy()
	overlay.visible = true
	overlay.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(overlay, "modulate:a", 1.0, 0.35)
	if run.run_outcome == "victory":
		overlay_title.text = "최종 승리!"
		overlay_title.add_theme_color_override("font_color", C_GOLD)
		overlay_body.text = "딜러의 시험 4전투를 모두 돌파했습니다.\n남은 HP %d / %d" % [st.player_hp, st.player_max_hp]
		overlay_btn.text = "다시 시작"
		_overlay_action = "restart"
	elif run.run_outcome == "defeat":
		overlay_title.text = "패배"
		overlay_title.add_theme_color_override("font_color", C_RED)
		overlay_body.text = "전투 %d / %d — %s 에게 쓰러졌습니다.\n순서와 방어 배치를 바꿔 다시 도전하세요." % [run.battle_index + 1, data.encounter_count(), e["ko"]]
		overlay_btn.text = "다시 시작"
		_overlay_action = "restart"
	else:
		var nxt: Dictionary = data.enemy_by_id[data.rules["encounters"][run.battle_index + 1]]
		overlay_title.text = "승리!"
		overlay_title.add_theme_color_override("font_color", C_GOLD)
		overlay_body.text = "%s 처치.\n남은 HP %d / %d (다음 전투로 이월)\n다음 상대: %s%s" % [e["ko"], st.player_hp, st.player_max_hp, nxt["ko"], " (보스)" if run.battle_index + 1 == data.encounter_count() - 1 else ""]
		overlay_btn.text = "다음 전투"
		_overlay_action = "next"


# ================================================================ 연출 도우미

func _tw() -> Tween:
	var t := create_tween()
	t.set_speed_scale(2.0 if _speed_mode == 1 else 1.0)
	_tweens.append(t)
	return t


func _w(t: float) -> void:
	if _skip:
		return
	var sp := 2.0 if _speed_mode == 1 else 1.0
	await get_tree().create_timer(t / sp).timeout


func _center(c: Control) -> Vector2:
	return c.position + c.size * Vector2(0.5, 0.55)


func _highlight_slot(i: int) -> void:
	_clear_slot_highlight()
	var p: Panel = slot_nodes[i]["box"]
	var sb := _sb(Color(0.3, 0.24, 0.12, 0.98), Color("#F2D48C"), 4, 8)
	p.add_theme_stylebox_override("panel", sb)


func _clear_slot_highlight() -> void:
	pass  # _refresh() 가 원래 스타일로 되돌린다


func _lunge(spr: Control, offset: Vector2) -> void:
	var home := spr.position
	var tw := _tw()
	tw.tween_property(spr, "position", home + offset, 0.12).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(spr, "position", home, 0.18).set_trans(Tween.TRANS_QUAD)


func _shake(spr: Control, amp: float) -> void:
	var home := spr.position
	var tw := _tw()
	for k in 4:
		tw.tween_property(spr, "position", home + Vector2(amp if k % 2 == 0 else -amp, 0), 0.04)
	tw.tween_property(spr, "position", home, 0.04)


func _flash(spr: Control, col: Color) -> void:
	var base := spr.modulate
	var tw := _tw()
	spr.modulate = col
	tw.tween_property(spr, "modulate", Color(1, 1, 1, base.a), 0.3)


func _pulse(c: Control) -> void:
	var tw := create_tween()
	c.scale = Vector2(1.06, 1.06)
	tw.tween_property(c, "scale", Vector2.ONE, 0.15)


func _projectile(from: Vector2, to: Vector2, col: Color, big: bool) -> void:
	if _skip:
		return
	var orb := Panel.new()
	var r := 34.0 if big else 22.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = col.lightened(0.3)
	sb.set_corner_radius_all(int(r))
	sb.shadow_color = Color(col.r, col.g, col.b, 0.8)
	sb.shadow_size = int(r)
	orb.add_theme_stylebox_override("panel", sb)
	orb.size = Vector2(r * 2, r * 2)
	orb.position = from - orb.size * 0.5
	orb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_layer.add_child(orb)
	var tw := _tw()
	tw.tween_property(orb, "position", to - orb.size * 0.5, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await _w(0.28)
	orb.queue_free()


func _burst(pos: Vector2, col: Color, power: float) -> void:
	if _quality == 0 or _skip:
		return
	var p := CPUParticles2D.new()
	p.position = pos
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = int((36 if _quality == 2 else 10) * power) + 2
	p.lifetime = 0.6
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.initial_velocity_min = 180.0 * power
	p.initial_velocity_max = 420.0 * power
	p.gravity = Vector2(0, 700)
	p.scale_amount_min = 4.0
	p.scale_amount_max = 9.0
	p.color = col.lightened(0.2)
	fx_layer.add_child(p)
	p.emitting = true
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)


func _float_text(txt: String, pos: Vector2, col: Color, size: int) -> void:
	if _skip:
		return
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", _font_bold)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	l.add_theme_constant_override("outline_size", 10)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(400, size * 1.4)
	l.position = pos - Vector2(200, 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_layer.add_child(l)
	var tw := create_tween()
	tw.set_speed_scale(2.0 if _speed_mode == 1 else 1.0)
	tw.tween_property(l, "position:y", l.position.y - 70, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.35)
	tw.tween_callback(l.queue_free)


func _tween_bar(bar: ProgressBar, to: int, lbl: Label, mx: int) -> void:
	var tw := _tw()
	tw.tween_property(bar, "value", float(to), 0.25)
	lbl.text = "%d / %d" % [to, mx]


func _deal_anim() -> void:
	for i in card_nodes.size():
		var d: Dictionary = card_nodes[i]
		var c: Control = d["root"]
		c.modulate.a = 0.0
		c.position = d["home"] + Vector2(0, 40)
		var tw := create_tween()
		tw.tween_interval(0.06 * i)
		tw.tween_property(c, "modulate:a", 1.0, 0.2)
		tw.parallel().tween_property(c, "position", d["home"], 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_callback(_refresh_card.bind(i))


func _toast(msg: String, dur: float) -> void:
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
		_fps_samples.append(fps)
	# 저사양 보호: 높음에서 3초 이상 50fps 미만이면 효과 품질 자동 하향
	if _quality == 2 and fps > 0 and fps < 50:
		_low_fps_time += delta
		if _low_fps_time > 3.0:
			_quality = 1
			_low_fps_time = 0.0
			btn_quality.text = "효과: 낮음"
			_toast("프레임 저하로 효과 품질을 낮췄습니다", 2.0)
	else:
		_low_fps_time = 0.0


# ================================================================ UI 팩토리

func _tex(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		_tex_cache[path] = load("res://" + path)
	return _tex_cache[path]


func _sb(bgc: Color, border: Color, bw: int, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bgc
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	return s


func _panel(parent: Node, r: Rect2, sb: StyleBox) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", sb)
	p.position = r.position
	p.size = r.size
	parent.add_child(p)
	return p


func _lbl(parent: Node, text: String, size: int, col := C_TEXT, pos := Vector2.ZERO, w := 0.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 3)
	l.position = pos
	if w > 0:
		l.size = Vector2(w, size * 1.45)
		l.clip_text = true
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _bar(parent: Node, r: Rect2, col: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.position = r.position
	b.size = r.size
	b.add_theme_stylebox_override("background", _sb(Color(0.05, 0.04, 0.06), C_GOLD.darkened(0.2), 2, 6))
	b.add_theme_stylebox_override("fill", _sb(col, Color(0, 0, 0, 0), 0, 6))
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(b)
	return b


func _btn(parent: Node, text: String, r: Rect2, cb: Callable, fsize := 22, accent := C_GOLD) -> Button:
	var b := Button.new()
	b.text = text
	b.position = r.position
	b.size = r.size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", fsize)
	b.add_theme_stylebox_override("normal", _sb(Color(0.15, 0.13, 0.18, 0.96), accent.darkened(0.15), 2, 8))
	b.add_theme_stylebox_override("hover", _sb(Color(0.24, 0.2, 0.29, 0.98), accent.lightened(0.2), 2, 8))
	b.add_theme_stylebox_override("pressed", _sb(Color(0.1, 0.09, 0.12, 1.0), accent.lightened(0.4), 3, 8))
	b.add_theme_stylebox_override("disabled", _sb(Color(0.11, 0.1, 0.12, 0.7), Color(0.28, 0.27, 0.3), 1, 8))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.43, 0.42))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _set_toggle(b: Button, on: bool) -> void:
	b.add_theme_stylebox_override("normal", _sb(Color(0.42, 0.33, 0.14, 0.98) if on else Color(0.15, 0.13, 0.18, 0.96), C_GOLD if on else C_GOLD.darkened(0.4), 2, 8))


func _show_fatal(msg: String) -> void:
	var l := Label.new()
	l.text = msg
	l.add_theme_font_size_override("font_size", 28)
	l.position = Vector2(60, 60)
	l.size = Vector2(1800, 900)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(l)


# ================================================================ 캡처 자동화 (--capture=DIR)
# 실제 창에서 실행해 렌더링된 화면을 저장한다. 입력은 실제 버튼 핸들러를 그대로 호출.

func _run_capture() -> void:
	var dir := _capture_dir
	DirAccess.make_dir_recursive_absolute(dir)
	var log_lines: Array = []
	var win := DisplayServer.window_get_size()
	log_lines.append("window=%dx%d" % [win.x, win.y])
	await _frames(40)
	await _shot(dir, "01_battle1_start")
	# 융합 가능한 조합을 찾아 실제 핸들러로 계획
	var pair := _find_fusion_pair()
	if pair.is_empty():
		_on_redeal()
		await _frames(30)
		pair = _find_fusion_pair()
	if not pair.is_empty():
		# 실제 마우스 이벤트로 클릭 (버튼 히트 영역/스트레치 좌표 검증)
		await _click(card_nodes[pair[0]]["root"])
		await _click(card_nodes[pair[1]]["root"])
		await _click(fuse_btns[0])
		await _click(btn_guard)
		for h in 6:
			if not run.plan.is_hand_used(h):
				await _click(card_nodes[h]["root"])
				break
		log_lines.append("mouse_clicks: filled=%d fusions=%s" % [run.plan.filled_count(), str(run.plan.fusions)])
	else:
		run.plan = AutoPlayer.best_plan(data, run.state)
		_refresh()
	log_lines.append("plan02 fusions=%s filled=%d" % [str(run.plan.fusions), run.plan.filled_count()])
	await _frames(30)
	var pv_sum: Dictionary = run.preview()["summary"]
	await _shot(dir, "02_plan_preview_fusion")
	_on_speed(0)
	await _click(btn_execute)
	await get_tree().create_timer(0.3).timeout
	# 실행 중 입력 잠금 확인: 카드/방어 클릭이 무시되어야 함
	var plan_before: int = run.plan.filled_count()
	var hand_before: Array = run.state.hand.duplicate()
	await _click(card_nodes[0]["root"])
	await _click(btn_guard)
	log_lines.append("input_lock: busy=%s plan_before=%d plan_after=%d hand_same=%s" % [str(_busy), plan_before, run.plan.filled_count(), str(hand_before == run.state.hand)])
	await get_tree().create_timer(0.85).timeout
	await _shot(dir, "03_executing_anim")
	while _busy:
		await _frames(5)
	log_lines.append("turn1 preview=%s" % str(pv_sum))
	log_lines.append("turn1 actual player_hp=%d enemy_hp=%d" % [run.state.player_hp, run.state.enemy_hp])
	await _frames(40)
	await _shot(dir, "04_next_turn")
	# FPS 측정 (대기 화면 3초)
	_fps_samples.clear()
	await get_tree().create_timer(3.2).timeout
	log_lines.append("idle_fps_samples=%s" % str(_fps_samples))
	var shots := {1: "06_battle2_start", 3: "07_boss_start"}
	var victory_shot := false
	var guard_count := 0
	while true:
		if overlay.visible:
			if not victory_shot and run.run_outcome == "ongoing":
				await _frames(30)
				await _shot(dir, "05_victory_overlay")
				victory_shot = true
			if run.run_outcome != "ongoing":
				break
			_on_overlay_button()
			await _frames(50)
			if shots.has(run.battle_index):
				await _shot(dir, shots[run.battle_index])
			continue
		run.plan = AutoPlayer.best_plan(data, run.state)
		_refresh()
		_on_speed(2)
		_on_execute()
		while _busy:
			await _frames(2)
		await _frames(3)
		guard_count += 1
		if guard_count > 300:
			break
	await _frames(40)
	log_lines.append("run_outcome=%s battle=%d hp=%d turns_auto=%d" % [run.run_outcome, run.battle_index + 1, run.state.player_hp, guard_count])
	await _shot(dir, "08_run_result")
	_on_overlay_button()
	await _frames(50)
	await _shot(dir, "09_after_restart")
	# 2x 실행 중 캡처
	run.plan = AutoPlayer.best_plan(data, run.state)
	_refresh()
	_on_speed(1)
	_on_execute()
	await get_tree().create_timer(0.5).timeout
	await _shot(dir, "10_executing_2x")
	while _busy:
		await _frames(5)
	log_lines.append("fps_all_samples=%s" % str(_fps_samples))
	var f := FileAccess.open(dir.path_join("capture_log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(log_lines) + "\n")
	f.close()
	get_tree().quit()


func _find_fusion_pair() -> Array:
	var hand: Array = run.state.hand
	for a in hand.size():
		for b in hand.size():
			if a == b:
				continue
			var ea: String = data.card_by_id[hand[a]]["element"]
			var eb: String = data.card_by_id[hand[b]]["element"]
			if not data.get_recipe(ea, eb).is_empty():
				return [a, b]
	return []


func _click(c: Control) -> void:
	var scale_f := float(DisplayServer.window_get_size().x) / 1920.0
	var p := c.get_global_rect().get_center() * scale_f
	var mv := InputEventMouseMotion.new()
	mv.position = p
	mv.global_position = p
	Input.parse_input_event(mv)
	await _frames(2)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = p
		ev.global_position = p
		Input.parse_input_event(ev)
		await _frames(2)
	await _frames(4)


func _frames(n: int) -> void:
	for k in n:
		await get_tree().process_frame


func _shot(dir: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(dir.path_join(name + ".png"))


# ================================================================ 성능 측정 (--bench=로그경로)
# 화면 읽기(캡처) 없이 대기 8초 + 1x 실행 연출 반복 12초 동안 FPS 기록.

func _run_bench(path: String) -> void:
	var lines: Array = []
	lines.append("window=%s vsync=%d quality=%d" % [str(DisplayServer.window_get_size()), DisplayServer.window_get_vsync_mode(), _quality])
	await get_tree().create_timer(2.0).timeout
	var idle: Array = []
	for k in 32:
		await get_tree().create_timer(0.25).timeout
		idle.append(Engine.get_frames_per_second())
	lines.append("idle_fps=%s" % str(idle))
	var anim: Array = []
	var t0 := Time.get_ticks_msec()
	_speed_mode = 0
	while Time.get_ticks_msec() - t0 < 12000:
		if overlay.visible:
			_on_overlay_button()
			await _frames(10)
			continue
		var ts := Time.get_ticks_usec()
		run.plan = AutoPlayer.best_plan(data, run.state)
		lines.append("autoplayer_search_ms=%.1f" % ((Time.get_ticks_usec() - ts) / 1000.0))
		_refresh()
		_on_execute()
		while _busy:
			await get_tree().create_timer(0.25).timeout
			anim.append(Engine.get_frames_per_second())
	lines.append("anim_fps=%s" % str(anim))
	lines.append("quality_end=%d" % _quality)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("
".join(lines) + "
")
	f.close()
	get_tree().quit()
