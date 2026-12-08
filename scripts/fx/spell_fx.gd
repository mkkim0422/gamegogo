extends Node2D
## 마법 연출 레이어 (표시 전용). 판정 결과를 바꾸지 않으며, 명중 시점에 on_impact 콜백만 호출한다.
## 18종(기본 12 + 융합 6)이 각각 다른 구성: 응축 → 이동/발현 → 명중 → 잔상.
## v0.9 아틀라스(4×4, 가산 합성) + 절차적 도형(충격파 고리, 광선, 기둥, 칼날 궤적, 균열, 암석, 문양, 입자).
## cancel() 로 즉시 중단 가능 (스킵). 중단돼도 화면 수치는 호출 측이 이벤트 값으로 맞춘다.

signal shake(px: float)
signal flash(col: Color, strength: float)
signal hitstop(sec: float)
signal tint(col: Color, strength: float, sec: float)
signal camera(zoom: float, focus: Vector2, dur: float)
signal actor_light(who: String, col: Color, amount: float, dur: float)
signal cue(name: String)      # charge / release — 시전 동작·소리를 연출 시점에 맞춘다

const COL := {
	"fire": Color("#FF7A3C"), "water": Color("#5AA8F0"), "earth": Color("#C9A662"),
	"wind": Color("#7FE3C6"), "light": Color("#FFE08A"), "dark": Color("#B07CF5"),
}

var speed := 1.0
var quality := 2          # 2 높음 / 1 낮음 / 0 끔(도형·아틀라스 최소)
var profiles: Dictionary = {}
var ground_y := 560.0
var _cancel := false
## 마법 이펙트 크기 배율. 캐릭터 크기(actor_scale)와 독립이다.
var power_basic := 1.0
var power_fusion := 1.0
var _pw := 1.0
var hit_dx := -70.0           # 명중점: 적 중심에서 앞쪽으로 (적 크기에 맞춰 전투 화면이 넣는다)
var fallback_self := false   # 전용 연출이 없는 마법의 임시 연출 위치·색
var fallback_col := Color(1.0, 0.9, 0.7)
var wall_dx := 250.0          # 방벽이 솟는 위치: 시전자 앞
## 교체 가능한 VFX 세트: 마법 id -> 폴더(00.png.. + profile.json). presentation.json 이 채운다.
var vfx_dirs: Dictionary = {"fireball": "res://assets/renewal/fx/fireball"}
var vfx_mode: Dictionary = {"fireball": "bespoke"}
var _sets: Dictionary = {}
var _add: CanvasItemMaterial
var _atlas_cache := {}
var _dot: GradientTexture2D
## 개발용 타이밍 계측(P1-01). slice_capture 의 timing 모드에서만 연결한다. 비어 있으면 아무 일도 하지 않는다.
## probe.call(kind, info): kind = "path"(선택된 연출 경로) / "vfx"(화면 기준점) / "on_impact"(명중 콜백 호출)
var probe := Callable()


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


## 계측: 연출의 화면 기준점. ref=true 가 그 마법의 기준점(첫 번째만 쓴다), false 는 선행 박자(참고용).
func _tp(fn: String, point: String, ref := true) -> void:
	if probe.is_valid():
		probe.call("vfx", {"fn": fn, "point": point, "ref": ref})


## 트윈 끝에 붙일 계측 콜백. 계측이 꺼져 있으면 빈 Callable (트윈에 아무것도 붙이지 않는다).
func _tp_cb(fn: String, point: String, ref := true) -> Callable:
	return _tp.bind(fn, point, ref) if probe.is_valid() else Callable()


func cancel() -> void:
	_cancel = true
	_wall_node = null
	_hold_node = null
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
	release_hold()
	_pw = 1.0 if key == "guard" else (power_fusion if key.contains("_") else power_basic)
	var hit := func():
		if not _cancel and on_impact.is_valid():
			if probe.is_valid():
				probe.call("on_impact", {"key": key})
			on_impact.call()
	# 전용 프레임 세트가 등록된 마법은 그 프로파일대로 재생한다 (새 VFX 원본을 코드 수정 없이 끼우는 길)
	if String(vfx_mode.get(key, "")) == "generic" and quality > 0 and not _load_set(key).is_empty():
		if probe.is_valid():
			probe.call("path", {"key": key, "path": "generic", "dir": String(vfx_dirs.get(key, ""))})
		await _staged_generic(key, origin, target, self_pos, hit)
		return
	if probe.is_valid():
		probe.call("path", {"key": key, "path": "bespoke" if key in BESPOKE else "fallback", "dir": ""})
	match key:
		"fireball": await _fireball_v11(origin, target, hit)
		"flare": await _flare(key, origin, target, hit)
		"wave": await _wave(key, origin, target, hit)
		"erosion": await _erosion(key, target, hit)
		"wall": await _wall_v11(self_pos, hit)
		"rock": await _rock(key, target, hit)
		"gust": await _gust(key, origin, target, hit)
		"blade": await _blade_v11(origin, target, hit)
		"heal": await _heal_v11(self_pos, hit)
		"purify": await _purify(key, self_pos, target, hit)
		"mark": await _mark(key, target, hit)
		"bolt": await _bolt(key, origin, target, hit)
		"fire_wind": await _firestorm_v11(origin, target, hit)
		"wind_fire": await _focused_flame(key, origin, target, hit)
		"water_earth": await _erosion_break(key, target, hit)
		"dark_fire": await _black_flame(key, origin, target, hit)
		"fire_fire": await _inferno(key, origin, target, hit)
		"earth_light": await _sanctuary(key, self_pos, hit)
		"guard": await _basic_guard(self_pos, hit)
		_:
			# 전용 연출이 없는 마법(실험 중인 신규 융합 등): 임시 공통 연출
			var at := self_pos if fallback_self else target + Vector2(hit_dx, -16)
			cue.emit("charge")
			_gather(origin, fallback_col.lightened(0.2), 0.26, 18, 120.0)
			actor_light.emit("player", fallback_col.lightened(0.2), 0.8, 0.2)
			await _w(0.28)
			if _cancel:
				return
			cue.emit("release")
			_tp("play:fallback", "burst_start")
			hit.call()
			_glow_burst(at, fallback_col, 460.0, 0.5, 0.45)
			_ring(at, fallback_col.lightened(0.4), 180.0, 0.3, 7.0)
			_sparks(at, fallback_col.lightened(0.2), 1.0, fallback_self, 26)
			if not fallback_self:
				shake.emit(5.0)
				hitstop.emit(0.05)
			actor_light.emit("player", fallback_col, 0.0, 0.3)
			await _w(0.3)


# ================================================================ 기본 도형

