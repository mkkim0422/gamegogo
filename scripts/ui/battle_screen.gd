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

const WORLD_H := 640.0          # 전장 높이 (1080 중 약 60%)
const GROUND_Y := 592.0
const PLAYER_X := 500.0
const ENEMY_X := 1330.0
const PLAYER_H := 470.0         # 기준(100%) 키. 실제 키는 actor_scale 을 곱한다.
const ENEMY_H := {"boss": 480.0, "elite": 450.0, "normal": 430.0}
## 전투 구도: 캐릭터 크기 배율 (기준 대비). 마법 이펙트 크기와는 독립이다.
const ACTOR_SCALE_DEFAULT := {"player": 1.0, "normal": 1.0, "elite": 1.0, "boss": 1.0}
const SLOT_X0 := 336.0
const SLOT_STEP := 318.0
const SLOT_W := 272.0
const CAM_HOME := Vector2(960, 330)
const C := UiKit

var presentation: Dictionary = {}
var actor_scale: Dictionary = ACTOR_SCALE_DEFAULT.duplicate()
var data
var run
var mode := "gauntlet"         # gauntlet(개발용 4연전) / dungeon(단일 전투)
var ctx: Dictionary = {}       # {settings:{shake,quality,speed}, gold, label}

# 노드
var world: Node2D
var world_clip: Control
var hand_root: Control
var keys_lbl: Label
var exec_lbl: Label
var e_armor_chip: Panel
var flash_on := true
var cam_zoom := 1.0
var cam_focus := CAM_HOME
var cam_off := Vector2.ZERO
var _cam_tw: Tween
var frame_ms: Array = []       # 실행 중 프레임 시간 기록 (bench 용)
var record_frames := false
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
var _summary_text := ""
var detailed_preview := false
var preview_btn: Button
var _cue_key := ""
var shadows: Array = []
var _cue_col := Color.WHITE
## 개발용 타이밍 계측(P1-01). slice_capture 의 timing 모드에서만 연결한다. 비어 있으면 아무 일도 하지 않는다.
## timing_probe.call(kind, info): kind = "action"(행동 연출 시작) / "number"(떠오르는 글자 표시) / "hp"(HP 표시값 변경)
var timing_probe := Callable()


func setup(game_data, session, mode_ := "gauntlet", ctx_ := {}) -> void:
	data = game_data
	run = session
	mode = mode_
	ctx = ctx_
	var st: Dictionary = ctx.get("settings", {})
	quality = int(st.get("quality", 2))
	shake_on = bool(st.get("shake", true))
	flash_on = bool(st.get("flash", true))
	speed_mode = int(st.get("speed", 0))
	_load_presentation()
	if ctx.get("actor_scale") is Dictionary:
		actor_scale.merge(ctx["actor_scale"], true)
	if ctx.get("presentation") is Dictionary:      # 개발·검수용 덮어쓰기 (예: 후보 모션 시험)
		for k in ctx["presentation"].keys():
			if presentation.get(k) is Dictionary and ctx["presentation"][k] is Dictionary:
				presentation[k].merge(ctx["presentation"][k], true)
			else:
				presentation[k] = ctx["presentation"][k]


## 연출 리소스 목록(크기 배율·VFX 폴더·모션 클립). 규칙 데이터가 아니다 — 판정에 쓰이지 않는다.
func _load_presentation() -> void:
	var raw = JSON.parse_string(FileAccess.get_file_as_string("res://assets/renewal/presentation.json"))
	presentation = raw if raw is Dictionary else {}
	if presentation.get("actor_scale") is Dictionary:
		actor_scale.merge(presentation["actor_scale"], true)


## presentation.json 의 actors.<id>.clips 를 캐릭터에 등록한다.
## clip: {"dir": 폴더, "count": 프레임 수, "fps": 12, "content_h": 원본에서 캐릭터 키(px), "foot": [x, y], "cue_frame": 7, "loop": false, "hand": [x, y]}
func _apply_clips(actor: ActorView, actor_id: String, target_h: float) -> void:
	actor.clips.clear()
	var spec: Dictionary = presentation.get("actors", {}).get(actor_id, {})
	var clips: Dictionary = spec.get("clips", {})
	for cname in clips.keys():
		var c: Dictionary = clips[cname]
		var frames: Array = []
		for i in int(c.get("count", 0)):
			frames.append(fx._load_tex("%s/%02d.png" % [String(c["dir"]).trim_suffix("/"), i]))
		var ft: Array = c.get("foot", [0, 0])
		var sc := target_h / maxf(1.0, float(c.get("content_h", target_h)))
		actor.add_clip(cname, frames, float(c.get("fps", 12)), Vector2(float(ft[0]), float(ft[1])), sc, int(c.get("cue_frame", -1)), bool(c.get("loop", false)))
		if cname == "cast" and c.get("hand") is Array and actor.has_clip("cast"):
			actor.hand_offset = (Vector2(float(c["hand"][0]), float(c["hand"][1])) - Vector2(float(ft[0]), float(ft[1]))) * sc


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
	fx.warm_up()
	_start_battle_visuals()
	refresh()
	_deal_anim()


# ================================================================ 빌드

