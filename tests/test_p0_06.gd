extends SceneTree
## P0-06: 시뮬 보상 선택 정책(first / random / build_fit) 검사.
##   빈 후보·단일 후보, first 의 첫 칸, build_fit 의 그룹 우선·저체력 우선·동점 순서,
##   random 의 고정 시드 재현·첫 칸 외 선택, A 와 D_rewards 의 선택 일치, 정책 호출 전후 GameRun.rng.state 불변,
##   sim_exp.gd 의 --reward-policy 옵션(알 수 없는 값 거부, 생략 = first, 파일명, 기록 형식) 소형 실행.
## 실행: godot --headless --path . --script res://tests/test_p0_06.gd
## 소형 실행은 captures/sim_p0_06/_test_tmp 에 파일을 만들고 끝날 때 지운다.
const GameData = preload("res://scripts/core/game_data.gd")
const GameRun = preload("res://scripts/core/game_run.gd")
const Sim = preload("res://tests/sim_exp.gd")
const RP = preload("res://tests/sim_reward_p0_06.gd")

const TMP := "captures/sim_p0_06/_test_tmp"

var passed := 0
var failed := 0


func check(ok: bool, msg: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", msg)


func read_rows(path: String) -> Array:
	var out: Array = []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return out
	while not f.eof_reached():
		var line := f.get_line()
		if line.strip_edges() != "":
			out.append(JSON.parse_string(line))
	f.close()
	return out


func run_sim(args: Array) -> int:
	var all: Array = ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/sim_exp.gd", "--"]
	all.append_array(args)
	var output: Array = []
	return OS.execute(OS.get_executable_path(), all, output, true)


func _init() -> void:
	var file_before := FileAccess.get_file_as_string("res://data/experiments.json")
	var da = Sim.make_data("A")
	var dd = Sim.make_data("D_rewards")
	check(da != null and dd != null, "A·D_rewards 데이터 생성")
	var cfg: Dictionary = RP.config_of(da)
	var cfg_d: Dictionary = RP.config_of(dd)

	# --- A. 정책 목록·기본값·설정 원천
	check(RP.POLICIES == ["first", "random", "build_fit"] and RP.DEFAULT_POLICY == "first", "정책 3종, 기본 first")
	check(RP.is_valid("first") and RP.is_valid("random") and RP.is_valid("build_fit") and not RP.is_valid("greedy") and not RP.is_valid(""), "알 수 없는 정책 판별")
	check(RP.APPLIED_PHASES == ["reward"], "적용 범위는 전투 보상(reward)뿐")
	var raw: Dictionary = JSON.parse_string(file_before)
	check(cfg["groups"] == raw["growth_rewards"]["groups"] and cfg["survival"] == raw["growth_rewards"]["survival"]
		and is_equal_approx(cfg["low_hp_ratio"], float(raw["growth_rewards"]["low_hp_ratio"])), "build_fit 설정 = experiments.json 의 growth_rewards 정의")
	check(cfg == cfg_d, "A 와 D_rewards 가 같은 build_fit 설정을 읽는다")
	check(raw["default"]["growth_rewards"] == false, "default.growth_rewards = false")
	check(da.exp_on("growth_rewards") == false and dd.exp_on("growth_rewards") == true, "A 는 꺼짐, D_rewards 는 켜짐")
	var diff: Array = []
	for k in da.exp:
		if da.exp[k] != dd.exp[k]:
			diff.append(k)
	check(diff == ["growth_rewards"], "A 와 D_rewards 의 유효 실험 설정 차이는 growth_rewards 하나 (%s)" % str(diff))

	# --- B. 빈 후보 / 단일 후보 / first
	for p in RP.POLICIES:
		var r0 := RP.make_rng(3)
		var s_before := r0.state
		check(RP.choose(p, [], r0, ["phoenix_heart"], 10, 120, cfg) == -1, "%s: 빈 후보 = -1" % p)
		check(r0.state == s_before, "%s: 빈 후보에서는 난수를 뽑지 않는다" % p)
		check(RP.choose(p, ["ember_shard"], RP.make_rng(3), [], 120, 120, cfg) == 0, "%s: 단일 후보 = 0번 칸" % p)
		check(RP.choose(p, ["ember_shard"], RP.make_rng(3), ["phoenix_heart"], 10, 120, cfg) == 0, "%s: 단일 후보(저체력) = 0번 칸" % p)
	check(RP.choose("first", ["armillary", "ember_shard", "stone_seal"], RP.make_rng(1), ["phoenix_heart"], 10, 120, cfg) == 0, "first: 빌드·체력과 무관하게 첫 칸")
	check(RP.choose("bogus", ["armillary"], RP.make_rng(1), [], 120, 120, cfg) == -2, "알 수 없는 정책 = -2")

	# --- C. build_fit
	# 그룹 점수
	check(RP.group_score("ember_shard", ["phoenix_heart"], cfg) == 1, "화 그룹 보유 1 → 화 후보 점수 1")
	check(RP.group_score("ember_shard", ["phoenix_heart", "frozen_heart"], cfg) == 1, "다른 그룹 보유는 더하지 않는다")
	check(RP.group_score("coral_pendant", ["frozen_heart", "stone_seal", "phoenix_heart"], cfg) == 2, "수·지 그룹 보유 2 → 점수 2")
	check(RP.group_score("fate_ring", ["armillary", "hourglass"], cfg) == 0, "유틸리티 그룹은 점수 0")
	check(RP.group_score("no_such_relic", ["phoenix_heart"], cfg) == 0, "미분류 후보는 점수 0")
	check(RP.group_score("ember_shard", [], cfg) == 0, "보유 유물이 없으면 점수 0")
	# 그룹 우선
	check(RP.choose("build_fit", ["armillary", "coral_pendant", "ember_shard"], null, ["phoenix_heart"], 120, 120, cfg) == 2, "그룹 우선: 화 보유 → 화 후보(2번 칸)")
	check(RP.choose("build_fit", ["ember_shard", "coral_pendant", "armillary"], null, ["frozen_heart", "stone_seal", "phoenix_heart"], 120, 120, cfg) == 1, "그룹 우선: 점수 2(수·지) > 1(화)")
	check(RP.choose("build_fit", ["no_such_relic", "jade_whistle"], null, ["storm_crown"], 120, 120, cfg) == 1, "그룹 우선: 미분류(0) < 풍(1)")
	# 저체력 우선 (경계: 비율이 low_hp_ratio 와 같으면 저체력)
	check(is_equal_approx(cfg["low_hp_ratio"], 0.45), "low_hp_ratio = 0.45")
	check(RP.is_low_hp(45, 100, cfg) and not RP.is_low_hp(46, 100, cfg) and RP.is_low_hp(54, 120, cfg) and not RP.is_low_hp(55, 120, cfg), "저체력 경계 (<= 0.45)")
	check(RP.choose("build_fit", ["ember_shard", "stone_seal"], null, ["phoenix_heart"], 54, 120, cfg) == 1, "저체력: 생존 후보(1번 칸)가 그룹 후보보다 우선")
	check(RP.choose("build_fit", ["ember_shard", "stone_seal"], null, ["phoenix_heart"], 55, 120, cfg) == 0, "체력 충분: 같은 입력에서 그룹 후보(0번 칸)")
	check(RP.choose("build_fit", ["armillary", "ember_shard"], null, ["phoenix_heart"], 10, 120, cfg) == 1, "저체력이어도 생존 후보가 없으면 그룹 점수로")
	check(RP.choose("build_fit", ["shadow_cloak", "ember_shard", "stone_seal"], null, ["frozen_heart"], 10, 120, cfg) == 2, "저체력: 생존 후보끼리는 그룹 점수(수·지 1 > 유틸리티 0)")
	check(RP.choose("build_fit", ["ember_shard", "guardian_crest", "shadow_cloak"], null, ["phoenix_heart"], 10, 120, cfg) == 1, "저체력: 생존 후보끼리 동점이면 앞 칸")
	# 동점 순서
	check(RP.choose("build_fit", ["storm_crown", "ember_shard", "stone_seal"], null, [], 120, 120, cfg) == 0, "동점(전부 0): 첫 칸")
	check(RP.choose("build_fit", ["armillary", "storm_crown", "jade_whistle"], null, ["storm_feather"], 120, 120, cfg) == 1, "동점(풍 1, 풍 1): 앞 칸(1번)")
	check(RP.choose("build_fit", ["jade_whistle", "storm_crown"], null, ["storm_feather"], 120, 120, cfg) == 0, "동점: 순서를 바꾸면 여전히 앞 칸(0번)")
	# 후보 배열·보유 목록을 바꾸지 않는다
	var ch_in: Array = ["armillary", "coral_pendant", "ember_shard"]
	var rel_in: Array = ["phoenix_heart"]
	RP.choose("build_fit", ch_in, null, rel_in, 10, 120, cfg)
	RP.choose("random", ch_in, RP.make_rng(1), rel_in, 10, 120, cfg)
	check(ch_in == ["armillary", "coral_pendant", "ember_shard"] and rel_in == ["phoenix_heart"], "후보 순서·보유 목록 불변")

	# --- D. random: 고정 시드 재현, 첫 칸 외 선택, 범위
	var fixed: Array = ["armillary", "coral_pendant", "ember_shard"]
	var seq_a: Array = []
	var seq_b: Array = []
	var ra := RP.make_rng(17)
	var rb := RP.make_rng(17)
	for i in 300:
		seq_a.append(RP.choose("random", fixed, ra, [], 120, 120, cfg))
		seq_b.append(RP.choose("random", fixed, rb, [], 120, 120, cfg))
	check(seq_a == seq_b, "random: 같은 시드 → 같은 선택열")
	var counts := [0, 0, 0]
	var in_range := true
	for s in seq_a:
		if s < 0 or s > 2:
			in_range = false
		else:
			counts[s] += 1
	check(in_range, "random: 칸 번호가 후보 범위 안")
	check(counts[1] > 0 and counts[2] > 0 and counts[0] > 0, "random: 첫 칸 외 후보도 선택 (%s)" % str(counts))
	check(counts[0] >= 60 and counts[1] >= 60 and counts[2] >= 60, "random: 300회에서 각 칸 60회 이상 (균등 추첨의 느슨한 점검, %s)" % str(counts))
	var seq_c: Array = []
	var rc := RP.make_rng(18)
	for i in 300:
		seq_c.append(RP.choose("random", fixed, rc, [], 120, 120, cfg))
	check(seq_c != seq_a, "random: 회차 시드가 다르면 선택열이 다르다")
	check(RP.make_rng(5).seed == 5 * 104729 + 6007 and RP.make_rng(5).state == RP.make_rng(5).state, "전용 RNG 초기화 규칙 (seed*104729+6007)")

	# --- E. 같은 후보·같은 회차 시드에서 A 와 D_rewards 의 선택이 같다
	var cases: Array = [
		[["armillary", "coral_pendant", "ember_shard"], ["phoenix_heart"], 120],
		[["ember_shard", "stone_seal"], ["phoenix_heart"], 30],
		[["storm_crown", "moon_pendant", "lantern"], ["abyss_mirror", "shadow_shard", "lantern"], 80],
		[["hourglass", "fate_ring"], [], 20],
	]
	var same := true
	for sd in [0, 1, 7, 59]:
		for p in RP.POLICIES:
			var r1 := RP.make_rng(sd)
			var r2 := RP.make_rng(sd)
			for c in cases:
				if RP.choose(p, c[0], r1, c[1], c[2], 120, cfg) != RP.choose(p, c[0], r2, c[1], c[2], 120, cfg_d):
					same = false
	check(same, "A·D_rewards: 같은 후보·같은 회차 시드 → 같은 선택 (3정책 × 4시드 × 4입력)")

	# --- F. 정책 호출 전후 GameRun.rng.state 불변 (실제 GameRun, 전투 보상 상태)
	for d in [da, dd]:
		var g = GameRun.new(d)
		g.start(5, {})
		g.relics = ["phoenix_heart"]
		g.hp = 40
		g.phase = "reward"
		g.pending = {"relic_choices": ["armillary", "stone_seal", "ember_shard"], "gold": 0, "aether": 0}
		var prng := RP.make_rng(5)
		for p in RP.POLICIES:
			var before: int = g.rng.state
			var slot: int = RP.choose_for_run(p, g, prng, RP.config_of(d))
			check(g.rng.state == before, "%s: 호출 전후 GameRun.rng.state 동일" % p)
			check(slot >= 0 and slot < 3, "%s: GameRun 후보에서 칸 선택 (%d)" % [p, slot])
			check(g.pending["relic_choices"] == ["armillary", "stone_seal", "ember_shard"] and g.relics == ["phoenix_heart"] and g.hp == 40, "%s: GameRun 상태 불변" % p)
		check(RP.choose_for_run("build_fit", g, prng, RP.config_of(d)) == 1, "GameRun 저체력(40/120): 생존 후보 stone_seal(1번 칸)")
		g.hp = 120
		check(RP.choose_for_run("build_fit", g, prng, RP.config_of(d)) == 2, "GameRun 체력 충분: 화 후보 ember_shard(2번 칸)")
		g.pending = {}
		var st0: int = prng.state
		check(RP.choose_for_run("random", g, prng, RP.config_of(d)) == -1 and prng.state == st0, "GameRun 후보 없음: -1, 난수 미사용")
		# 기존 경로로 적용
		g.pending = {"relic_choices": ["armillary", "stone_seal", "ember_shard"]}
		check(g.take_reward_relic("ember_shard") and g.relics == ["phoenix_heart", "ember_shard"], "take_reward_relic 으로 적용")
		check(not g.take_reward_relic("stone_seal"), "이미 고른 화면에서 다시 고르면 실패(false)")

	# --- G. sim_exp.gd 소형 실행 (시드 0~2, simple)
	var base: Array = ["--variant=D_rewards", "--policy=simple", "--from=0", "--to=3", "--out=" + TMP]
	check(run_sim(base + ["--reward-policy=bogus"]) == 1, "알 수 없는 보상 정책 → 종료 코드 1")
	check(not FileAccess.file_exists("res://%s/D_rewards__simple__bogus__0_3.jsonl" % TMP), "알 수 없는 보상 정책은 파일을 만들지 않는다")
	check(run_sim(base) == 0, "옵션 생략 실행")
	for p in RP.POLICIES:
		check(run_sim(base + ["--reward-policy=" + p, "--metrics=1"]) == 0, "--reward-policy=%s 실행" % p)
	var plain: Array = read_rows("res://%s/D_rewards__simple__0_3.jsonl" % TMP)
	check(plain.size() == 3, "옵션 생략: 기존 파일명 <변형>__<정책>__<from>_<to>.jsonl")
	var no_new := true
	for r in plain:
		if r.has("p0_06") or r.has("reward_policy") or r.has("p0_02"):
			no_new = false
	check(no_new, "옵션 생략: 행에 reward_policy·p0_06 필드 없음 (기존 스키마)")
	for p in RP.POLICIES:
		var rows: Array = read_rows("res://%s/D_rewards__simple__%s__0_3.jsonl" % [TMP, p])
		check(rows.size() == 3, "%s: 파일명에 보상 정책 포함" % p)
		check(FileAccess.file_exists("res://%s/D_rewards__simple__%s__0_3.meta.json" % [TMP, p])
			and FileAccess.file_exists("res://%s/D_rewards__simple__%s__0_3.turns.jsonl" % [TMP, p]), "%s: meta·turns 파일" % p)
		var meta = JSON.parse_string(FileAccess.get_file_as_string("res://%s/D_rewards__simple__%s__0_3.meta.json" % [TMP, p]))
		check(meta is Dictionary and meta.get("reward_policy", "") == p and meta["reward_policy_scope"]["applied_phases"] == ["reward"]
			and meta["experiments"]["growth_rewards"] == true, "%s: meta 에 보상 정책·적용 범위·실험 설정" % p)
		var ok_rec := true
		var screens := 0
		for r in rows:
			if r.get("reward_policy", "") != p or not r.has("p0_06") or not r["p0_06"]["errors"].is_empty():
				ok_rec = false
				continue
			for s in r["p0_06"]["screens"]:
				screens += 1
				var slot := int(s["slot"])
				if slot < 0 or slot >= s["offered"].size() or s["offered"][slot] != s["taken"] or not (s["taken"] in r["relic_ids"]):
					ok_rec = false
				if s["applied"] != (s["phase"] == "reward"):
					ok_rec = false
				if (not s["applied"] or p == "first") and slot != 0:
					ok_rec = false
		check(ok_rec and screens > 0, "%s: 화면 기록 — 획득 id = 제시[칸], 보유 목록에 포함, 정책 미적용 화면은 0번 칸 (화면 %d개)" % [p, screens])
		if p == "first":
			var same_rows := rows.size() == plain.size()
			for i in mini(rows.size(), plain.size()):
				for k in plain[i]:
					if k != "ms" and JSON.stringify(plain[i][k]) != JSON.stringify(rows[i].get(k)):
						same_rows = false
			check(same_rows, "명시적 first = 옵션 생략과 같은 회차 결과 (ms 제외 전 필드)")
	# 정리
	var dir := DirAccess.open("res://" + TMP)
	if dir != null:
		for n in dir.get_files():
			dir.remove(n)
		DirAccess.remove_absolute(ProjectSettings.globalize_path("res://" + TMP))
	check(not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("res://" + TMP)), "임시 폴더 정리")

	check(FileAccess.get_file_as_string("res://data/experiments.json") == file_before, "data/experiments.json 파일 불변")
	print("RESULT: ", passed, " passed, ", failed, " failed")
	quit(0 if failed == 0 else 1)
