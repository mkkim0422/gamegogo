extends RefCounted
## 한 전투의 상태 (순수 데이터). resolve 는 항상 복사본에서 계산한다.

var player_hp := 0
var player_max_hp := 0
var guard := 0
var enemy_id := ""
var enemy_element := ""
var enemy_hp := 0
var enemy_max_hp := 0
var enemy_armor := 0
var expose := 0            # 전투 동안 지속, 중첩 없이 최대값 유지
var turn := 0              # 0부터
var redeals_left := 0
var hand: Array = []       # 카드 id 6장
var outcome := "ongoing"   # ongoing / victory / defeat


func copy():
	var s = get_script().new()
	for k in to_dict().keys():
		var v = get(k)
		s.set(k, v.duplicate() if v is Array else v)
	return s


func to_dict() -> Dictionary:
	return {
		"player_hp": player_hp, "player_max_hp": player_max_hp, "guard": guard,
		"enemy_id": enemy_id, "enemy_element": enemy_element, "enemy_hp": enemy_hp,
		"enemy_max_hp": enemy_max_hp, "enemy_armor": enemy_armor, "expose": expose,
		"turn": turn, "redeals_left": redeals_left, "hand": hand.duplicate(), "outcome": outcome,
	}
