extends RefCounted
## 전투 계산 모듈 (UI 분리, 무작위 없음 → 같은 입력이면 항상 같은 결과).
## 예상 미리보기와 실제 실행이 모두 resolve_turn() 하나만 사용한다.
##
## 판정 순서 (GAME_DESIGN.md):
##  턴 시작 방어 0 → 슬롯 1..4 마다 [플레이어 행동 → 해당 슬롯 적 행동].
##  카드 피해 = max(0, floor(기본 * 약점배율) - max(0, 적 고정방어 - 노출)).
##  노출: 전투 동안 지속, 최대값 유지. expose_damage 는 노출 먼저.
##  방어: 피해 흡수 후 감소, 턴 종료 소멸. 회복은 최대 HP 상한.
##  융합: 두 슬롯 소비, 두 번째 슬롯에서만 발동 (첫 슬롯에서도 적 공격은 발생).
##  적 처치 / 플레이어 사망 시 남은 행동 중단.

const TurnPlan = preload("res://scripts/core/turn_plan.gd")


## 적 행동 타임라인 (UI 표시와 실행이 같은 함수 사용). 0 = 대기.
static func enemy_actions(data, enemy_id: String, turn: int) -> Array:
	var pat: Array = data.enemy_by_id[enemy_id]["pattern"]
	return pat[turn % pat.size()]


static func calc_damage(data, base: int, element: String, enemy_element: String, armor: int, expose: int) -> Dictionary:
	var weak: bool = data.is_weak(element, enemy_element)
	var mult: float = float(data.rules["weakness_multiplier"]) if weak else 1.0
	var raw := int(floor(base * mult + 0.000001))
	var eff_armor := maxi(0, armor - expose)
	return {"damage": maxi(0, raw - eff_armor), "raw": raw, "weak": weak, "armor_block": mini(raw, eff_armor)}


## 슬롯 i 에서 플레이어가 하는 일 (계산 전 설명).
static func describe_slot(data, plan, hand: Array, i: int) -> Dictionary:
	var s: Dictionary = plan.slots[i]
	var f: int = plan.fusion_at(i)
	if f >= 0:
		var ca: Dictionary = data.card_by_id[hand[plan.slots[f]["hand"]]]
		var cb: Dictionary = data.card_by_id[hand[plan.slots[f + 1]["hand"]]]
		var recipe: Dictionary = data.get_recipe(ca["element"], cb["element"])
		if recipe.is_empty():
			# 데이터 변경 등으로 무효가 된 융합 → 안전하게 개별 사용
			return {"kind": "card", "src": data.card_by_id[hand[s["hand"]]]}
		return {"kind": "fusion_hold" if i == f else "fusion", "src": recipe, "parts": [ca, cb]}
	match s["kind"]:
		TurnPlan.CARD:
			return {"kind": "card", "src": data.card_by_id[hand[s["hand"]]]}
		TurnPlan.GUARD:
			return {"kind": "guard", "src": {"ko": "기본 방어", "effect": "guard", "value": int(data.rules["fallback_guard"]), "element": ""}}
	return {"kind": "wait", "src": {}}


## 한 턴 계산. state 는 변경하지 않는다. {events, final, summary}
static func resolve_turn(data, state, plan) -> Dictionary:
	var s = state.copy()
	s.guard = 0
	var start_php: int = s.player_hp
	var start_ehp: int = s.enemy_hp
	var events: Array = []
	var dealt := 0
	var taken := 0
	var absorbed_total := 0
	var guard_gained := 0
	var healed := 0
	var row: Array = enemy_actions(data, s.enemy_id, s.turn)
	for i in plan.slot_count:
		if s.outcome != "ongoing":
			break
		var act := describe_slot(data, plan, s.hand, i)
		var src: Dictionary = act["src"]
		var ev := {"type": "player", "slot": i, "kind": act["kind"], "name": src.get("ko", ""),
			"element": src.get("element", ""), "effect": src.get("effect", ""),
			"damage": 0, "weak": false, "armor_block": 0, "expose_set": -1,
			"guard_gain": 0, "heal": 0, "no_effect": false}
		if act["kind"] == "card" or act["kind"] == "fusion" or act["kind"] == "guard":
			var eff: String = src["effect"]
			var val: int = int(src["value"])
			if eff == "expose" or eff == "expose_damage":
				var ex: int = val if eff == "expose" else int(src["expose"])
				s.expose = maxi(s.expose, ex)
				ev["expose_set"] = s.expose
			if eff == "damage" or eff == "expose_damage":
				var d := calc_damage(data, val, src["element"], s.enemy_element, s.enemy_armor, s.expose)
				ev["damage"] = d["damage"]
				ev["weak"] = d["weak"]
				ev["armor_block"] = d["armor_block"]
				s.enemy_hp = maxi(0, s.enemy_hp - int(d["damage"]))
				dealt += int(d["damage"])
			if eff == "guard" or eff == "guard_heal":
				s.guard += val
				ev["guard_gain"] = val
				guard_gained += val
			if eff == "heal" or eff == "guard_heal":
				var amount: int = val if eff == "heal" else int(src["heal"])
				var gain := mini(amount, s.player_max_hp - s.player_hp)
				s.player_hp += gain
				ev["heal"] = gain
				healed += gain
			if eff == "cleanse":
				ev["no_effect"] = true  # 현재 디버프 없음
		ev["enemy_hp"] = s.enemy_hp
		ev["player_hp"] = s.player_hp
		ev["guard"] = s.guard
		ev["expose"] = s.expose
		events.append(ev)
		if s.enemy_hp <= 0:
			s.outcome = "victory"
			events.append({"type": "victory", "slot": i})
			break
		var atk: int = int(row[i])
		var absorbed := mini(s.guard, atk)
		var loss := atk - absorbed
		s.guard -= absorbed
		s.player_hp = maxi(0, s.player_hp - loss)
		taken += loss
		absorbed_total += absorbed
		events.append({"type": "enemy", "slot": i, "attack": atk, "absorbed": absorbed, "hp_loss": loss,
			"player_hp": s.player_hp, "guard": s.guard})
		if s.player_hp <= 0:
			s.outcome = "defeat"
			events.append({"type": "defeat", "slot": i})
			break
	var guard_left: int = s.guard
	s.guard = 0  # 턴 종료 시 방어 소멸
	if s.outcome == "ongoing":
		s.turn += 1
	return {
		"events": events,
		"final": s,
		"summary": {
			"player_hp_before": start_php, "player_hp_after": s.player_hp,
			"enemy_hp_before": start_ehp, "enemy_hp_after": s.enemy_hp,
			"dealt": dealt, "taken": taken, "absorbed": absorbed_total,
			"guard_gained": guard_gained, "guard_left": guard_left, "healed": healed,
			"outcome": s.outcome, "expose": s.expose,
		},
	}