func _atlas(key: String, pos: Vector2, scl: float, from := 0, to := 15, dur := 0.5, rot := 0.0) -> Sprite2D:
	scl *= _pw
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
	r_to *= _pw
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
func _rocks(pos: Vector2, col: Color, n: int, spread: float, h: float, hold := 0.3, on_up := Callable()) -> void:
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
		if k == 0 and on_up.is_valid():
			t.tween_callback(on_up)      # 계측 전용: 첫 암석이 다 솟은 시점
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
	if quality == 0:
		return
	var g := _glow(pos + Vector2(0, -r * 0.5), col, r * 0.7, 0.0, 1.15)
	var tg := _tw()
	tg.tween_property(g, "modulate:a", 0.42, dur * 0.2)
	tg.parallel().tween_property(g, "scale", Vector2(r * 1.25 / 64.0, r * 1.45 / 64.0), dur * 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tg.tween_interval(dur * 0.3)
	tg.tween_property(g, "modulate:a", 0.0, dur * 0.4)
	tg.tween_callback(g.queue_free)
	var d := Dome.new()
	d.col = Color(col.r, col.g, col.b, 0.45)
	d.r = r
	d.position = pos
	d.material = _add
	d.scale = Vector2(0.4, 0.4)
	add_child(d)
	var t := _tw()
	t.tween_property(d, "scale", Vector2.ONE, dur * 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(dur * 0.3)
	t.tween_property(d, "modulate:a", 0.0, dur * 0.45)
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
func _projectile(key: String, from: Vector2, to: Vector2, col: Color, dur: float, scl := 0.8, arc := -60.0, on_arrive := Callable()) -> void:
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
	if on_arrive.is_valid():
		t.tween_callback(on_arrive)      # 계측 전용: 투사체가 목표에 닿은 시점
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


## 화염 폭발: 적 위치 중심의 범위형 폭발 (투사체 없음)
func _flare(key: String, _o: Vector2, tg: Vector2, hit: Callable) -> void:
	var gp := Vector2(tg.x, ground_y)
	_ring(gp, COL.fire, 30.0, 0.22, 4.0, 0.3)
	_sigil(gp + Vector2(0, -4), Color(1.0, 0.5, 0.2, 0.8), 150.0, 0.6, 0.3)
	await _w(0.24)
	hit.call()
	_tp("_flare", "explosion_start")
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
	# P1-01 타이밍 수정: 명중 표시(피해 숫자·HP)를 첫 물결이 적에게 닿는 순간(0.30초)에 맞춘다.
	# 이전에는 0.07초×3 + 0.16초를 차례로 기다렸고, 대기마다 프레임 단위로 올림되어
	# 첫 물결이 닿은 뒤 약 0.117초(60Hz 7프레임) 지나서야 숫자가 떴다 (captures/slice/timing/timing_before.json).
	var arrive := get_tree().create_timer(0.3 / speed)
	for k in 3:
		var s := _atlas(key, from, 0.9 + k * 0.25, 2 + k, 12, 0.34)
		var t := _tw()
		t.tween_property(s, "position", to, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		if k == 0 and probe.is_valid():
			t.tween_callback(_tp_cb("_wave", "first_wave_contact"))
		_ring(from.lerp(to, 0.3 * k), COL.water, 120.0, 0.3, 6.0, 0.3)
		await _w(0.07)
	if not _cancel and arrive.time_left > 0.0:
		await arrive.timeout
	hit.call()
	_tp("_wave", "splash_start", false)
	_sparks(tg + Vector2(0, 40), COL.water, 1.2, true, 40)
	_ring(Vector2(tg.x, ground_y), COL.water, 230.0, 0.4, 12.0, 0.3)
	shake.emit(4.0)
	hitstop.emit(0.04)
	await _w(0.31)      # 명중을 0.07초 당긴 만큼 뒤를 늘려 연출 전체 길이(0.61초)는 그대로 둔다


## 침식: 적 표면을 타고 흐르는 물줄기와 입자 (피해 없음, 방어 약화)
func _erosion(key: String, tg: Vector2, hit: Callable) -> void:
	_tp("_erosion", "water_flow_start", false)
	_atlas(key, tg, 1.2, 0, 15, 0.6)
	for k in 5:
		var x := tg.x + randf_range(-90, 90)
		var top := tg.y - 150 + randf_range(-20, 20)
		var pts := PackedVector2Array([Vector2(x, top), Vector2(x + randf_range(-14, 14), top + 90), Vector2(x + randf_range(-20, 20), top + 200)])
		_line(pts, Color(0.4, 0.75, 1.0, 0.8), 10.0, 0.5)
		await _w(0.05)
	hit.call()
	_tp("_erosion", "splash_start")
	_sparks(tg + Vector2(0, 60), COL.water, 0.6, false, 24)
	tint.emit(COL.water, 0.12, 0.3)
	await _w(0.3)



## 바위 충격: 지면 균열이 적에게 달려가 암석이 치받는다
func _rock(key: String, tg: Vector2, hit: Callable) -> void:
	var gp := Vector2(tg.x, ground_y)
	_cracks(gp + Vector2(-190, 0), COL.earth, 5, 240.0)
	shake.emit(3.0)
	await _w(0.2)
	_tp("_rock", "rocks_emerge_start", false)
	_rocks(gp, COL.earth, 5, 110.0, 260.0, 0.22, _tp_cb("_rock", "first_rock_full_height"))
	await _w(0.1)
	hit.call()
	_tp("_rock", "impact_burst_start", false)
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
	var tgs := _tw()
	tgs.tween_property(s, "position", tg, 0.2).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	if probe.is_valid():
		tgs.tween_callback(_tp_cb("_gust", "gust_front_contact"))
	await _w(0.2)
	hit.call()
	_ring(tg, COL.wind, 200.0, 0.3, 8.0)
	_sparks(tg, COL.wind, 0.9, false, 26)
	shake.emit(4.0)
	hitstop.emit(0.04)
	await _w(0.24)




## 정화: 자신에게서 퍼지는 빛의 파동이 적까지 닿아 암흑을 태운다
func _purify(key: String, sp: Vector2, tg: Vector2, hit: Callable) -> void:
	_atlas(key, sp, 1.1, 0, 10, 0.4)
	for k in 3:
		_ring(sp, Color(1.0, 0.97, 0.8), 260.0 + k * 240.0, 0.45, 9.0)
		await _w(0.08)
	await _w(0.06)
	hit.call()
	_tp("_purify", "target_pillar_start")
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
	_tp("_mark", "sigil_start", false)
	_sigil(tg, Color(0.75, 0.5, 1.0, 0.95), 120.0, 0.7)
	_atlas(key, tg, 1.0, 0, 15, 0.6)
	await _w(0.26)
	hit.call()
	_tp("_mark", "seal_burst_start")
	_ring(tg, COL.dark, 40.0, 0.25, 14.0)
	_sparks(tg, COL.dark, 0.5, false, 18)
	await _w(0.36)


## 그림자 탄환: 직선으로 꽂히는 보라색 탄환 + 명중
func _bolt(key: String, o: Vector2, tg: Vector2, hit: Callable) -> void:
	await _charge(key, o, COL.dark, 0.14, 0.4)
	_line(PackedVector2Array([o, tg]), Color(0.7, 0.45, 1.0, 0.5), 8.0, 0.2, false)
	await _projectile(key, o, tg, COL.dark, 0.16, 0.7, 0.0, _tp_cb("_bolt", "projectile_contact"))
	hit.call()
	_boom(key, tg, COL.dark, 1.0, 5.0)
	_sigil(tg, Color(0.7, 0.45, 1.0, 0.6), 70.0, 0.3)
	await _w(0.26)


func _basic_guard(sp: Vector2, hit: Callable) -> void:
	hit.call()
	_dome(Vector2(sp.x, ground_y), Color(0.55, 0.75, 1.0), 150.0, 0.45)
	await _w(0.3)


# ================================================================ 융합 마법 6종 (더 크고 길다)


## 집중 화염: 고밀도 화염 광선
func _focused_flame(key: String, o: Vector2, tg: Vector2, hit: Callable) -> void:
	tint.emit(Color(1.0, 0.7, 0.3), 0.25, 0.8)
	await _charge(key, o, Color(1.0, 0.8, 0.4), 0.3, 0.8)
	var far := tg + (tg - o).normalized() * 500.0
	_tp("_focused_flame", "beam_start")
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
	_tp("_erosion_break", "water_seep_start", false)
	_atlas(key, tg, 1.5, 0, 9, 0.4)
	for k in 6:
		var x := tg.x + randf_range(-120, 120)
		_line(PackedVector2Array([Vector2(x, tg.y - 190), Vector2(x + randf_range(-16, 16), tg.y), Vector2(x, gp.y)]), Color(0.4, 0.75, 1.0, 0.85), 12.0, 0.4)
	_ring(gp, COL.water, 220.0, 0.4, 8.0, 0.3)
	await _w(0.38)
	_cracks(gp, COL.earth, 7, 260.0)
	_tp("_erosion_break", "rocks_emerge_start", false)
	_rocks(gp, COL.earth, 8, 170.0, 330.0, 0.3, _tp_cb("_erosion_break", "first_rock_full_height"))
	shake.emit(6.0)
	await _w(0.16)
	hit.call()
	_tp("_erosion_break", "impact_burst_start", false)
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
	await _projectile(key, o, tg, COL.dark, 0.3, 1.25, -110.0, _tp_cb("_black_flame", "projectile_contact"))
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
	_tp("_inferno", "explosion_start")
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
	_tp("_sanctuary", "rocks_emerge_start", false)
	_rocks(gp + Vector2(-170, 0), COL.earth, 3, 40.0, 280.0, 0.7)
	_rocks(gp + Vector2(170, 0), COL.earth, 3, 40.0, 280.0, 0.7)
	shake.emit(6.0)
	await _w(0.3)
	_tp("_sanctuary", "light_pillar_start", false)
	_pillar(gp, COL.light, 300.0, 620.0, 0.8)
	_atlas(key, sp, 1.8, 0, 15, 0.7)
	await _w(0.16)
	hit.call()
	_tp("_sanctuary", "dome_start")
	_dome(gp, Color(1.0, 0.88, 0.5), 260.0, 0.75)
	_ring(gp, COL.light, 320.0, 0.5, 10.0, 0.3)
	_sparks(gp + Vector2(0, -60), Color(1.0, 0.95, 0.6), 1.0, true, 50)
	flash.emit(COL.light, 0.25)
	await _w(0.6)


# ================================================================ v1.1 대표 전투 연출 (세로 단면)
# 화염구만 신규 독립 VFX(assets/renewal/fx/fireball, 12프레임: 응축 4 / 이동 3 / 명중 5).
# 폭풍 칼날·대지 방벽·빛의 회복·화염 폭풍은 같은 단계 구성(준비→발동→명중→복귀)과
# 카메라·조명·타격감을 적용했지만 그림은 임시(절차 도형, 화염구 프레임 재사용, 후보 프레임에서 잘라낸 암석)다.
# 여기서는 피해를 계산하지 않는다. hit 콜백이 확정된 이벤트를 화면에 반영할 뿐이다.

const STAGED := ["fireball", "blade", "wall", "heal", "fire_wind"]
## play() 의 match 에 전용 연출 분기가 있는 마법 (계측의 경로 표시용. 연출 선택에는 쓰지 않는다)
const BESPOKE := ["fireball", "flare", "wave", "erosion", "wall", "rock", "gust", "blade", "heal", "purify", "mark", "bolt",
	"fire_wind", "wind_fire", "water_earth", "dark_fire", "fire_fire", "earth_light", "guard"]
const FB_DIR := "res://assets/renewal/fx/fireball/"
const FB_SIZE := 448.0
const CAM_HOME := Vector2(960, 330)

var _fb: Array = []
var _fb_profile: Dictionary = {}
var _soft: GradientTexture2D
var _beam: GradientTexture2D
var _rock_tex: Texture2D
var _wall_node: Node2D
var _hold_node: Node2D


## 두 프레임을 겹쳐 넘기는 플립북 (프레임 수가 적어도 뚝뚝 끊기지 않게)
class FlipBook extends Node2D:
	var frames: Array = []
	var t := 0.0
	var a: Sprite2D
	var b: Sprite2D
	var blend := 0.45       # 프레임 끝부분에서 다음 프레임이 겹쳐 들어오는 구간
	var glow: Sprite2D      # 같은 그림의 가산 합성 겹 (불의 심지가 번져 보이게)
	func _init() -> void:
		a = Sprite2D.new()
		b = Sprite2D.new()
		add_child(a)
		add_child(b)
	func set_pivot(pivot: Vector2, size: float) -> void:
		var off := Vector2(size, size) * 0.5 - pivot
		a.offset = off
		b.offset = off
	func _process(_d: float) -> void:
		if frames.is_empty():
			return
		var f := clampf(t, 0.0, 0.9999) * frames.size()
		var i := int(f)
		var frac := f - i
		a.texture = frames[i]
		if glow != null:
			glow.texture = a.texture
			glow.offset = a.offset
		if i + 1 < frames.size() and frac > 1.0 - blend:
			b.texture = frames[i + 1]
			b.visible = true
			var k := (frac - (1.0 - blend)) / blend
			b.modulate.a = k
			a.modulate.a = 1.0 - k * 0.6
		else:
			b.visible = false
			a.modulate.a = 1.0


func _soft_tex() -> Texture2D:
	if _soft == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0)])
		_soft = GradientTexture2D.new()
		_soft.gradient = g
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 128
		_soft.height = 128
	return _soft


