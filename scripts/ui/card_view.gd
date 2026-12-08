extends Button
## 공통 카드 뷰: 프레임(card_common) + 실제 일러스트 + 동적 텍스트(이름/효과/현재 적 기준 수치).
## 상태: 기본 / 호버 / 선택(슬롯 번호) / 융합 / 비활성 / 뒷면(배분 연출).

const UiKit = preload("res://scripts/ui/ui_kit.gd")
const GameData = preload("res://scripts/core/game_data.gd")

const W := 206.0
const H := 292.0

var index := -1
var home := Vector2.ZERO
var _art: TextureRect
var _art_border: Panel
var _frame: TextureRect
var _back: TextureRect
var _elem_icon: TextureRect
var _name: Label
var _eff: Label
var _detail: Label
var _badge: Panel
var _badge_lbl: Label
var _tag: Label
var _dim: ColorRect
var _outer: Panel
var _hover := false
var _selected := false
var _fused := false
var _off := false
var _elem_col := Color.WHITE
var face_up := true


func _init() -> void:
	flat = true
	focus_mode = Control.FOCUS_NONE
	size = Vector2(W, H)
	custom_minimum_size = size
	pivot_offset = size * 0.5
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(st, StyleBoxEmpty.new())
	_frame = UiKit.image(self, "assets/ui/card_common.png", Rect2(-8, -22, W + 16, H + 34))
	_frame.stretch_mode = TextureRect.STRETCH_SCALE
	_art = UiKit.image(self, "", Rect2(16, 14, W - 32, 146), true)
	_art.clip_contents = true
	_art_border = UiKit.panel(self, Rect2(16, 14, W - 32, 146), UiKit.sb(Color(0, 0, 0, 0), UiKit.C_GOLD, 2, 4))
	_art_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_elem_icon = UiKit.image(self, "", Rect2(10, 6, 50, 50))
	_name = UiKit.bold(UiKit.lbl(self, "", 25, UiKit.C_TEXT, Vector2(8, 162), W - 16, HORIZONTAL_ALIGNMENT_CENTER))
	_eff = UiKit.lbl(self, "", 23, UiKit.C_TEXT, Vector2(8, 197), W - 16, HORIZONTAL_ALIGNMENT_CENTER)
	_detail = UiKit.lbl(self, "", 21, UiKit.C_DIM, Vector2(6, 230), W - 12, HORIZONTAL_ALIGNMENT_CENTER)
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.0)
	_dim.position = Vector2(8, 6)
	_dim.size = Vector2(W - 16, H - 16)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	_outer = UiKit.panel(self, Rect2(-2, -4, W + 4, H - 6), UiKit.sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 12))
	_outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag = UiKit.bold(UiKit.lbl(self, "", 21, UiKit.C_GOLD_HI, Vector2(8, 120), W - 16, HORIZONTAL_ALIGNMENT_CENTER))
	_badge = UiKit.panel(self, Rect2(W - 54, 2, 50, 50), UiKit.sb(Color("#3A2A10"), UiKit.C_GOLD_HI, 3, 25))
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_lbl = UiKit.bold(UiKit.lbl(_badge, "", 26, UiKit.C_GOLD_HI, Vector2(0, 4), 50, HORIZONTAL_ALIGNMENT_CENTER))
	_back = UiKit.image(self, "assets/ui/card_back.png", Rect2(-2, -4, W + 4, H + 8))
	_back.stretch_mode = TextureRect.STRETCH_SCALE
	_back.visible = false
	mouse_entered.connect(func(): _set_hover(true))
	mouse_exited.connect(func(): _set_hover(false))
	_apply()


func set_card(card: Dictionary, upgrade := 0) -> void:
	var el: String = card.get("element", "")
	_elem_col = GameData.ELEMENT_COLOR.get(el, UiKit.C_GOLD)
	_art.texture = UiKit.tex(card.get("art", ""))
	_elem_icon.texture = UiKit.tex(card.get("icon", "assets/icons/elements/%s.png" % el))
	_name.text = card.get("ko", "") + ("+%d" % upgrade if upgrade > 0 else "")
	_name.add_theme_color_override("font_color", _elem_col.lightened(0.35))
	tooltip_text = "%s · %s" % [card.get("ko", ""), GameData.ELEMENT_KO.get(el, "")]
	_apply()


func set_texts(effect_text: String, detail: String, detail_col := UiKit.C_DIM) -> void:
	_eff.text = effect_text
	_detail.text = detail
	_detail.add_theme_color_override("font_color", detail_col)


## slot: -1 미선택, 0.. 슬롯 번호. fused: 융합 묶음 여부. off: 넣을 수 없음(칸 가득).
func set_state(slot: int, fused: bool, off: bool, tag := "") -> void:
	_selected = slot >= 0
	_fused = fused
	_off = off
	_badge.visible = _selected
	_badge_lbl.text = str(slot + 1)
	_tag.text = tag
	_apply()


func _set_hover(on: bool) -> void:
	_hover = on
	_apply()
	var tw := create_tween()
	tw.tween_property(self, "position", home + (Vector2(0, -16) if on and face_up else Vector2.ZERO), 0.1)


func _apply() -> void:
	var border := UiKit.C_GOLD.darkened(0.2)
	var bw := 2
	var dim := 0.0
	var outer := Color(0, 0, 0, 0)
	if _fused:
		border = UiKit.C_PURPLE
		bw = 4
		outer = UiKit.C_PURPLE
	elif _selected:
		border = UiKit.C_GOLD_HI
		bw = 4
		outer = UiKit.C_GOLD_HI
	elif _off:
		dim = 0.38
	elif _hover:
		border = _elem_col.lightened(0.4)
		bw = 4
	_art_border.add_theme_stylebox_override("panel", UiKit.sb(Color(0, 0, 0, 0), border, bw, 4))
	_dim.color = Color(0, 0, 0, dim)
	_outer.add_theme_stylebox_override("panel", UiKit.sb(Color(0, 0, 0, 0), outer, 4 if outer.a > 0.0 else 0, 12))
	_badge.add_theme_stylebox_override("panel", UiKit.sb(Color("#2A1A40") if _fused else Color("#3A2A10"), UiKit.C_PURPLE if _fused else UiKit.C_GOLD_HI, 3, 25))


## 배분 연출: 뒷면으로 날아와 뒤집힌다.
func deal_in(delay: float, from: Vector2) -> void:
	face_up = false
	_back.visible = true
	modulate.a = 0.0
	position = from
	scale = Vector2(0.6, 0.6)
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_callback(func(): UiKit.sfx("card_deal"))
	tw.tween_property(self, "modulate:a", 1.0, 0.08)
	tw.parallel().tween_property(self, "position", home, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "scale", Vector2.ONE, 0.24)
	tw.tween_property(self, "scale:x", 0.02, 0.09)
	tw.tween_callback(func():
		_back.visible = false
		face_up = true)
	tw.tween_property(self, "scale:x", 1.0, 0.09)


func show_face() -> void:
	_back.visible = false
	face_up = true
	modulate.a = 1.0
	scale = Vector2.ONE
	position = home
