extends Node2D
## 캐릭터 표시 전용 뷰 (판정과 무관). 원점 = 발 위치(접지점).
## 주인공: 자세 이미지 교체(대기/시전/방어/피격/승리/패배) + Tween + 셰이더.
## 몬스터: 이미지 1장 + Tween(준비·돌진·경직) + 셰이더(섬광·소멸).
## 한계: 컷아웃 자세 교체이며 관절 애니메이션이 아니다.

const SHADER := """
shader_type canvas_item;
uniform vec4 flash_color : source_color = vec4(1.0);
uniform float flash = 0.0;
uniform float dissolve = 0.0;
uniform vec4 glow_color : source_color = vec4(1.0, 0.4, 0.2, 1.0);
uniform float glow = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float n = hash(floor(UV * 90.0));
	float edge = smoothstep(dissolve - 0.08, dissolve, n * 0.85 + (1.0 - UV.y) * 0.15);
	c.rgb = mix(c.rgb, flash_color.rgb, flash);
	c.rgb += glow_color.rgb * glow * (0.35 + 0.65 * UV.y);
	if (dissolve > 0.0) {
		c.rgb += vec3(1.0, 0.6, 0.25) * (1.0 - edge) * 1.5 * step(0.01, edge);
		c.a *= edge;
	}
	COLOR = c * COLOR;
}
"""

var facing := 1.0            # +1 오른쪽을 봄(주인공), -1 왼쪽을 봄(적)
var speed := 1.0
var floaty := false          # 떠 있는 적(망령)
var height_px := 400.0       # 화면상 키
var poses: Dictionary = {}   # 자세 이름 -> {tex, scale, offset}
var pose := ""
var sprite: Sprite2D
var _ghost: Sprite2D
var _mat: ShaderMaterial
var _idle: Tween
var _motion: Tween
var _fx: Array = []
var _base_y := 0.0
var _t := 0.0
var dead := false


func _init() -> void:
	sprite = Sprite2D.new()
	sprite.centered = false
	var sh := Shader.new()
	sh.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	sprite.material = _mat
	add_child(sprite)
	_ghost = Sprite2D.new()
	_ghost.centered = false
	_ghost.visible = false
	add_child(_ghost)


## anchors: data/actor_anchors.json 의 항목. content_h: 기준 자세의 내용 높이(px, 원본).
func add_pose(name_: String, tex: Texture2D, a: Dictionary, px_scale: float, x_adjust := 0.0) -> void:
	if tex == null:
		return
	poses[name_] = {
		"tex": tex,
		"scale": px_scale,
		"offset": Vector2(-(float(a.get("mass_x", tex.get_width() * 0.5)) + x_adjust), -float(a.get("bottom", tex.get_height()))),
	}
	if pose == "":
		set_pose(name_, true)


func set_pose(name_: String, instant := false) -> void:
	if not poses.has(name_) or name_ == pose:
		return
	var p: Dictionary = poses[name_]
	if not instant and sprite.texture != null:
		# 이전 자세를 잔상으로 잠깐 남겨 교체가 튀지 않게 한다
		_ghost.texture = sprite.texture
		_ghost.offset = sprite.offset
		_ghost.scale = sprite.scale
		_ghost.position = sprite.position
		_ghost.modulate = Color(1, 1, 1, 0.6)
		_ghost.visible = true
		var tw := create_tween()
		tw.tween_property(_ghost, "modulate:a", 0.0, 0.1 / speed)
		tw.tween_callback(func(): _ghost.visible = false)
	pose = name_
	sprite.texture = p["tex"]
	sprite.offset = p["offset"]
	sprite.scale = Vector2(p["scale"], p["scale"])


func _process(delta: float) -> void:
	_t += delta
	if dead:
		return
	# 대기: 호흡(세로 신축) + 미세 흔들림. 떠 있는 적은 상하 부유.
	var breathe := sin(_t * 2.1) * 0.012
	var sway := sin(_t * 1.3 + 1.0) * 0.008
	var s: float = poses[pose]["scale"] if poses.has(pose) else 1.0
	if _motion == null or not _motion.is_valid() or not _motion.is_running():
		sprite.scale = Vector2(s * (1.0 - breathe * 0.4), s * (1.0 + breathe))
		sprite.skew = sway
		sprite.position.y = (sin(_t * 1.7) * 9.0 - 14.0) if floaty else 0.0


