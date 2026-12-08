extends RefCounted
## P0-06: 시뮬 보상 선택 정책 (first / random / build_fit). 게임 규칙이 아니라 자동 시뮬의 선택 규칙이다.
## 사람의 선택이나 재미의 근거가 아니다.
##
## 적용 범위 (tests/sim_exp.gd): 전투 보상(GameRun.phase == "reward")에만 정책을 적용한다.
##   시작 유물(start_relic)·보물(treasure)은 같은 take_reward_relic() 경로를 쓰지만 기존대로 첫 후보를 고른다.
##   보스 승리(victory)의 후보는 회차가 끝나므로 기존대로 고르지 않는다. 상점 구매는 이 경로가 아니다.
## 공통: 후보 배열의 순서를 바꾸지 않는다. 후보가 없으면 -1 을 돌려주고 난수를 뽑지 않는다.
##   GameRun.rng·전투 RNG 를 받지 않는다 (random 은 호출자가 준 보상 선택 전용 RNG 만 쓴다).
##   활성 실험 여부·미래 손패·전투 결과를 입력으로 받지 않는다.
##
##   first     : 첫 칸(0).
##   random    : 제시된 칸을 균등하게 뽑는다 (rng.randi_range(0, n-1), 화면당 1회. 후보가 1개여도 1회 뽑는다).
##   build_fit : ① hp / max_hp <= low_hp_ratio 이고 생존 목록(survival) 후보가 하나라도 있으면 그 후보들만 남긴다.
##               ② 남은 후보 중 그룹 점수가 가장 높은 칸. 그룹 점수 = 후보가 속한 비유틸리티(utility 제외) 그룹마다
##                  현재 보유 유물(GameRun.relics) 중 그 그룹에 속한 수를 더한 값. 미분류·유틸리티 전용 후보는 0.
##               ③ 동점이면 원래 후보 순서의 앞 칸.
##               groups / survival / low_hp_ratio 는 data/experiments.json 의 growth_rewards 정의를 읽는다 (A 와 D_rewards 가 같은 값).

const POLICIES := ["first", "random", "build_fit"]
const DEFAULT_POLICY := "first"
const APPLIED_PHASES := ["reward"]
const UTILITY_GROUP := "utility"


static func is_valid(policy: String) -> bool:
	return policy in POLICIES


## 회차 시드 → 보상 선택 전용 RNG. A 와 D_rewards 에 같은 규칙을 쓴다. 경로 선택 RNG(seed*7919+13)·GameRun.rng(seed) 와 별개다.
static func make_rng(run_seed: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = run_seed * 104729 + 6007
	return r


## 실험 정의(GameData.exp_def)에서 build_fit 이 쓰는 값만 꺼낸다. 활성 여부(data.exp)는 보지 않는다.
static func config_of(data) -> Dictionary:
	var cfg: Dictionary = data.exp_def.get("growth_rewards", {})
	return {"groups": cfg.get("groups", {}), "survival": cfg.get("survival", []), "low_hp_ratio": float(cfg.get("low_hp_ratio", 0.0))}


## 후보 하나의 그룹 점수.
static func group_score(id: String, relics: Array, cfg: Dictionary) -> int:
	var groups: Dictionary = cfg.get("groups", {})
	var score := 0
	for g in groups.keys():
		if String(g) == UTILITY_GROUP or not (id in groups[g]):
			continue
		for owned in relics:
			if owned in groups[g]:
				score += 1
	return score


static func is_low_hp(hp: int, max_hp: int, cfg: Dictionary) -> bool:
	return float(hp) / maxf(1.0, float(max_hp)) <= float(cfg.get("low_hp_ratio", 0.0))


## 고를 칸 번호(0부터). 후보가 없으면 -1, 알 수 없는 정책이면 -2.
static func choose(policy: String, choices: Array, rng: RandomNumberGenerator, relics: Array, hp: int, max_hp: int, cfg: Dictionary) -> int:
	if choices.is_empty():
		return -1
	match policy:
		"first":
			return 0
		"random":
			return rng.randi_range(0, choices.size() - 1)
		"build_fit":
			var slots: Array = []
			if is_low_hp(hp, max_hp, cfg):
				var surv: Array = cfg.get("survival", [])
				for i in choices.size():
					if choices[i] in surv:
						slots.append(i)
			if slots.is_empty():
				slots = range(choices.size())
			var best := -1
			var best_score := -1
			for i in slots:
				var sc := group_score(String(choices[i]), relics, cfg)
				if sc > best_score:   # 동점이면 앞 칸 유지
					best_score = sc
					best = i
			return best
	return -2


## GameRun 을 읽기만 해서 고른다 (relics·hp·max_hp·pending 후보). g.rng 에는 접근하지 않는다.
static func choose_for_run(policy: String, g, rng: RandomNumberGenerator, cfg: Dictionary) -> int:
	return choose(policy, g.pending.get("relic_choices", []), rng, g.relics, int(g.hp), int(g.max_hp), cfg)
