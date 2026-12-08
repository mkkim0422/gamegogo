extends RefCounted
## 전투 계산 모듈 (UI 분리, 무작위 없음 → 같은 입력이면 항상 같은 결과).
## 예상 미리보기와 실제 실행이 모두 resolve_turn() 하나만 사용한다.
##
## 판정 순서 (GAME_DESIGN.md):
##  턴 시작 방어 0 → 슬롯 1..4 마다 [플레이어 행동 → 해당 슬롯 적 행동] → 턴 종료 처리.
##  카드 피해 = max(0, floor((기본+보정) * 약점배율) - max(0, 적 고정방어 - 노출)).
##  노출: 전투 동안 지속, 최대값 유지. expose_damage 는 노출 먼저.
##  방어: 피해 흡수 후 감소, 턴 종료 소멸. 회복은 최대 HP 상한.
##  융합: 두 슬롯 소비, 두 번째 슬롯에서만 발동 (첫 슬롯에서도 적 공격은 발생).
##  적 처치 / 플레이어 사망 시 남은 행동 중단.
##
## v1.0 확장 (전부 데이터 기반, 데이터가 없으면 v0.2 와 완전히 같은 결과):
##  상태 효과 rules.statuses — burn(화: 턴 종료 지속 피해), disrupt(풍: 다음 적 공격 감소),
##    fortify(토: 명중 시 방어 획득), curse(암흑: 다음 피해 증폭).
##  유물 state.relics — relics.json 의 hook/when/limit 로 처리. 유물이 만든 추가 피해는 다른 유물을 발동시키지 않는다.
##  강화 state.upgrades — 개별 카드 수치 가산.

const TurnPlan = preload("res://scripts/core/turn_plan.gd")


## 적 행동 타임라인 원본 (패턴 그대로). 0 = 대기.
static func enemy_actions(data, enemy_id: String, turn: int) -> Array:
	var pat: Array = data.enemy_by_id[enemy_id]["pattern"]
	return pat[turn % pat.size()]


## 현재 전투 상태 기준 타임라인 (정예 공격 보정 포함). UI 표시와 실행이 같은 함수 사용.
static func enemy_row_for(data, state) -> Array:
	var row: Array = enemy_actions(data, state.enemy_id, state.turn)
	var bonus: int = state.enemy_attack_bonus + enrage_bonus(data, state.turn)
	if bonus == 0:
		return row
	var out: Array = []
	for v in row:
		out.append(int(v) + bonus if int(v) > 0 else 0)
	return out


## 격노: 장기전 방지 (rules.enrage 가 있을 때만). turn 은 0부터.
static func enrage_bonus(data, turn: int) -> int:
	var en: Dictionary = data.rules.get("enrage", {})
	if en.is_empty():
		return 0
	var over := turn + 1 - int(en.get("start_turn", 99)) + 1
	return maxi(0, over) * int(en.get("per_turn", 0))


static func calc_damage(data, base: int, element: String, enemy_element: String, armor: int, expose: int, mult_override := -1.0) -> Dictionary:
	var weak: bool = data.is_weak(element, enemy_element)
	var mult: float = float(data.rules["weakness_multiplier"]) if weak else 1.0
	if weak and mult_override > 0.0:
		mult = mult_override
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


# ---------------------------------------------------------------- 유물 공통 처리

static func _when_ok(w: Dictionary, ctx: Dictionary) -> bool:
	for k in w.keys():
		if ctx.get(k) != w[k]:
			# JSON 숫자는 float 로 읽히므로 수치 비교 보정
			if (w[k] is float or w[k] is int) and (ctx.get(k) is float or ctx.get(k) is int) and float(w[k]) == float(ctx.get(k)):
				continue
			return false
	return true


## hook 에 해당하는 보유 유물의 amount 합. 조건·횟수 제한을 통과한 유물만, 통과 시 사용 기록.
static func _relic_sum(data, s, turn_used: Dictionary, hook: String, ctx: Dictionary, triggered: Array) -> float:
	var total := 0.0
	for id in s.relics:
		var r: Dictionary = data.relic_by_id.get(id, {})
		if r.is_empty() or r["hook"] != hook:
			continue
		if not _when_ok(r.get("when", {}), ctx):
			continue
		var lim: String = r.get("limit", "none")
		if lim == "turn" and turn_used.has(id):
			continue
		if lim == "battle" and s.relic_used.has(id):
			continue
		if lim == "turn":
			turn_used[id] = true
		elif lim == "battle":
			s.relic_used[id] = true
		triggered.append(id)
		total += float(r.get("amount", 0))
	return total


static func _apply_status(st: Dictionary, name: String, element: String, effect: String) -> bool:
	if not st.has(name):
		return false
	var c: Dictionary = st[name]
	return c.get("element", "") == element and effect in c.get("on", ["damage", "expose_damage"])