func _build() -> void:
	# 전장: 잘라내기 영역(world_clip) 안의 world 만 카메라(줌·흔들림)를 받는다. UI는 고정.
	world_clip = Control.new()
	world_clip.name = "WorldClip"
	world_clip.size = Vector2(1920, WORLD_H)
	world_clip.clip_contents = true
	world_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(world_clip)
	world = Node2D.new()
	world.name = "World"
	world_clip.add_child(world)
	var bg := Sprite2D.new()
	bg.name = "Background"
	bg.texture = C.tex(data.dungeon.get("region", {}).get("background", "assets/backgrounds/battle/bg_act01_cathedral.png"))
	bg.centered = false
	bg.position = Vector2(-80, -12)
	if bg.texture != null:
		bg.scale = Vector2(2080.0 / bg.texture.get_width(), 1170.0 / bg.texture.get_height())
	world.add_child(bg)
	tint_rect = ColorRect.new()
	tint_rect.color = Color(0, 0, 0, 0)
	tint_rect.position = Vector2(-120, -80)
	tint_rect.size = Vector2(2160, 900)
	tint_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world.add_child(tint_rect)
	# 접지 그림자: 부드러운 타원 (적 그림자는 전투 시작 때 몸집에 맞춘다)
	for x in [PLAYER_X, ENEMY_X]:
		var sh := Sprite2D.new()
		sh.texture = _shadow_tex()
		sh.modulate = Color(0, 0, 0, 0.62)
		sh.position = Vector2(x, GROUND_Y - 2)
		sh.scale = Vector2(3.4, 0.5) * (float(actor_scale["player"]) if x == PLAYER_X else 1.0)
		world.add_child(sh)
		shadows.append(sh)

	# 주인공: 자세 6종 (v11 정제 컷아웃). 대기는 고해상도 원본.
	player = ActorView.new()
	player.name = "Player"
	player.facing = 1.0
	var p_h := PLAYER_H * float(actor_scale["player"])
	player.height_px = p_h
	player.position = Vector2(PLAYER_X, GROUND_Y)
	world.add_child(player)
	var a_idle: Dictionary = _anchors.get("player_idle", {})
	var pose_scale := p_h / (float(a_idle.get("bottom", 466)) - float(a_idle.get("top", 4)))
	player.add_pose("idle", C.tex("assets/v11/actors/player_idle.png"), a_idle, pose_scale)
	for pn in ["cast", "guard", "hit", "victory", "defeat"]:
		player.add_pose(pn, C.tex("assets/v11/actors/player_%s.png" % pn), _anchors.get("player_" + pn, {}), pose_scale, 0.0)

	var a_cast: Dictionary = _anchors.get("player_cast", {})
	player.hand_offset = Vector2((446.0 - float(a_cast.get("mass_x", 220.2))) * pose_scale + 22.0 * float(actor_scale["player"]), (68.0 - float(a_cast.get("bottom", 464))) * pose_scale)

	enemy = ActorView.new()
	enemy.name = "Enemy"
	enemy.facing = -1.0
	enemy.position = Vector2(ENEMY_X, GROUND_Y)
	world.add_child(enemy)

	fx = SpellFx.new()
	fx.name = "SpellFx"
	fx.profiles = data.fx_profiles
	fx.ground_y = GROUND_Y
	var pw: Dictionary = presentation.get("vfx_power", {})
	fx.power_basic = float(pw.get("basic", 1.0))
	fx.power_fusion = float(pw.get("fusion", 1.0))
	var vx: Dictionary = presentation.get("vfx", {})
	for k in vx.keys():
		fx.vfx_dirs[k] = String(vx[k].get("dir", ""))
		fx.vfx_mode[k] = String(vx[k].get("mode", "generic"))
	_apply_clips(player, "player", p_h)
	world.add_child(fx)
	fx.shake.connect(_shake)
	fx.flash.connect(_flash)
	fx.hitstop.connect(_hitstop)
	fx.tint.connect(_tint)
	fx.camera.connect(_cam_to)
	fx.actor_light.connect(_actor_light)
	fx.cue.connect(_on_fx_cue)

	# 전장 아래쪽을 조작 영역으로 자연스럽게 잇는 그라데이션 (전장 위, UI 아래)
	var fade := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(C.C_BG.r, C.C_BG.g, C.C_BG.b, 0.0))
	g.set_color(1, Color(C.C_BG.r, C.C_BG.g, C.C_BG.b, 0.92))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 8
	gt.height = 64
	fade.texture = gt
	fade.stretch_mode = TextureRect.STRETCH_SCALE
	fade.position = Vector2(0, WORLD_H - 46)
	fade.size = Vector2(1920, 46)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world_clip.add_child(fade)

	float_layer = Control.new()
	float_layer.name = "FloatText"
	float_layer.size = Vector2(1920, 1080)
	float_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(float_layer)

	_build_status_panels()
	var lower := C.panel(self, Rect2(0, WORLD_H, 1920, 1080 - WORLD_H), C.sb(Color(C.C_BG.r, C.C_BG.g, C.C_BG.b, 0.97), C.C_GOLD, 0, 0))
	lower.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lower.name = "LowerBackdrop"
	var line := ColorRect.new()
	line.color = Color(C.C_GOLD.r, C.C_GOLD.g, C.C_GOLD.b, 0.7)
	line.position = Vector2(0, WORLD_H)
	line.size = Vector2(1920, 2)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)
	_build_timeline()
	_build_hand()

	blocker = Control.new()
	blocker.name = "InputBlocker"
	blocker.position = Vector2(0, WORLD_H)
	blocker.size = Vector2(1920, 1080 - WORLD_H)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	blocker.visible = false
	add_child(blocker)

	_build_hud()

	flash_rect = ColorRect.new()
	flash_rect.color = Color(1, 1, 1, 0)
	flash_rect.size = Vector2(1920, WORLD_H)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world_clip.add_child(flash_rect)

	banner = Control.new()
	banner.name = "FusionBanner"
	banner.position = Vector2(700, 62)
	banner.size = Vector2(520, 120)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.modulate.a = 0.0
	add_child(banner)
	C.panel(banner, Rect2(0, 0, 520, 120), C.sb(Color(0.08, 0.05, 0.12, 0.9), C.C_PURPLE, 3, 10)).mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_art = C.image(banner, "", Rect2(8, 8, 174, 104), true)
	banner_art.clip_contents = true
	banner_lbl = C.serif(C.lbl(banner, "", 38, C.C_GOLD_HI, Vector2(196, 12), 316))
	C.lbl(banner, "융합 마법", 22, C.C_PURPLE, Vector2(198, 72), 300)

	toast_lbl = C.lbl(self, "", 28, C.C_TEXT, Vector2(460, 592), 1000, HORIZONTAL_ALIGNMENT_CENTER)
	toast_lbl.add_theme_constant_override("outline_size", 8)
	toast_lbl.modulate.a = 0.0
	_build_overlay()


func _shadow_tex() -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	return t