func center() -> Vector2:
	return global_position + Vector2(0, -height_px * 0.5)


func hand() -> Vector2:
	return global_position + Vector2(height_px * 0.34 * facing, -height_px * 0.62)


func head() -> Vector2:
	return global_position + Vector2(0, -height_px * 1.0)


func _new_motion() -> Tween:
	if _motion != null and _motion.is_valid():
		_motion.kill()
	sprite.position = Vector2.ZERO
	sprite.rotation = 0.0
	_motion = create_tween()
	_motion.set_speed_scale(speed)
	return _motion


func flash(col: Color, strength := 0.85, dur := 0.22) -> void:
	_mat.set_shader_parameter("flash_color", col)
	_mat.set_shader_parameter("flash", strength)
	var tw := create_tween()
	tw.set_speed_scale(speed)
	tw.tween_method(func(v): _mat.set_shader_parameter("flash", v), strength, 0.0, dur)


func set_glow(col: Color, amount: float, dur := 0.2) -> void:
	_mat.set_shader_parameter("glow_color", col)
	var from: float = _mat.get_shader_parameter("glow") if _mat.get_shader_parameter("glow") != null else 0.0
	var tw := create_tween()
	tw.set_speed_scale(speed)
	tw.tween_method(func(v): _mat.set_shader_parameter("glow", v), from, amount, dur)


# ---------------------------------------------------------------- 주인공