## 한 턴 계산. state 는 변경하지 않는다. {events, final, summary}
static func resolve_turn(data, state, plan) -> Dictionary:
	var s = state.copy()
	s.guard = 0
	var st: Dictionary = data.rules.get("statuses", {})
	var start_php: int = s.player_hp
	var start_ehp: int = s.enemy_hp
	var events: Array = []
	var dealt := 0
	var taken := 0
	var absorbed_total := 0
	var guard_gained := 0
	var healed := 0
	var extra_damage := 0       # 화상·가시 등 간접 피해
	var turn_used := {}         # 턴당 1회 유물
	var ind_damage_n := 0       # 이번 턴 개별 피해 카드 수
	var fusion_damage_n := 0    # 이번 턴 피해 융합 수
	var did_card := false
	var did_fusion := false
	var prev_ind_wind := false
	var disrupt_pending := 0
	var disrupt_count := 0
	var last_slot := 0
	var row: Array = enemy_row_for(data, s)
	for i in plan.slot_count:
		if s.outcome != "ongoing":
			break
		last_slot = i
		var act := describe_slot(data, plan, s.hand, i)
		var src: Dictionary = act["src"]
		var kind: String = act["kind"]
		var el: String = src.get("element", "")
		var ev := {"type": "player", "slot": i, "kind": kind, "name": src.get("ko", ""),
			"id": src.get("id", ""), "element": el, "effect": src.get("effect", ""),
			"damage": 0, "weak": false, "armor_block": 0, "expose_set": -1,
			"guard_gain": 0, "heal": 0, "no_effect": false, "relics": [], "status": [], "curse_bonus": 0}
		var this_ind_wind := false
		if kind == "card" or kind == "fusion" or kind == "guard":
			var eff: String = src["effect"]
			var val: int = int(src["value"])
			var is_fusion := kind == "fusion"
			var is_card := kind == "card"
			var recipe_key: String = (String(src["a"]) + "|" + String(src["b"])) if is_fusion else ""
			if is_fusion:
				ev["id"] = String(src["a"]) + "_" + String(src["b"])
				did_fusion = true
			elif is_card:
				did_card = true
				val += int(s.upgrades.get(src["id"], 0))
			var ctx := {"individual": is_card, "fusion": is_fusion, "fallback": kind == "guard",
				"element": el, "recipe": recipe_key, "card": src.get("id", "")}
			var trig: Array = ev["relics"]
			if eff == "expose" or eff == "expose_damage":
				var ex: int = val if eff == "expose" else int(src["expose"])
				ex += int(_relic_sum(data, s, turn_used, "expose_bonus", ctx, trig))
				s.expose = maxi(s.expose, ex)
				ev["expose_set"] = s.expose
			if eff == "damage" or eff == "expose_damage":
				if is_card:
					ind_damage_n += 1
				if is_fusion:
					fusion_damage_n += 1
				ctx["weak"] = data.is_weak(el, s.enemy_element)
				ctx["nth_individual_damage"] = ind_damage_n if is_card else 0
				ctx["nth_fusion_damage"] = fusion_damage_n if is_fusion else 0
				ctx["after_individual_wind"] = prev_ind_wind and is_card
				var base := val + int(_relic_sum(data, s, turn_used, "damage_bonus", ctx, trig))
				if s.curse > 0 and st.has("curse"):
					var cb := int(st["curse"].get("bonus_damage", 0))
					base += cb
					ev["curse_bonus"] = cb
					s.curse -= 1
				var wm := _relic_sum(data, s, turn_used, "weak_mult", ctx, trig)
				var d := calc_damage(data, base, el, s.enemy_element, s.enemy_armor, s.expose, wm)
				var dmg: int = d["damage"]
				var extra_mult := _relic_sum(data, s, turn_used, "damage_extra_mult", ctx, trig)
				if extra_mult > 0.0:
					dmg += int(floor(dmg * extra_mult + 0.000001))
				ev["damage"] = dmg
				ev["weak"] = d["weak"]
				ev["armor_block"] = d["armor_block"]
				s.enemy_hp = maxi(0, s.enemy_hp - dmg)
				dealt += dmg
				this_ind_wind = is_card and el == "wind"
			if eff == "guard" or eff == "guard_heal":
				val += int(_relic_sum(data, s, turn_used, "guard_bonus", ctx, trig))
				s.guard += val
				ev["guard_gain"] = val
				guard_gained += val
			if eff == "heal" or eff == "guard_heal":
				var amount: int = val if eff == "heal" else int(src["heal"])
				amount += int(_relic_sum(data, s, turn_used, "heal_bonus", ctx, trig))
				var gain := mini(amount, s.player_max_hp - s.player_hp)
				s.player_hp += gain
				ev["heal"] = gain
				healed += gain
			if eff == "cleanse":
				ev["no_effect"] = true  # v0.2: 디버프 없음
			if src.get("cleanse", false):
				ev["cleanse"] = true    # v1.0: 정화(플레이어 디버프 제거) — 현재 플레이어 디버프 없음
			# 상태 효과 부여 (원소 + 효과 종류 기준, 전부 상한 있음)
			if not st.is_empty() and kind != "guard" and s.enemy_hp > 0:
				if _apply_status(st, "burn", el, eff):
					s.burn = mini(int(st["burn"]["max_stacks"]), s.burn + int(st["burn"].get("stacks_per_hit", 1)))
					ev["status"].append("burn")
				if _apply_status(st, "curse", el, eff):
					s.curse = mini(int(st["curse"]["max_stacks"]), s.curse + int(st["curse"].get("stacks_per_hit", 1)))
					ev["status"].append("curse")
				if _apply_status(st, "fortify", el, eff):
					var fg := int(st["fortify"]["guard"])
					s.guard += fg
					guard_gained += fg
					ev["fortify"] = fg
					ev["status"].append("fortify")
				if _apply_status(st, "disrupt", el, eff) and disrupt_count < int(st["disrupt"].get("max_per_turn", 1)):
					disrupt_count += 1
					disrupt_pending += int(st["disrupt"]["boss_reduction"] if s.enemy_tier == "boss" else st["disrupt"]["reduction"])
					ev["status"].append("disrupt")
		prev_ind_wind = this_ind_wind
		ev["enemy_hp"] = s.enemy_hp
		ev["player_hp"] = s.player_hp
		ev["guard"] = s.guard
		ev["expose"] = s.expose
		ev["burn"] = s.burn
		ev["curse"] = s.curse
		events.append(ev)
		if s.enemy_hp <= 0:
			s.outcome = "victory"
			break
		var atk: int = int(row[i])
		var eev := {"type": "enemy", "slot": i, "attack": atk, "disrupted": 0, "relics": []}
		var atk_eff := atk
		if atk > 0 and disrupt_pending > 0:
			var red := mini(atk, disrupt_pending)
			atk_eff -= red
			eev["disrupted"] = red
			disrupt_pending = 0
		var absorbed := mini(s.guard, atk_eff)
		var loss := atk_eff - absorbed
		s.guard -= absorbed
		if loss > 0:
			var cut := int(_relic_sum(data, s, turn_used, "reduce_hp_damage", {}, eev["relics"]))
			loss = maxi(0, loss - cut)
			eev["reduced"] = cut
		s.player_hp = maxi(0, s.player_hp - loss)
		taken += loss
		absorbed_total += absorbed
		eev["attack_eff"] = atk_eff
		eev["absorbed"] = absorbed
		eev["hp_loss"] = loss
		eev["player_hp"] = s.player_hp
		eev["guard"] = s.guard
		eev["thorns"] = 0
		if loss > 0 and s.player_hp > 0:
			var th := int(_relic_sum(data, s, turn_used, "thorns", {}, eev["relics"]))
			if th > 0:
				s.enemy_hp = maxi(0, s.enemy_hp - th)
				extra_damage += th
				eev["thorns"] = th
		eev["enemy_hp"] = s.enemy_hp
		events.append(eev)
		if s.player_hp <= 0:
			s.outcome = "defeat"
			events.append({"type": "defeat", "slot": i})
			break
		if s.enemy_hp <= 0:
			s.outcome = "victory"
			break
	# 턴 종료 처리
	if s.outcome == "ongoing":
		if s.burn > 0 and st.has("burn"):
			var bd: int = s.burn * int(st["burn"]["damage_per_stack"])
			s.enemy_hp = maxi(0, s.enemy_hp - bd)
			extra_damage += bd
			s.burn = maxi(0, s.burn - int(st["burn"].get("decay_per_turn", 1)))
			events.append({"type": "burn", "slot": last_slot, "damage": bd, "enemy_hp": s.enemy_hp, "burn": s.burn})
			if s.enemy_hp <= 0:
				s.outcome = "victory"
	if s.outcome != "defeat":
		var trig2: Array = []
		var th2 := int(_relic_sum(data, s, turn_used, "end_turn_heal", {"card_and_fusion": did_card and did_fusion}, trig2))
		if th2 > 0:
			var g2 := mini(th2, s.player_max_hp - s.player_hp)
			s.player_hp += g2
			healed += g2
			events.append({"type": "turn_heal", "slot": last_slot, "heal": g2, "player_hp": s.player_hp, "relics": trig2})
	if s.outcome == "victory":
		var vev := {"type": "victory", "slot": last_slot, "relics": [], "heal": 0}
		var vh := int(_relic_sum(data, s, turn_used, "victory_heal", {}, vev["relics"]))
		if vh > 0:
			var g3 := mini(vh, s.player_max_hp - s.player_hp)
			s.player_hp += g3
			vev["heal"] = g3
			vev["player_hp"] = s.player_hp
		events.append(vev)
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
			"outcome": s.outcome, "expose": s.expose, "extra_damage": extra_damage,
		},
	}
