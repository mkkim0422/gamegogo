extends SceneTree
## P0-05: 화염 폭풍(fire_wind)·집중 화염(wind_fire) 동시 기회 턴의 선택 집계 (단일 턴 집계 — 전체 회차 결과가 아니다).
## 입력: tests/sim_exp.gd --metrics=1 이 남긴 <변형>__<정책>__<from>_<to>.turns.jsonl (P0-02 턴 계측: 제출 직전 손패 + 제출 계획).
## 기회 판정은 tests/sim_audit_p0_03.gd 의 fuse_opportunities() (TurnPlan.can_fuse 기준)를 그대로 쓴다.
## 실행: godot --headless --path . --script res://tests/sim_opp_p0_05.gd -- --in=captures/sim_p0_05/raw --out=captures/sim_p0_05/opportunity.json
## 게임 규칙·정책·RNG 를 건드리지 않는다. 자동 정책의 선택을 세는 것이며 사람의 선택·재미의 근거가 아니다.
##
## 정의 (표본 단위: 제출 턴 1개)
##   opp         = 그 턴의 손패에서 fire_wind 와 wind_fire 가 둘 다 합법 융합 기회인 턴 수 (동시 기회 분모)
##   both        = 제출 계획에 두 융합이 모두 들어간 턴 수
##   storm_only  = 화염 폭풍만 들어간 턴 수,  focus_only = 집중 화염만 들어간 턴 수
##   neither     = 둘 다 들어가지 않은 턴 수 (다른 융합·개별 카드·방어를 낸 턴 포함)
##   opp == both + storm_only + focus_only + neither
##   storm_planned = both + storm_only, focus_planned = both + focus_only (각 융합을 계획에 넣은 턴 수)
##   opp_two_pairs = 동시 기회 턴 중 화 2장 이상 + 풍 2장 이상이라 한 계획에 둘 다 넣을 수 있는 턴 수 (both 의 상한)
##   one_sided   = 둘 중 하나만 기회인 턴 수 (두 레시피는 같은 원소 쌍의 순서만 달라 0 이어야 한다. 점검 값)
##   turns       = 전체 제출 턴 수
## 보스 여부: 턴 기록의 tier == "boss".

const Sim = preload("res://tests/sim_exp.gd")
const Audit = preload("res://tests/sim_audit_p0_03.gd")

const STORM := "fire_wind"
const FOCUS := "wind_fire"
const KEYS := ["turns", "opp", "both", "storm_only", "focus_only", "neither", "storm_planned", "focus_planned", "opp_two_pairs", "one_sided"]


static func new_bucket() -> Dictionary:
	var b := {}
	for k in KEYS:
		b[k] = 0
	return b


## 동시 기회 턴이면 "both" / "storm_only" / "focus_only" / "neither", 아니면 "".
static func classify(data, hand: Array, plan_rec: Dictionary) -> String:
	var opp: Array = Audit.fuse_opportunities(data, hand)
	if not (STORM in opp and FOCUS in opp):
		return ""
	var s := false
	var f := false
	for fu in plan_rec["f"]:
		if String(fu[1]) == STORM:
			s = true
		elif String(fu[1]) == FOCUS:
			f = true
	if s and f:
		return "both"
	if s:
		return "storm_only"
	if f:
		return "focus_only"
	return "neither"


## 화 2장 이상 + 풍 2장 이상 (한 계획의 슬롯 4칸에 두 융합을 모두 넣을 수 있는 손패).
static func both_in_one_plan(data, hand: Array) -> bool:
	var fire := 0
	var wind := 0
	for id in hand:
		var el := String(data.card_by_id[id]["element"])
		if el == "fire":
			fire += 1
		elif el == "wind":
			wind += 1
	return fire >= 2 and wind >= 2


static func add(b: Dictionary, data, hand: Array, plan_rec: Dictionary) -> void:
	b["turns"] += 1
	var c := classify(data, hand, plan_rec)
	if c == "":
		var opp: Array = Audit.fuse_opportunities(data, hand)
		if STORM in opp or FOCUS in opp:
			b["one_sided"] += 1
		return
	b["opp"] += 1
	b[c] += 1
	if c == "both" or c == "storm_only":
		b["storm_planned"] += 1
	if c == "both" or c == "focus_only":
		b["focus_planned"] += 1
	if both_in_one_plan(data, hand):
		b["opp_two_pairs"] += 1


func _init() -> void:
	var in_dir := ""
	var out_path := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--in="): in_dir = a.substr(5)
		elif a.begins_with("--out="): out_path = a.substr(6)
	if in_dir == "" or out_path == "":
		print("usage: -- --in=<raw 폴더> --out=<출력 json>")
		quit(2)
		return
	var dir := DirAccess.open("res://" + in_dir)
	if dir == null:
		print("input folder not found: ", in_dir)
		quit(2)
		return
	var names: Array = []
	for n in dir.get_files():
		if n.ends_with(".turns.jsonl"):
			names.append(n)
	names.sort()
	if names.is_empty():
		print("no *.turns.jsonl in ", in_dir)
		quit(2)
		return
	var groups := {}
	var data_by_variant := {}
	var bad_lines := 0
	for n in names:
		var f := FileAccess.open("res://%s/%s" % [in_dir, n], FileAccess.READ)
		while not f.eof_reached():
			var line := f.get_line()
			if line.strip_edges() == "":
				continue
			var row = JSON.parse_string(line)
			if not (row is Dictionary) or not row.has("hand") or not row.has("plan"):
				bad_lines += 1
				continue
			var variant := String(row["variant"])
			if not data_by_variant.has(variant):
				var d = Sim.make_data(variant)   # 그 변형의 규칙으로 기회를 판정한다 (변형마다 새 인스턴스)
				if d == null:
					print("cannot build data for variant ", variant, ": ", Sim.make_error)
					quit(1)
					return
				data_by_variant[variant] = d
			var key := "%s|%s" % [variant, String(row["policy"])]
			if not groups.has(key):
				groups[key] = {"variant": variant, "policy": String(row["policy"]), "files": [],
					"boss": new_bucket(), "non_boss": new_bucket(), "all": new_bucket()}
			var g: Dictionary = groups[key]
			if not (n in g["files"]):
				g["files"].append(n)
			var hand: Array = row["hand"]
			var is_boss: bool = String(row["tier"]) == "boss"
			add(g["boss" if is_boss else "non_boss"], data_by_variant[variant], hand, row["plan"])
			add(g["all"], data_by_variant[variant], hand, row["plan"])
		f.close()
	var out_groups: Array = []
	var keys: Array = groups.keys()
	keys.sort()
	var ok := bad_lines == 0
	for k in keys:
		var g: Dictionary = groups[k]
		for part in ["boss", "non_boss", "all"]:
			var b: Dictionary = g[part]
			if b["opp"] != b["both"] + b["storm_only"] + b["focus_only"] + b["neither"]:
				ok = false
		for kk in KEYS:
			if g["all"][kk] != g["boss"][kk] + g["non_boss"][kk]:
				ok = false
		out_groups.append(g)
	var doc := {"task": "P0-05", "unit": "submitted turn (single-turn tally, not a full-run result)",
		"storm": STORM, "focus": FOCUS, "input_dir": in_dir, "bad_lines": bad_lines, "checks_ok": ok, "groups": out_groups}
	var of := FileAccess.open("res://" + out_path, FileAccess.WRITE)
	of.store_string(JSON.stringify(doc, " ") + "\n")
	of.close()
	print("groups=", out_groups.size(), " bad_lines=", bad_lines, " checks_ok=", ok)
	quit(0 if ok else 1)
