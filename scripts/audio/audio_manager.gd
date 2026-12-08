extends Node
## 오디오 관리자 (autoload "Audio"). Master / BGM / SFX 버스 분리, BGM 교차 페이드, 동시 SFX 8개 제한.
## 전투 판정·난수와 무관하다 (재생 실패해도 게임 진행에 영향 없음).

const BASE_DB := {"Master": -3.0, "BGM": -16.0, "SFX": -8.0}   # v0.10 가이드 초기값
const MAX_SFX := 8
const CROSSFADE := 0.4
const NO_LOOP := ["victory"]

var volumes := {"Master": 0.8, "BGM": 0.7, "SFX": 0.8}   # 0..1 슬라이더 값
var muted := false
var _map: Dictionary = {}
var _bgm_a: AudioStreamPlayer
var _bgm_b: AudioStreamPlayer
var _bgm_key := ""
var _pool: Array = []
var _last_played: Dictionary = {}
var _cache: Dictionary = {}
var played_log: Array = []     # QA: 재생 요청 기록 (키)
var log_enabled := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b in ["BGM", "SFX"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, b)
			AudioServer.set_bus_send(idx, "Master")
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/audio_map.json"))
	if parsed is Dictionary:
		_map = parsed
	_bgm_a = _mk("BGM")
	_bgm_b = _mk("BGM")
	for i in MAX_SFX:
		_pool.append(_mk("SFX"))
	apply_volumes()


func _mk(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func apply_volumes() -> void:
	for b in ["Master", "BGM", "SFX"]:
		var idx := AudioServer.get_bus_index(b)
		var v: float = clampf(float(volumes.get(b, 1.0)), 0.0, 1.0)
		AudioServer.set_bus_mute(idx, v <= 0.001 or (b == "Master" and muted))
		AudioServer.set_bus_volume_db(idx, BASE_DB[b] + linear_to_db(maxf(v, 0.001)) - linear_to_db(0.8))


func set_volume(bus: String, v: float) -> void:
	volumes[bus] = clampf(v, 0.0, 1.0)
	apply_volumes()


func _stream(path: String) -> AudioStream:
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]


func play_bgm(key: String) -> void:
	if key == _bgm_key:
		return
	_bgm_key = key
	if log_enabled:
		played_log.append("bgm:" + key)
	var path: String = _map.get("bgm", {}).get(key, "")
	var st := _stream(path)
	var old := _bgm_a
	_bgm_a = _bgm_b
	_bgm_b = old
	var tw := create_tween().set_parallel()
	tw.tween_property(old, "volume_db", -60.0, CROSSFADE)
	tw.chain().tween_callback(old.stop)
	if st == null:
		return
	if st is AudioStreamOggVorbis:
		st.loop = not (key in NO_LOOP)
	_bgm_a.stream = st
	_bgm_a.volume_db = -60.0
	_bgm_a.play()
	var tw2 := create_tween()
	tw2.tween_property(_bgm_a, "volume_db", 0.0, CROSSFADE)


func sfx(key: String) -> void:
	var path: String = _map.get("ui_sfx", {}).get(key, _map.get("spell_sfx", {}).get(key, ""))
	if path == "":
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(key, -1000)) < 50:
		return   # 같은 소리 중복 콜백 방지
	_last_played[key] = now
	if log_enabled:
		played_log.append(key)
	var st := _stream(path)
	if st == null:
		return
	for p in _pool:
		if not p.playing:
			p.stream = st
			p.play()
			return
	# 8개 모두 사용 중이면 가장 오래된 것을 교체
	var oldest: AudioStreamPlayer = _pool[0]
	for p in _pool:
		if p.get_playback_position() > oldest.get_playback_position():
			oldest = p
	oldest.stream = st
	oldest.play()


func stop_sfx() -> void:
	for p in _pool:
		p.stop()


func current_bgm() -> String:
	return _bgm_key
