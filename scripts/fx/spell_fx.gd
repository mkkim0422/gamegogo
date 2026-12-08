extends Node2D
## 마법 연출 레이어 (표시 전용). 판정 결과를 바꾸지 않으며, 명중 시점에 on_impact 콜백만 호출한다.
## 18종(기본 12 + 융합 6)이 각각 다른 구성: 응축 → 이동/발현 → 명중 → 잔상.
## v0.9 아틀라스(4×4, 가산 합성) + 절차적 도형(충격파 고리, 광선, 기둥, 칼날 궤적, 균열, 암석, 문양, 입자).
## cancel() 로 즉시 중단 가능 (스킵). 중단돼도 화면 수치는 호출 측이 이벤트 값으로 맞춘다.

signal shake(px: float)
signal flash(col: Color, strength: float)
signal hitstop(sec: float)
signal tint(col: Color, strength: float, sec: float)

const COL := {
	"fire": Color("#FF7A3C"), "water": Color("#5AA8F0"), "earth": Color("#C9A662"),
	"wind": Color("#7FE3C6"), "light": Color("#FFE08A"), "dark": Color("#B07CF5"),
}

var speed := 1.0
var quality := 2          # 2 높음 / 1 낮음 / 0 끔(도형·아틀라스 최소)
var profiles: Dictionary = {}
var ground_y := 560.0
var _cancel := false
var _add: CanvasItemMaterial
var _atlas_cache := {}
var _dot: GradientTexture2D


func _ready() -> void:
	_add = CanvasItemMaterial.new()
	_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD


func _dot_tex() -> Texture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
		_dot.width = 32
		_dot.height = 32
	return _dot


func cancel() -> void:
	_cancel = true
	for c in get_children():
		c.queue_free()


func _w(t: float) -> void:
	if _cancel:
		return
	await get_tree().create_timer(t / speed).timeout


func _tw() -> Tween:
	var t := create_tween()
	t.set_speed_scale(speed)
	return t


## key: 카드 id 또는 융합 "a_b". origin: 시전자 손, target: 적 중심, self_pos: 시전자 중심.
func play(key: String, origin: Vector2, target: Vector2, self_pos: Vector2, on_impact: Callable) -> void:
	_cancel = false
	var hit := func():
		if not _cancel and on_impact.is_valid():
			on_impact.call()
	match key:
		"fireball": await _fireball(key, origin, target, hit)
		"flare": await _flare(key, origin, target, hit)
		"wave": await _wave(key, origin, target, hit)
		"erosion": await _erosion(key, target, hit)
		"wall": await _wall(key, self_pos, hit)
		"rock": await _rock(key, target, hit)
		"gust": await _gust(key, origin, target, hit)
		"blade": await _blade(key, origin, target, hit)
		"heal": await _heal(key, self_pos, hit)
		"purify": await _purify(key, self_pos, target, hit)
		"mark": await _mark(key, target, hit)
		"bolt": await _bolt(key, origin, target, hit)
		"fire_wind": await _firestorm(key, origin, target, hit)
		"wind_fire": await _focused_flame(key, origin, target, hit)
		"water_earth": await _erosion_break(key, target, hit)
		"dark_fire": await _black_flame(key, origin, target, hit)
		"fire_fire": await _inferno(key, origin, target, hit)
		"earth_light": await _sanctuary(key, self_pos, hit)
		"guard": await _basic_guard(self_pos, hit)
		_:
			hit.call()
			await _w(0.2)


# ================================================================ 기본 도형

func _atlas(key: String, pos: Vector2, scl: float, from := 0, to := 15, dur := 0.5, rot := 0.0) -> Sprite2D:
	var p: Dictionary = profiles.get(key, {})
	var s := Sprite2D.new()
	if not p.is_empty():
		var path: String = p["atlas"]
		if not _atlas_cache.has(path):
			_atlas_cache[path] = load(path) if ResourceLoader.exists(path) else null
		s.texture = _atlas_cache[path]
		s.hframes = int(p.get("columns", 4))
		s.vframes = int(p.get("rows", 4))
	s.material = _add
	s.position = pos
	s.scale = Vector2(scl, scl)
	s.rotation = rot
	s.frame = from
	add_child(s)
	if s.texture != null and dur > 0.0:
		var t := _tw()
		t.tween_property(s, "frame", to, dur)
		t.tween_callback(s.queue_free)
	return s


