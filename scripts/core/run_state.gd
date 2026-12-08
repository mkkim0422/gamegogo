extends RefCounted
## 전투 세션: 연속 전투(개발용 4연전 모드) 또는 던전의 단일 전투를 진행한다.
## HP 이월, 전투마다 무료 재배분 초기화, 승패/재시작.
## 무작위는 이 객체의 RNG 하나뿐(배분) → 같은 시드 + 같은 입력이면 같은 진행.
##
## opts (전부 선택, 없으면 v0.2 와 같은 동작):
##   encounters: [{id, tier}]  — 없으면 rules.encounters (마지막 = boss)
##   player_hp, relics, upgrades, extra_redeals

const BattleState = preload("res://scripts/core/battle_state.gd")
const TurnPlan = preload("res://scripts/core/turn_plan.gd")
const BattleEngine = preload("res://scripts/core/battle_engine.gd")

var data
var rng := RandomNumberGenerator.new()
var seed_value := 0
var restarts := 0
var battle_index := 0
var state
var plan
var run_outcome := "ongoing"   # ongoing / victory / defeat
var opts: Dictionary = {}
var encounters: Array = []
var first_deal := true         # 이번 전투의 첫 배분인지 (배분 유물용)
var kept_card := ""            # 모래시계로 보관한 카드
var action_used: Dictionary = {}   # 전투당 1회 능동 유물 (fate_ring, hourglass)
var gold_earned := 0           # 유물로 얻은 추가 골드 (던전 정산용)


func _init(game_data, seed_override := -1, options := {}) -> void:
	data = game_data
	opts = options
	start(seed_override if seed_override >= 0 else int(data.rules["seed"]))


func start(seed_in: int) -> void:
	seed_value = seed_in
	rng.seed = seed_in
	battle_index = 0
	run_outcome = "ongoing"
	gold_earned = 0
	encounters = []
	if opts.has("encounters"):
		encounters = opts["encounters"]
	else:
		var ids: Array = data.rules["encounters"]
		for i in ids.size():
			encounters.append({"id": ids[i], "tier": "boss" if i == ids.size() - 1 else "normal"})
	_begin_battle(0, int(opts.get("player_hp", data.rules["player_hp"])))


## 재시작: 기본 시드 + 재시작 횟수 (재현 가능하면서 매번 다른 배분)
func restart() -> void:
	restarts += 1
	start(int(data.rules["seed"]) + restarts)


func _begin_battle(idx: int, hp: int) -> void:
	var enc: Dictionary = encounters[idx]
	var enemy: Dictionary = data.enemy_by_id[enc["id"]]
	var prev_relics: Array = state.relics if state != null else opts.get("relics", [])
	var prev_up: Dictionary = state.upgrades if state != null else opts.get("upgrades", {})
	state = BattleState.new()
	state.player_max_hp = int(data.rules["player_hp"])
	state.player_hp = hp
	state.enemy_id = enemy["id"]
	state.enemy_element = enemy["element"]
	state.enemy_tier = enc.get("tier", "normal")
	var hp_mult := 1.0
	if state.enemy_tier == "elite":
		var el: Dictionary = data.dungeon.get("elite", {})
		hp_mult = float(el.get("hp_mult", 1.0))
		state.enemy_attack_bonus = int(el.get("attack_bonus", 0))
		state.enemy_armor = int(el.get("armor_bonus", 0))
	state.enemy_hp = int(round(int(enemy["hp"]) * hp_mult))
	state.enemy_max_hp = state.enemy_hp
	state.enemy_armor += int(enemy["armor"])
	state.expose = 0
	state.turn = 0
	state.relics = prev_relics.duplicate()
	state.upgrades = prev_up.duplicate()
	state.redeals_left = int(data.rules["free_redeal_per_battle"]) + int(opts.get("extra_redeals", 0)) + int(_relic_total("redeal_bonus"))
	plan = TurnPlan.new(int(data.rules["slots"]))
	first_deal = true
	kept_card = ""
	action_used = {}
	deal()


func _relic_total(hook: String) -> float:
	var t := 0.0
	for id in state.relics:
		var r: Dictionary = data.relic_by_id.get(id, {})
		if not r.is_empty() and r["hook"] == hook:
			t += float(r.get("amount", 0))
	return t


func has_relic_hook(hook: String) -> String:
	for id in state.relics:
		var r: Dictionary = data.relic_by_id.get(id, {})
		if not r.is_empty() and r["hook"] == hook:
			return id
	return ""


