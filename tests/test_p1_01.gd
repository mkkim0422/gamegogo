extends SceneTree
## P1-01: 타이밍 계측(개발용)과 산출물 검사.
##   A. 계측 콜백은 기본으로 끊겨 있고(게임·다른 모드에서는 아무 일도 안 함), 연결했을 때만 호출된다.
##   B. 대상 18종 = 실험을 모두 끈 GameData 의 카드 12 + 융합 6.
##   C. captures/slice/timing/timing_before.json · timing_after.json 의 구조(18종, 누락 0, null 에는 사유, 간격 재계산 일치).
##   D. outliers.json = 수정 전 표에서 abs(간격) > 0.100초인 id 집합. 수정 대상(TM_FIXES)은 그 집합 안. 수정한 항목은 수정 후 0.100초 이하.
## 실행: godot --headless --path . --script res://tests/test_p1_01.gd
## C·D 는 실제 창에서 만든 산출물을 읽는다 (headless 에서는 렌더링이 없어 다시 만들 수 없다).
##   만드는 법: godot --path . --resolution 1280x720 res://scenes/slice.tscn -- --mode=timing --label=before  (수정 후에는 --label=after)
const GameData = preload("res://scripts/core/game_data.gd")
const SpellFx = preload("res://scripts/fx/spell_fx.gd")
const Battle = preload("res://scripts/ui/battle_screen.gd")
const Slice = preload("res://scripts/dev/slice_capture.gd")

const DIR := "res://captures/slice/timing/"
const TH_US := 100000

var passed := 0
var failed := 0
var _calls: Array = []


func check(ok: bool, msg: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", msg)


func _probe(kind: String, info: Dictionary) -> void:
	_calls.append([kind, info])


func _load(name_: String):
	if not FileAccess.file_exists(DIR + name_):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(DIR + name_))


func _over(row: Dictionary) -> bool:
	for k in ["gap_number_minus_vfx_us", "gap_hp_minus_vfx_us"]:
		if row.get(k) != null and absf(float(row[k])) > float(TH_US):
			return true
	return false


func _sorted(a: Array) -> Array:
	var b := a.duplicate()
	b.sort()
	return b


