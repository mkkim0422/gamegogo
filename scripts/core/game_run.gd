extends RefCounted
## 한 번의 던전 런: HP·골드·유물·강화·지도 위치·보상·상점·이벤트. (개인 덱·마나·카드 제거 없음)
## 골드 = 런 한정, 에테르 = 영구(메타). 화면과 무관한 순수 로직이라 헤드리스 테스트 가능.

const RunState = preload("res://scripts/core/run_state.gd")
const Dungeon = preload("res://scripts/core/dungeon.gd")

var data
var seed_value := 0
var rng := RandomNumberGenerator.new()
var hp := 0
var max_hp := 0
var gold := 0
var relics: Array = []
var upgrades: Dictionary = {}       # 카드 id -> 강화 단계
var redeal_charms := 0              # 전투당 추가 재배분 (상점)
var map: Dictionary = {}
var layer := -1                     # 현재 위치한 층 (-1 = 입구)
var node := -1
var path: Array = []                # 지나온 노드 인덱스
var phase := "map"                  # map / battle / reward / shop / rest / event / treasure / start_relic / victory / defeat
var pending: Dictionary = {}        # 현재 화면에 필요한 내용 (보상 후보, 상점 진열, 이벤트)
var aether_earned := 0
var battles_won := 0
var nodes_cleared := 0
var log: Array = []


func _init(game_data) -> void:
	data = game_data


func start(seed_in: int, meta: Dictionary = {}) -> void:
	seed_value = seed_in
	rng.seed = seed_in
	max_hp = int(data.rules["player_hp"])
	hp = max_hp
	gold = int(data.dungeon["start_gold"])
	relics = []
	upgrades = {}
	redeal_charms = 0
	map = Dungeon.generate(data, seed_in)
	layer = -1
	node = -1
	path = []
	aether_earned = 0
	battles_won = 0
	nodes_cleared = 0
	phase = "map"
	pending = {}
	var unlocks: Array = meta.get("unlocks", [])
	if "deep_pockets" in unlocks:
		gold += 30
	if "dealer_favor" in unlocks:
		phase = "start_relic"
		pending = {"relic_choices": roll_relics(3, ["common"]), "gold": 0, "aether": 0, "title": "딜러의 호의"}


# ---------------------------------------------------------------- 지도

func available_nodes() -> Array:
	if phase != "map":
		return []
	var layers: Array = map["layers"]
	if layer < 0:
		return range(layers[0].size())
	if layer >= layers.size() - 1:
		return []
	return layers[layer][node]["next"].duplicate()


func current_node() -> Dictionary:
	if layer < 0:
		return {}
	return map["layers"][layer][node]


func enter(idx: int) -> bool:
	if not (idx in available_nodes()):
		return false
	layer += 1
	node = idx
	path.append(idx)
	var n: Dictionary = current_node()
	pending = {}
	match n["type"]:
		"battle", "elite", "boss":
			phase = "battle"
		"shop":
			phase = "shop"
			pending = _make_shop()
		"rest":
			phase = "rest"
			pending = {"heal": int(data.dungeon["rest"]["heal"]) + int(_relic_amount("rest_bonus"))}
		"treasure":
			phase = "treasure"
			var cfg: Dictionary = data.dungeon["rewards"]["treasure"]
			pending = {"gold": rng.randi_range(int(cfg["gold"][0]), int(cfg["gold"][1])), "aether": 0,
				"relic_choices": roll_relics(int(cfg["relic_choices"]), [], true), "title": "보물 상자"}
			gold += int(pending["gold"])
		"event":
			phase = "event"
			var evs: Array = data.dungeon["events"]
			pending = {"event": evs[rng.randi_range(0, evs.size() - 1)]["id"]}
	return true


func _relic_amount(hook: String) -> float:
	var t := 0.0
	for id in relics:
		var r: Dictionary = data.relic_by_id.get(id, {})
		if r.get("hook", "") == hook:
			t += float(r.get("amount", 0))
	return t


# ---------------------------------------------------------------- 전투

func battle_tier() -> String:
	var t: String = current_node().get("type", "battle")
	return "boss" if t == "boss" else ("elite" if t == "elite" else "normal")