func _beam_tex() -> Texture2D:
	if _beam == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		_beam = GradientTexture2D.new()
		_beam.gradient = g
		_beam.fill_from = Vector2(0, 0.5)
		_beam.fill_to = Vector2(1, 0.5)
		_beam.width = 64
		_beam.height = 8
	return _beam


func _load_staged() -> void:
	if not _fb.is_empty():
		return
	var st := _load_set("fireball")
	_fb = st.get("frames", [])
	_fb_profile = st.get("profile", {})
	var rp := "res://assets/renewal/fx/wall/rock_wall_temp.png"
	_rock_tex = load(rp) if ResourceLoader.exists(rp) else null


func _fb_phase(name_: String) -> Dictionary:
	for p in _fb_profile.get("phases", []):
		if p["name"] == name_:
			return p
	return {}


func _fb_frames(ph: Dictionary) -> Array:
	var out: Array = []
	for i in ph.get("frames", []):
		out.append(_fb[int(i)])
	return out


func _fb_pivot(ph: Dictionary) -> Vector2:
	var pv: Array = ph.get("pivot", [224, 224])
	return Vector2(float(pv[0]), float(pv[1]))


## 첫 사용 순간의 끊김 방지: 전투 시작 때 효과 그림·재질을 한 번 그려 GPU에 올려 둔다.
func warm_up() -> void:
	_load_staged()
	var holder := Node2D.new()
	holder.position = Vector2(-4000, -4000)
	holder.modulate = Color(1, 1, 1, 0.02)
	add_child(holder)
	var texes: Array = _fb.duplicate()
	texes.append_array([_soft_tex(), _beam_tex(), _dot_tex(), _rock_tex])
	for key in profiles.keys():
		var path: String = profiles[key].get("atlas", "")
		if path != "" and not _atlas_cache.has(path):
			_atlas_cache[path] = load(path) if ResourceLoader.exists(path) else null
		texes.append(_atlas_cache.get(path))
	for tx in texes:
		if tx == null:
			continue
		for add in [false, true]:
			var s := Sprite2D.new()
			s.texture = tx
			s.scale = Vector2(0.05, 0.05)
			if add:
				s.material = _add
			holder.add_child(s)
	var p := CPUParticles2D.new()
	p.texture = _dot_tex()
	p.material = _add
	p.amount = 4
	p.emitting = true
	holder.add_child(p)
	var ln := Line2D.new()
	ln.points = PackedVector2Array([Vector2.ZERO, Vector2(8, 0)])
	ln.material = _add
	holder.add_child(ln)
	var r := Ring.new()
	holder.add_child(r)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(holder):
		holder.queue_free()


