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
# --- v1.0 확장 (v0.2 데이터에서는 전부 기본값이라 결과에 영향 없음)
var enemy_tier := "normal"     # normal / elite / boss
var enemy_attack_bonus := 0    # 정예 공격 보정
var burn := 0                  # 화상 중첩 (적)
var curse := 0                 # 저주 중첩 (적)
var relics: Array = []         # 보유 유물 id (획득 순)
var relic_used: Dictionary = {}  # 전투당 1회 유물 사용 기록
var upgrades: Dictionary = {}  # 카드 id -> 강화 수치
var flags: Dictionary = {}     # 실험 기믹 상태 (예: 골렘 갑옷 균열). 실험이 꺼져 있으면 항상 비어 있다.


func copy():
	var s = get_script().new()
	for k in to_dict().keys():
		var v = get(k)
		s.set(k, v.duplicate() if (v is Array or v is Dictionary) else v)
	return s


func to_dict() -> Dictionary:
	return {
		"player_hp": player_hp, "player_max_hp": player_max_hp, "guard": guard,
		"enemy_id": enemy_id, "enemy_element": enemy_element, "enemy_hp": enemy_hp,
		"enemy_max_hp": enemy_max_hp, "enemy_armor": enemy_armor, "expose": expose,
		"turn": turn, "redeals_left": redeals_left, "hand": hand.duplicate(), "outcome": outcome,
		"enemy_tier": enemy_tier, "enemy_attack_bonus": enemy_attack_bonus,
		"burn": burn, "curse": curse, "relics": relics.duplicate(),
		"relic_used": relic_used.duplicate(), "upgrades": upgrades.duplicate(), "flags": flags.duplicate(),
	}
