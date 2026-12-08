extends RefCounted
## data/*.json 로더 + 검증. 모든 수치/순서의 단일 기준은 JSON이다.
## UI와 무관한 순수 데이터 모듈 (헤드리스 테스트에서 그대로 사용).

const ELEMENTS := ["fire", "water", "earth", "wind", "light", "dark"]
const CARD_EFFECTS := ["damage", "expose", "guard", "heal", "cleanse"]
const FUSION_EFFECTS := ["damage", "expose_damage", "guard_heal"]
## 배분 풀에서 제외하는 효과: 정화는 현재 적이 디버프를 부여하지 않아 실질 효과가 없다 (GAME_DESIGN 판정 순서).
const DEAL_EXCLUDED_EFFECTS := ["cleanse"]
## 실험 card_roles 가 켜졌을 때만 카드에 허용하는 효과 (기본 데이터에는 없다).
const CARD_EFFECTS_EXPERIMENT := ["expose_damage"]

## 성장 유물 실험의 두 변형(교체형 growth_relics / 추가형 growth_relics_add)은 같은 정의(exp_def.growth_relics)를 쓰며 동시에 켤 수 없다.
const GROWTH_RELIC_DEF := "growth_relics"
const EXCLUSIVE_EXPERIMENTS := [["growth_relics", "growth_relics_add"]]
## 성장 유물 정의가 쓸 수 있는 훅 (BattleEngine.resolve_turn 이 성장 실험이 켜졌을 때만 평가한다).
const GROWTH_RELIC_HOOKS := ["burn_catalyst", "burn_bonus", "expose_bonus", "disrupt_bonus", "overheal_guard", "curse_consume_bonus"]

const ELEMENT_KO := {
	"fire": "화(火)", "water": "수(水)", "earth": "토(土)",
	"wind": "풍(風)", "light": "빛", "dark": "암흑",
}
const ELEMENT_COLOR := {
	"fire": Color("#E65A32"), "water": Color("#478ED1"), "earth": Color("#A58A59"),
	"wind": Color("#62C6AD"), "light": Color("#EACB72"), "dark": Color("#9564D2"),
}

var root := "res://"
var data_dir := "data/"
var relics: Array = []
var relic_by_id: Dictionary = {}
var dungeon: Dictionary = {}
var fx_profiles: Dictionary = {}
var cards: Array = []
var card_by_id: Dictionary = {}
var deal_pool: Array = []          # 배분 가능한 카드 id
var fusions: Array = []
var fusion_by_pair: Dictionary = {} # "a|b" -> recipe (a = 앞 슬롯 원소, b = 뒤 슬롯 원소)
var enemies: Array = []
var enemy_by_id: Dictionary = {}
var rules: Dictionary = {}
var load_errors: Array = []
## 게임성 실험 (data/experiments.json). exp 가 비어 있거나 전부 꺼져 있으면 v1.0 과 같은 결과.
var exp_def: Dictionary = {}
var exp: Dictionary = {"resonance": false, "recipe": "", "golem_break": false, "fusion_roles": false, "growth_relics": false, "growth_rewards": false, "card_roles": false, "growth_relics_add": false}
## 마지막 set_experiments() 가 거부된 사유 ("" = 거부되지 않음).
var exp_error := ""
var _base_cards: Array = []
var _base_fusions: Array = []
var _base_relics: Array = []