## 현재 노드의 전투 세션. 전투 중 저장은 하지 않으며, 같은 노드는 같은 시드로 다시 시작된다.
func make_battle() -> RefCounted:
	var n: Dictionary = current_node()
	return RunState.new(data, seed_value * 131 + layer * 17 + node + 1, {
		"encounters": [{"id": n["enemy"], "tier": battle_tier()}],
		"player_hp": hp, "relics": relics.duplicate(), "upgrades": upgrades.duplicate(),
		"extra_redeals": redeal_charms,
	})


func finish_battle(session) -> void:
	hp = int(session.state.player_hp)
	if session.state.outcome != "victory":
		phase = "defeat"
		pending = {}
		return
	battles_won += 1
	var tier := battle_tier()
	var rw: Dictionary = data.dungeon["rewards"]
	var cfg: Dictionary = rw["boss"] if tier == "boss" else (rw["elite"] if tier == "elite" else rw["battle"])
	var g := rng.randi_range(int(cfg["gold"][0]), int(cfg["gold"][1])) + int(session.gold_earned)
	var ae := int(cfg.get("aether", 0))
	var nchoice := int(cfg.get("relic_choices", 0))
	if tier == "normal" and battles_won == 1:
		nchoice = int(rw["first_battle"]["relic_choices"])
	gold += g
	aether_earned += ae
	pending = {"gold": g, "aether": ae, "relic_choices": roll_relics(nchoice, [], true), "title": "전투 승리"}
	phase = "victory" if tier == "boss" else "reward"
	if tier == "boss":
		nodes_cleared += 1
		aether_earned += int(rw.get("node_aether", 0))


## 보상·보물·휴식·상점·이벤트를 마치고 지도로
func leave_node() -> void:
	if phase in ["victory", "defeat", "map", "battle"]:
		return
	if phase != "start_relic":
		nodes_cleared += 1
		aether_earned += int(data.dungeon["rewards"].get("node_aether", 0))
	phase = "map"
	pending = {}


# ---------------------------------------------------------------- 유물

func roll_relics(n: int, rarities: Array = [], growth_aware := false) -> Array:
	var cand: Array = []
	for r in data.relics:
		if r["id"] in relics or r.get("consumable", false) or not r.get("available", true):
			continue
		if not rarities.is_empty() and not (r["rarity"] in rarities):
			continue
		cand.append(r["id"])
	if growth_aware and data.exp_on("growth_rewards") and n >= 2:
		return _growth_reward_choices(cand, n)
	var out: Array = []
	while out.size() < n and not cand.is_empty():
		var k := rng.randi_range(0, cand.size() - 1)
		out.append(cand[k])
		cand.remove_at(k)
	return out


## 실험 D: 최대 한 칸만 현재 방향 보정, 별도 생존/전환 선택지. 상점/첫 시작은 기존 추첨.
func _growth_reward_choices(cand: Array, n: int) -> Array:
	var cfg: Dictionary = data.exp_def["growth_rewards"]
	var groups: Dictionary = cfg["groups"]
	var primary := ""
	var best := 0
	for group in groups.keys():
		if group == "utility":
			continue
		var count := 0
		for id in relics:
			if id in groups[group]:
				count += 1
		if count > best:
			best = count
			primary = String(group)
	var out: Array = []
	if primary != "":
		var relevant: Array = cand.filter(func(id): return id in groups[primary])
		_take_growth_choice(cand, relevant, out)
	if out.size() < n and float(hp) / maxf(1.0, float(max_hp)) <= float(cfg["low_hp_ratio"]):
		var survival: Array = cand.filter(func(id): return id in cfg["survival"])
		_take_growth_choice(cand, survival, out)
	if out.size() < n and primary != "":
		var pivot: Array = cand.filter(func(id): return not (id in groups[primary]))
		_take_growth_choice(cand, pivot, out)
	while out.size() < n and not cand.is_empty():
		_take_growth_choice(cand, cand.duplicate(), out)
	return out


func _take_growth_choice(cand: Array, pool: Array, out: Array) -> void:
	if pool.is_empty():
		return
	var id = pool[rng.randi_range(0, pool.size() - 1)]
	out.append(id)
	cand.erase(id)