func _draw_one(filter: Callable = Callable()) -> String:
	var pool: Array = data.deal_pool
	# 가중치 유물이 없으면 v0.2 와 같은 RNG 호출 (randi_range 1회)
	var weights: Array = []
	var weighted := false
	for cid in pool:
		var w := 1.0
		var c: Dictionary = data.card_by_id[cid]
		if filter.is_valid() and not filter.call(c):
			w = 0.0
			weighted = true
		for id in state.relics:
			var r: Dictionary = data.relic_by_id.get(id, {})
			if not r.is_empty() and r["hook"] == "deal_weight" and r["when"].get("element", "") == c["element"]:
				w *= float(r["amount"])
				weighted = true
		weights.append(w)
	if not weighted:
		return pool[rng.randi_range(0, pool.size() - 1)]
	var total := 0.0
	for w in weights:
		total += w
	var roll := rng.randf() * total
	for i in pool.size():
		roll -= weights[i]
		if roll < 0.0:
			return pool[i]
	return pool[pool.size() - 1]


## 6장 복원추출(중복 허용). 이전 손패/선택 소멸. 배분 유물은 여기서만 적용.
func deal() -> void:
	var hand: Array = []
	for k in int(data.rules["hand_size"]):
		hand.append(_draw_one())
	var last := hand.size() - 1
	if kept_card != "":
		hand[last] = kept_card      # 모래시계: 보관 카드가 마지막 칸
		kept_card = ""
	elif first_deal:
		# 강제 배치 유물은 획득 순으로 하나만 적용
		for id in state.relics:
			var r: Dictionary = data.relic_by_id.get(id, {})
			if r.is_empty() or r["hook"] != "deal_force_last":
				continue
			var need: Dictionary = r["when"]
			var ok := false
			for cid in hand:
				if _card_matches(data.card_by_id[cid], need):
					ok = true
			if not ok or need.get("always_last", false):
				if not _card_matches(data.card_by_id[hand[last]], need):
					hand[last] = _draw_one(func(c): return _card_matches(c, need))
			break
	first_deal = false
	state.hand = hand
	plan.clear()


static func _card_matches(c: Dictionary, need: Dictionary) -> bool:
	if need.has("element") and c["element"] != need["element"]:
		return false
	if need.has("effect") and c["effect"] != need["effect"]:
		return false
	return true


## 무료 재배분: 턴 선택 전체 초기화 + 6장 새로.
func redeal() -> bool:
	if state.redeals_left <= 0 or state.outcome != "ongoing":
		return false
	state.redeals_left -= 1
	deal()
	return true


## 운명의 반지: 전투당 1회, 미선택 카드 1장만 다시 뽑는다 (선택은 유지).
func can_partial_redeal() -> bool:
	return has_relic_hook("partial_redeal") != "" and not action_used.has("partial_redeal") and state.outcome == "ongoing"


func partial_redeal(hand_idx: int) -> bool:
	if not can_partial_redeal() or hand_idx < 0 or hand_idx >= state.hand.size() or plan.is_hand_used(hand_idx):
		return false
	action_used["partial_redeal"] = true
	state.hand[hand_idx] = _draw_one()
	return true


## 시간의 모래시계: 전투당 1회, 미선택 카드 1장을 다음 배분의 마지막 칸에 보관.
func can_keep_card() -> bool:
	return has_relic_hook("keep_card") != "" and not action_used.has("keep_card") and state.outcome == "ongoing"


func keep_card(hand_idx: int) -> bool:
	if not can_keep_card() or hand_idx < 0 or hand_idx >= state.hand.size() or plan.is_hand_used(hand_idx):
		return false
	action_used["keep_card"] = true
	kept_card = state.hand[hand_idx]
	return true


func enemy() -> Dictionary:
	return data.enemy_by_id[state.enemy_id]


func enemy_row() -> Array:
	return BattleEngine.enemy_row_for(data, state)


func preview() -> Dictionary:
	return BattleEngine.resolve_turn(data, state, plan)


## 최소 1행동 필요 (빈 계획은 실행 불가). 화면·자동 플레이가 실행 전에 확인한다.
func can_execute() -> bool:
	return state.outcome == "ongoing" and plan.filled_count() > 0


## 실행: preview 와 같은 함수 결과를 그대로 상태에 반영.
func execute() -> Dictionary:
	var result := preview()
	state = result["final"]
	match state.outcome:
		"ongoing":
			deal()
		"victory":
			gold_earned += int(_relic_total("victory_gold"))
			if battle_index >= encounters.size() - 1:
				run_outcome = "victory"
		"defeat":
			run_outcome = "defeat"
	return result


func is_last_battle() -> bool:
	return battle_index >= encounters.size() - 1


func is_boss() -> bool:
	return state.enemy_tier == "boss"


## 승리 후 다음 전투로 (HP 이월, 재배분 초기화, 노출·상태 초기화).
func advance_battle() -> bool:
	if state.outcome != "victory" or is_last_battle():
		return false
	battle_index += 1
	_begin_battle(battle_index, state.player_hp)
	return true