func load_all(root_path := "res://", data_path := "data/") -> bool:
	root = root_path
	data_dir = data_path
	load_errors.clear()
	cards = _read_json(data_dir + "cards.json", [])
	fusions = _read_json(data_dir + "fusions.json", [])
	enemies = _read_json(data_dir + "enemies.json", [])
	rules = _read_json(data_dir + "rules.json", {})
	relics = _read_json(data_dir + "relics.json", [], true)
	dungeon = _read_json(data_dir + "dungeon.json", {}, true)
	fx_profiles = _read_json(data_dir + "fx_profiles.json", {}, true)
	relic_by_id.clear()
	for r in relics:
		relic_by_id[r["id"]] = r
	for c in cards:
		c["value"] = int(c.get("value", 0))
	_index_cards()
	exp_def = _read_json(data_dir + "experiments.json", {}, true)
	for r in exp_def.get("recipes", []):
		for k in ["value", "expose", "heal", "end_heal", "attack_reduce", "attack_reduce_boss"]:
			if r.has(k):
				r[k] = int(r[k])
	fusion_by_pair.clear()
	for f in fusions:
		f["value"] = int(f.get("value", 0))
		if f.has("expose"):
			f["expose"] = int(f["expose"])
		if f.has("heal"):
			f["heal"] = int(f["heal"])
		fusion_by_pair[pair_key(f["a"], f["b"])] = f
	enemy_by_id.clear()
	for e in enemies:
		e["hp"] = int(e["hp"])
		e["armor"] = int(e.get("armor", 0))
		var pat: Array = []
		for row in e["pattern"]:
			var r: Array = []
			for v in row:
				r.append(int(v))
			pat.append(r)
		e["pattern"] = pat
		enemy_by_id[e["id"]] = e
	for k in ["player_hp", "hand_size", "slots", "free_redeal_per_battle", "fallback_guard", "seed"]:
		if rules.has(k):
			rules[k] = int(rules[k])
	_base_cards = cards.duplicate(true)
	_base_fusions = fusions.duplicate(true)
	_base_relics = relics.duplicate(true)
	return load_errors.is_empty()


## 카드 배열 → id 인덱스·배분 풀 (load_all 과 set_experiments 가 같은 함수를 쓴다).
func _index_cards() -> void:
	card_by_id.clear()
	deal_pool.clear()
	for c in cards:
		card_by_id[c["id"]] = c
		if not (c["effect"] in DEAL_EXCLUDED_EFFECTS):
			deal_pool.append(c["id"])


## 실험 켜기/끄기. cfg: {"resonance": bool, "recipe": "water_light" 또는 "", "golem_break": bool}
## 신규 융합은 한 번에 최대 1종만 활성 (기존 6종은 항상 유지).
## 반환: true = 적용됨. false = 거부됨(동시에 켤 수 없는 실험이 함께 켜진 입력) — 이전 설정·데이터를 그대로 두고 exp_error 에 사유를 남긴다.
func set_experiments(cfg: Dictionary) -> bool:
	exp_error = _exclusive_conflict(cfg)
	if exp_error != "":
		return false
	exp = {"resonance": bool(cfg.get("resonance", false)), "recipe": String(cfg.get("recipe", "")), "golem_break": bool(cfg.get("golem_break", false)),
		"fusion_roles": bool(cfg.get("fusion_roles", false)), "growth_relics": bool(cfg.get("growth_relics", false)), "growth_rewards": bool(cfg.get("growth_rewards", false)),
		"card_roles": bool(cfg.get("card_roles", false)), "growth_relics_add": bool(cfg.get("growth_relics_add", false))}
	# 항상 기본 데이터를 먼저 복원한 다음 켜진 패치만 적용한다 (반복 호출·끄기에 잔여 상태 없음).
	cards = _base_cards.duplicate(true)
	if exp_on("card_roles"):
		for c in cards:
			var card_patch: Dictionary = exp_def["card_roles"].get(c["id"], {})
			c.merge(card_patch, true)
			for k in ["value", "expose", "heal"]:
				if c.has(k):
					c[k] = int(c[k])
	_index_cards()
	fusions = _base_fusions.duplicate(true)
	relics = _base_relics.duplicate(true)
	if exp_on("fusion_roles"):
		for f in fusions:
			var key := String(f["a"]) + "_" + String(f["b"])
			var patch_values: Dictionary = exp_def["fusion_roles"].get(key, {})
			f.merge(patch_values, true)
	if exp_on("growth_relics"):
		for r in relics:
			var patch_values: Dictionary = exp_def["growth_relics"].get(r["id"], {})
			r.merge(patch_values, true)
	elif exp_on("growth_relics_add"):
		# 추가형: 원래 정의(hook·when·limit·amount)는 그대로 두고, 교체형과 같은 정의 사전을 보조 효과("aux")로 연결한다.
		# aux 는 exp_def 의 사전을 복사하지 않고 그대로 가리킨다 (읽기 전용 — 엔진은 값을 읽기만 한다).
		for r in relics:
			var defs: Dictionary = exp_def.get(GROWTH_RELIC_DEF, {})
			if not defs.has(r["id"]):
				continue
			var aux: Dictionary = defs[r["id"]]
			r["aux"] = aux
			r["desc"] = "%s 추가: %s" % [String(r["desc"]), String(aux.get("desc", ""))]
			# 보상 후보 풀은 교체형과 같게 둔다 (달의 목걸이: 보조 효과는 1지역에서도 발동 가능).
			for k in ["available", "unavailable_reason"]:
				if aux.has(k):
					r[k] = aux[k]
	relic_by_id.clear()
	for r in relics:
		relic_by_id[r["id"]] = r
	fusion_by_pair.clear()
	for f in fusions:
		fusion_by_pair[pair_key(f["a"], f["b"])] = f
	var found := false
	for r in exp_def.get("recipes", []):
		if r["id"] == exp["recipe"] and not fusion_by_pair.has(pair_key(r["a"], r["b"])):
			fusion_by_pair[pair_key(r["a"], r["b"])] = r
			found = true
	if not found:
		exp["recipe"] = ""
	return true