func _build_hud() -> void:
	# 상단 띠: 전장을 가리지 않게 반투명, 조작 버튼은 그대로 유지
	var hud := C.panel(self, Rect2(0, 0, 1920, 56), C.sb(Color(0.03, 0.02, 0.05, 0.62), Color(0, 0, 0, 0), 0, 0))
	hud.name = "HUD"
	C.serif(C.lbl(hud, "ELEMENTAL", 32, C.C_GOLD, Vector2(26, 4)))
	hud_battle = C.lbl(hud, "", 24, C.C_TEXT, Vector2(280, 10), 600)
	hud_turn = C.bold(C.lbl(hud, "", 24, C.C_GOLD_HI, Vector2(890, 10), 110))
	hud_gold = C.lbl(hud, "", 23, C.C_GOLD_HI, Vector2(1010, 11), 150)
	hud_fps = C.lbl(hud, "", 18, C.C_DIM, Vector2(1160, 16), 80)
	C.lbl(hud, "속도", 21, C.C_DIM, Vector2(1240, 12))
	var names := ["1x", "2x", "즉시"]
	for i in 3:
		speed_btns.append(C.btn(hud, names[i], Rect2(1290 + i * 76, 7, 70, 42), on_speed.bind(i), 21))
	btn_quality = C.btn(hud, "", Rect2(1528, 7, 176, 42), _on_quality, 21)
	btn_pause = C.btn(hud, "일시정지 (Esc)", Rect2(1714, 7, 190, 42), func(): pause_requested.emit(), 21)


func _build_status_panels() -> void:
	var soft := C.sb(Color(0.04, 0.03, 0.06, 0.5), Color(0, 0, 0, 0), 0, 12)
	var pp := C.panel(self, Rect2(24, 64, 424, 132), soft)
	pp.name = "PlayerStatus"
	pp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	C.bold(C.lbl(pp, "은발의 마도사", 26, C.C_TEXT, Vector2(16, 4)))
	p_hp_ghost = C.bar(pp, Rect2(16, 44, 392, 18), Color(1.0, 0.9, 0.6))
	p_hp_bar = C.bar(pp, Rect2(16, 44, 392, 18), C.C_RED)
	p_hp_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	p_hp_lbl = C.bold(C.lbl(pp, "", 25, Color.WHITE, Vector2(16, 64), 150))
	p_hp_lbl.add_theme_constant_override("outline_size", 6)
	C.image(pp, "assets/icons/interface/guard.png", Rect2(166, 64, 34, 34))
	p_guard_lbl = C.bold(C.lbl(pp, "", 23, C.C_BLUE, Vector2(202, 66), 110))
	p_preview_lbl = C.lbl(pp, "", 23, C.C_TEXT, Vector2(16, 98), 392)
	relic_box = Control.new()
	relic_box.name = "Relics"
	relic_box.position = Vector2(28, 204)
	relic_box.size = Vector2(370, 110)
	add_child(relic_box)

	var ep := C.panel(self, Rect2(1472, 64, 424, 176), soft)
	ep.name = "EnemyStatus"
	ep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	e_tag_lbl = C.bold(C.lbl(ep, "", 22, C.C_RED, Vector2(16, 8), 90))
	e_name_lbl = C.bold(C.lbl(ep, "", 26, C.C_TEXT, Vector2(108, 4), 300, HORIZONTAL_ALIGNMENT_RIGHT))
	e_hp_ghost = C.bar(ep, Rect2(16, 44, 392, 18), Color(1.0, 0.9, 0.6))
	e_hp_bar = C.bar(ep, Rect2(16, 44, 392, 18), C.C_RED)
	e_hp_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	e_preview_lbl = C.lbl(ep, "", 22, C.C_TEXT, Vector2(16, 66), 250)
	e_hp_lbl = C.bold(C.lbl(ep, "", 25, Color.WHITE, Vector2(258, 64), 150, HORIZONTAL_ALIGNMENT_RIGHT))
	e_hp_lbl.add_theme_constant_override("outline_size", 6)
	# 짧은 칩: 원소 / 약점 / 방어 (자세한 설명은 툴팁)
	var chip := C.sb(Color(0.05, 0.04, 0.07, 0.86), C.C_GOLD.darkened(0.35), 1, 8)
	var c1 := C.panel(ep, Rect2(16, 100, 86, 34), chip)
	e_elem_icon = C.image(c1, "", Rect2(3, 2, 30, 30))
	e_elem_lbl = C.lbl(c1, "", 21, C.C_TEXT, Vector2(36, 2), 48)
	var c2 := C.panel(ep, Rect2(108, 100, 186, 34), C.sb(Color(0.16, 0.12, 0.04, 0.9), C.C_GOLD_HI, 1, 8))
	e_weak_icon = C.image(c2, "", Rect2(3, 2, 30, 30))
	e_weak_lbl = C.bold(C.lbl(c2, "", 21, C.C_GOLD_HI, Vector2(36, 2), 148))
	e_armor_chip = C.panel(ep, Rect2(300, 100, 108, 34), chip)
	e_armor_lbl = C.lbl(e_armor_chip, "", 21, C.C_TEXT, Vector2(0, 2), 108, HORIZONTAL_ALIGNMENT_CENTER)
	e_status_box = Control.new()
	e_status_box.position = Vector2(16, 138)
	e_status_box.size = Vector2(392, 36)
	ep.add_child(e_status_box)