class Ring extends Node2D:
	var radius := 10.0
	var width := 8.0
	var col := Color.WHITE
	var squash := 1.0
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, squash))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, col, width, true)


## 충격파 고리 (squash<1 이면 바닥에 깔린 타원)
func _ring(pos: Vector2, col: Color, r_to: float, dur := 0.35, width := 10.0, squash := 1.0) -> void:
	if quality == 0:
		return
	var r := Ring.new()
	r.position = pos
	r.col = col
	r.width = width
	r.squash = squash
	r.material = _add
	add_child(r)
	var t := _tw()
	t.tween_property(r, "radius", r_to, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(r, "width", 1.0, dur)
	t.parallel().tween_property(r, "col:a", 0.0, dur)
	t.tween_callback(r.queue_free)


func _sparks(pos: Vector2, col: Color, power := 1.0, up := false, n := 30) -> void:
	if quality == 0:
		return
	var p := CPUParticles2D.new()
	p.position = pos
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = maxi(4, int((n if quality == 2 else n / 3.0) * power))
	p.lifetime = 0.7
	p.direction = Vector2(0, -1)
	p.spread = 60.0 if up else 180.0
	p.initial_velocity_min = 140.0 * power
	p.initial_velocity_max = 460.0 * power
	p.gravity = Vector2(0, -260 if up else 620)
	p.texture = _dot_tex()
	p.scale_amount_min = 0.25
	p.scale_amount_max = 0.7
	var sc := Curve.new()
	sc.add_point(Vector2(0, 1.0))
	sc.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = sc
	p.color = col
	p.material = _add
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)


## 굵기가 변하는 빛줄기/궤적
func _line(pts: PackedVector2Array, col: Color, width: float, dur: float, taper := true) -> Line2D:
	var l := Line2D.new()
	l.points = pts
	l.width = width
	l.default_color = col
	l.material = _add
	l.begin_cap_mode = Line2D.LINE_CAP_ROUND
	l.end_cap_mode = Line2D.LINE_CAP_ROUND
	if taper:
		var c := Curve.new()
		c.add_point(Vector2(0, 0.1))
		c.add_point(Vector2(0.5, 1.0))
		c.add_point(Vector2(1, 0.1))
		l.width_curve = c
	add_child(l)
	var t := _tw()
	t.tween_property(l, "modulate:a", 0.0, dur).set_delay(dur * 0.3)
	t.tween_callback(l.queue_free)
	return l


