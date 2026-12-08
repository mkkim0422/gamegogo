extends RefCounted
## 공통 UI 도구: 색, 폰트, Theme, 버튼/패널/라벨 팩토리. 모든 화면이 재사용한다.

const C_BG := Color("#141218")
const C_PANEL := Color("#25212D")
const C_GOLD := Color("#B49A65")
const C_GOLD_HI := Color("#F2D48C")
const C_TEXT := Color("#E8DFCD")
const C_DIM := Color("#9A9082")
const C_RED := Color("#E0574C")
const C_GREEN := Color("#73C978")
const C_BLUE := Color("#78AEE6")
const C_PURPLE := Color("#B58AF0")

static var font: Font
static var font_bold: Font
static var font_serif: Font
static var _theme: Theme
static var _tex_cache := {}


static func ensure_fonts() -> void:
	if font != null:
		return
	font = _load_font("res://assets/fonts/NotoSansKR-Regular.otf", 400)
	font_bold = _load_font("res://assets/fonts/NotoSansKR-Bold.otf", 700)
	font_serif = _load_font("res://assets/fonts/NotoSerifKR-Bold.otf", 700)


static func _load_font(path: String, weight: int) -> Font:
	if ResourceLoader.exists(path):
		var f = load(path)
		if f is Font:
			return f
	var sf := SystemFont.new()   # 폴백: OS 글꼴
	sf.font_names = PackedStringArray(["Malgun Gothic", "Noto Sans CJK KR", "sans-serif"])
	sf.font_weight = weight
	return sf


static func theme() -> Theme:
	if _theme != null:
		return _theme
	ensure_fonts()
	var t := Theme.new()
	t.default_font = font
	t.default_font_size = 22
	var tip := sb(Color(0.07, 0.06, 0.09, 0.97), C_GOLD, 2, 8)
	tip.set_content_margin_all(12)
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", C_TEXT)
	t.set_font_size("font_size", "TooltipLabel", 20)
	t.set_font("font", "TooltipLabel", font)
	_theme = t
	return t


static func tex(path: String) -> Texture2D:
	if path == "":
		return null
	if not _tex_cache.has(path):
		var p := path if path.begins_with("res://") else "res://" + path
		_tex_cache[path] = load(p) if ResourceLoader.exists(p) else null
	return _tex_cache[path]


static func sb(bgc: Color, border: Color, bw: int, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bgc
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	return s


static func panel(parent: Node, r: Rect2, style: StyleBox = null) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", style if style != null else sb(Color(0.08, 0.07, 0.1, 0.88), C_GOLD, 2, 10))
	p.position = r.position
	p.size = r.size
	parent.add_child(p)
	return p


static func lbl(parent: Node, text: String, size: int, col := C_TEXT, pos := Vector2.ZERO, w := 0.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	ensure_fonts()
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 3)
	l.position = pos
	if w > 0:
		l.size = Vector2(w, size * 1.5)
		l.clip_text = true
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


static func bold(l: Label) -> Label:
	l.add_theme_font_override("font", font_bold)
	return l


static func serif(l: Label) -> Label:
	l.add_theme_font_override("font", font_serif)
	return l


## 여러 줄 본문 (자동 줄바꿈)
static func text(parent: Node, t: String, size: int, r: Rect2, col := C_TEXT, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := lbl(parent, t, size, col, r.position, 0.0, align)
	l.clip_text = false
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(r.size.x, 0)
	l.size = r.size
	return l


static func image(parent: Node, path: String, r: Rect2, cover := false) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex(path)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if cover else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.position = r.position
	t.size = r.size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t


static func bar(parent: Node, r: Rect2, col: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.position = r.position
	b.size = r.size
	b.add_theme_stylebox_override("background", sb(Color(0.05, 0.04, 0.06), C_GOLD.darkened(0.2), 2, 6))
	b.add_theme_stylebox_override("fill", sb(col, Color(0, 0, 0, 0), 0, 6))
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(b)
	return b


static func btn(parent: Node, text_: String, r: Rect2, cb: Callable, fsize := 22, accent := C_GOLD) -> Button:
	ensure_fonts()
	var b := Button.new()
	b.text = text_
	b.position = r.position
	b.size = r.size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", fsize)
	b.add_theme_stylebox_override("normal", sb(Color(0.15, 0.13, 0.18, 0.96), accent.darkened(0.15), 2, 8))
	b.add_theme_stylebox_override("hover", sb(Color(0.24, 0.2, 0.29, 0.98), accent.lightened(0.2), 2, 8))
	b.add_theme_stylebox_override("pressed", sb(Color(0.1, 0.09, 0.12, 1.0), accent.lightened(0.4), 3, 8))
	b.add_theme_stylebox_override("disabled", sb(Color(0.11, 0.1, 0.12, 0.7), Color(0.28, 0.27, 0.3), 1, 8))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.43, 0.42))
	b.pressed.connect(func(): sfx("ui_click"))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


static func set_toggle(b: Button, on: bool) -> void:
	b.add_theme_stylebox_override("normal", sb(Color(0.42, 0.33, 0.14, 0.98) if on else Color(0.15, 0.13, 0.18, 0.96), C_GOLD if on else C_GOLD.darkened(0.4), 2, 8))


## 전체 화면 배경 + 어둡게 덮개
static func backdrop(parent: Control, path: String, dim := 0.45) -> void:
	image(parent, path, Rect2(0, 0, 1920, 1080), true)
	var c := ColorRect.new()
	c.color = Color(0.03, 0.02, 0.05, dim)
	c.size = Vector2(1920, 1080)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)


static func audio() -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		return ml.root.get_node_or_null("Audio")
	return null


static func sfx(key: String) -> void:
	var a := audio()
	if a != null:
		a.sfx(key)


static func bgm(key: String) -> void:
	var a := audio()
	if a != null:
		a.play_bgm(key)