## 동시에 켤 수 없는 실험이 함께 켜져 있으면 사유 문자열, 아니면 "".
static func _exclusive_conflict(cfg: Dictionary) -> String:
	for group in EXCLUSIVE_EXPERIMENTS:
		var on: Array = []
		for k in group:
			if bool(cfg.get(k, false)):
				on.append(k)
		if on.size() > 1:
			return "동시에 켤 수 없는 실험: " + " + ".join(on)
	return ""


func exp_on(key: String) -> bool:
	if key == "growth_relics_add":
		# 추가형은 교체형과 같은 정의(exp_def.growth_relics)를 쓴다.
		return bool(exp.get(key, false)) and exp_def.has(key) and exp_def.has(GROWTH_RELIC_DEF)
	return bool(exp.get(key, false)) and exp_def.has(key)


static func pair_key(a: String, b: String) -> String:
	return a + "|" + b


func get_recipe(elem_a: String, elem_b: String) -> Dictionary:
	return fusion_by_pair.get(pair_key(elem_a, elem_b), {})


## rules.weakness 해석: key = 방어자 원소, value = 그 원소가 약한 공격 원소.
## (예: "fire": "water" → 화 속성 적은 수 속성 공격에 약하다.)
func is_weak(attack_element: String, defender_element: String) -> bool:
	return String(rules.get("weakness", {}).get(defender_element, "")) == attack_element


func weakness_of(defender_element: String) -> String:
	return String(rules.get("weakness", {}).get(defender_element, ""))


func encounter_count() -> int:
	return rules.get("encounters", []).size()


func validate() -> Array:
	var errs: Array = load_errors.duplicate()
	var ids := {}
	for c in cards:
		if ids.has(c["id"]):
			errs.append("중복 카드 id: %s" % c["id"])
		ids[c["id"]] = true
		if not (c["element"] in ELEMENTS):
			errs.append("카드 %s: 알 수 없는 원소 %s" % [c["id"], c["element"]])
		if not (c["effect"] in CARD_EFFECTS) and not (exp_on("card_roles") and c["effect"] in CARD_EFFECTS_EXPERIMENT):
			errs.append("카드 %s: 알 수 없는 효과 %s" % [c["id"], c["effect"]])
		if c["effect"] == "expose_damage" and not c.has("expose"):
			errs.append("카드 %s: expose 값 없음" % c["id"])
		if not FileAccess.file_exists(root + String(c.get("art", ""))):
			errs.append("카드 %s: 아트 없음 %s" % [c["id"], c.get("art", "")])
	var pairs := {}
	for f in fusions:
		var k := pair_key(f["a"], f["b"])
		if pairs.has(k):
			errs.append("중복 융합 레시피: %s" % k)
		pairs[k] = true
		for el in [f["a"], f["b"], f["element"]]:
			if not (el in ELEMENTS):
				errs.append("융합 %s: 알 수 없는 원소 %s" % [k, el])
		if not (f["effect"] in FUSION_EFFECTS):
			errs.append("융합 %s: 알 수 없는 효과 %s" % [k, f["effect"]])
		if f["effect"] == "expose_damage" and not f.has("expose"):
			errs.append("융합 %s: expose 값 없음" % k)
		if f["effect"] == "guard_heal" and not f.has("heal"):
			errs.append("융합 %s: heal 값 없음" % k)
	var slots := int(rules.get("slots", 0))
	for e in enemies:
		if not (e["element"] in ELEMENTS):
			errs.append("적 %s: 알 수 없는 원소" % e["id"])
		if e["pattern"].is_empty():
			errs.append("적 %s: 패턴 없음" % e["id"])
		for row in e["pattern"]:
			if row.size() != slots:
				errs.append("적 %s: 패턴 길이 %d != 슬롯 %d" % [e["id"], row.size(), slots])
		if not FileAccess.file_exists(root + String(e.get("art", ""))):
			errs.append("적 %s: 아트 없음" % e["id"])
	for enc in rules.get("encounters", []):
		if not enemy_by_id.has(enc):
			errs.append("encounters에 없는 적: %s" % enc)
	for el in ELEMENTS:
		if not rules.get("weakness", {}).has(el):
			errs.append("weakness 누락: %s" % el)
	if deal_pool.is_empty():
		errs.append("배분 풀이 비어 있음")
	for k in ["player_hp", "hand_size", "slots", "free_redeal_per_battle", "weakness_multiplier", "fallback_guard", "encounters", "seed"]:
		if not rules.has(k):
			errs.append("rules.json 누락 키: %s" % k)
	return errs