func _build_timeline() -> void:
	var tl := Control.new()
	tl.name = "Timeline"
	tl.size = Vector2(1920, 1080)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tl)
	C.bold(C.lbl(tl, "행동 순서", 26, C.C_GOLD, Vector2(34, 648)))
	count_lbl = C.lbl(tl, "", 22, C.C_TEXT, Vector2(34, 683), 290)
	C.lbl(tl, "칸마다 내 행동 → 적 행동", 21, C.C_DIM, Vector2(34, 711), 296)
	C.lbl(tl, "융합: 인접 2장, 뒤 칸 발동", 21, C.C_DIM, Vector2(34, 738), 296)
	var gap := SLOT_STEP - SLOT_W
	for i in 3:
		var band := Control.new()
		band.position = Vector2(SLOT_X0 + i * SLOT_STEP - 6, 646)
		band.size = Vector2(SLOT_W * 2 + gap + 12, 94)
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
		d["box"] = C.panel(tl, Rect2(x, 650, SLOT_W, 86), C.sb(Color(0.16, 0.14, 0.2, 0.9), C.C_GOLD.darkened(0.3), 2, 8))
		# 칸 머리줄: 번호 + 적 행동 예고 + 그 공격의 예상 결과
		d["intent"] = C.panel(tl, Rect2(x + 3, 653, SLOT_W - 6, 28), C.sb(Color(0.12, 0.1, 0.13, 0.95), C.C_DIM, 1, 5))
		d["intent"].mouse_filter = Control.MOUSE_FILTER_IGNORE
		d["num"] = C.bold(C.lbl(d["intent"], str(i + 1), 22, C.C_GOLD, Vector2(8, -2)))
		d["atk_icon"] = C.image(d["intent"], "assets/icons/interface/attack.png", Rect2(26, 1, 26, 26))
		d["atk"] = C.bold(C.lbl(d["intent"], "", 22, C.C_TEXT, Vector2(54, -2), 100))
		d["atk_pv"] = C.lbl(d["intent"], "", 21, C.C_TEXT, Vector2(120, -1), 140, HORIZONTAL_ALIGNMENT_RIGHT)
		d["icon"] = C.image(d["box"], "", Rect2(8, 35, 46, 46), true)
		d["icon"].clip_contents = true
		d["name"] = C.bold(C.lbl(d["box"], "", 23, C.C_TEXT, Vector2(62, 27), 204))
		d["val"] = C.lbl(d["box"], "", 21, C.C_TEXT, Vector2(62, 54), 206)
		d["left"] = C.btn(tl, "◀", Rect2(x, 739, 58, 28), _on_move.bind(i, -1), 18)
		d["remove"] = C.btn(tl, "빼기", Rect2(x + 64, 739, SLOT_W - 128, 28), _on_slot_remove.bind(i), 21)
		d["right"] = C.btn(tl, "▶", Rect2(x + SLOT_W - 58, 739, 58, 28), _on_move.bind(i, 1), 18)
		slot_nodes.append(d)
	for i in 3:
		var b := C.btn(tl, "융\n합", Rect2(SLOT_X0 + i * SLOT_STEP + SLOT_W + 3, 656, gap - 6, 74), on_fuse.bind(i), 21, C.C_PURPLE)
		b.visible = false
		fuse_btns.append(b)
	var sp := C.panel(tl, Rect2(1576, 646, 328, 126), C.sb(Color(0.1, 0.09, 0.12, 0.95), C.C_GOLD, 2, 10))
	sp.name = "PreviewSummary"
	summary_lbl = RichTextLabel.new()
	summary_lbl.bbcode_enabled = true
	summary_lbl.scroll_active = false
	summary_lbl.position = Vector2(12, 2)
	summary_lbl.size = Vector2(312, 124)
	summary_lbl.add_theme_font_size_override("normal_font_size", 21)
	summary_lbl.add_theme_font_override("bold_font", C.font_bold)
	summary_lbl.add_theme_font_size_override("bold_font_size", 21)
	summary_lbl.add_theme_constant_override("line_separation", -3)
	summary_lbl.add_theme_color_override("default_color", C.C_TEXT)
	summary_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp.add_child(summary_lbl)
	preview_btn = C.btn(sp, "상세", Rect2(246, 2, 76, 28), _toggle_preview, 20)
	preview_btn.tooltip_text = "행동별 예상 피해와 방어를 표시합니다"


func _toggle_preview() -> void:
	if busy:
		return
	detailed_preview = not detailed_preview
	preview_btn.text = "간단" if detailed_preview else "상세"
	refresh()