## 중복 불가. 즉시 발동형(소모품)은 보유 목록에 넣지 않고 효과만 적용.
func add_relic(id: String) -> bool:
	var r: Dictionary = data.relic_by_id.get(id, {})
	if r.is_empty() or id in relics:
		return false
	if r["hook"] == "instant_heal":
		heal(int(r["amount"]))
		return true
	relics.append(id)
	return true


func take_reward_relic(id: String) -> bool:
	if not (phase in ["reward", "treasure", "start_relic", "victory"]) or not (id in pending.get("relic_choices", [])):
		return false
	if not add_relic(id):
		return false
	pending["relic_choices"] = []
	pending["taken"] = id
	return true


func heal(n: int) -> int:
	var g := mini(n, max_hp - hp)
	hp += maxi(0, g)
	return maxi(0, g)


# ---------------------------------------------------------------- 휴식

func do_rest() -> int:
	if phase != "rest" or pending.get("done", false):
		return 0
	pending["done"] = true
	return heal(int(pending["heal"]))


# ---------------------------------------------------------------- 상점

func _make_shop() -> Dictionary:
	var cfg: Dictionary = data.dungeon["shop"]
	var ids: Array = []
	for c in data.deal_pool:
		if int(upgrades.get(c, 0)) < int(cfg["upgrade_max_level"]):
			ids.append(c)
	var ups: Array = []
	while ups.size() < int(cfg["upgrade_offers"]) and not ids.is_empty():
		var k := rng.randi_range(0, ids.size() - 1)
		ups.append(ids[k])
		ids.remove_at(k)
	var stock: Array = roll_relics(int(cfg["relic_slots"]))
	if data.relic_by_id.has("healing_potion") and not stock.is_empty() and rng.randf() < 0.5:
		stock[stock.size() - 1] = "healing_potion"
	return {"relics": stock, "upgrades": ups, "heal_left": 1, "sold": []}


func price_of(kind: String, id := "") -> int:
	var cfg: Dictionary = data.dungeon["shop"]
	var p := 0
	match kind:
		"relic":
			p = int(data.relic_by_id[id]["price"])
		"heal":
			p = int(cfg["heal_price"])
		"upgrade":
			p = int(cfg["upgrade_price"])
		"redeal":
			p = int(cfg["redeal_charm_price"])
	return maxi(1, p - int(_relic_amount("shop_discount")))


func can_buy(kind: String, id := "") -> bool:
	if phase != "shop" or gold < price_of(kind, id):
		return false
	var cfg: Dictionary = data.dungeon["shop"]
	match kind:
		"relic":
			return id in pending["relics"] and not (id in pending["sold"]) and not (id in relics)
		"heal":
			return int(pending["heal_left"]) > 0 and hp < max_hp
		"upgrade":
			return id in pending["upgrades"] and not (("up:" + id) in pending["sold"]) and int(upgrades.get(id, 0)) < int(cfg["upgrade_max_level"])
		"redeal":
			return redeal_charms < int(cfg["redeal_charm_max"])
	return false


func buy(kind: String, id := "") -> bool:
	if not can_buy(kind, id):
		return false
	var cfg: Dictionary = data.dungeon["shop"]
	gold -= price_of(kind, id)
	match kind:
		"relic":
			add_relic(id)
			pending["sold"].append(id)
		"heal":
			heal(int(cfg["heal_amount"]))
			pending["heal_left"] = 0
		"upgrade":
			upgrades[id] = int(upgrades.get(id, 0)) + 1
			pending["sold"].append("up:" + id)
		"redeal":
			redeal_charms += 1
	return true


func upgrade_bonus() -> int:
	return int(data.dungeon["shop"]["upgrade_bonus"])


# ---------------------------------------------------------------- 이벤트

func current_event() -> Dictionary:
	for e in data.dungeon["events"]:
		if e["id"] == pending.get("event", ""):
			return e
	return {}


