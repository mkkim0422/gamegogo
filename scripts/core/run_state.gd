extends RefCounted
## 4전투 연결 런: HP 이월, 전투마다 무료 재배분 초기화, 승패/재시작.
## 무작위는 이 객체의 RNG 하나뿐(배분) → 같은 시드 + 같은 입력이면 같은 진행.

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


func _init(game_data, seed_override := -1) -> void:
	data = game_data
	start(seed_override if seed_override >= 0 else int(data.rules["seed"]))


func start(seed_in: int) -> void:
	seed_value = seed_in
	rng.seed = seed_in
	battle_index = 0
	run_outcome = "ongoing"
	_begin_battle(0, int(data.rules["player_hp"]))


## 재시작: 기본 시드 + 재시작 횟수 (재현 가능하면서 매번 다른 배분)
func restart() -> void:
	restarts += 1
	start(int(data.rules["seed"]) + restarts)


func _begin_battle(idx: int, hp: int) -> void:
	var enemy: Dictionary = data.enemy_by_id[data.rules["encounters"][idx]]
	state = BattleState.new()
	state.player_max_hp = int(data.rules["player_hp"])
	state.player_hp = hp
	state.enemy_id = enemy["id"]
	state.enemy_element = enemy["element"]
	state.enemy_hp = int(enemy["hp"])
	state.enemy_max_hp = int(enemy["hp"])
	state.enemy_armor = int(enemy["armor"])
	state.expose = 0
	state.turn = 0
	state.redeals_left = int(data.rules["free_redeal_per_battle"])
	plan = TurnPlan.new(int(data.rules["slots"]))
	deal()


## 6장 복원추출(중복 허용), 정화 등 배분 제외 카드는 풀에 없음. 이전 손패/선택 소멸.
func deal() -> void:
	var pool: Array = data.deal_pool
	var hand: Array = []
	for k in int(data.rules["hand_size"]):
		hand.append(pool[rng.randi_range(0, pool.size() - 1)])
	state.hand = hand
	plan.clear()


## 무료 재배분: 턴 선택 전체 초기화 + 6장 새로.
func redeal() -> bool:
	if state.redeals_left <= 0 or state.outcome != "ongoing":
		return false
	state.redeals_left -= 1
	deal()
	return true


func enemy() -> Dictionary:
	return data.enemy_by_id[state.enemy_id]


func enemy_row() -> Array:
	return BattleEngine.enemy_actions(data, state.enemy_id, state.turn)


func preview() -> Dictionary:
	return BattleEngine.resolve_turn(data, state, plan)


## 실행: preview 와 같은 함수 결과를 그대로 상태에 반영.
func execute() -> Dictionary:
	var result := preview()
	state = result["final"]
	match state.outcome:
		"ongoing":
			deal()
		"victory":
			if battle_index >= data.encounter_count() - 1:
				run_outcome = "victory"
		"defeat":
			run_outcome = "defeat"
	return result


func is_last_battle() -> bool:
	return battle_index >= data.encounter_count() - 1


## 승리 후 다음 전투로 (HP 이월, 재배분 초기화, 노출 초기화).
func advance_battle() -> bool:
	if state.outcome != "victory" or is_last_battle():
		return false
	battle_index += 1
	_begin_battle(battle_index, state.player_hp)
	return true