func _build_hand() -> void:
	hand_root = Control.new()
	hand_root.name = "Hand"
	hand_root.size = Vector2(1920, 1080)
	hand_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hand_root)
	var hand := hand_root
	for i in 6:
		var cv := CardView.new()
		cv.index = i
		cv.home = Vector2(34 + i * 216, 786)
		cv.position = cv.home
		cv.pressed.connect(on_card_pressed.bind(i))
		hand.add_child(cv)
		cards.append(cv)
	btn_guard = C.btn(hand, "기본 방어 (+%d)" % int(data.rules["fallback_guard"]), Rect2(1344, 784, 266, 64), on_guard, 24, C.C_BLUE)
	btn_cancel = C.btn(hand, "선택 취소", Rect2(1344, 856, 266, 54), on_cancel, 22)
	btn_redeal = TextureButton.new()
	btn_redeal.name = "RedealButton"
	btn_redeal.texture_normal = C.tex("assets/ui/redeal_button.png")
	btn_redeal.ignore_texture_size = true
	btn_redeal.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	btn_redeal.position = Vector2(1338, 914)
	btn_redeal.size = Vector2(278, 112)
	btn_redeal.focus_mode = Control.FOCUS_NONE
	btn_redeal.pressed.connect(on_redeal)
	hand.add_child(btn_redeal)
	redeal_lbl = C.lbl(btn_redeal, "", 21, C.C_TEXT, Vector2(74, 0), 192, HORIZONTAL_ALIGNMENT_CENTER)
	redeal_lbl.size.y = 112
	redeal_lbl.clip_text = false
	redeal_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	btn_ring = C.btn(hand, "반지: 교체", Rect2(1344, 1030, 130, 40), _on_pick.bind("partial"), 21, C.C_PURPLE)
	btn_hourglass = C.btn(hand, "모래시계", Rect2(1480, 1030, 130, 40), _on_pick.bind("keep"), 21, C.C_PURPLE)
	btn_ring.tooltip_text = "운명의 반지: 선택하지 않은 카드 1장을 다시 뽑는다"
	btn_hourglass.tooltip_text = "모래시계: 카드 1장을 다음 배분까지 보관한다"
	btn_execute = TextureButton.new()
	btn_execute.name = "ExecuteButton"
	btn_execute.texture_normal = C.tex("assets/ui/execute_button.png")
	btn_execute.ignore_texture_size = true
	btn_execute.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	btn_execute.position = Vector2(1620, 792)
	btn_execute.size = Vector2(290, 158)
	btn_execute.focus_mode = Control.FOCUS_NONE
	btn_execute.pressed.connect(on_execute)
	hand.add_child(btn_execute)
	var el := C.serif(C.lbl(btn_execute, "전투 실행", 34, Color("#FFF1CF"), Vector2(0, 54), 290, HORIZONTAL_ALIGNMENT_CENTER))
	el.add_theme_constant_override("outline_size", 8)
	keys_lbl = C.lbl(hand, "Space 실행 · 1~6 카드\nG 방어 · R 재배분\nBackspace 취소 · Esc 정지", 21, C.C_DIM, Vector2(1616, 956), 300, HORIZONTAL_ALIGNMENT_CENTER)
	keys_lbl.size.y = 100
	keys_lbl.clip_text = false
	# 실행 중 읽기 전용 표시 (조작 영역은 그대로 보이되 입력만 잠근다)
	exec_lbl = C.bold(C.lbl(hand_root.get_parent(), "실행 중 · 입력 잠금
위 '즉시' 버튼으로
연출 건너뛰기", 22, C.C_GOLD_HI, Vector2(1616, 956), 300, HORIZONTAL_ALIGNMENT_CENTER))
	exec_lbl.size.y = 100
	exec_lbl.clip_text = false
	exec_lbl.visible = false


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
	var tkey := tier if ENEMY_H.has(tier) else "normal"
	var target_h: float = ENEMY_H[tkey] * float(actor_scale.get(tkey, 1.0))
	fx.hit_dx = -70.0 * float(actor_scale.get(tkey, 1.0))
	fx.wall_dx = 250.0 * lerpf(1.0, float(actor_scale["player"]), 0.7)
	var content_h := float(a.get("bottom", tex.get_height())) - float(a.get("top", 0))
	enemy.poses.clear()
	enemy.pose = ""
	enemy.height_px = target_h
	enemy.floaty = e["id"] == "abyss_wraith"
	enemy.add_pose("idle", tex, a, target_h / content_h)
	_apply_clips(enemy, e["id"], target_h)
	if shadows.size() > 1:
		var ew := (float(a.get("right", tex.get_width())) - float(a.get("left", 0))) * target_h / content_h
		shadows[1].scale = Vector2(ew / 128.0 * 1.15, 0.62)
		shadows[1].visible = not enemy.floaty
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
	e_elem_lbl.text = String(GameData.ELEMENT_KO[el]).split("(")[0]
	e_elem_lbl.get_parent().tooltip_text = "적의 속성: %s" % GameData.ELEMENT_KO[el]
	e_elem_lbl.add_theme_color_override("font_color", GameData.ELEMENT_COLOR[el].lightened(0.25))
	var wk: String = data.weakness_of(el)
	e_weak_icon.texture = C.tex("assets/icons/elements/%s.png" % wk)
	e_weak_lbl.text = "약점 %s ×%s" % [String(GameData.ELEMENT_KO[wk]).split("(")[0], str(data.rules["weakness_multiplier"])]
	e_weak_lbl.get_parent().tooltip_text = "%s 속성 마법이 %s배 피해를 줍니다" % [GameData.ELEMENT_KO[wk], str(data.rules["weakness_multiplier"])]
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
			b.text = "해\n제"
			var rc: Dictionary = plan.fusion_recipe(i, data, st.hand)
			band.get_meta("art").texture = C.tex(rc.get("art", ""))
		elif plan.can_fuse(i, data, st.hand):
			b.visible = true
			b.text = "융\n합"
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
	p_preview_lbl.text = ("예상 → HP %d" % php_after) if filled > 0 and detailed_preview else ("카드를 골라 행동을 계획하세요" if filled == 0 else "")
	p_preview_lbl.add_theme_color_override("font_color", C.C_DIM if filled == 0 else (Color("#FF9A8A") if php_after < st.player_hp else C.C_GREEN))
	e_preview_lbl.text = ("예상 → %d" % ehp_after) if filled > 0 and detailed_preview else ""
	e_preview_lbl.add_theme_color_override("font_color", C.C_GOLD_HI)
	var t := "[b][color=#B49A65]예상 결과[/color][/b]\n"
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
			elif _exp_line(pv) != "":
				t += _exp_line(pv)
			else:
				t += "[color=#9A9082]방어는 턴 종료 시 소멸[/color]"
	if not detailed_preview:
		t = "[b][color=#B49A65]예상 결과[/color][/b]\n"
		if filled == 0:
			t += "카드를 선택하세요"
		else:
			t += "내 HP %d → %d\n적 HP %d → %d" % [sm["player_hp_before"], php_after, sm["enemy_hp_before"], ehp_after]
	_summary_text = t
	summary_lbl.text = t


## 실험 규칙(공명·갑옷 균열)이 이번 계획에서 실제로 일으키는 일을 한 줄로. 꺼져 있으면 항상 "".
func _exp_line(pv: Dictionary) -> String:
	for ev in pv["events"]:
		if ev["type"] == "armor_break":
			return "[color=#FF9A5A]균열: 다음 턴 방어 %d→%d, 공격 +%d[/color]" % [ev["armor_before"], ev["armor_after"], ev["attack_bonus"]]
	for ev in pv["events"]:
		if ev["type"] == "player" and ev.has("resonance"):
			var r: Dictionary = ev["resonance"]
			return "[color=#B58AF0]%s: %d번 칸 %s +%d[/color]" % [r["ko"], int(ev["slot"]) + 1, {"damage": "피해", "guard": "방어", "heal": "회복"}[r["as"]], r["bonus"]]
	var rs: Dictionary = BattleEngine.resonance_of(data, run.plan, run.state.hand)
	if not rs.is_empty():
		return "[color=#9A9082]%s: %s[/color]" % [rs["ko"], "융합하면 +%d" % rs["bonus"] if rs["type"] == "pairs" else "해당 행동 없음"]
	return ""


func _set_armor_text(expose: int) -> void:
	var st = run.state
	var eff_armor: int = maxi(0, st.enemy_armor - expose)
	e_armor_lbl.text = ("방어 %d" % eff_armor) if expose <= 0 else ("방어 %d→%d" % [st.enemy_armor, eff_armor])
	e_armor_lbl.add_theme_color_override("font_color", C.C_TEXT if expose <= 0 else C.C_BLUE.lightened(0.2))
	e_armor_chip.tooltip_text = "고정 방어 %d − 노출 %d = 실효 %d\n받는 피해마다 실효 방어만큼 줄어듭니다" % [st.enemy_armor, expose, eff_armor]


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
		var p := C.panel(e_status_box, Rect2(x, 0, 124, 34), C.sb(Color(0.05, 0.04, 0.07, 0.9), C.C_GOLD.darkened(0.3), 1, 8))
		p.tooltip_text = "%s %d\n%s" % [cfg.get("ko", it[0]), it[1], cfg.get("desc", "")]
		C.image(p, cfg.get("icon", ""), Rect2(2, 1, 34, 32))
		C.bold(C.lbl(p, "%s %d" % [cfg.get("ko", ""), it[1]], 21, C.C_TEXT, Vector2(38, 2), 84))
		x += 130.0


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
	d["atk"].position.x = 54 if atk > 0 else 30
	if atk > 0:
		var eff_atk: int = int(ee.get("attack_eff", atk))
		d["atk"].text = ("%d→%d" % [atk, eff_atk]) if detailed_preview and eff_atk != atk else str(atk)
		d["atk"].add_theme_color_override("font_color", Color("#FF9A8A"))
		intent.add_theme_stylebox_override("panel", C.sb(Color(0.34, 0.08, 0.07, 0.95), C.C_RED, 1, 5))
	else:
		d["atk"].text = "적 대기"
		d["atk"].add_theme_color_override("font_color", C.C_DIM)
		intent.add_theme_stylebox_override("panel", C.sb(Color(0.1, 0.09, 0.12, 0.95), Color(0.3, 0.28, 0.32), 1, 5))
	var apv: Label = d["atk_pv"]
	if not detailed_preview or plan.filled_count() == 0 or atk == 0:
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
			val_l.text = (event_text(pe) if not pe.is_empty() else "처치 후 생략") if detailed_preview else "방어 %d" % int(data.rules["fallback_guard"])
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
			val_l.text = (event_text(pe) if not pe.is_empty() else "처치 후 생략") if detailed_preview else _simple_slot_text(src, st.enemy_element)
			var weak_mark: bool = not detailed_preview and _slot_hits_weakness(src, st.enemy_element)
			val_l.add_theme_color_override("font_color", C.C_DIM if pe.is_empty() else (C.C_GOLD_HI if weak_mark else C.C_TEXT))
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
	var tags: Array = []
	var descriptions: Array = []
	var sts: Dictionary = data.statuses()
	for sn in sts.keys():
		if sts[sn].get("element", "") == el and c["effect"] in sts[sn].get("on", []):
			tags.append(String(sts[sn]["ko"]))
			descriptions.append(String(sts[sn].get("desc", "")))
	if c["effect"] == "expose":
		descriptions.append("적 고정 방어를 %d만큼 낮춥니다. 전투 동안 가장 높은 노출 수치 유지." % val)
	elif c["effect"] == "guard":
		descriptions.append("이번 턴 동안 피해를 막습니다.")
	elif c["effect"] == "heal":
		descriptions.append("최대 HP까지만 회복합니다. 일부 유물은 초과 회복을 활용합니다.")
	if c.get("cleanse", false):
		tags.append("정화")
		descriptions.append("플레이어의 해제 가능한 약화 효과를 제거합니다. 현재 1지역 적은 약화 효과를 부여하지 않습니다.")
	cv.set_texts(effect_text(c, up), " · ".join(tags), C.C_DIM)
	cv.tooltip_text = "%s · %s\n%s" % [c["ko"], GameData.ELEMENT_KO.get(el, ""), effect_text(c, up)]
	for desc in descriptions:
		cv.tooltip_text += "\n" + String(desc)

	var slot: int = run.plan.slot_of_hand(i)
	var fused: bool = slot >= 0 and run.plan.fusion_at(slot) >= 0
	var off: bool = slot < 0 and run.plan.first_empty() < 0 and _pick_mode == ""
	cv.set_state(slot, fused, off, "융합" if fused else "")


func effect_text(src: Dictionary, up := 0) -> String:
	match src.get("effect", ""):
		"damage":
			var text := "피해 %d" % (int(src["value"]) + up)
			if src.has("attack_reduce"):
				var reduction := int(src.get("attack_reduce_boss", src["attack_reduce"]) if run.state.enemy_tier == "boss" else src["attack_reduce"])
				text += " · 방해 %d" % reduction
			return text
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


## 간단 모드 행동 칸 전용: 약점 원소 공격인지(수치 계산 없이 발동 여부만).
func _slot_hits_weakness(src: Dictionary, enemy_element: String) -> bool:
	return src.get("effect", "") in ["damage", "expose_damage"] and data.is_weak(String(src.get("element", "")), enemy_element)


## 간단 모드 행동 칸 글: 기본 수치 + 약점 공격일 때만 짧은 '약점' 표시. 손패 카드는 effect_text 를 그대로 쓴다.
## '노출 N 후 피해 N' 은 글이 길어 칸 폭(206px)을 넘으므로 구분점 없이 붙인다(상세 모드의 '피해 N 약점' 과 같은 꼴).
func _simple_slot_text(src: Dictionary, enemy_element: String) -> String:
	var text := effect_text(src)
	if _slot_hits_weakness(src, enemy_element):
		text += " 약점" if src.get("effect", "") == "expose_damage" else " · 약점"
	return text


func event_text(ev: Dictionary) -> String:
	var parts: Array = []
	if ev["expose_set"] >= 0:
		parts.append("노출 %d" % ev["expose_set"])
	if ev["effect"] == "damage" or ev["effect"] == "expose_damage":
		parts.append("피해 %d%s" % [ev["damage"], " 약점" if ev["weak"] else ""])
	if ev.has("resonance"):
		parts.append("%s +%d" % [ev["resonance"]["ko"], ev["resonance"]["bonus"]])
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
	var tm_old_text := lbl.text
	var tm_old_bar := bar.value
	bar.max_value = mx
	ghost.max_value = mx
	lbl.text = "%d / %d" % [hp, mx]
	if timing_probe.is_valid() and lbl.text != tm_old_text:
		# HP 라벨의 표시값이 바뀐 순간 (잔상 바의 보간과 무관). 피해면 본체 바도 같은 호출에서 바뀐다.
		_tm("hp", {"target": "player" if bar == p_hp_bar else "enemy", "label_before": tm_old_text, "label_after": lbl.text,
			"bar_before": tm_old_bar, "bar_to": hp, "bar_same_call": instant or _skip or hp < tm_old_bar})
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
	_set_readonly(true)
	fx.speed = _spd()
	fx.quality = quality
	player.speed = _spd()
	enemy.speed = _spd()
	await _animate(result)
	if not _skip and fx.has_wall():
		fx.crumble_wall()
		await _w(0.3)
	Engine.time_scale = 1.0
	for t in _tweens:
		if t and t.is_valid():
			t.kill()
	_tweens.clear()
	fx.cancel()
	tint_rect.color.a = 0.0
	flash_rect.color.a = 0.0
	_cam_reset(0.0)
	player.set_light(Color.WHITE, 0.0, 0.0)
	enemy.set_light(Color.WHITE, 0.0, 0.0)
	busy = false
	blocker.visible = false
	_set_readonly(false)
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


## 계측 전용 (timing 모드에서만 연결됨)
func _tm(kind: String, info: Dictionary) -> void:
	if timing_probe.is_valid():
		timing_probe.call(kind, info)


func _animate(result: Dictionary) -> void:
	var tm_index := -1
	for ev in result["events"]:
		if _skip:
			break
		tm_index += 1
		_tm("action", {"index": tm_index, "type": String(ev["type"]), "kind": String(ev.get("kind", "")), "id": String(ev.get("id", ""))})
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
			"armor_break":
				C.sfx("impact")
				enemy.stagger(1.2, Color(1.0, 0.6, 0.3))
				fx._sparks(enemy.center(), Color(1.0, 0.6, 0.3), 1.2, false, 40)
				_shake(5.0)
				float_text("%s — 방어 %d → %d" % [ev["name"], ev["armor_before"], ev["armor_after"]], enemy.center() + Vector2(0, -170), Color(1.0, 0.7, 0.4), 36)
				toast("%s! 다음 턴 가장 큰 공격 +%d" % [ev["name"], ev["attack_bonus"]], 2.2)
				await _w(0.7)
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
	_tm("action", {"index": tm_index + 1, "type": "turn_end", "kind": "", "id": ""})


func _anim_player(ev: Dictionary) -> void:
	var col: Color = GameData.ELEMENT_COLOR.get(ev["element"], C.C_BLUE)
	var kind: String = ev["kind"]
	if kind == "wait":
		float_text("대기", player.head() + Vector2(0, 40), C.C_DIM, 30)
		await _w(0.28)
		return
	if kind == "fusion_hold":
		C.sfx("card_fuse")
		# 첫 원소의 기운을 손에 모아 둔다 (다음 칸의 융합 마법까지 유지)
		player.cast_prepare(col)
		fx.hold_charge(player.hand(), col)
		_actor_light("player", col.lightened(0.2), 0.6, 0.25)
		_cam_to(1.02, player.center() + Vector2(160, 40), 0.3)
		float_text("융합 준비", player.head() + Vector2(210, 150), C.C_PURPLE, 32)
		await _w(0.4)
		return
	var eff: String = ev["effect"]
	var self_target := eff == "guard" or eff == "heal" or eff == "guard_heal"
	var key: String = String(ev["id"]) if kind != "guard" else "guard"
	var applied := [false]
	var impact := func():
		applied[0] = true
		_apply_player_impact(ev, col)
	if kind == "fusion":
		_show_banner({"ko": ev["name"], "art": "assets/cards/fusion/%s.png" % ev["id"]}, 0.8)
		C.sfx("card_fuse")
		await _w(0.22)
	if _skip:
		return
	var staged: bool = key in SpellFx.STAGED and quality > 0
	_cue_key = key
	_cue_col = col
	if staged:
		# 단계형 연출: 준비 동작은 지금, 발동 동작과 발동음은 연출의 release 시점에 맞춘다
		if self_target and eff != "heal":
			player.guard_pose(col, 0.9)
		else:
			player.cast_prepare(col)
	elif self_target and eff != "heal":
		player.guard_pose(col)
		C.sfx(key)
	else:
		player.cast_prepare(col)
		await _w(0.15)
		if _skip:
			return
		player.cast_release()
		C.sfx(key)
	var origin := player.hand()
	fx.fallback_self = self_target
	fx.fallback_col = col
	await fx.play(key if quality > 0 or not (key in SpellFx.STAGED) else key, origin, enemy.center(), player.center(), impact)
	if _skip:
		return
	if not applied[0]:
		_apply_player_impact(ev, col)
	await _w(0.16)


## 연출 쪽 신호: 응축 시작 / 발동 순간. 시전 동작과 소리를 그 시점에 맞춘다.
func _on_fx_cue(cue_name: String) -> void:
	if _skip or quality == 0:
		return
	match cue_name:
		"charge":
			C.sfx("card_select")
		"release":
			C.sfx(_cue_key)
			if player.pose == "cast" or player.is_clip("cast"):
				player.cast_release()


## 명중 시점의 화면 표시 (수치는 이벤트에 이미 확정된 값)
func _apply_player_impact(ev: Dictionary, col: Color) -> void:
	var ec := enemy.center()
	var pc := player.center()
	var is_fusion: bool = ev["kind"] == "fusion"
	var eff: String = ev["effect"]
	_relic_fx(ev.get("relics", []) + ev.get("aux_relics", []).filter(func(id): return not (id in ev.get("relics", []))), player.head())
	if ev["expose_set"] >= 0:
		float_text("노출 %d" % ev["expose_set"], ec + Vector2(-130, -190), C.C_PURPLE, 32)
		_set_armor_text(int(ev.get("expose", ev["expose_set"])))
	if eff == "damage" or eff == "expose_damage":
		C.sfx("impact")
		enemy.stagger(1.6 if is_fusion else 1.0, col.lightened(0.5))
		float_text("-%d" % ev["damage"], ec + Vector2(0, -120), C.C_GOLD_HI if ev["weak"] else Color.WHITE, 78 if is_fusion else 58, "enemy_damage")
		if ev["weak"]:
			C.sfx("weakness")
			float_text("약점!", ec + Vector2(130, -210), C.C_GOLD_HI, 40)
			fx._ring(ec, C.C_GOLD_HI, 260.0, 0.4, 14.0)
			_flash(C.C_GOLD_HI, 0.08)
		if ev["armor_block"] > 0:
			float_text("방어 -%d" % ev["armor_block"], ec + Vector2(-150, -96), C.C_DIM, 26)
		if int(ev.get("curse_bonus", 0)) > 0:
			float_text("저주 +%d" % ev["curse_bonus"], ec + Vector2(150, -100), C.C_PURPLE, 28)
		set_enemy_bar(ev["enemy_hp"])
	var y := -30.0
	for sname in ev.get("status", []):
		if sname == "fortify":
			continue
		var cfg: Dictionary = data.statuses().get(sname, {})
		float_text(String(cfg.get("ko", sname)), ec + Vector2(-150, y), GameData.ELEMENT_COLOR.get(cfg.get("element", ""), C.C_TEXT).lightened(0.3), 30)
		y += 40.0
	_set_status_icons(int(ev.get("burn", 0)), int(ev.get("curse", 0)), int(ev.get("expose", 0)))
	if ev.has("resonance"):
		float_text("%s +%d" % [ev["resonance"]["ko"], ev["resonance"]["bonus"]], pc + Vector2(-190, -250), C.C_PURPLE, 30)
	if int(ev.get("attack_reduce", 0)) > 0:
		float_text("다음 공격 -%d" % ev["attack_reduce"], ec + Vector2(150, -40), C.C_PURPLE, 28)
	var gg: int = int(ev["guard_gain"]) + int(ev.get("fortify", 0))
	if gg > 0:
		C.sfx("guard")
		float_text("방어 +%d" % gg, pc + Vector2(0, -180), C.C_BLUE, 40)
	if eff == "heal" or eff == "guard_heal":
		float_text("회복 +%d" % ev["heal"], pc + Vector2(0, -240), C.C_GREEN, 40, "player_heal")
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
		fx.pulse_wall()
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
	banner.position.y = 44
	var t := create_tween()
	t.set_speed_scale(_spd())
	t.tween_property(banner, "modulate:a", 1.0, 0.12)
	t.parallel().tween_property(banner, "position:y", 62.0, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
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


## 화면 흔들림: 전장만 움직인다(UI 고정). 60~100ms 안에 감쇠. 설정에서 끌 수 있다.
func _shake(px: float) -> void:
	if not shake_on or _skip or px <= 0.0:
		return
	px = minf(px, 9.0)
	if _shake_tw != null and _shake_tw.is_valid():
		_shake_tw.kill()
	_shake_tw = create_tween()
	var n := 4
	for k in n:
		var amp := px * (1.0 - k / float(n))
		_shake_tw.tween_property(self, "cam_off", Vector2(randf_range(-amp, amp), randf_range(-amp, amp) * 0.6), 0.022)
	_shake_tw.tween_property(self, "cam_off", Vector2.ZERO, 0.02)


func _flash(col: Color, strength: float) -> void:
	if _skip or quality == 0 or not flash_on:
		return
	flash_rect.color = Color(col.r, col.g, col.b, clampf(strength, 0.0, 0.35))
	create_tween().tween_property(flash_rect, "color:a", 0.0, 0.2)


## 카메라: 전장만 확대(기본 1.02~1.04, 융합 최대 1.08). focus 는 전장 좌표.
func _cam_to(zoom: float, focus: Vector2, dur: float) -> void:
	if _skip:
		return
	if _cam_tw != null and _cam_tw.is_valid():
		_cam_tw.kill()
	zoom = clampf(zoom, 1.0, 1.08)
	_cam_tw = create_tween().set_parallel()
	_cam_tw.set_speed_scale(_spd())
	_cam_tw.tween_property(self, "cam_zoom", zoom, maxf(dur, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_cam_tw.tween_property(self, "cam_focus", focus, maxf(dur, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _cam_reset(dur: float) -> void:
	if _cam_tw != null and _cam_tw.is_valid():
		_cam_tw.kill()
	if dur <= 0.0:
		cam_zoom = 1.0
		cam_focus = CAM_HOME
		cam_off = Vector2.ZERO
		_apply_cam()
		return
	_cam_tw = create_tween().set_parallel()
	_cam_tw.set_speed_scale(_spd())
	_cam_tw.tween_property(self, "cam_zoom", 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cam_tw.tween_property(self, "cam_focus", CAM_HOME, dur)


func _apply_cam() -> void:
	world.scale = Vector2(cam_zoom, cam_zoom)
	world.position = cam_focus * (1.0 - cam_zoom) + cam_off


## 전장 좌표 → 화면 좌표 (떠오르는 글자는 UI 층에 있다)
func to_screen(p: Vector2) -> Vector2:
	return world.position + p * world.scale


## 마법 빛이 캐릭터를 비춘다 (표시 전용). who: "player" / "enemy"
func _actor_light(who: String, col: Color, amount: float, dur: float) -> void:
	if _skip or quality == 0:
		return
	# 빛은 두 캐릭터 사이(마법이 있는 쪽)에서 온다: 주인공은 오른쪽, 적은 왼쪽
	if who == "player":
		player.set_light(col, amount, dur, true)
	else:
		enemy.set_light(col, amount, dur, false)


func _set_readonly(on: bool) -> void:
	hand_root.modulate = Color(0.62, 0.62, 0.68) if on else Color.WHITE
	exec_lbl.visible = on
	keys_lbl.visible = not on
	if is_instance_valid(preview_btn):
		preview_btn.disabled = on
		preview_btn.visible = not on
	if on:
		summary_lbl.text = _summary_text.replace("예상 결과", "확정된 결과 · 실행 중")
	for d in slot_nodes:
		for k in ["left", "remove", "right"]:
			d[k].modulate.a = 0.35 if on else 1.0
	for b in fuse_btns:
		b.modulate.a = 0.35 if on else 1.0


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


func float_text(txt: String, pos: Vector2, col: Color, fsize: int, tm_kind := "") -> void:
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
	l.position = to_screen(pos) - Vector2(240, 0)
	l.pivot_offset = l.size * 0.5
	l.scale = Vector2(1.5, 1.5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	float_layer.add_child(l)
	_tm("number", {"text": txt, "kind": tm_kind})      # 글자가 화면 층에 올라간 순간 (계측 전용)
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
			cv.deal_in(0.07 * i, Vector2(1700, 770))


func toast(msg: String, dur: float) -> void:
	toast_lbl.text = msg
	toast_lbl.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(dur)
	tw.tween_property(toast_lbl, "modulate:a", 0.0, 0.4)


func _process(delta: float) -> void:
	if hud_fps == null:
		return
	_apply_cam()
	if record_frames and busy:
		frame_ms.append(delta * 1000.0 / maxf(Engine.time_scale, 0.001))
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
