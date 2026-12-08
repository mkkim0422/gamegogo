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
uniform vec4 light_color : source_color = vec4(1.0, 0.6, 0.3, 1.0);
uniform float light = 0.0;       // 마법 빛의 세기
uniform float light_side = 1.0;  // +1: 그림 오른쪽에서 비춤, -1: 왼쪽
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float n = hash(floor(UV * 90.0));
	float edge = smoothstep(dissolve - 0.08, dissolve, n * 0.85 + (1.0 - UV.y) * 0.15);
	c.rgb = mix(c.rgb, flash_color.rgb, flash);
	c.rgb += glow_color.rgb * glow * (0.35 + 0.65 * UV.y);
	if (light > 0.0) {
		// 빛이 오는 쪽 가장자리를 더 밝게: 알파 차이로 윤곽(림)을 찾는다
		vec2 d = vec2(light_side * TEXTURE_PIXEL_SIZE.x * 6.0, -TEXTURE_PIXEL_SIZE.y * 2.0);
		float rim = clamp(c.a - texture(TEXTURE, UV + d).a, 0.0, 1.0);
		float side = clamp(0.5 + light_side * (UV.x - 0.5) * 1.6, 0.0, 1.0);
		c.rgb += light_color.rgb * light * (0.10 + 0.34 * side) * (0.4 + c.rgb);
		c.rgb += light_color.rgb * rim * light * 1.3;
	}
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
var hand_offset := Vector2.ZERO   # 시전 자세의 실제 손끝 (발 기준). 0이면 추정값
var _light_tw: Tween
var _light := 0.0
## 연속 프레임 모션(클립). 등록돼 있으면 "한 장 그림을 밀고 기울이는" 임시 모션 대신 재생한다.
## 새 원화가 오면 presentation.json 에 폴더만 적으면 된다 (코드 수정 없음).
signal clip_cue(clip_name: String)
var clips: Dictionary = {}   # 이름 -> {frames, fps, foot, scale, cue, loop}
var _clip := ""
var _clip_t := 0.0
var _clip_hold := false
var _clip_cued := false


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


func add_clip(name_: String, frames: Array, fps: float, foot: Vector2, px_scale: float, cue_frame := -1, loop := false) -> void:
	var fr: Array = frames.filter(func(t): return t != null)
	if fr.is_empty():
		return
	clips[name_] = {"frames": fr, "fps": maxf(1.0, fps), "foot": foot, "scale": px_scale, "cue": cue_frame, "loop": loop}


func has_clip(name_: String) -> bool:
	return clips.has(name_)


func is_clip(name_: String) -> bool:
	return _clip == name_


## hold_at_cue: 발동 프레임 직전에서 멈춰 기다린다 → clip_release() 가 불리면 이어서 재생 (마법·타격 시점과 정확히 맞추기 위함)
func clip_begin(name_: String, hold_at_cue := true) -> void:
	if not clips.has(name_):
		return
	if _motion != null and _motion.is_valid():
		_motion.kill()
	sprite.position = Vector2.ZERO
	sprite.rotation = 0.0
	sprite.skew = 0.0
	_clip = name_
	_clip_t = 0.0
	_clip_cued = false
	_clip_hold = hold_at_cue and int(clips[name_]["cue"]) > 0
	_clip_apply(0)


func clip_release() -> void:
	_clip_hold = false


func _clip_apply(f: int) -> void:
	var c: Dictionary = clips[_clip]
	sprite.texture = c["frames"][clampi(f, 0, c["frames"].size() - 1)]
	sprite.offset = -c["foot"]
	sprite.scale = Vector2(c["scale"], c["scale"])


func _clip_step(delta: float) -> void:
	var c: Dictionary = clips[_clip]
	var n: int = c["frames"].size()
	var cue: int = c["cue"]
	_clip_t += delta * speed
	var f := int(_clip_t * c["fps"])
	if _clip_hold and f >= cue:
		f = cue - 1
		_clip_t = (float(cue) - 0.01) / c["fps"]
	elif cue >= 0 and f >= cue and not _clip_cued:
		_clip_cued = true
		clip_cue.emit(_clip)
	if f >= n:
		if c["loop"]:
			_clip_t = 0.0
			f = 0
		elif dead:
			_clip_apply(n - 1)
			_clip = ""
			return
		else:
			var was := _clip
			_clip = ""
			pose = ""
			if was == "cast" or was == "guard" or was == "attack":
				clear_glow(0.2)
			set_pose("idle", true)
			return
	_clip_apply(f)