## 시전 준비: 자세 전환 + 뒤로 당김 + 원소빛
func cast_prepare(col: Color) -> void:
	set_pose("cast")
	set_glow(col, 0.35, 0.15)
	var m := _new_motion()
	m.tween_property(sprite, "position", Vector2(-16 * facing, 3), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	m.parallel().tween_property(sprite, "rotation", -0.05 * facing, 0.14)


## 시전: 앞으로 내지르기 → 복귀
func cast_release() -> void:
	set_pose("cast")
	var m := _new_motion()
	m.tween_property(sprite, "position", Vector2(34 * facing, -6), 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	m.parallel().tween_property(sprite, "rotation", 0.04 * facing, 0.1)
	m.tween_interval(0.16)
	m.tween_property(sprite, "position", Vector2.ZERO, 0.2).set_trans(Tween.TRANS_QUAD)
	m.parallel().tween_property(sprite, "rotation", 0.0, 0.2)
	m.tween_callback(func():
		set_glow(Color.WHITE, 0.0, 0.2)
		if not dead:
			set_pose("idle"))


func guard_pose(col: Color) -> void:
	set_pose("guard")
	set_glow(col, 0.3, 0.1)
	var m := _new_motion()
	m.tween_property(sprite, "position", Vector2(-8 * facing, 4), 0.1)
	m.tween_interval(0.35)
	m.tween_property(sprite, "position", Vector2.ZERO, 0.15)
	m.tween_callback(func():
		set_glow(Color.WHITE, 0.0, 0.2)
		if not dead:
			set_pose("idle"))


## 피격: 피격 자세 + 뒤로 밀림 + 섬광. blocked 이면 방어 자세로 버팀.
func hit(blocked: bool) -> void:
	if blocked:
		set_pose("guard")
		flash(Color(0.6, 0.8, 1.0), 0.6)
	else:
		set_pose("hit")
		flash(Color(1.0, 0.25, 0.2), 0.8)
	var back := (-14.0 if blocked else -34.0) * facing
	var m := _new_motion()
	m.tween_property(sprite, "position", Vector2(back, 0), 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	m.parallel().tween_property(sprite, "rotation", (-0.02 if blocked else -0.07) * facing, 0.07)
	m.tween_interval(0.16)
	m.tween_property(sprite, "position", Vector2.ZERO, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	m.parallel().tween_property(sprite, "rotation", 0.0, 0.22)
	m.tween_callback(func():
		if not dead:
			set_pose("idle"))


func victory() -> void:
	set_pose("victory")
	var m := _new_motion()
	m.tween_property(sprite, "position", Vector2(0, -26), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	m.tween_property(sprite, "position", Vector2.ZERO, 0.22).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	set_glow(Color(1.0, 0.85, 0.45), 0.3, 0.3)


func defeat() -> void:
	dead = true
	set_pose("defeat")
	flash(Color(1, 0.2, 0.2), 0.7, 0.5)
	var tw := create_tween()
	tw.set_speed_scale(speed)
	tw.tween_property(sprite, "modulate", Color(0.45, 0.4, 0.5, 0.9), 0.6)


# ---------------------------------------------------------------- 몬스터 (주인공의 일반 연출도 겸용)

## 공격 준비: 몸을 웅크리고 뒤로 당기며 붉게 달아오른다
func windup(strong := false) -> void:
	set_glow(Color(1.0, 0.25, 0.1), 0.5 if strong else 0.3, 0.2)
	var s: float = poses[pose]["scale"]
	var m := _new_motion()
	m.tween_property(sprite, "position", Vector2(-38 * facing, 8), 0.22 if not strong else 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	m.parallel().tween_property(sprite, "rotation", -0.08 * facing, 0.22 if not strong else 0.4)
	m.parallel().tween_property(sprite, "scale", Vector2(s * 1.06, s * 0.94), 0.22 if not strong else 0.4)


## 공격: 앞으로 돌진 → 복귀
func strike(strong := false) -> void:
	var s: float = poses[pose]["scale"]
	var reach := (190.0 if strong else 130.0) * facing
	var m := _new_motion()
	m.tween_property(sprite, "position", Vector2(reach, -10), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	m.parallel().tween_property(sprite, "rotation", 0.1 * facing, 0.09)
	m.parallel().tween_property(sprite, "scale", Vector2(s * 0.95, s * 1.06), 0.09)
	m.tween_interval(0.1)
	m.tween_property(sprite, "position", Vector2.ZERO, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	m.parallel().tween_property(sprite, "rotation", 0.0, 0.26)
	m.parallel().tween_property(sprite, "scale", Vector2(s, s), 0.26)
	m.tween_callback(func(): set_glow(Color.WHITE, 0.0, 0.2))


## 피격·경직: 뒤로 젖혀지며 떨림
func stagger(power := 1.0, col := Color.WHITE) -> void:
	flash(col, 0.9, 0.25)
	var m := _new_motion()
	var back := -22.0 * power * facing
	m.tween_property(sprite, "position", Vector2(back, 0), 0.05)
	m.parallel().tween_property(sprite, "rotation", -0.06 * power * facing, 0.05)
	for k in 3:
		m.tween_property(sprite, "position", Vector2(back + (8.0 if k % 2 == 0 else -8.0) * power, 0), 0.04)
	m.tween_property(sprite, "position", Vector2.ZERO, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	m.parallel().tween_property(sprite, "rotation", 0.0, 0.2)


## 사망: 불씨처럼 흩어지며 가라앉음
func die() -> void:
	dead = true
	flash(Color(1, 0.9, 0.7), 1.0, 0.3)
	var m := _new_motion()
	m.tween_method(func(v): _mat.set_shader_parameter("dissolve", v), 0.0, 1.05, 0.9)
	m.parallel().tween_property(sprite, "position", Vector2(-20 * facing, 26), 0.9)
	m.parallel().tween_property(sprite, "rotation", -0.12 * facing, 0.9)


func appear() -> void:
	dead = false
	_mat.set_shader_parameter("dissolve", 0.0)
	_mat.set_shader_parameter("flash", 0.0)
	_mat.set_shader_parameter("glow", 0.0)
	sprite.modulate = Color(1, 1, 1, 0)
	sprite.position = Vector2.ZERO
	sprite.rotation = 0.0
	var tw := create_tween()
	tw.tween_property(sprite, "modulate", Color.WHITE, 0.45)


func reset_visual(final_dead := false) -> void:
	if _motion != null and _motion.is_valid():
		_motion.kill()
	sprite.position = Vector2.ZERO
	sprite.rotation = 0.0
	_mat.set_shader_parameter("flash", 0.0)
	_mat.set_shader_parameter("glow", 0.0)
	if final_dead:
		_mat.set_shader_parameter("dissolve", 1.05)