## 세로 빛기둥
func _pillar(pos: Vector2, col: Color, w: float, h: float, dur: float) -> void:
	var g := Gradient.new()
	g.set_color(0, Color(col.r, col.g, col.b, 0.0))
	g.add_point(0.5, Color(col.r, col.g, col.b, 0.9))
	g.set_color(g.get_point_count() - 1, Color(col.r, col.g, col.b, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 64
	gt.height = 8
	var s := Sprite2D.new()
	s.texture = gt
	s.material = _add
	s.position = pos + Vector2(0, -h * 0.5)
	s.scale = Vector2(0.05, h / 8.0)
	add_child(s)
	var t := _tw()
	t.tween_property(s, "scale:x", w / 64.0, dur * 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(dur * 0.3)
	t.tween_property(s, "modulate:a", 0.0, dur * 0.4)
	t.tween_callback(s.queue_free)


## 바닥에서 솟는 암석 조각
func _rocks(pos: Vector2, col: Color, n: int, spread: float, h: float, hold := 0.3) -> void:
	for k in n:
		var poly := Polygon2D.new()
		var bw := randf_range(34, 66)
		var bh := h * randf_range(0.55, 1.0)
		var lean := randf_range(-0.3, 0.3) * bw
		# 깎인 바위: 어두운 밑동 → 밝은 꼭대기, 왼쪽 면에 하이라이트
		poly.polygon = PackedVector2Array([Vector2(-bw * 0.5, 0), Vector2(-bw * 0.42 + lean * 0.5, -bh * 0.55), Vector2(-bw * 0.1 + lean, -bh),
			Vector2(bw * 0.22 + lean, -bh * 0.82), Vector2(bw * 0.46 + lean * 0.4, -bh * 0.4), Vector2(bw * 0.5, 0)])
		var dark := Color(0.11, 0.09, 0.09)
		var mid := Color(0.34, 0.28, 0.24).lerp(col, 0.12)
		var top := Color(0.6, 0.52, 0.42).lerp(col, 0.2)
		poly.vertex_colors = PackedColorArray([dark, mid, top, mid, dark.lightened(0.08), dark])
		var facet := Polygon2D.new()
		facet.polygon = PackedVector2Array([Vector2(-bw * 0.42 + lean * 0.5, -bh * 0.55), Vector2(-bw * 0.1 + lean, -bh), Vector2(-bw * 0.02 + lean * 0.6, -bh * 0.3), Vector2(-bw * 0.2, 0), Vector2(-bw * 0.5, 0)])
		facet.color = Color(top.r, top.g, top.b, 0.35)
		poly.add_child(facet)
		var edge := Line2D.new()
		edge.points = PackedVector2Array([Vector2(-bw * 0.5, 0), Vector2(-bw * 0.42 + lean * 0.5, -bh * 0.55), Vector2(-bw * 0.1 + lean, -bh), Vector2(bw * 0.22 + lean, -bh * 0.82), Vector2(bw * 0.46 + lean * 0.4, -bh * 0.4), Vector2(bw * 0.5, 0)])
		edge.width = 2.5
		edge.default_color = Color(1.0, 0.9, 0.65, 0.55)
		poly.add_child(edge)
		poly.position = pos + Vector2(lerpf(-spread, spread, (k + 0.5) / float(n)) + randf_range(-8, 8), 6)
		poly.scale = Vector2(1, 0.02)
		add_child(poly)
		var t := _tw()
		t.tween_interval(0.03 * k)
		t.tween_property(poly, "scale:y", 1.0, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_interval(hold)
		t.tween_property(poly, "position:y", poly.position.y + bh * 0.5, 0.25)
		t.parallel().tween_property(poly, "modulate:a", 0.0, 0.25)
		t.tween_callback(poly.queue_free)


## 바닥 균열
func _cracks(pos: Vector2, col: Color, n := 5, reach := 170.0) -> void:
	for k in n:
		var ang := lerpf(-0.5, 0.5, k / float(maxi(1, n - 1))) + randf_range(-0.1, 0.1)
		var pts := PackedVector2Array()
		var p := Vector2.ZERO
		for seg in 5:
			pts.append(p)
			p += Vector2(cos(ang) * reach / 5.0 * (1 if k % 2 == 0 else -1), sin(ang) * 14.0 + randf_range(-7, 7))
		var l := _line(pts, col, 7.0, 0.6, false)
		l.position = pos


## 회전하며 각인되는 문양
class Sigil extends Node2D:
	var col := Color.WHITE
	var r := 80.0
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		draw_arc(Vector2.ZERO, r, 0, TAU, 40, col, 5.0, true)
		draw_arc(Vector2.ZERO, r * 0.62, 0, TAU, 32, col, 3.0, true)
		for k in 6:
			var a := TAU * k / 6.0
			draw_line(Vector2(cos(a), sin(a)) * r * 0.62, Vector2(cos(a + 2.1), sin(a + 2.1)) * r * 0.62, col, 3.0, true)


func _sigil(pos: Vector2, col: Color, r: float, dur: float, squash := 1.0) -> void:
	var s := Sigil.new()
	s.col = col
	s.r = r
	s.position = pos
	s.material = _add
	s.scale = Vector2(2.2, 2.2 * squash)
	s.modulate.a = 0.0
	add_child(s)
	var t := _tw()
	t.tween_property(s, "scale", Vector2(1.0, squash), dur * 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(s, "modulate:a", 1.0, dur * 0.25)
	if squash == 1.0:
		t.parallel().tween_property(s, "rotation", 1.4, dur)
	t.tween_interval(dur * 0.3)
	t.tween_property(s, "modulate:a", 0.0, dur * 0.35)
	t.tween_callback(s.queue_free)


## 반구형 보호막
class Dome extends Node2D:
	var col := Color.WHITE
	var r := 150.0
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		draw_arc(Vector2.ZERO, r, PI, TAU, 40, col, 7.0, true)
		draw_arc(Vector2.ZERO, r * 0.9, PI, TAU, 40, Color(col.r, col.g, col.b, col.a * 0.35), 16.0, true)
		draw_line(Vector2(-r, 0), Vector2(r, 0), col, 4.0, true)


func _dome(pos: Vector2, col: Color, r: float, dur: float) -> void:
	var d := Dome.new()
	d.col = col
	d.r = r
	d.position = pos
	d.material = _add
	d.scale = Vector2(0.2, 0.2)
	add_child(d)
	var t := _tw()
	t.tween_property(d, "scale", Vector2.ONE, dur * 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(dur * 0.45)
	t.tween_property(d, "modulate:a", 0.0, dur * 0.3)
	t.tween_callback(d.queue_free)


## 응축: 손 위치에서 작은 아틀라스 + 빨려드는 고리
func _charge(key: String, pos: Vector2, col: Color, dur: float, scl := 0.45) -> void:
	_atlas(key, pos, scl, 0, 5, dur)
	if quality > 0:
		var r := Ring.new()
		r.position = pos
		r.col = col
		r.radius = 90.0
		r.width = 3.0
		r.material = _add
		add_child(r)
		var t := _tw()
		t.tween_property(r, "radius", 8.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_callback(r.queue_free)
	await _w(dur)


## 투사체: 아틀라스가 곡선으로 날아간다 + 꼬리
func _projectile(key: String, from: Vector2, to: Vector2, col: Color, dur: float, scl := 0.8, arc := -60.0) -> void:
	if _cancel:
		return
	var s := _atlas(key, from, scl, 4, 10, dur, (to - from).angle())
	var trail := Line2D.new()
	trail.width = 26.0 * scl
	trail.default_color = Color(col.r, col.g, col.b, 0.55)
	trail.material = _add
	var c := Curve.new()
	c.add_point(Vector2(0, 0.0))
	c.add_point(Vector2(1, 1.0))
	trail.width_curve = c
	add_child(trail)
	var mid := (from + to) * 0.5 + Vector2(0, arc)
	var step := func(v: float):
		var p := from.lerp(mid, v).lerp(mid.lerp(to, v), v)
		if is_instance_valid(s):
			s.position = p
		if is_instance_valid(trail):
			trail.add_point(p)
			if trail.get_point_count() > 9:
				trail.remove_point(0)
	var t := _tw()
	t.tween_method(step, 0.0, 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(trail.queue_free)
	await _w(dur)


func _boom(key: String, pos: Vector2, col: Color, scl: float, shake_px: float, stop := 0.05) -> void:
	_atlas(key, pos, scl, 9, 15, 0.38)
	_ring(pos, col, 150.0 * scl, 0.35, 12.0)
	_sparks(pos, col, scl)
	shake.emit(shake_px)
	flash.emit(col, 0.18 * scl)
	hitstop.emit(stop)


# ================================================================ 기본 마법 12종

## 화염구: 화염 응축 → 투사체 → 명중 폭발
func _fireball(key: String, o: Vector2, tg: Vector2, hit: Callable) -> void:
	await _charge(key, o, COL.fire, 0.18)
	await _projectile(key, o, tg, COL.fire, 0.24, 0.8, -50.0)
	hit.call()
	_boom(key, tg, COL.fire, 1.1, 5.0)
	await _w(0.26)


## 화염 폭발: 적 위치 중심의 범위형 폭발 (투사체 없음)
func _flare(key: String, _o: Vector2, tg: Vector2, hit: Callable) -> void:
	var gp := Vector2(tg.x, ground_y)
	_ring(gp, COL.fire, 30.0, 0.22, 4.0, 0.3)
	_sigil(gp + Vector2(0, -4), Color(1.0, 0.5, 0.2, 0.8), 150.0, 0.6, 0.3)
	await _w(0.24)
	hit.call()
	_atlas(key, tg, 1.9, 2, 15, 0.42)
	_ring(gp, COL.fire, 300.0, 0.4, 16.0, 0.32)
	_ring(tg, Color(1.0, 0.9, 0.6), 190.0, 0.3, 10.0)
	_sparks(tg, COL.fire, 1.5, true, 44)
	shake.emit(7.0)
	flash.emit(COL.fire, 0.25)
	hitstop.emit(0.06)
	await _w(0.3)


## 물의 파동: 전방으로 번지는 물결 3겹 + 물보라
func _wave(key: String, o: Vector2, tg: Vector2, hit: Callable) -> void:
	var from := Vector2(o.x, ground_y - 60)
	var to := Vector2(tg.x, ground_y - 60)
	for k in 3:
		var s := _atlas(key, from, 0.9 + k * 0.25, 2 + k, 12, 0.34)
		var t := _tw()
		t.tween_property(s, "position", to, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_ring(from.lerp(to, 0.3 * k), COL.water, 120.0, 0.3, 6.0, 0.3)
		await _w(0.07)
	await _w(0.16)
	hit.call()
	_sparks(tg + Vector2(0, 40), COL.water, 1.2, true, 40)
	_ring(Vector2(tg.x, ground_y), COL.water, 230.0, 0.4, 12.0, 0.3)
	shake.emit(4.0)
	hitstop.emit(0.04)
	await _w(0.24)


## 침식: 적 표면을 타고 흐르는 물줄기와 입자 (피해 없음, 방어 약화)
func _erosion(key: String, tg: Vector2, hit: Callable) -> void:
	_atlas(key, tg, 1.2, 0, 15, 0.6)
	for k in 5:
		var x := tg.x + randf_range(-90, 90)
		var top := tg.y - 150 + randf_range(-20, 20)
		var pts := PackedVector2Array([Vector2(x, top), Vector2(x + randf_range(-14, 14), top + 90), Vector2(x + randf_range(-20, 20), top + 200)])
		_line(pts, Color(0.4, 0.75, 1.0, 0.8), 10.0, 0.5)
		await _w(0.05)
	hit.call()
	_sparks(tg + Vector2(0, 60), COL.water, 0.6, false, 24)
	tint.emit(COL.water, 0.12, 0.3)
	await _w(0.3)


## 대지 방벽: 암석이 솟아오르고 방어막이 선다
func _wall(_key: String, sp: Vector2, hit: Callable) -> void:
	var gp := Vector2(sp.x + 110, ground_y)
	_cracks(gp, COL.earth, 4, 120.0)
	await _w(0.1)
	_rocks(gp, COL.earth, 6, 90.0, 230.0, 0.5)
	shake.emit(4.0)
	await _w(0.16)
	hit.call()
	_dome(Vector2(sp.x, ground_y), COL.earth, 190.0, 0.6)
	_sparks(gp, COL.earth, 0.7, true, 22)
	await _w(0.36)


## 바위 충격: 지면 균열이 적에게 달려가 암석이 치받는다
func _rock(key: String, tg: Vector2, hit: Callable) -> void:
	var gp := Vector2(tg.x, ground_y)
	_cracks(gp + Vector2(-190, 0), COL.earth, 5, 240.0)
	shake.emit(3.0)
	await _w(0.2)
	_rocks(gp, COL.earth, 5, 110.0, 260.0, 0.22)
	await _w(0.1)
	hit.call()
	_atlas(key, tg + Vector2(0, 30), 1.3, 6, 15, 0.36)
	_ring(gp, COL.earth, 240.0, 0.35, 12.0, 0.3)
	_sparks(tg + Vector2(0, 70), COL.earth, 1.2, true, 34)
	shake.emit(8.0)
	hitstop.emit(0.07)
	await _w(0.3)


## 돌풍: 공기가 응축됐다가 한 번에 밀어닥친다
func _gust(key: String, o: Vector2, tg: Vector2, hit: Callable) -> void:
	await _charge(key, o, COL.wind, 0.16, 0.5)
	for k in 4:
		var y := o.y + (k - 1.5) * 34
		_line(PackedVector2Array([Vector2(o.x, y), Vector2((o.x + tg.x) * 0.5, y + randf_range(-26, 26)), Vector2(tg.x + 60, y + randf_range(-10, 10))]), Color(0.6, 1.0, 0.9, 0.7), 14.0, 0.28)
	var s := _atlas(key, o, 1.0, 3, 13, 0.24, 0.0)
	_tw().tween_property(s, "position", tg, 0.2).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	await _w(0.2)
	hit.call()
	_ring(tg, COL.wind, 200.0, 0.3, 8.0)
	_sparks(tg, COL.wind, 0.9, false, 26)
	shake.emit(4.0)
	hitstop.emit(0.04)
	await _w(0.24)


## 폭풍 칼날: 날카로운 초승달 궤적 3연참
func _blade(key: String, _o: Vector2, tg: Vector2, hit: Callable) -> void:
	for k in 3:
		var a := -0.9 + k * 0.9
		var d := Vector2(cos(a), sin(a)) * 190.0
		var pts := PackedVector2Array([tg - d, tg + Vector2(-d.y, d.x) * 0.22, tg + d])
		_line(pts, Color(0.85, 1.0, 0.95, 0.95), 20.0, 0.22)
		_atlas(key, tg, 0.9, 6 + k * 2, 13, 0.2, a)
		shake.emit(2.5)
		if k == 1:
			hit.call()
			hitstop.emit(0.05)
		await _w(0.1)
	_sparks(tg, COL.wind, 1.0, false, 26)
	_ring(tg, COL.wind, 150.0, 0.25, 5.0)
	await _w(0.22)


## 빛의 회복: 황금빛 기둥 + 위로 오르는 회복 입자
func _heal(key: String, sp: Vector2, hit: Callable) -> void:
	var gp := Vector2(sp.x, ground_y)
	_ring(gp, COL.light, 150.0, 0.4, 6.0, 0.3)
	_pillar(gp, COL.light, 190.0, 520.0, 0.75)
	_atlas(key, sp, 1.3, 0, 15, 0.65)
	await _w(0.22)
	hit.call()
	_sparks(gp + Vector2(0, -40), Color(1.0, 0.95, 0.6), 0.7, true, 40)
	tint.emit(COL.light, 0.1, 0.4)
	await _w(0.4)


## 정화: 자신에게서 퍼지는 빛의 파동이 적까지 닿아 암흑을 태운다
func _purify(key: String, sp: Vector2, tg: Vector2, hit: Callable) -> void:
	_atlas(key, sp, 1.1, 0, 10, 0.4)
	for k in 3:
		_ring(sp, Color(1.0, 0.97, 0.8), 260.0 + k * 240.0, 0.45, 9.0)
		await _w(0.08)
	await _w(0.06)
	hit.call()
	_pillar(Vector2(tg.x, ground_y), Color(1.0, 0.98, 0.85), 120.0, 480.0, 0.4)
	_ring(tg, COL.light, 170.0, 0.3, 8.0)
	_sparks(tg, COL.light, 0.9, true, 30)
	flash.emit(Color(1, 1, 0.9), 0.22)
	shake.emit(3.0)
	hitstop.emit(0.04)
	await _w(0.3)


## 암흑 표식: 적에게 각인되는 저주 문양 (피해 없음)
func _mark(key: String, tg: Vector2, hit: Callable) -> void:
	tint.emit(COL.dark, 0.2, 0.5)
	_sigil(tg, Color(0.75, 0.5, 1.0, 0.95), 120.0, 0.7)
	_atlas(key, tg, 1.0, 0, 15, 0.6)
	await _w(0.26)
	hit.call()
	_ring(tg, COL.dark, 40.0, 0.25, 14.0)
	_sparks(tg, COL.dark, 0.5, false, 18)
	await _w(0.36)


## 그림자 탄환: 직선으로 꽂히는 보라색 탄환 + 명중
func _bolt(key: String, o: Vector2, tg: Vector2, hit: Callable) -> void:
	await _charge(key, o, COL.dark, 0.14, 0.4)
	_line(PackedVector2Array([o, tg]), Color(0.7, 0.45, 1.0, 0.5), 8.0, 0.2, false)
	await _projectile(key, o, tg, COL.dark, 0.16, 0.7, 0.0)
	hit.call()
	_boom(key, tg, COL.dark, 1.0, 5.0)
	_sigil(tg, Color(0.7, 0.45, 1.0, 0.6), 70.0, 0.3)
	await _w(0.26)


func _basic_guard(sp: Vector2, hit: Callable) -> void:
	hit.call()
	_dome(Vector2(sp.x, ground_y), Color(0.55, 0.75, 1.0), 150.0, 0.45)
	await _w(0.3)


# ================================================================ 융합 마법 6종 (더 크고 길다)

## 화염 폭풍: 적을 삼키는 거대한 불꽃 회오리
func _firestorm(key: String, o: Vector2, tg: Vector2, hit: Callable) -> void:
	tint.emit(COL.fire, 0.28, 0.9)
	await _charge(key, o, COL.fire, 0.22, 0.7)
	var gp := Vector2(tg.x, ground_y)
	for k in 7:
		var y := lerpf(0.0, -420.0, k / 6.0)
		var s := _atlas(key, gp + Vector2(sin(k * 1.3) * 40.0, y), 0.9 + k * 0.22, k % 6, 15, 0.7, k * 0.8)
		_tw().tween_property(s, "rotation", k * 0.8 + 6.0, 0.7)
		_ring(gp + Vector2(0, y), Color(1.0, 0.55, 0.2, 0.8), 90.0 + k * 34.0, 0.5, 7.0, 0.32)
		shake.emit(3.0)
		await _w(0.05)
	hit.call()
	_sparks(tg, COL.fire, 1.8, true, 60)
	_sparks(tg, COL.wind, 1.0, true, 26)
	shake.emit(12.0)
	flash.emit(COL.fire, 0.35)
	hitstop.emit(0.09)
	await _w(0.5)


## 집중 화염: 고밀도 화염 광선
func _focused_flame(key: String, o: Vector2, tg: Vector2, hit: Callable) -> void:
	tint.emit(Color(1.0, 0.7, 0.3), 0.25, 0.8)
	await _charge(key, o, Color(1.0, 0.8, 0.4), 0.3, 0.8)
	var far := tg + (tg - o).normalized() * 500.0
	var l1 := _line(PackedVector2Array([o, far]), Color(1.0, 0.5, 0.15, 0.9), 70.0, 0.55, false)
	var l2 := _line(PackedVector2Array([o, far]), Color(1.0, 0.97, 0.8, 1.0), 24.0, 0.55, false)
	l1.width = 4.0
	l2.width = 2.0
	_tw().tween_property(l1, "width", 70.0, 0.08)
	_tw().tween_property(l2, "width", 24.0, 0.08)
	_atlas(key, o, 1.0, 4, 15, 0.5, (tg - o).angle())
	hit.call()
	for k in 4:
		_atlas(key, tg, 1.2 + k * 0.15, 8, 15, 0.22)
		_ring(tg, Color(1.0, 0.75, 0.35), 150.0 + k * 30.0, 0.22, 8.0)
		_sparks(tg, COL.fire, 1.0, false, 20)
		shake.emit(8.0)
		await _w(0.09)
	flash.emit(Color(1, 0.85, 0.6), 0.3)
	hitstop.emit(0.08)
	await _w(0.36)


## 침식 붕괴: 물이 스며든 뒤 암석이 무너져 내린다
func _erosion_break(key: String, tg: Vector2, hit: Callable) -> void:
	tint.emit(COL.water, 0.22, 0.9)
	var gp := Vector2(tg.x, ground_y)
	_atlas(key, tg, 1.5, 0, 9, 0.4)
	for k in 6:
		var x := tg.x + randf_range(-120, 120)
		_line(PackedVector2Array([Vector2(x, tg.y - 190), Vector2(x + randf_range(-16, 16), tg.y), Vector2(x, gp.y)]), Color(0.4, 0.75, 1.0, 0.85), 12.0, 0.4)
	_ring(gp, COL.water, 220.0, 0.4, 8.0, 0.3)
	await _w(0.38)
	_cracks(gp, COL.earth, 7, 260.0)
	_rocks(gp, COL.earth, 8, 170.0, 330.0, 0.3)
	shake.emit(6.0)
	await _w(0.16)
	hit.call()
	_atlas(key, tg, 2.0, 8, 15, 0.4)
	_ring(gp, COL.earth, 340.0, 0.4, 16.0, 0.3)
	_sparks(tg, COL.earth, 1.6, true, 44)
	_sparks(tg, COL.water, 1.2, true, 34)
	shake.emit(13.0)
	flash.emit(COL.water, 0.28)
	hitstop.emit(0.09)
	await _w(0.44)


## 흑염: 검은 불꽃 구체가 보라색 에너지와 함께 터진다
func _black_flame(key: String, o: Vector2, tg: Vector2, hit: Callable) -> void:
	tint.emit(Color(0.25, 0.05, 0.4), 0.42, 1.0)
	await _charge(key, o, COL.dark, 0.26, 0.7)
	await _projectile(key, o, tg, COL.dark, 0.3, 1.25, -110.0)
	hit.call()
	_sigil(tg, Color(0.8, 0.5, 1.0, 0.9), 170.0, 0.7)
	for k in 3:
		_atlas(key, tg + Vector2(randf_range(-50, 50), randf_range(-60, 40)), 1.5 + k * 0.3, 7, 15, 0.4)
		_ring(tg, Color(0.7, 0.35, 1.0), 200.0 + k * 70.0, 0.4, 12.0)
		_sparks(tg, COL.dark, 1.4, true, 30)
		_sparks(tg, COL.fire, 0.8, true, 16)
		shake.emit(10.0)
		await _w(0.1)
	flash.emit(Color(0.7, 0.4, 1.0), 0.3)
	hitstop.emit(0.09)
	await _w(0.4)


## 대폭발: 길게 응축한 뒤 화면을 덮는 폭발
func _inferno(key: String, o: Vector2, tg: Vector2, hit: Callable) -> void:
	tint.emit(Color(0.1, 0.02, 0.0), 0.5, 0.5)
	var r := Ring.new()
	r.position = tg
	r.col = Color(1.0, 0.6, 0.25)
	r.radius = 420.0
	r.width = 5.0
	r.material = _add
	add_child(r)
	var t := _tw()
	t.tween_property(r, "radius", 10.0, 0.44).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(r.queue_free)
	_atlas(key, o, 0.6, 0, 5, 0.4)
	var core := _atlas(key, tg, 0.3, 0, 6, 0.44)
	_tw().tween_property(core, "scale", Vector2(0.9, 0.9), 0.44)
	await _w(0.46)
	hit.call()
	tint.emit(Color(1.0, 0.5, 0.15), 0.4, 0.7)
	flash.emit(Color(1.0, 0.95, 0.8), 0.6)
	_atlas(key, tg, 3.4, 6, 15, 0.6)
	_atlas(key, tg + Vector2(-140, 40), 2.0, 8, 15, 0.5)
	_atlas(key, tg + Vector2(150, -30), 2.2, 7, 15, 0.55)
	for k in 3:
		_ring(Vector2(tg.x, ground_y), Color(1.0, 0.65, 0.3), 420.0 + k * 160.0, 0.5 + k * 0.1, 20.0, 0.32)
	_ring(tg, Color(1.0, 0.9, 0.7), 380.0, 0.4, 18.0)
	_sparks(tg, COL.fire, 2.2, true, 80)
	shake.emit(18.0)
	hitstop.emit(0.12)
	await _w(0.62)


## 성역: 암석 방벽이 둘러서고 황금빛 보호막과 회복의 빛이 내린다
func _sanctuary(key: String, sp: Vector2, hit: Callable) -> void:
	tint.emit(COL.light, 0.22, 1.0)
	var gp := Vector2(sp.x, ground_y)
	_cracks(gp, COL.earth, 6, 200.0)
	_rocks(gp + Vector2(-170, 0), COL.earth, 3, 40.0, 280.0, 0.7)
	_rocks(gp + Vector2(170, 0), COL.earth, 3, 40.0, 280.0, 0.7)
	shake.emit(6.0)
	await _w(0.3)
	_pillar(gp, COL.light, 300.0, 620.0, 0.8)
	_atlas(key, sp, 1.8, 0, 15, 0.7)
	await _w(0.16)
	hit.call()
	_dome(gp, Color(1.0, 0.88, 0.5), 260.0, 0.75)
	_ring(gp, COL.light, 320.0, 0.5, 10.0, 0.3)
	_sparks(gp + Vector2(0, -60), Color(1.0, 0.95, 0.6), 1.0, true, 50)
	flash.emit(COL.light, 0.25)
	await _w(0.6)