func _ps() -> float:
	return float(poses.get(pose, poses.get("idle", {"scale": 1.0}))["scale"])


## 어떤 동작이 연속 프레임이고 어떤 동작이 임시(한 장 그림 이동)인지. 보고·검수용.
func motion_status() -> Dictionary:
	var out := {}
	for a in ["idle", "cast", "guard", "hit", "attack", "die", "defeat"]:
		out[a] = "clip" if clips.has(a) else "fallback"
	return out


func set_pose(name_: String, instant := false) -> void:
	if name_ == "idle" and clips.has("idle"):
		pose = "idle" if poses.has("idle") else pose
		clip_begin("idle", false)
		return
	_clip = ""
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
	if _clip != "":
		_clip_step(delta)
		return
	if dead:
		return
	# 대기: 호흡(세로 신축) + 미세 흔들림. 떠 있는 적은 상하 부유.
	var breathe := sin(_t * 2.1) * 0.012
	var sway := sin(_t * 1.3 + 1.0) * 0.008
	var s: float = _ps()
	if _motion == null or not _motion.is_valid() or not _motion.is_running():
		sprite.scale = Vector2(s * (1.0 - breathe * 0.4), s * (1.0 + breathe))
		sprite.skew = sway
		sprite.position.y = (sin(_t * 1.7) * 9.0 - 14.0) if floaty else 0.0


## 아래 좌표는 모두 전장(world) 기준이다. 카메라가 움직여도 연출 위치가 어긋나지 않는다.
func center() -> Vector2:
	return position + Vector2(0, -height_px * 0.5)


func hand() -> Vector2:
	return position + hand_offset if hand_offset != Vector2.ZERO else position + Vector2(height_px * 0.34 * facing, -height_px * 0.62)


func head() -> Vector2:
	return position + Vector2(0, -height_px * 1.0)


func feet() -> Vector2:
	return position


## 마법 빛 (방향성 림 라이트). 그림이 좌우 반전돼 있으면 방향도 뒤집는다.
func set_light(col: Color, amount: float, dur := 0.12, from_right := true) -> void:
	_mat.set_shader_parameter("light_color", col)
	_mat.set_shader_parameter("light_side", 1.0 if from_right else -1.0)
	if _light_tw != null and _light_tw.is_valid():
		_light_tw.kill()
	if dur <= 0.0:
		_light = amount
		_mat.set_shader_parameter("light", amount)
		return
	_light_tw = create_tween()
	_light_tw.set_speed_scale(speed)
	var from := _light
	_light_tw.tween_method(func(v: float):
		_light = v
		_mat.set_shader_parameter("light", v), from, amount, dur)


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


## 원소빛을 끈다 (색은 그대로 두고 세기만 줄여야 흰 안개처럼 보이지 않는다)
func clear_glow(dur := 0.2) -> void:
	var from: float = _mat.get_shader_parameter("glow") if _mat.get_shader_parameter("glow") != null else 0.0
	var tw := create_tween()
	tw.set_speed_scale(speed)
	tw.tween_method(func(v): _mat.set_shader_parameter("glow", v), from, 0.0, dur)


func set_glow(col: Color, amount: float, dur := 0.2) -> void:
	_mat.set_shader_parameter("glow_color", col)
	var from: float = _mat.get_shader_parameter("glow") if _mat.get_shader_parameter("glow") != null else 0.0
	var tw := create_tween()
	tw.set_speed_scale(speed)
	tw.tween_method(func(v): _mat.set_shader_parameter("glow", v), from, amount, dur)


# ---------------------------------------------------------------- 주인공

