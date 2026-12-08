extends RefCounted
## 한 턴의 행동 계획: 4슬롯 + 명시적 인접 2장 융합.
## 규칙: 슬롯 최대 4, 카드 1장은 한 슬롯에만, 기본 방어는 반복 가능(한 슬롯 소비),
## 융합은 인접한 카드 2장만, 한 슬롯은 한 융합에만, 지원 레시피가 있을 때만.
## 융합된 슬롯은 순서 변경 불가(먼저 해제).

const EMPTY := "empty"
const CARD := "card"
const GUARD := "guard"

var slot_count := 4
var slots: Array = []     # {"kind": EMPTY|CARD|GUARD, "hand": int}
var fusions: Array = []   # 융합 시작 슬롯 인덱스 i (i, i+1 이 묶임)


func _init(n := 4) -> void:
	slot_count = n
	clear()


func clear() -> void:
	slots = []
	for i in slot_count:
		slots.append({"kind": EMPTY, "hand": -1})
	fusions = []


func copy():
	var p = get_script().new(slot_count)
	p.slots = []
	for s in slots:
		p.slots.append(s.duplicate())
	p.fusions = fusions.duplicate()
	return p


func filled_count() -> int:
	var n := 0
	for s in slots:
		if s["kind"] != EMPTY:
			n += 1
	return n


func first_empty() -> int:
	for i in slot_count:
		if slots[i]["kind"] == EMPTY:
			return i
	return -1


func slot_of_hand(h: int) -> int:
	for i in slot_count:
		if slots[i]["kind"] == CARD and slots[i]["hand"] == h:
			return i
	return -1


func is_hand_used(h: int) -> bool:
	return slot_of_hand(h) >= 0


func add_card(h: int) -> int:
	if h < 0 or is_hand_used(h):
		return -1
	var i := first_empty()
	if i < 0:
		return -1
	slots[i] = {"kind": CARD, "hand": h}
	return i


func add_guard() -> int:
	var i := first_empty()
	if i < 0:
		return -1
	slots[i] = {"kind": GUARD, "hand": -1}
	return i


func remove_slot(i: int) -> bool:
	if i < 0 or i >= slot_count or slots[i]["kind"] == EMPTY:
		return false
	unfuse(i)
	slots[i] = {"kind": EMPTY, "hand": -1}
	return true


func remove_hand(h: int) -> bool:
	return remove_slot(slot_of_hand(h))


## 슬롯 i 가 속한 융합의 시작 인덱스, 없으면 -1
func fusion_at(i: int) -> int:
	for f in fusions:
		if i == f or i == f + 1:
			return f
	return -1


func is_fusion_start(i: int) -> bool:
	return i in fusions


## 슬롯 i, i+1 융합 가능 여부. 가능하면 레시피, 아니면 {}.
func fusion_recipe(i: int, data, hand: Array) -> Dictionary:
	if i < 0 or i + 1 >= slot_count:
		return {}
	var a: Dictionary = slots[i]
	var b: Dictionary = slots[i + 1]
	if a["kind"] != CARD or b["kind"] != CARD:
		return {}
	var ca: Dictionary = data.card_by_id[hand[a["hand"]]]
	var cb: Dictionary = data.card_by_id[hand[b["hand"]]]
	return data.get_recipe(ca["element"], cb["element"])


func can_fuse(i: int, data, hand: Array) -> bool:
	if fusion_at(i) >= 0 or fusion_at(i + 1) >= 0:
		return false
	return not fusion_recipe(i, data, hand).is_empty()


func fuse(i: int, data, hand: Array) -> bool:
	if not can_fuse(i, data, hand):
		return false
	fusions.append(i)
	fusions.sort()
	return true


func unfuse(i: int) -> bool:
	var f := fusion_at(i)
	if f < 0:
		return false
	fusions.erase(f)
	return true


func can_swap(i: int, j: int) -> bool:
	if i < 0 or j < 0 or i >= slot_count or j >= slot_count or absi(i - j) != 1:
		return false
	if fusion_at(i) >= 0 or fusion_at(j) >= 0:
		return false
	return slots[i]["kind"] != EMPTY or slots[j]["kind"] != EMPTY


func swap(i: int, j: int) -> bool:
	if not can_swap(i, j):
		return false
	var t = slots[i]
	slots[i] = slots[j]
	slots[j] = t
	return true


# ---------------------------------------------------------------- v1.0: 묶음 단위 이동
# 단위 = 단일 칸 또는 융합된 2칸. 융합을 풀지 않고 묶음째 순서를 바꾼다.

func units() -> Array:
	var out: Array = []
	var i := 0
	while i < slot_count:
		if is_fusion_start(i):
			out.append({"start": i, "len": 2})
			i += 2
		else:
			out.append({"start": i, "len": 1})
			i += 1
	return out


func _unit_index(us: Array, slot: int) -> int:
	for k in us.size():
		if slot >= us[k]["start"] and slot < us[k]["start"] + us[k]["len"]:
			return k
	return -1


func _unit_empty(u: Dictionary) -> bool:
	return u["len"] == 1 and slots[u["start"]]["kind"] == EMPTY


func can_move_unit(slot: int, dir: int) -> bool:
	if slot < 0 or slot >= slot_count:
		return false
	var us := units()
	var a := _unit_index(us, slot)
	var b := a + dir
	if a < 0 or b < 0 or b >= us.size():
		return false
	return not (_unit_empty(us[a]) and _unit_empty(us[b]))


func move_unit(slot: int, dir: int) -> bool:
	if not can_move_unit(slot, dir):
		return false
	var us := units()
	var a := _unit_index(us, slot)
	var b := a + dir
	var t = us[a]
	us[a] = us[b]
	us[b] = t
	var new_slots: Array = []
	var new_fus: Array = []
	for u in us:
		if u["len"] == 2:
			new_fus.append(new_slots.size())
		for k in u["len"]:
			new_slots.append(slots[u["start"] + k])
	slots = new_slots
	fusions = new_fus
	return true