func _init() -> void:
	# --- A. 계측 콜백 기본 꺼짐
	var fx = SpellFx.new()
	check(not fx.probe.is_valid(), "SpellFx.probe 기본값은 빈 Callable")
	fx._tp("f", "p")
	check(_calls.is_empty(), "probe 가 없으면 _tp 는 아무것도 호출하지 않음")
	check(not fx._tp_cb("f", "p").is_valid(), "probe 가 없으면 _tp_cb 는 빈 Callable (트윈에 붙지 않음)")
	fx.probe = _probe
	fx._tp("fn_a", "point_a")
	fx._tp("fn_a", "pre", false)
	check(_calls.size() == 2 and _calls[0][0] == "vfx" and _calls[0][1] == {"fn": "fn_a", "point": "point_a", "ref": true} and _calls[1][1]["ref"] == false, "probe 연결 시 _tp 가 기준점·선행 박자를 구분해 알림")
	check(fx._tp_cb("f", "p").is_valid(), "probe 연결 시 _tp_cb 는 호출 가능")
	fx.free()
	var bt = Battle.new()
	check(not bt.timing_probe.is_valid(), "BattleScreen.timing_probe 기본값은 빈 Callable")
	_calls.clear()
	bt._tm("number", {"text": "x", "kind": ""})
	check(_calls.is_empty(), "timing_probe 가 없으면 _tm 은 아무것도 호출하지 않음")
	bt.timing_probe = _probe
	bt._tm("hp", {"target": "enemy"})
	check(_calls.size() == 1 and _calls[0][0] == "hp", "timing_probe 연결 시 _tm 이 알림")
	bt.free()

	# --- B. 대상 18종
	var d = GameData.new()
	d.load_all("res://")
	d.set_experiments({})
	var want: Array = []
	for c in d.cards:
		want.append(String(c["id"]))
	for f in d.fusions:
		want.append(String(f.get("id", "%s_%s" % [f["a"], f["b"]])))
	check(d.cards.size() == 12 and d.fusions.size() == 6 and want.size() == 18, "실험을 끈 GameData: 카드 12 + 융합 6")
	for k in d.exp_def.get("default", {}).keys():
		var v = d.exp_def["default"][k]
		check((typeof(v) == TYPE_BOOL and v == false) or (typeof(v) == TYPE_STRING and v == ""), "experiments.json 기본값 꺼짐: %s" % k)
	for id in want:
		check(id in SpellFx.BESPOKE, "전용 연출 분기 목록에 %s" % id)
	check(Slice.TM_THRESHOLD_US == TH_US, "임계값 0.100초 = 100000µs")

	# --- C. 전후 표
	var tables := {}
	for label in ["before", "after"]:
		var t = _load("timing_%s.json" % label)
		check(t is Dictionary, "timing_%s.json 있음" % label)
		if not (t is Dictionary):
			continue
		tables[label] = t
		var ids: Array = []
		for r in t["rows"]:
			ids.append(String(r["id"]))
		var uniq := {}
		for id in ids:
			uniq[id] = true
		check(ids.size() == 18 and uniq.size() == 18, "%s: 중복 없는 18개 id" % label)
		check(_sorted(ids) == _sorted(want), "%s: id 집합 = GameData 카드 12 + 융합 6" % label)
		check(int(t["instrumentation_errors"]) == 0, "%s: 계측 오류 0" % label)
		check(String(t["conditions"]["speed"]).begins_with("1x") and String(t["conditions"]["display_driver"]) != "headless", "%s: 1x, 실제 렌더링" % label)
		for k in t["conditions"]["experiments"].keys():
			var v = t["conditions"]["experiments"][k]
			check((typeof(v) == TYPE_BOOL and v == false) or (typeof(v) == TYPE_STRING and v == ""), "%s: 실험 %s 꺼짐" % [label, k])
		for r in t["rows"]:
			var id := String(r["id"])
			check(r["errors"].is_empty(), "%s %s: 오류 없음" % [label, id])
			check(r["type"] == ("fusion" if id.contains("_") else "card"), "%s %s: 카드·융합 구분" % [label, id])
			check(r.get("vfx") is Dictionary and r.get("on_impact") is Dictionary and String(r.get("vfx_path", "")) != "" and String(r.get("vfx_reference_point", "")) != "" and String(r.get("vfx_fn", "")) != "",
				"%s %s: VFX 경로·기준점·명중 콜백 시각 있음" % [label, id])
			var dmg: bool = r["effect"] in ["damage", "expose_damage"]
			var heal: bool = r["effect"] in ["heal", "guard_heal"]
			if dmg or heal:
				var ok: bool = r.get("number") is Dictionary and r.get("hp") is Dictionary
				check(ok, "%s %s: 숫자·HP 표시 시각 있음" % [label, id])
				if ok:
					check(r["number"]["target"] == ("enemy" if dmg else "player") and r["number"]["kind"] == ("enemy_damage" if dmg else "player_heal") and r["hp"]["target"] == r["number"]["target"],
						"%s %s: 대상·숫자 종류 (적 피해 / 아군 회복)" % [label, id])
					var diff := int(r["hp"]["hp_after"]) - int(r["hp"]["hp_before"])
					check((dmg and diff == -int(r["engine"]["damage"]) and diff < 0 and int(r["hp"]["hp_after"]) > 0) or (heal and diff == int(r["engine"]["heal"]) and diff > 0),
						"%s %s: HP 표시 전후 값이 엔진 결과와 같고 실제로 변함" % [label, id])
					check(int(r["gap_number_minus_vfx_us"]) == int(r["number"]["t_us"]) - int(r["vfx"]["t_us"]) and int(r["gap_hp_minus_vfx_us"]) == int(r["hp"]["t_us"]) - int(r["vfx"]["t_us"]),
						"%s %s: 간격 = 표시 시각 − VFX 시각" % [label, id])
					check(int(r["vfx"]["t_us"]) > 0 and int(r["number"]["t_us"]) > 0 and int(r["hp"]["t_us"]) > 0, "%s %s: 시각이 0 으로 채워지지 않음" % [label, id])
			else:
				check(r.get("number") == null and r.get("hp") == null and r.get("gap_number_minus_vfx_us") == null and r.get("gap_hp_minus_vfx_us") == null
					and String(r.get("number_null_reason", "")) != "" and String(r.get("hp_null_reason", "")) != "", "%s %s: 해당 없는 열은 null + 사유" % [label, id])

	# --- D. 초과 목록
	var o = _load("outliers.json")
	check(o is Dictionary, "outliers.json 있음")
	if o is Dictionary and tables.has("before") and tables.has("after"):
		var over_ids: Array = []
		for r in tables["before"]["rows"]:
			if _over(r):
				over_ids.append(String(r["id"]))
		var listed: Array = []
		for e in o["outliers"]:
			listed.append(String(e["id"]))
		check(_sorted(listed) == _sorted(over_ids) and _sorted(o["outlier_ids"]) == _sorted(over_ids), "outliers.json id 집합 = 수정 전 표의 초과 집합 %s" % str(over_ids))
		for id in Slice.TM_FIXES.keys():
			check(id in over_ids, "수정 대상 %s 는 초과 집합 안" % id)
		check(_sorted(o["fixed_ids"]) == _sorted(Slice.TM_FIXES.keys()), "fixed_ids = TM_FIXES")
		var after_by := {}
		for r in tables["after"]["rows"]:
			after_by[String(r["id"])] = r
		for e in o["outliers"]:
			var id := String(e["id"])
			check(e["after"] is Dictionary and int(e["after"]["gap_number_minus_vfx_us"]) == int(after_by[id]["gap_number_minus_vfx_us"]), "초과 %s: 수정 후 간격이 표와 같음" % id)
			if e["fixed"]:
				check(not _over(after_by[id]) and e["still_over"] == false, "수정한 %s: 수정 후 두 간격 모두 0.100초 이하" % id)
			else:
				check(String(e["reason"]) != "", "보류한 %s: 사유 있음" % id)
		check(o["over_in_after_but_not_before"].is_empty(), "수정 후에 새로 초과가 된 마법 없음")

	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