func statuses() -> Dictionary:
	return rules.get("statuses", {})


func validate_relics() -> Array:
	var errs: Array = []
	var ids := {}
	for r in relics:
		if ids.has(r["id"]):
			errs.append("중복 유물 id: %s" % r["id"])
		ids[r["id"]] = true
		for k in ["ko", "desc", "rarity", "price", "hook", "icon", "limit", "stackable", "source"]:
			if not r.has(k):
				errs.append("유물 %s: %s 누락" % [r["id"], k])
		if not FileAccess.file_exists(root + String(r.get("icon", ""))):
			errs.append("유물 %s: 아이콘 없음" % r["id"])
	# --- 성장 유물 실험 (교체형·추가형 공통 정의)
	var conflict := _exclusive_conflict(exp)
	if conflict != "":
		errs.append("실험 설정: " + conflict)
	conflict = _exclusive_conflict(exp_def.get("default", {}))
	if conflict != "":
		errs.append("experiments.json default: " + conflict)
	var base_by_id := {}
	for r in _base_relics:
		base_by_id[r["id"]] = r
	var defs: Dictionary = exp_def.get(GROWTH_RELIC_DEF, {})
	for id in defs.keys():
		var d: Dictionary = defs[id]
		if not base_by_id.has(id):
			errs.append("성장 유물 정의 %s: 기본 유물에 없는 id" % id)
		if not (String(d.get("hook", "")) in GROWTH_RELIC_HOOKS):
			errs.append("성장 유물 정의 %s: 알 수 없는 훅 %s" % [id, d.get("hook", "")])
		for k in ["amount", "limit", "when", "desc"]:
			if not d.has(k):
				errs.append("성장 유물 정의 %s: %s 누락" % [id, k])
		if not (String(d.get("limit", "")) in ["turn", "battle", "none"]):
			errs.append("성장 유물 정의 %s: 알 수 없는 limit %s" % [id, d.get("limit", "")])
	for r in relics:
		if not r.has("aux"):
			continue
		var id: String = r["id"]
		if not exp_on("growth_relics_add"):
			errs.append("유물 %s: 추가형이 꺼져 있는데 보조 효과가 연결됨" % id)
		if not defs.has(id) or not is_same(r["aux"], defs[id]):
			errs.append("유물 %s: 보조 효과가 성장 유물 정의를 가리키지 않음" % id)
		var b: Dictionary = base_by_id.get(id, {})
		for k in ["hook", "amount", "limit", "when"]:
			if b.is_empty() or r.get(k) != b.get(k):
				errs.append("유물 %s: 추가형에서 원래 %s 이(가) 바뀜" % [id, k])
		if String(r["aux"].get("hook", "")) == String(r.get("hook", "")):
			errs.append("유물 %s: 보조 효과 훅이 원래 훅과 같음" % id)
	if exp_on("growth_relics_add"):
		for id in defs.keys():
			if relic_by_id.has(id) and not relic_by_id[id].has("aux"):
				errs.append("유물 %s: 추가형인데 보조 효과가 연결되지 않음" % id)
	return errs


func _read_json(rel: String, fallback, optional := false):
	var path := root + rel
	if not FileAccess.file_exists(path):
		if not optional:
			load_errors.append("파일 없음: " + path)
		return fallback
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed == null:
		load_errors.append("JSON 파싱 실패: " + path)
		return fallback
	return parsed