func can_choose(i: int) -> bool:
	var e := current_event()
	if phase != "event" or e.is_empty() or pending.has("result") or i < 0 or i >= e["choices"].size():
		return false
	var c: Dictionary = e["choices"][i]
	if int(c.get("gold", 0)) < 0 and gold < -int(c["gold"]):
		return false
	if int(c.get("hp", 0)) < 0 and hp <= -int(c["hp"]):
		return false   # 이벤트로는 죽지 않는다
	return true


func choose_event(i: int) -> String:
	if not can_choose(i):
		return ""
	var c: Dictionary = current_event()["choices"][i]
	var out: Array = []
	var dh := int(c.get("hp", 0))
	if dh > 0:
		out.append("HP +%d" % heal(dh))
	elif dh < 0:
		hp += dh
		out.append("HP %d" % dh)
	var dg := int(c.get("gold", 0))
	if dg != 0:
		gold += dg
		out.append("골드 %+d" % dg)
	var da := int(c.get("aether", 0))
	if da > 0:
		aether_earned += da
		out.append("에테르 +%d" % da)
	if int(c.get("upgrade_random", 0)) > 0:
		var ids: Array = []
		for cid in data.deal_pool:
			if int(upgrades.get(cid, 0)) < int(data.dungeon["shop"]["upgrade_max_level"]):
				ids.append(cid)
		if not ids.is_empty():
			var cid: String = ids[rng.randi_range(0, ids.size() - 1)]
			upgrades[cid] = int(upgrades.get(cid, 0)) + 1
			out.append("%s 강화" % data.card_by_id[cid]["ko"])
	if int(c.get("relic_random", 0)) > 0:
		var rr := roll_relics(1)
		if not rr.is_empty():
			add_relic(rr[0])
			out.append("유물: %s" % data.relic_by_id[rr[0]]["ko"])
	pending["result"] = " · ".join(out) if not out.is_empty() else "아무 일도 일어나지 않았다"
	return pending["result"]


# ---------------------------------------------------------------- 저장

func to_dict() -> Dictionary:
	# 전투 중에는 노드 진입 직전 상태로 저장한다 (이어하기 시 그 전투를 처음부터)
	var d := {"version": 1, "seed": seed_value, "rng_state": str(rng.state), "hp": hp, "max_hp": max_hp, "gold": gold,
		"relics": relics.duplicate(), "upgrades": upgrades.duplicate(), "redeal_charms": redeal_charms,
		"layer": layer, "node": node, "path": path.duplicate(), "phase": phase, "pending": pending.duplicate(true),
		"aether_earned": aether_earned, "battles_won": battles_won, "nodes_cleared": nodes_cleared}
	return d


func from_dict(d: Dictionary) -> bool:
	for k in ["seed", "hp", "max_hp", "gold", "relics", "upgrades", "layer", "node", "phase"]:
		if not d.has(k):
			return false
	seed_value = int(d["seed"])
	map = Dungeon.generate(data, seed_value)
	rng.seed = seed_value
	if d.has("rng_state") and String(d["rng_state"]).is_valid_int():
		rng.state = int(String(d["rng_state"]))
	max_hp = int(d["max_hp"])
	hp = clampi(int(d["hp"]), 1, max_hp)
	gold = maxi(0, int(d["gold"]))
	relics = []
	for id in d["relics"]:
		if data.relic_by_id.has(id) and not (id in relics):
			relics.append(id)
	upgrades = {}
	for k in d["upgrades"].keys():
		if data.card_by_id.has(k):
			upgrades[k] = int(d["upgrades"][k])
	redeal_charms = int(d.get("redeal_charms", 0))
	layer = int(d["layer"])
	node = int(d["node"])
	path = []
	for p in d.get("path", []):
		path.append(int(p))
	phase = String(d["phase"])
	pending = d.get("pending", {})
	aether_earned = int(d.get("aether_earned", 0))
	battles_won = int(d.get("battles_won", 0))
	nodes_cleared = int(d.get("nodes_cleared", 0))
	var layers: Array = map["layers"]
	if layer >= layers.size() or (layer >= 0 and (node < 0 or node >= layers[layer].size())):
		return false
	if not (phase in ["map", "battle", "reward", "shop", "rest", "event", "treasure", "start_relic"]):
		return false
	return true