func _book(frames: Array, pivot: Vector2, pos: Vector2, scl: float, additive_glow := true) -> FlipBook:
	var fb := FlipBook.new()
	fb.frames = frames
	fb.set_pivot(pivot, FB_SIZE)
	fb.position = pos
	fb.scale = Vector2(scl, scl)
	fb.a.scale = Vector2(_pw, _pw)
	fb.b.scale = Vector2(_pw, _pw)
	add_child(fb)
	if additive_glow and quality > 0:
		var g := Sprite2D.new()
		g.material = _add
		g.modulate = Color(1.0, 0.75, 0.45, 0.4)
		g.scale = Vector2(1.06, 1.06) * _pw
		fb.add_child(g)
		fb.glow = g
	return fb


## 부드러운 빛 덩어리 (가산). 바닥·배경을 물들이는 조명 역할.
func _glow(pos: Vector2, col: Color, radius: float, alpha: float, squash := 1.0) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = _soft_tex()
	s.material = _add
	s.position = pos
	s.modulate = Color(col.r, col.g, col.b, alpha)
	s.scale = Vector2(radius / 64.0, radius / 64.0 * squash)
	add_child(s)
	return s


func _glow_burst(pos: Vector2, col: Color, radius: float, alpha: float, dur: float, squash := 1.0) -> void:
	if quality == 0:
		return
	radius *= _pw
	var s := _glow(pos, col, radius * 0.5, alpha, squash)
	var t := _tw()
	t.tween_property(s, "scale", Vector2(radius / 64.0, radius / 64.0 * squash), dur * 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(s, "modulate:a", 0.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(s.queue_free)


## 한 점으로 빨려 드는 불티 (응축)
func _gather(pos: Vector2, col: Color, dur: float, n := 22, radius := 150.0) -> void:
	if quality == 0:
		return
	var p := CPUParticles2D.new()
	p.position = pos
	p.amount = n if quality == 2 else n / 2
	p.lifetime = maxf(0.2, dur * 0.8)
	p.one_shot = true
	p.explosiveness = 0.2
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
	p.emission_sphere_radius = radius
	p.gravity = Vector2.ZERO
	p.radial_accel_min = -radius * 9.0
	p.radial_accel_max = -radius * 6.0
	p.tangential_accel_min = 180.0
	p.tangential_accel_max = 320.0
	p.texture = _dot_tex()
	p.scale_amount_min = 0.2
	p.scale_amount_max = 0.5
	p.color = col
	p.material = _add
	p.speed_scale = speed
	add_child(p)
	p.emitting = true
	get_tree().create_timer((dur + 0.4) / speed).timeout.connect(p.queue_free)


## 피어오르는 연기 (일반 합성, 어두운 색)
func _smoke(pos: Vector2, n := 7, spread := 90.0, rise := 120.0, dur := 0.9, col := Color(0.16, 0.12, 0.12, 0.55)) -> void:
	if quality < 2:
		return
	for k in n:
		var s := Sprite2D.new()
		s.texture = _soft_tex()
		s.position = pos + Vector2(randf_range(-spread, spread), randf_range(-20, 20))
		s.modulate = col
		var s0 := randf_range(0.5, 0.9)
		s.scale = Vector2(s0, s0)
		add_child(s)
		var t := _tw()
		t.set_parallel()
		t.tween_property(s, "position", s.position + Vector2(randf_range(-40, 40), -rise * randf_range(0.6, 1.3)), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(s, "scale", Vector2(s0 * 2.2, s0 * 2.2), dur)
		t.tween_property(s, "modulate:a", 0.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.chain().tween_callback(s.queue_free)


func _cam_home(dur := 0.3) -> void:
	camera.emit(1.0, CAM_HOME, dur)


# ---------------------------------------------------------------- 화염구 (신규 VFX)

## 손끝에서 응축 → 직선에 가까운 호로 비행 → 적의 명중점에서 폭발 → 바닥에 남는 불 고리
func _fireball_v11(o: Vector2, tg: Vector2, hit: Callable) -> void:
	_load_staged()
	var fire: Color = COL.fire
	var ph_c := _fb_phase("charge")
	var ph_t := _fb_phase("travel")
	var ph_i := _fb_phase("impact")
	var dur_c := 0.38
	var dur_t := 0.2
	var hp := tg + Vector2(hit_dx, -16)                       # 명중점: 몸통 앞쪽
	var gp := Vector2(hp.x + 30.0, ground_y - 26.0)        # 명중 뒤 바닥으로 내려앉는 지점

	# 1) 응축: 화면이 살짝 어두워지고 손끝의 불빛이 시전자를 비춘다
	camera.emit(1.03, o.lerp(hp, 0.3) + Vector2(0, 40), 0.34)
	tint.emit(Color(0.02, 0.0, 0.06), 0.36, 1.05)
	actor_light.emit("player", Color(1.0, 0.62, 0.3), 1.0, 0.3)
	cue.emit("charge")
	var book := _book(_fb_frames(ph_c), _fb_pivot(ph_c), o, 0.42)
	var gl := _glow(o, fire, 40.0, 0.0)
	_gather(o, Color(1.0, 0.7, 0.3), dur_c, 26, 140.0)
	var t := _tw()
	t.set_parallel()
	t.tween_property(book, "t", 1.0, dur_c)
	t.tween_property(book, "scale", Vector2(0.72, 0.72), dur_c).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(book, "rotation", 0.55, dur_c)
	t.tween_property(gl, "scale", Vector2(3.4, 3.4), dur_c)
	t.tween_property(gl, "modulate:a", 0.6, dur_c)
	await _w(dur_c)
	if _cancel:
		return

	# 2) 발사: 시전 동작과 같은 순간에 출발
	cue.emit("release")
	book.frames = _fb_frames(ph_t)
	book.set_pivot(_fb_pivot(ph_t), FB_SIZE)
	book.t = 0.0
	book.scale = Vector2(0.86, 0.86)
	var trail := Line2D.new()
	trail.width = 54.0
	trail.material = _add
	var wc := Curve.new()
	wc.add_point(Vector2(0, 0.0))
	wc.add_point(Vector2(1, 1.0))
	trail.width_curve = wc
	var gr := Gradient.new()
	gr.set_color(0, Color(1.0, 0.35, 0.1, 0.0))
	gr.set_color(1, Color(1.0, 0.75, 0.35, 0.7))
	trail.gradient = gr
	add_child(trail)
	move_child(trail, book.get_index())
	var embers := CPUParticles2D.new()
	if quality > 0:
		embers.amount = 36 if quality == 2 else 14
		embers.lifetime = 0.45
		embers.local_coords = false
		embers.direction = Vector2(-1, 0)
		embers.spread = 35.0
		embers.initial_velocity_min = 40.0
		embers.initial_velocity_max = 200.0
		embers.gravity = Vector2(0, 240)
		embers.texture = _dot_tex()
		embers.scale_amount_min = 0.18
		embers.scale_amount_max = 0.5
		embers.color = Color(1.0, 0.65, 0.25)
		embers.material = _add
		embers.speed_scale = speed
		book.add_child(embers)
	var mid := (o + hp) * 0.5 + Vector2(0, -44)
	var prev := [o]
	var step := func(v: float):
		var p := o.lerp(mid, v).lerp(mid.lerp(hp, v), v)
		if is_instance_valid(book):
			book.rotation = (p - prev[0]).angle() if p.distance_to(prev[0]) > 0.5 else book.rotation
			book.position = p
			book.t = v
		if is_instance_valid(gl):
			gl.position = p
		if is_instance_valid(trail):
			trail.add_point(p)
			if trail.get_point_count() > 10:
				trail.remove_point(0)
		prev[0] = p
		if v >= 1.0:
			_tp("_fireball_v11", "projectile_contact")
	book.rotation = (mid - o).angle()
	var t2 := _tw()
	t2.tween_method(step, 0.0, 1.0, dur_t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	camera.emit(1.035, hp + Vector2(-120, 30), dur_t)
	actor_light.emit("player", Color(1.0, 0.62, 0.3), 0.0, dur_t)
	actor_light.emit("enemy", Color(1.0, 0.6, 0.28), 0.9, dur_t)
	await _w(dur_t)
	if _cancel:
		return

	# 3) 명중: 확정된 이벤트를 화면에 반영 → 폭발 → 바닥 불 고리 → 잔불
	hit.call()
	_tp("_fireball_v11", "impact_burst_start", false)
	if is_instance_valid(trail):
		var tf := _tw()
		tf.tween_property(trail, "modulate:a", 0.0, 0.12)
		tf.tween_callback(trail.queue_free)
	if is_instance_valid(embers):
		embers.emitting = false
	var imp: Array = _fb_frames(ph_i)
	book.frames = imp.slice(0, 2)
	book.set_pivot(_fb_pivot(ph_i), FB_SIZE)
	book.t = 0.0
	book.rotation = 0.0
	book.position = hp
	book.scale = Vector2(0.95, 0.95)
	actor_light.emit("enemy", Color(1.0, 0.72, 0.4), 0.95, 0.0)
	actor_light.emit("enemy", Color(1.0, 0.5, 0.2), 0.0, 0.5)
	_glow_burst(hp, Color(1.0, 0.6, 0.25), 560.0, 0.55, 0.4)
	_glow_burst(Vector2(hp.x, ground_y), Color(1.0, 0.45, 0.15), 520.0, 0.6, 0.7, 0.22)
	_ring(hp, Color(1.0, 0.85, 0.6, 0.9), 210.0, 0.26, 7.0)
	_sparks(hp, Color(1.0, 0.7, 0.3), 1.25, false, 34)
	if is_instance_valid(gl):
		gl.queue_free()
	camera.emit(1.045, hp + Vector2(-60, 30), 0.07)
	shake.emit(4.0)
	flash.emit(fire, 0.1)
	hitstop.emit(0.055)
	var t3 := _tw()
	t3.set_parallel()
	t3.tween_property(book, "t", 1.0, 0.17)
	t3.tween_property(book, "scale", Vector2(1.5, 1.5), 0.17).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await _w(0.17)
	if _cancel:
		return
	book.frames = imp.slice(2)
	book.t = 0.0
	book.position = gp
	book.scale = Vector2(1.35, 1.35)
	_smoke(hp + Vector2(0, -20), 7, 80.0, 130.0, 0.9)
	var t4 := _tw()
	t4.set_parallel()
	t4.tween_property(book, "t", 1.0, 0.36)
	t4.tween_property(book, "scale", Vector2(1.55, 1.45), 0.36)
	t4.tween_property(book, "modulate:a", 0.0, 0.14).set_delay(0.24)
	t4.chain().tween_callback(book.queue_free)
	_cam_home(0.34)
	await _w(0.34)


# ---------------------------------------------------------------- 폭풍 칼날 (임시 그림: 절차 도형)

## 초승달 칼날 다각형 (바깥 날은 밝고 안쪽은 투명)
func _crescent(radius: float, thick: float, col: Color) -> Polygon2D:
	var poly := Polygon2D.new()
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var n := 16
	var amax := 1.2
	for k in n + 1:
		var a := lerpf(-amax, amax, k / float(n))
		pts.append(Vector2(cos(a), sin(a)) * radius)
		var edge := 1.0 - pow(absf(a) / amax, 3.0)
		cols.append(Color(0.92 + col.r * 0.08, 1.0, 0.97, 0.95 * edge))
	for k in n + 1:
		var a := lerpf(-amax, amax, k / float(n))
		var w := thick * (1.0 - pow(absf(a) / amax, 2.0))
		pts.append(Vector2(cos(a), sin(a)) * radius - Vector2(w, 0))
		cols.append(Color(col.r, col.g, col.b, 0.0))
	var quads: Array = []
	for k in n:
		quads.append(PackedInt32Array([k, k + 1, n + 2 + k, n + 1 + k]))
	poly.polygon = pts
	poly.vertex_colors = cols
	poly.polygons = quads
	poly.material = _add
	return poly


func _blade_v11(o: Vector2, tg: Vector2, hit: Callable) -> void:
	var wind: Color = COL.wind
	var hp := tg + Vector2(-50, -10)
	camera.emit(1.03, o.lerp(hp, 0.35) + Vector2(0, 40), 0.24)
	tint.emit(Color(0.0, 0.03, 0.05), 0.26, 0.8)
	actor_light.emit("player", wind.lightened(0.2), 0.7, 0.2)
	cue.emit("charge")
	_gather(o, wind.lightened(0.3), 0.24, 18, 120.0)
	var pre := _crescent(46.0, 26.0, wind)
	pre.position = o
	pre.scale = Vector2(0.2, 0.2)
	add_child(pre)
	var t := _tw()
	t.tween_property(pre, "scale", Vector2(1.0, 1.0), 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(pre, "rotation", -0.5, 0.24)
	await _w(0.24)
	if _cancel:
		return
	cue.emit("release")
	pre.queue_free()
	# 큰 칼날 하나가 날아간다
	var c := _crescent(120.0, 64.0, wind)
	c.position = o
	c.rotation = (hp - o).angle()
	c.scale = Vector2(0.6, 0.6)
	add_child(c)
	var gl := _glow(o, wind, 160.0, 0.35)
	var t2 := _tw()
	t2.set_parallel()
	t2.tween_property(c, "position", hp, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t2.tween_property(c, "scale", Vector2(1.15, 1.35), 0.16)
	t2.tween_property(gl, "position", hp, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if probe.is_valid():
		t2.chain().tween_callback(_tp_cb("_blade_v11", "projectile_contact"))
	_line(PackedVector2Array([o, o.lerp(hp, 0.5) + Vector2(0, -10), hp]), Color(0.8, 1.0, 0.95, 0.5), 22.0, 0.22)
	actor_light.emit("player", wind, 0.0, 0.16)
	actor_light.emit("enemy", wind.lightened(0.3), 0.8, 0.16)
	camera.emit(1.035, hp + Vector2(-100, 30), 0.16)
	await _w(0.16)
	if _cancel:
		return
	hit.call()
	c.queue_free()
	gl.queue_free()
	actor_light.emit("enemy", Color(0.85, 1.0, 0.95), 0.9, 0.0)
	actor_light.emit("enemy", wind, 0.0, 0.4)
	shake.emit(3.0)
	hitstop.emit(0.045)
	_glow_burst(hp, wind.lightened(0.2), 420.0, 0.6, 0.3)
	# 교차하는 세 번의 베기 자국 (표시일 뿐, 피해 판정은 1회)
	for k in 3:
		var a := -0.75 + k * 0.75
		var d := Vector2(cos(a), sin(a)) * 230.0
		_line(PackedVector2Array([hp - d, hp + Vector2(-d.y, d.x) * 0.16, hp + d]), Color(0.9, 1.0, 0.97, 0.95), 16.0, 0.2)
		var s := _crescent(150.0, 40.0, wind)
		s.position = hp
		s.rotation = a + PI * 0.5
		s.scale = Vector2(0.5, 1.2)
		add_child(s)
		var ts := _tw()
		ts.tween_property(s, "scale", Vector2(1.3, 1.3), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		ts.parallel().tween_property(s, "modulate:a", 0.0, 0.16)
		ts.tween_callback(s.queue_free)
		await _w(0.06)
	_sparks(hp, wind.lightened(0.3), 1.0, false, 26)
	_cam_home(0.28)
	await _w(0.3)


# ---------------------------------------------------------------- 대지 방벽 (임시 그림: 후보 프레임에서 잘라낸 암석)

func _wall_v11(sp: Vector2, hit: Callable) -> void:
	_load_staged()
	var earth: Color = COL.earth
	var gp := Vector2(sp.x + wall_dx, ground_y + 10.0)
	camera.emit(1.03, Vector2(sp.x + 190.0, ground_y - 170.0), 0.26)
	actor_light.emit("player", earth.lightened(0.2), 0.6, 0.2)
	cue.emit("charge")
	_cracks(gp, earth, 5, 150.0)
	_glow_burst(gp, earth, 360.0, 0.5, 0.6, 0.25)
	await _w(0.2)
	if _cancel:
		return
	cue.emit("release")
	_tp("_wall_v11", "wall_rise_start", false)
	clear_wall()
	if _rock_tex == null:
		_rocks(gp, earth, 6, 90.0, 230.0, 0.5, _tp_cb("_wall_v11", "wall_risen"))
	else:
		# 땅에서 솟는다: 잘라내기 영역 안에서 아래→위로 올라온다
		var clip := Control.new()
		var w := _rock_tex.get_width() * 1.75
		var h := _rock_tex.get_height() * 1.75
		clip.clip_contents = true
		clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.position = gp + Vector2(-w * 0.5, -h - 4.0)
		clip.size = Vector2(w, h + 4.0)
		var spr := Sprite2D.new()
		spr.texture = _rock_tex
		spr.centered = false
		spr.scale = Vector2(1.75, 1.75)
		spr.position = Vector2(0, h)
		clip.add_child(spr)
		var holder := Node2D.new()
		holder.add_child(clip)
		add_child(holder)
		_wall_node = holder
		var tr := _tw()
		tr.tween_property(spr, "position:y", -10.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if probe.is_valid():
			tr.tween_callback(_tp_cb("_wall_v11", "wall_risen"))      # 계측 전용: 방벽이 다 솟은 시점
		tr.tween_property(spr, "position:y", 4.0, 0.08)
	shake.emit(4.0)
	_sparks(gp, earth, 0.9, true, 24)
	_smoke(gp + Vector2(0, -10), 6, 90.0, 70.0, 0.8, Color(0.45, 0.38, 0.3, 0.5))
	await _w(0.18)
	if _cancel:
		return
	hit.call()
	_glow_burst(gp + Vector2(0, -150), earth.lightened(0.2), 380.0, 0.4, 0.5)
	actor_light.emit("player", earth, 0.0, 0.4)
	_cam_home(0.3)
	await _w(0.34)


## 방벽은 방어가 유지되는 동안(턴 끝까지) 서 있다가 무너진다.
func has_wall() -> bool:
	return _wall_node != null and is_instance_valid(_wall_node)


func pulse_wall() -> void:
	if not has_wall():
		return
	_wall_node.modulate = Color(1.8, 1.6, 1.2)
	create_tween().tween_property(_wall_node, "modulate", Color.WHITE, 0.25)


func crumble_wall() -> void:
	if not has_wall():
		return
	var n := _wall_node
	_wall_node = null
	_smoke(n.get_child(0).position + Vector2(120, 380), 5, 80.0, 60.0, 0.6, Color(0.45, 0.38, 0.3, 0.45))
	var t := create_tween()
	t.set_speed_scale(speed)
	t.tween_property(n, "position:y", 60.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(n, "modulate:a", 0.0, 0.3)
	t.tween_callback(n.queue_free)


func clear_wall() -> void:
	if has_wall():
		_wall_node.queue_free()
	_wall_node = null


# ---------------------------------------------------------------- 빛의 회복 (임시 그림: 절차 도형)

func _heal_v11(sp: Vector2, hit: Callable) -> void:
	var light: Color = COL.light
	var gp := Vector2(sp.x, ground_y)
	camera.emit(1.03, sp + Vector2(120, 30), 0.3)
	tint.emit(Color(0.03, 0.02, 0.0), 0.3, 1.1)
	cue.emit("charge")
	_tp("_heal_v11", "beam_start", false)
	_sigil(gp, light, 150.0, 1.0, 0.28)
	actor_light.emit("player", Color(1.0, 0.92, 0.6), 0.8, 0.3)
	# 위에서 내려오는 빛기둥
	var beam := Sprite2D.new()
	beam.texture = _beam_tex()
	beam.material = _add
	beam.modulate = Color(light.r, light.g, light.b, 0.0)
	beam.position = gp + Vector2(0, -330)
	beam.scale = Vector2(1.2, 86.0)
	add_child(beam)
	var tb := _tw()
	tb.tween_property(beam, "modulate:a", 0.75, 0.22)
	tb.parallel().tween_property(beam, "scale:x", 4.6, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tb.tween_interval(0.3)
	tb.tween_property(beam, "modulate:a", 0.0, 0.4)
	tb.parallel().tween_property(beam, "scale:x", 1.0, 0.4)
	tb.tween_callback(beam.queue_free)
	_glow_burst(gp, light, 480.0, 0.55, 0.9, 0.24)
	await _w(0.3)
	if _cancel:
		return
	cue.emit("release")
	_tp("_heal_v11", "helix_start", false)
	# 몸을 감아 오르는 두 줄기 빛
	for k in 2:
		var ln := Line2D.new()
		ln.width = 9.0
		ln.material = _add
		ln.default_color = Color(1.0, 0.95, 0.7, 0.9)
		var wc := Curve.new()
		wc.add_point(Vector2(0, 0.0))
		wc.add_point(Vector2(0.7, 1.0))
		wc.add_point(Vector2(1, 0.2))
		ln.width_curve = wc
		add_child(ln)
		var ph := k * PI
		var helix := func(v: float):
			if not is_instance_valid(ln):
				return
			var a := v * 9.0 + ph
			ln.add_point(gp + Vector2(cos(a) * (120.0 - v * 40.0), -v * 470.0 + sin(a) * 22.0))
			if ln.get_point_count() > 16:
				ln.remove_point(0)
		var th := _tw()
		th.tween_method(helix, 0.0, 1.0, 0.5)
		th.tween_property(ln, "modulate:a", 0.0, 0.2)
		th.tween_callback(ln.queue_free)
	await _w(0.22)
	if _cancel:
		return
	hit.call()
	_tp("_heal_v11", "heal_burst_start")
	actor_light.emit("player", Color(1.0, 0.97, 0.75), 1.3, 0.0)
	actor_light.emit("player", light, 0.0, 0.6)
	_glow_burst(sp, Color(1.0, 0.95, 0.7), 420.0, 0.6, 0.5)
	_sparks(gp + Vector2(0, -60), Color(1.0, 0.95, 0.6), 0.8, true, 46)
	_ring(gp, light, 210.0, 0.5, 5.0, 0.28)
	_cam_home(0.4)
	await _w(0.5)


# ---------------------------------------------------------------- 화염 폭풍 (융합. 임시 그림: 화염구 프레임 재사용)

func _firestorm_v11(o: Vector2, tg: Vector2, hit: Callable) -> void:
	_load_staged()
	var fire: Color = COL.fire
	var gp := Vector2(tg.x - 20.0, ground_y - 6.0)
	var ph_c := _fb_phase("charge")
	var ph_i := _fb_phase("impact")
	var swirl: Array = _fb_frames(ph_c)
	camera.emit(1.05, o.lerp(tg, 0.4) + Vector2(0, 30), 0.3)
	tint.emit(Color(0.05, 0.0, 0.02), 0.5, 1.5)
	actor_light.emit("player", Color(1.0, 0.6, 0.3), 1.0, 0.25)
	cue.emit("charge")
	var ch := _book(swirl, _fb_pivot(ph_c), o, 0.5)
	_gather(o, COL.wind.lightened(0.2), 0.3, 22, 170.0)
	_gather(o, Color(1.0, 0.7, 0.3), 0.3, 22, 130.0)
	var tc := _tw()
	tc.set_parallel()
	tc.tween_property(ch, "t", 1.0, 0.3)
	tc.tween_property(ch, "rotation", 3.2, 0.3)
	tc.tween_property(ch, "scale", Vector2(0.95, 0.95), 0.3)
	await _w(0.3)
	if _cancel:
		return
	cue.emit("release")
	var tx := _tw()
	tx.tween_property(ch, "modulate:a", 0.0, 0.12)
	tx.parallel().tween_property(ch, "position", o.lerp(gp, 0.25), 0.12)
	tx.tween_callback(ch.queue_free)
	var ph_t := _fb_phase("travel")
	var seed_ball := _book(_fb_frames(ph_t), _fb_pivot(ph_t), o, 0.8)
	var land := gp + Vector2(0, -70)
	seed_ball.rotation = (land - o).angle()
	var tsb := _tw()
	tsb.tween_property(seed_ball, "position", land, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tsb.parallel().tween_property(seed_ball, "t", 1.0, 0.14)
	tsb.tween_callback(seed_ball.queue_free)
	actor_light.emit("player", fire, 0.0, 0.3)
	await _w(0.14)
	if _cancel:
		return
	actor_light.emit("enemy", Color(1.0, 0.6, 0.28), 1.1, 0.25)
	_tp("_firestorm_v11", "tornado_start", false)
	camera.emit(1.07, gp + Vector2(-80, -190), 0.5)
	# 회오리: 눌린 소용돌이 원반을 아래에서 위로 쌓아 빠르게 돌린다
	var col_glow := _glow(gp + Vector2(0, -230), fire, 300.0, 0.0, 1.9)
	_tw().tween_property(col_glow, "modulate:a", 0.5, 0.25)
	var discs: Array = []
	var layers := 7 if quality == 2 else 4
	for k in layers:
		var f := k / float(layers - 1)
		var d := Sprite2D.new()
		d.texture = swirl[2 + (k % 2)]
		d.offset = Vector2(FB_SIZE, FB_SIZE) * 0.5 - _fb_pivot(ph_c)
		var holder := Node2D.new()
		holder.position = gp + Vector2(sin(k * 1.7) * 22.0, -30.0 - f * 430.0)
		holder.scale = Vector2(0.2, 0.08)
		holder.modulate.a = 0.0
		holder.add_child(d)
		add_child(holder)
		discs.append(holder)
		var wide := 0.75 + f * 0.95
		var td := _tw()
		td.tween_interval(k * 0.035)
		td.tween_property(holder, "scale", Vector2(wide, wide * 0.36), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		td.parallel().tween_property(holder, "modulate:a", 0.95, 0.12)
		var ts := _tw()
		ts.tween_property(d, "rotation", TAU * (2.6 - f), 0.86)
		shake.emit(2.0)
	if quality > 0:
		var p := CPUParticles2D.new()
		p.position = gp
		p.amount = 60 if quality == 2 else 20
		p.lifetime = 0.7
		p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 90.0
		p.direction = Vector2(0, -1)
		p.spread = 18.0
		p.initial_velocity_min = 380.0
		p.initial_velocity_max = 760.0
		p.gravity = Vector2.ZERO
		p.tangential_accel_min = -700.0
		p.tangential_accel_max = 700.0
		p.texture = _dot_tex()
		p.scale_amount_min = 0.25
		p.scale_amount_max = 0.7
		p.color = Color(1.0, 0.6, 0.25)
		p.material = _add
		p.speed_scale = speed
		add_child(p)
		get_tree().create_timer(0.62 / speed).timeout.connect(func():
			if is_instance_valid(p):
				p.emitting = false)
		get_tree().create_timer(1.6 / speed).timeout.connect(func():
			if is_instance_valid(p):
				p.queue_free())
	await _w(0.52)
	if _cancel:
		return
	# 붕괴 → 폭발
	hit.call()
	_tp("_firestorm_v11", "explosion_start")
	for h in discs:
		if is_instance_valid(h):
			var te := _tw()
			te.tween_property(h, "scale", h.scale * Vector2(1.7, 0.3), 0.16)
			te.parallel().tween_property(h, "modulate:a", 0.0, 0.16)
			te.parallel().tween_property(h, "position:y", gp.y - 60.0, 0.16)
			te.tween_callback(h.queue_free)
	var tg2 := _tw()
	tg2.tween_property(col_glow, "modulate:a", 0.0, 0.3)
	tg2.tween_callback(col_glow.queue_free)
	var imp: Array = _fb_frames(ph_i)
	var boom := _book(imp.slice(0, 2), _fb_pivot(ph_i), tg + Vector2(-30, -10), 1.3)
	var t3 := _tw()
	t3.set_parallel()
	t3.tween_property(boom, "t", 1.0, 0.2)
	t3.tween_property(boom, "scale", Vector2(2.3, 2.3), 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	actor_light.emit("enemy", Color(1.0, 0.75, 0.45), 1.15, 0.0)
	actor_light.emit("enemy", fire, 0.0, 0.6)
	_glow_burst(tg, Color(1.0, 0.6, 0.25), 760.0, 0.6, 0.5)
	_glow_burst(Vector2(tg.x, ground_y), Color(1.0, 0.45, 0.15), 800.0, 0.7, 0.9, 0.22)
	_ring(tg, Color(1.0, 0.85, 0.6, 0.9), 330.0, 0.3, 9.0)
	_sparks(tg, Color(1.0, 0.7, 0.3), 1.8, false, 60)
	camera.emit(1.08, tg + Vector2(-40, 30), 0.07)
	shake.emit(8.0)
	flash.emit(fire, 0.11)
	hitstop.emit(0.07)
	await _w(0.2)
	if _cancel:
		return
	boom.frames = imp.slice(2)
	boom.t = 0.0
	boom.position = Vector2(tg.x, ground_y - 30.0)
	boom.scale = Vector2(2.1, 1.9)
	_smoke(tg, 9, 130.0, 170.0, 1.0)
	var t4 := _tw()
	t4.set_parallel()
	t4.tween_property(boom, "t", 1.0, 0.4)
	t4.tween_property(boom, "modulate:a", 0.0, 0.16).set_delay(0.26)
	t4.chain().tween_callback(boom.queue_free)
	_cam_home(0.4)
	await _w(0.42)


# ---------------------------------------------------------------- 융합 대기

## 융합 첫 칸: 손에 첫 원소의 기운을 모아 둔다. 다음 칸에서 융합 마법이 시작될 때 풀린다.
func hold_charge(pos: Vector2, col: Color) -> void:
	release_hold()
	if quality == 0:
		return
	var n := Node2D.new()
	n.position = pos
	add_child(n)
	_hold_node = n
	var g := Sprite2D.new()
	g.texture = _soft_tex()
	g.material = _add
	g.modulate = Color(col.r, col.g, col.b, 0.0)
	g.scale = Vector2(0.4, 0.4)
	n.add_child(g)
	var t := _tw()
	t.tween_property(g, "modulate:a", 0.75, 0.25)
	t.parallel().tween_property(g, "scale", Vector2(1.5, 1.5), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var core := Sprite2D.new()
	core.texture = _dot_tex()
	core.material = _add
	core.modulate = col.lightened(0.6)
	core.scale = Vector2(1.6, 1.6)
	n.add_child(core)
	var p := CPUParticles2D.new()
	p.amount = 18 if quality == 2 else 8
	p.lifetime = 0.55
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
	p.emission_sphere_radius = 90.0
	p.gravity = Vector2.ZERO
	p.radial_accel_min = -520.0
	p.radial_accel_max = -380.0
	p.tangential_accel_min = 160.0
	p.tangential_accel_max = 260.0
	p.texture = _dot_tex()
	p.scale_amount_min = 0.2
	p.scale_amount_max = 0.45
	p.color = col.lightened(0.3)
	p.material = _add
	p.speed_scale = speed
	n.add_child(p)
	_gather(pos, col.lightened(0.3), 0.3, 16, 120.0)


func release_hold() -> void:
	if _hold_node != null and is_instance_valid(_hold_node):
		var n := _hold_node
		var t := create_tween()
		t.tween_property(n, "modulate:a", 0.0, 0.12)
		t.tween_callback(n.queue_free)
	_hold_node = null


# ================================================================ 교체 가능한 VFX 세트 (v1.2)
# 폴더 규격: 00.png, 01.png ... + profile.json
#   {"frame_size":[w,h], "element":"wind", "scale":1.0, "damage_event_ms":650,
#    "phases":[{"name":"charge","frames":[0,1,2],"start_ms":0,"end_ms":400,"anchor":"caster_hand","pivot":[x,y]}, ...]}
# anchor: caster_hand / interpolate_hand_to_target / target_hit / target_hit_then_ground / target_ground /
#         caster_ground / caster_center / caster_front_ground
# 판정에는 관여하지 않는다. damage_event_ms 시점에 확정된 이벤트를 화면에 반영(hit)할 뿐이다.

func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null:
			return ImageTexture.create_from_image(img)
	return null


func _load_set(key: String) -> Dictionary:
	if _sets.has(key):
		return _sets[key]
	var out := {}
	var d := String(vfx_dirs.get(key, "")).trim_suffix("/")
	if d != "" and FileAccess.file_exists(d + "/profile.json"):
		var raw = JSON.parse_string(FileAccess.get_file_as_string(d + "/profile.json"))
		if raw is Dictionary and raw.get("phases") is Array:
			var n := 0
			for ph in raw["phases"]:
				for i in ph.get("frames", []):
					n = maxi(n, int(i) + 1)
			var frames: Array = []
			for i in n:
				frames.append(_load_tex("%s/%02d.png" % [d, i]))
			out = {"frames": frames, "profile": raw}
	_sets[key] = out
	return out


func _anchor_pos(anchor: String, o: Vector2, tg: Vector2, sp: Vector2) -> Vector2:
	match anchor:
		"caster_hand", "interpolate_hand_to_target": return o
		"target_ground": return Vector2(tg.x, ground_y)
		"caster_ground": return Vector2(sp.x, ground_y)
		"caster_center": return sp
		"caster_front_ground": return Vector2(sp.x + wall_dx, ground_y)
	return tg + Vector2(hit_dx, -16)


func _staged_generic(key: String, o: Vector2, tg: Vector2, sp: Vector2, hit: Callable) -> void:
	var st := _load_set(key)
	var prof: Dictionary = st["profile"]
	var all: Array = st["frames"]
	var fs: Array = prof.get("frame_size", [448, 448])
	var base := float(prof.get("scale", 1.0))
	var col: Color = COL.get(String(prof.get("element", "")), Color(1.0, 0.9, 0.7))
	var dmg_ms := float(prof.get("damage_event_ms", -1))
	var fusion := key.contains("_")
	var self_cast := true
	for ph in prof["phases"]:
		if not String(ph.get("anchor", "")).begins_with("caster"):
			self_cast = false
	var has_travel := false
	for ph in prof["phases"]:
		if String(ph.get("anchor", "")) == "interpolate_hand_to_target":
			has_travel = true
	var done := [false, false]   # [hit, release]
	var do_hit := func(at: Vector2):
		if done[0]:
			return
		done[0] = true
		_tp("_staged_generic", "damage_event_burst_start", not has_travel)
		if not done[1]:
			done[1] = true
			cue.emit("release")
		hit.call()
		if not self_cast:
			_glow_burst(at, col, 520.0, 0.5, 0.4)
			_ring(at, col.lightened(0.5), 200.0, 0.26, 7.0)
			_sparks(at, col.lightened(0.2), 1.2, false, 30)
			shake.emit(8.0 if fusion else 4.0)
			flash.emit(col, 0.1)
			hitstop.emit(0.07 if fusion else 0.05)
			actor_light.emit("enemy", col.lightened(0.3), 0.9, 0.0)
			actor_light.emit("enemy", col, 0.0, 0.5)
		else:
			_glow_burst(at, col.lightened(0.3), 420.0, 0.45, 0.5)
	cue.emit("charge")
	tint.emit(Color(0.02, 0.0, 0.06), 0.3, float(prof.get("duration_ms", 900)) / 1000.0)
	actor_light.emit("player", col.lightened(0.2), 0.9, 0.25)
	camera.emit(1.06 if fusion else 1.03, (o if self_cast else o.lerp(tg, 0.4)) + Vector2(0, 40), 0.3)
	var book: FlipBook
	for ph in prof["phases"]:
		var dur := maxf(0.05, (float(ph["end_ms"]) - float(ph["start_ms"])) / 1000.0)
		var anchor := String(ph.get("anchor", "target_hit"))
		var pos := _anchor_pos(anchor, o, tg, sp)
		var frames: Array = []
		for i in ph["frames"]:
			frames.append(all[int(i)])
		var pv: Array = ph.get("pivot", [float(fs[0]) * 0.5, float(fs[1]) * 0.5])
		if book != null and is_instance_valid(book):
			book.queue_free()
		book = _book(frames, Vector2(float(pv[0]), float(pv[1])), pos, base * float(ph.get("scale", 1.0)), bool(prof.get("additive_glow", true)))
		book.set_pivot(Vector2(float(pv[0]), float(pv[1])), float(fs[0]))
		if dmg_ms >= 0.0 and float(ph["start_ms"]) >= dmg_ms:
			do_hit.call(pos)
		var t := _tw()
		t.tween_property(book, "t", 1.0, dur)
		if anchor == "interpolate_hand_to_target":
			if not done[1]:
				done[1] = true
				cue.emit("release")
			var hp := tg + Vector2(hit_dx, -16)
			book.rotation = (hp - o).angle()
			t.parallel().tween_property(book, "position", hp, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			if probe.is_valid():
				t.tween_callback(_tp_cb("_staged_generic", "projectile_contact"))
			actor_light.emit("player", col, 0.0, dur)
			actor_light.emit("enemy", col.lightened(0.2), 0.8, dur)
		elif anchor == "target_hit_then_ground":
			t.parallel().tween_property(book, "position", Vector2(pos.x + 30.0, ground_y - 26.0), dur).set_delay(dur * 0.4)
		if dmg_ms > float(ph["start_ms"]) and dmg_ms < float(ph["end_ms"]):
			await _w((dmg_ms - float(ph["start_ms"])) / 1000.0)
			if _cancel:
				return
			do_hit.call(pos)
			await _w((float(ph["end_ms"]) - dmg_ms) / 1000.0)
		else:
			await _w(dur)
		if _cancel:
			return
	do_hit.call(tg + Vector2(hit_dx, -16))
	if book != null and is_instance_valid(book):
		var tf := _tw()
		tf.tween_property(book, "modulate:a", 0.0, 0.12)
		tf.tween_callback(book.queue_free)
	actor_light.emit("player", col, 0.0, 0.3)
	_cam_home(0.3)
	await _w(0.14)
