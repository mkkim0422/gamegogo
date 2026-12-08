extends RefCounted
## 저장: 런(진행 중인 던전) / 메타(에테르·해금·설정) 분리. user://elemental_*.json (Aether Plaza 저장과 폴더·파일명이 다름).
## 쓰기: 임시 파일 → 기존 파일을 .bak 으로 → 교체. 읽기 실패(손상) 시 .bak 으로 복구, 그것도 실패하면 기본값.

const RUN_PATH := "user://elemental_run.json"
const META_PATH := "user://elemental_meta.json"

var base := "user://"
var last_recovery := ""     # "", "bak", "reset"  (QA·안내용)


func _init(base_dir := "user://") -> void:
	base = base_dir


func _p(path: String) -> String:
	return base + path.get_file()


static func default_meta() -> Dictionary:
	return {"version": 1, "aether": 0, "unlocks": [], "runs": 0, "wins": 0,
		"settings": {"master": 0.8, "bgm": 0.7, "sfx": 0.8, "quality": 2, "shake": true, "flash": true, "speed": 0, "fullscreen": false}}


func _write(path: String, d: Dictionary) -> bool:
	var p := _p(path)
	var tmp := p + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(d, " "))
	f.close()
	var dir := DirAccess.open(base)
	if dir == null:
		return false
	if FileAccess.file_exists(p):
		dir.remove(p.get_file() + ".bak")
		dir.rename(p.get_file(), p.get_file() + ".bak")
	return dir.rename(tmp.get_file(), p.get_file()) == OK


func _read_one(p: String):
	if not FileAccess.file_exists(p):
		return null
	var txt := FileAccess.get_file_as_string(p)
	var j := JSON.new()
	if j.parse(txt) != OK or not (j.data is Dictionary):
		return null
	return j.data


## 반환: Dictionary 또는 null(없음/복구 불가)
func _read(path: String):
	last_recovery = ""
	var p := _p(path)
	var d = _read_one(p)
	if d != null:
		return d
	var had := FileAccess.file_exists(p)
	d = _read_one(p + ".bak")
	if d != null:
		last_recovery = "bak"
		return d
	if had:
		last_recovery = "reset"
	return null


func load_meta() -> Dictionary:
	var m := default_meta()
	var raw = _read(META_PATH)
	if not (raw is Dictionary):
		return m
	var d: Dictionary = raw
	m["aether"] = maxi(0, int(d.get("aether", 0)))
	m["runs"] = int(d.get("runs", 0))
	m["wins"] = int(d.get("wins", 0))
	if d.get("unlocks") is Array:
		m["unlocks"] = d["unlocks"]
	if d.get("settings") is Dictionary:
		for k in m["settings"].keys():
			if d["settings"].has(k) and typeof(d["settings"][k]) in [TYPE_FLOAT, TYPE_INT, TYPE_BOOL]:
				m["settings"][k] = d["settings"][k]
	return m


func save_meta(m: Dictionary) -> bool:
	return _write(META_PATH, m)


func has_run() -> bool:
	return FileAccess.file_exists(_p(RUN_PATH)) or FileAccess.file_exists(_p(RUN_PATH) + ".bak")


func save_run(game_run) -> bool:
	return _write(RUN_PATH, game_run.to_dict())


## game_run 에 불러온다. 실패(없음·손상·검증 실패)하면 false.
func load_run(game_run) -> bool:
	var raw = _read(RUN_PATH)
	if not (raw is Dictionary):
		return false
	var d: Dictionary = raw
	if not game_run.from_dict(d):
		last_recovery = "reset"
		return false
	return true


func clear_run() -> void:
	var dir := DirAccess.open(base)
	if dir != null:
		dir.remove(RUN_PATH.get_file())
		dir.remove(RUN_PATH.get_file() + ".bak")