## 시전 준비: 자세 전환 + 뒤로 당김 + 원소빛
func cast_prepare(col: Color) -> void:
	if clips.has("cast"):
		set_glow(col, 0.35, 0.15)
		clip_begin("cast")
		return
	set_pose("cast")
	set_glow(col, 0.35, 0.15)
	var m := _new_motion()
	m.tween_property(sprite, "position", Vector2(-16 * facing, 3), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	m.parallel().tween_property(sprite, "rotation", -0.05 * facing, 0.14)


## 시전: 앞으로 내지르기 → 복귀
func cast_release() -> void:
	if _clip == "cast":
		clip_release()
		return
	set_pose("cast")
	var m := _new_motion()
	m.tween_property(sprite, "position", Vector2(34 * facing, -6), 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	m.parallel().tween_property(sprite, "rotation", 0.04 * facing, 0.1)
	m.tween_interval(0.16)
	m.tween_property(sprite, "position", Vector2.ZERO, 0.2).set_trans(Tween.TRANS_QUAD)
	m.parallel().tween_property(sprite, "rotation", 0.0, 0.2)
	m.tween_callback(func():
		clear_glow(0.2)
		if not dead:
			set_pose("idle"))


func guard_pose(col: Color, hold := 0.35) -> void:
	if clips.has("guard"):
		set_glow(col, 0.3, 0.1)
		clip_begin("guard", false)
		return
	set_pose("guard")
	set_glow(col, 0.3, 0.1)
	var m := _new_motion()
	m.tween_property(sprite, "position", Vector2(-8 * facing, 4), 0.1)
	m.tween_interval(hold)
	m.tween_property(sprite, "position", Vector2.ZERO, 0.15)
	m.tween_callback(func():
		clear_glow(0.2)
		if not dead:
			set_pose("idle"))


## 피격: 피격 자세 + 뒤로 밀림 + 섬광. blocked 이면 방어 자세로 버팀.
func hit(blocked: bool) -> void:
	if clips.has("guard" if blocked else "hit"):
		flash(Color(0.6, 0.8, 1.0) if blocked else Color(1.0, 0.25, 0.2), 0.55, 0.18)
		clip_begin("guard" if blocked else "hit", false)
		return
	if blocked:
		set_pose("guard")
		flash(Color(0.6, 0.8, 1.0), 0.6)
	else:
		set_pose("hit")
		flash(Color(1.0, 0.25, 0.2), 0.55, 0.18)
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
	if clips.has("defeat"):
		clip_begin("defeat", false)
		return
	set_pose("defeat")
	flash(Color(1, 0.2, 0.2), 0.7, 0.5)
	var tw := create_tween()
	tw.set_speed_scale(speed)
	tw.tween_property(sprite, "modulate", Color(0.45, 0.4, 0.5, 0.9), 0.6)


# ---------------------------------------------------------------- 몬스터 (주인공의 일반 연출도 겸용)

## 공격 준비: 몸을 웅크리고 뒤로 당기며 붉게 달아오른다
func windup(strong := false) -> void:
	set_glow(Color(1.0, 0.25, 0.1), 0.5 if strong else 0.3, 0.2)
	if clips.has("attack"):
		clip_begin("attack")
		return
	var s: float = _ps()
	var m := _new_motion()
	m.tween_property(sprite, "position", Vector2(-38 * facing, 8), 0.22 if not strong else 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	m.parallel().tween_property(sprite, "rotation", -0.08 * facing, 0.22 if not strong else 0.4)
	m.parallel().tween_property(sprite, "scale", Vector2(s * 1.06, s * 0.94), 0.22 if not strong else 0.4)


## 공격: 앞으로 돌진 → 복귀
func strike(strong := false) -> void:
	if _clip == "attack":
		clip_release()
		return
	var s: float = _ps()
	var reach := (190.0 if strong else 130.0) * facing
	var m := _new_motion()
	m.tween_property(sprite, "position", Vector2(reach, -10), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	m.parallel().tween_property(sprite, "rotation", 0.1 * facing, 0.09)
	m.parallel().tween_property(sprite, "scale", Vector2(s * 0.95, s * 1.06), 0.09)
	m.tween_interval(0.1)
	m.tween_property(sprite, "position", Vector2.ZERO, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	m.parallel().tween_property(sprite, "rotation", 0.0, 0.26)
	m.parallel().tween_property(sprite, "scale", Vector2(s, s), 0.26)
	m.tween_callback(func(): clear_glow(0.2))


## 피격·경직: 뒤로 젖혀지며 떨림
func stagger(power := 1.0, col := Color.WHITE) -> void:
	flash(col, 0.55, 0.16)
	if clips.has("hit"):
		clip_begin("hit", false)
		return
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
	if clips.has("die"):
		clip_begin("die", false)
		return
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
