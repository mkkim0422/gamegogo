# ELEMENTAL v1.3 개발 보고서 (2026-12-08, 분기 `v13`, 기준 `ELEMENTAL_v13_handoff.zip`)

확인한 것만 단정했다. 확인하지 못한 것은 "확인 안 됨", 추측은 "추측"으로 적었다.
**사람이 직접 플레이하거나 영상을 재생해 본 검증은 아직 없다. 아래의 어떤 항목도 "최종 품질 합격"이 아니다.**
이전 보고서: `DEV_REPORT_v12.md`. v1.2 상태는 git 태그 `v1.2` 로 되돌릴 수 있다.

## 1. 한눈에

| 구분 | 항목 | 상태 |
|---|---|---|
| 적용 (기본 게임) | 카드·예측 UI 간소화 + "상세/간단" 토글 | 실제 화면 확인 (720p·1080p 잘림 없음) |
| 적용 | 캐릭터 크기 후보 A (주인공 50 / 일반 55 / 정예 60 / 보스 65%) | 실제 화면 4안 비교 후 선택 |
| 적용 | 마법 배율 기본 1.35 / 융합 1.50 (캐릭터와 독립) | 실제 화면 확인 |
| 적용 | 폭풍 칼날 VFX 후보 (그림 프레임 12장) | 현행(코드 도형)과 나란히 비교 후 채택 |
| 적용 | 실험판 세이브 분리 (`--exp=` 는 `user://exp/`) | 실제 세이브 해시 불변 확인 |
| 후보 (기본 꺼짐) | F_roles 화염 폭풍 44 + 적 공격 감소 8(보스 6) | 시뮬 합격 기준 통과, 사람 검증 전 |
| 후보 (기본 꺼짐) | D_rewards 빌드 맞춤 보상 | 시뮬 결과 중립, 판단 보류 |
| 보류 | D_relics 유물 6종 변경 | 생존 정책 승률 하락 — 그대로는 채택 비권장 |
| 불합격 (미적용) | 빛의 회복·화염 폭풍 VFX 후보 | 현행보다 작고 약함 |
| 불합격 (시험 전용) | 골렘 관절 공격 클립 | 팔 벌리기로 읽힘, 타격 방향·접촉 없음 |
| 미적용 | 대지 방벽 후보 프레임, legacy 재배치 13종, mesh 리그 20종 | 3·4절 |
| 미구현 | 도감, 딜러 대사, 첫 손패 교육, 적 기믹 3종, 사람 플레이 검증 | 6절 |

## 2. 코드 (P0)

- 체크포인트: 태그 `v1.2`, 작업 분기 `v13`. 패치 전 원본 7개는 `C:\민규앱\123\elemental_godot_v13_patch_backup` 에도 있다.
- `patch/apply_patch.py` 해시 검사: 7개 파일 모두 원본 SHA-256 일치 → 수동 병합 없이 적용.
- 패치 외에 내가 바꾼 것:
  - `scripts/main.gd` — `--exp=` 실행 시 세이브 폴더를 `user://exp/` 로 분리 (패치에는 없었다. 분리 전에는 실험판이 본 세이브를 같이 썼다).
  - `tests/sim_exp.gd` — 런 기록에 보유 유물 ID(`relic_ids`) 추가.
  - `scripts/dev/slice_capture.gd` — 상세 예측 화면 캡처 1장 추가.
  - `assets/renewal/presentation.json` — 크기·배율·폭풍 칼날.
  - `build/windows/PLAYTEST_F_fusion_roles.bat`, `PLAYTEST_D1_growth_relics.bat`, `PLAYTEST_D2_growth_rewards.bat`.
- 패치가 바꾼 파일: `data/experiments.json`, `scripts/core/game_data.gd`, `battle_engine.gd`, `game_run.gd`, `scripts/ui/battle_screen.gd`, `scripts/main.gd`, `tests/sim_exp.gd`, 신규 `tests/test_v13.gd`.
- 기본 규칙은 바뀌지 않았다: 실험을 끈 A 변형이 v1.2 로그와 시드 0~59 × 3정책 **180판 전부 동일**(결과·턴·피해·HP·유물 수).

### 테스트 (원문: `captures/v13/tests/`)
| 항목 | 결과 | SCRIPT ERROR / Parse Error / ERROR |
|---|---|---|
| test_runner | 1,110 / 1,110 | 0 |
| test_v1 | 7,063 / 7,063 | 0 |
| test_exp | 2,386 / 2,386 | 0 |
| test_v13 (신규) | 1,020 / 1,020 | 0 |
| 실제 클릭 QA 720p / 1080p | 64/64, 64/64 | 0 |
| 1x·2x·즉시·중간 스킵 동일성 | 17/17 | 0 |
| 프레임 시간 720p / 1080p | 평균 16.7ms. 720p 첫 사용 최악: 높음 34.9ms(2프레임), 낮음 49.5ms(1프레임) | |
| 빌드 자체 점검 (내보낸 exe) | 타이틀→딜러→지도→전투 화면 저장 9장 | |

## 3. UI — 화면에서 보이는 것
- 카드: 이름, 기본 수치("피해 20"), 상태 태그 한 줄("화상"). 이전의 "실제 23·약점" 줄은 없어졌고 상세 규칙은 마우스 툴팁으로 옮겨졌다. **툴팁이 실제로 뜨는 화면은 캡처하지 못했다(확인 안 됨).**
- 예상 결과 패널: 기본은 "내 HP 120 → 104 / 적 HP 300 → 246" 두 줄. 오른쪽 위 "상세" 버튼을 누르면 이전의 행동별 예측(막음, 방어 관통, 칸별 HP 변화)이 돌아온다. 캡처: `captures/v13/ui/ui_03_full_plan.png`, `ui_03b_detail_preview.png`.
- 간단 모드의 주의점: 행동 칸의 숫자는 기본 수치다(약점·방어 반영 전). 정확한 합계는 예상 결과 두 줄에만 있다. 약점 배율을 칸에서 바로 못 보는 것이 재미에 손해인지는 사람 검증이 필요하다(의견: 약점 표시만은 칸에 남기는 쪽이 낫다고 본다 — 미적용).
- `preview/card_ui_candidate.jpg` 의 카드 모양 시안은 적용하지 않았다(배치 참고용).

## 4. 전투 구도·VFX·모션

### 크기 (실제 Godot 화면, `captures/v13/comp/_sheet_golem.png`, `_sheet_knight.png`)
| 후보 | 주인공/일반/보스 | 본 것 | 판정 |
|---|---|---|---|
| 현행 v1.2 | 75/80/85 | 캐릭터가 전장 높이를 거의 채움, 마법이 지나갈 공간이 좁다 | 교체 |
| 중간안 (내 비교용) | 60/65/72 | 무난하나 현행과 인상 차이가 작다 | |
| **A** | 50/55/65 | 전장이 넓게 보이고 마법이 상대적으로 커진다. 골렘은 여전히 보스로 읽힌다 | **선택** |
| B (v1.2의 절반) | 37.5/40/42.5 | 캐릭터가 배경 소품처럼 작아져 얼굴·자세를 읽기 어렵다 | 탈락 |
- 주의: 융합 1.50 에서 화염 폭풍 폭발 순간 0.2~0.4초 동안 적이 완전히 가려진다(`_sheet_A_seq.png` #10). 피해 숫자는 보인다. 허용할지는 사람 판단이 필요하다.
- 일반 적(55%)과 주인공(50%)의 키가 거의 같아 일반 적의 위압감은 줄었다.

### VFX (같은 구도에서 현행 위 / 후보 아래, `captures/v13/vfx_rec/_cmp_*.png` + mp4)
| 마법 | 후보 | 본 것 | 판정 |
|---|---|---|---|
| 폭풍 칼날 | 그림 프레임 12장 | 손에서 청록 초승달이 커지며 날아가 적에 꽂힌다. 현행은 얇은 선 | **채택** (신규 원화는 아님 — 이전 생성 프레임 재규격화) |
| 빛의 회복 | 12장 | 발밑의 작은 불꽃 기둥. 현행의 큰 빛기둥보다 약하다 | 탈락 |
| 화염 폭풍 | 12장 | 적 발밑의 작은 불. 회오리가 없다. 현행(화염구→회오리→폭발)보다 약하다 | 탈락 |
| 대지 방벽 | 12장 | **실행 검증 안 함.** 현행 방벽은 이미 솟음→턴 동안 유지→적 공격 뒤 붕괴로 동작(대표 영상 8.6~11.6초에서 확인). 후보 프레임을 같은 구조에 넣는 작업은 하지 않았다 | 미적용 |
| legacy 13종 | v09 아틀라스 재배치 | 지시대로 적용하지 않았다. 실행 비교도 하지 않았다 | 미적용 |
- 독립 VFX 원본이 있는 마법은 여전히 화염구·폭풍 칼날 2종뿐이다. 나머지 16종은 v1.0 아틀라스 또는 코드 도형이다.
- 소리: 음량 수치만 확인(최대 -9.2dB). 귀로 들은 검수 없음.

### 모션
- 기본 게임에 등록된 클립: **0개** (전부 fallback = 정지 그림 이동. 최종 품질 불합격 유지).
- 골렘 관절 공격(16프레임)은 시험 설정 `assets/renewal/trial/presentation_golem_trial.json` 으로만 등록해 실제 실행했다(`captures/v13/golem/_golem_attack_big.png`, `vfx_rec/golem_trial.mp4`). 본 것: 미끄러지지 않고 발은 제자리. 그러나 두 팔을 좌우로 벌렸다 내리는 동작이라 강타로 읽히지 않고, 주인공 쪽으로 향하지도 닿지도 않은 채 멀리서 피해 숫자가 뜬다. **불합격, 기본 미등록.**
- mesh 리그 20종(`rig/assets`)은 지시대로 등록하지 않았고 실행 검증도 하지 않았다.
- 원화가 더 필요한 곳: 마도사 시전·방어·피격·승리의 중간 프레임 / 기사 검 들기→내려치기 / 망령 촉수 공격 / 포식자 도약·턱 / 골렘 앞으로 내딛는 다리와 내려치는 팔(현재 그림은 정면 서 있는 1장뿐이라 전진 타격을 만들 수 없다), 골렘 숨은 다리.

## 5. 게임성 실험 (같은 시드 0~59, 7층 한 판 전체, `captures/sim_v13/`)

| 변형 | 단순 승률 | 생존 승률 | 탐욕 승률 | 화염 폭풍 선택 (생존/탐욕) | 집중 화염 (생존/탐욕) |
|---|---|---|---|---|---|
| A 현행 | 1.7% | 75.0% | 91.7% | 0 / 0 | 129 / 144 |
| F_roles | 1.7% | 76.7% | 95.0% | 161 / 106 | 86 / 73 |
| D_relics | 1.7% | 68.3% | 91.7% | 0 / 0 | 137 / 135 |
| D_rewards | 3.3% | 71.7% | 93.3% | 0 / 0 | 132 / 150 |
| D_combined | 1.7% | 71.7% | 93.3% | 164 / 105 | 98 / 72 |

- **F_roles**: 화염 폭풍이 0% → 전체 융합의 18~21%로 쓰이고 집중 화염도 계속 쓰인다(강제 정답 아님). 사용 융합 종류 5 → 6. 승률 +1.7~3.3%p, 타임아웃 0. 합격 기준 통과. 채택은 사람 플레이 후.
- **D_relics**: 생존 정책에서 승→패 7판, 패→승 3판. 원인(추측): 패치가 유물 6종의 기존 효과를 새 효과로 **교체**해서 기존 효과가 사라진다. 최대 회복량은 164 → 178 로 무한 회복 징후 없음. 그대로는 채택 비권장.
- **D_rewards**: 승률 차이는 60판 표본의 오차 범위 안(±2~4판). 가진 유물 종류는 달라졌다(상위 5종이 바뀜).
- 한계: 자동 정책은 보상에서 **항상 첫 번째 후보**를 집는다. D_rewards 에서는 첫 칸이 빌드 맞춤 칸이므로 "사람이 무엇을 고르는가"는 이 결과로 알 수 없다. 승률은 안전성 점검용이며 재미의 근거가 아니다. 유력 후보의 0~199 확대 실행은 하지 않았다.

## 6. 미구현·미완료
- 마법 도감, 딜러 대사, 첫 손패 교육 보정, 적 기믹 3종(기사·망령·포식자), 런 안에서 신규 융합 1종 고르는 화면.
- 신규 융합 3종의 카드 그림·전용 연출.
- 실험판 보상·유물 화면의 실제 플레이 영상(이번에 녹화하지 않았다).
- 1지역 첫 회차의 사람 플레이 검증 전부.

## 7. 산출물
| 무엇 | 위치 |
|---|---|
| 대표 전투 영상 (새 구도, 72초, 1280×720 60fps, H.264+AAC, 30MB) | `captures/v13/video/battle_v13_720p60.mp4` |
| 턴별 기록 (6턴 승리, 내 HP 27) | `captures/v13/video/_slice_battle.txt` |
| VFX 비교 영상 6개 + 골렘 시험 영상 | `captures/v13/vfx_rec/*.mp4` |
| 크기·VFX·골렘 비교 시트 | `captures/v13/comp/_sheet_*.png`, `vfx_rec/_cmp_*.png`, `golem/_golem_attack_big.png` |
| 시뮬 요약·원자료 | `captures/sim_v13/_summary.csv`, `_summary_choices.json`, `*.jsonl` |
| 빌드 | `build/windows/ELEMENTAL_alpha.exe` (+ `PLAYTEST_*.bat` 9개) |
| 검수 묶음 | `C:\민규앱\123\ELEMENTAL_v13_REVIEW.zip` |

## 8. 디스크 정리 (목록 원문: `docs/CLEANUP_v13.txt`)
- C 드라이브 여유 12,379MB → 16,012MB (**3,633MB 확보**).
- 지운 것: 소리 포함 MP4가 있는 AVI 원본 9개, 이전 검수 묶음의 고화질 중복 zip과 풀린 폴더, zip 이 남아 있는 `_incoming_v012`·`_incoming_vslice` 풀린 폴더, 이미 설치된 Godot 내보내기 템플릿의 설치 파일(1.2GB), 비교 시트에 쓰지 않은 중간 캡처 236장.
- 남긴 것: Git, 세이브, 소스·데이터·원본 에셋, 최신 빌드, 사용자가 준 zip 전부, `_incoming_v13`(미검수 후보 원본), `ELEMENTAL_REVIEW.zip`, 패치 백업 폴더. `C:\game` 등 다른 프로젝트는 건드리지 않았다.
- 정리 후 재확인: 빌드 자체 점검 화면 9장 저장, test_v13 1,020 통과, 내보내기 재실행 성공.
- 새로 설치한 도구: 없음 (ffmpeg 는 이전에 `C:\tools\ffmpeg_pip` 에 설치, 101MB).

## 9. P0-02 시뮬 지표 확장 (2026-12-09, 분기 `night/auto`)

자동 정책 3종(simple / greedy / survival)의 선택을 센 값이다. **사람의 선택이나 재미의 근거가 아니다.** 화면 변경은 없다(데이터 산출 작업).

### 9.1 실행 명령 (프로젝트 루트에서, 실제로 실행한 것)
```
# ① 시뮬 (시드 0~59, 변형 5 × 정책 3 = 15회 실행. 변형·정책만 바꿔 반복)
#    변형: A F_roles D_relics D_rewards D_combined / 정책: simple greedy survival
"C:/tools/godot/Godot_v4.7.2-stable_win64_console.exe" --headless --path . --script res://tests/sim_exp.gd -- --variant=A --policy=greedy --from=0 --to=60 --out=captures/sim_p0_02/raw --metrics=1

# ② 집계 + A 회귀 대조 (종료 코드 0 = 일치, 1 = 불일치 또는 검산 실패)
python automation/tools/aggregate_sim_p0_02.py --input captures/sim_p0_02/raw --baseline captures/sim_v13 --out captures/sim_p0_02

# ③ 경계 사례 검사
python automation/tools/aggregate_sim_p0_02.py --self-test
"C:/tools/godot/Godot_v4.7.2-stable_win64_console.exe" --headless --path . --script res://tests/test_p0_02.gd
```
- `--to` 는 끝 값 미포함(0~59 = `--from=0 --to=60`). `--metrics=1` 을 빼면 기존과 같은 출력만 나온다(계측 기본 꺼짐).
- 기존 JSONL 필드(원기록에서 확인): `variant, policy, seed, outcome, turns, battles, relic_ids, relics, cards, fusions, hp_end, …`. 계측을 켜면 행에 `p0_02` 하나가 추가된다.

### 9.2 산출물
| 무엇 | 위치 |
|---|---|
| 회차 원자료 (기존 필드 + `p0_02` 정수 카운터) | `captures/sim_p0_02/raw/<변형>__<정책>__0_60.jsonl` |
| 턴별 기록 (손패, 제출 계획, 대조 적, 대조 계획) | `captures/sim_p0_02/raw/<변형>__<정책>__0_60.turns.jsonl` |
| id 목록 (카드 12, 기존 융합 6, 적 정렬 목록, 실험 설정) | `captures/sim_p0_02/raw/<변형>__<정책>__0_60.meta.json` |
| 지표 (같은 값, 같은 행 순서) | `captures/sim_p0_02/metrics.csv`, `captures/sim_p0_02/metrics.json` (`rows`) |
| A 회귀 대조 결과 | `captures/sim_p0_02/baseline_check.json` |
| 기준 원기록 (읽기만 함, 수정 없음) | `captures/sim_v13/A__{simple,greedy,survival}__0_60.jsonl` |
| 실행 로그 | `captures/sim_p0_02/logs/` |
| 코드 | `tests/sim_exp.gd`(계측 연결), `tests/sim_metrics_p0_02.gd`(계측 정의), `tests/test_p0_02.gd`, `automation/tools/aggregate_sim_p0_02.py` |

`metrics.csv` 열: `variant, policy, metric, key, kind, numerator, denominator, rate, mean`. 비율(`rate`)은 0~1, 소수 6자리 반올림. **분모가 0이면 JSON 은 `null`, CSV 는 빈칸.** 변형×정책별로 정수 분자·분모를 먼저 합산한 뒤 나눈다(회차별 비율의 평균이 아니다).

### 9.3 지표 정의
| metric | 분자 | 분모 | 표본 단위 | 범위 |
|---|---|---|---|---|
| `card_usage` (카드 12행) | 그 카드 id 가 제출 계획의 카드 칸에 들어간 장수 | 그 id 가 제출 직전 최종 손패에 나온 장수 | 카드 1장 | 전체 회차의 모든 제출 턴 |
| `fusion_share` (기존 6행 `kind=base` + 실험 레시피 `kind=experiment`) | 그 레시피 제출 횟수 | 전체 제출 융합 횟수(실험 레시피 포함) | 제출 융합 1회 | 〃 |
| `fusion_turn_share` | 융합이 1개 이상인 제출 턴 수 | 전체 제출 턴 수 | 턴 | 〃 |
| `strategy_change` | 현재 적과 대조 적에서 정책의 계획이 달라진 비교 수 | 유효 비교 수 | **단일 턴 대조 실험** 1건 | 턴마다 1건 |
| `strategy_skipped` | 평가하지 못한 비교 수(사유별) | 유효 + 불가 | 〃 | 〃 |
| `relic_diversity` | 종료 시 `relic_ids` 를 정렬한 고유 조합 수 | 비교 가능한 종료 회차 수 | 회차 | **전체 회차 결과** |
| `relic_combo` / `relic_hold` | 그 조합(그 유물 보유)으로 끝난 회차 수 | 비교 가능한 종료 회차 수 | 회차 | 〃 |
| `end_sample` | 승 / 패 (`kind=complete`), 미완료 사유별 (`kind=incomplete`) 회차 수 | 전체 회차 수 | 회차 | 〃 |
| `win_rate` | `outcome == victory` 회차 수 | 전체 회차 수 | 회차 | 〃 |
| `battle_turns` | 회차 행의 `turns` 합 (기존 정의: 전투에서 실행한 턴 수) | 회차 수 | 회차 | 평균은 `mean` 열, `rate` 는 비움 |
| `same_seed_vs_A` | 같은 정책·시드에서 A 와 승패가 갈린 시드 수 (`loss_to_win` / `win_to_loss`) | 양쪽에 다 있는 시드 수 | 시드 | 전체 회차 결과 |

- 카드: 같은 id 두 장은 각각, 융합 재료 두 장도 각각 센다. 기본 방어·빈 칸은 제외(`guard_slots`, `empty_slots` 로 따로 기록). 턴 중 전투가 끝나 발동하지 못한 카드도 제출 계획에 있으면 센다. 손패는 `execute()` 직전에 읽는다 — 이 시뮬의 정책은 재배분을 쓰지 않으며, 쓰더라도 이 시점은 재배분 후 손패다. 카드 id 목록은 `GameData.cards` 전체라 배분되지 않는 카드도 0건 행으로 나온다.
- 융합: `TurnPlan.fusions` 의 시작 칸마다 `fusion_recipe()` 로 레시피를 확인해 1회씩 센다. 레시피 id 는 전투 엔진의 융합 이벤트 id 와 같은 `a_b`(예: `wind_fire`). `fusions.json` 에는 id 필드가 없다. 기존 6종 목록은 실험을 켜기 전(`load_all` 직후)의 `GameData.fusions` 에서 읽는다.
- 유물 조합: 획득 순서 무시, 빈 조합은 `(none)` 으로 집계. 비교 가능한 종료 회차 = `outcome` 이 `victory`/`defeat` 이고 `relic_ids` 가 있는 회차. 타임아웃 등은 `end_sample` 의 `kind=incomplete` 로 따로 센다. 회차 원자료에는 보상 후보·선택 기록이 없어 보유 결과(`relic_hold`)만 집계했다.
- **한계: 자동 정책은 보상에서 항상 첫 번째 후보를 고른다.** 유물 조합 다양성은 "추첨 순서가 얼마나 다양한가"에 가깝고, 사람이 무엇을 고를지는 이 값으로 알 수 없다.

### 9.4 전략 변화율: 대조 적 선택과 상태 구성 (`tests/sim_metrics_p0_02.gd`)
- **대조 적**: `GameData.enemies` 의 id 를 사전순 정렬(`abyss_wraith, flame_beast, lava_golem, undead_knight`)하고, 현재 적 위치 + 1 + (seq mod 3) 번째를 순환해서 고른다. seq = 그 회차의 누적 제출 턴 번호(0부터). RNG 를 쓰지 않는다.
- **대조 상태**: 실제 상태의 `BattleState.copy()` 에서 적 관련 값만 바꾼다.
  - 바꾸는 것: `enemy_id`, `enemy_element`, `enemy_max_hp = round(적 hp × 정예 hp_mult)`, `enemy_armor = 적 armor + 정예 armor_bonus`, `enemy_attack_bonus = 정예 attack_bonus` (`RunState._begin_battle` 과 같은 식. 정예가 아니면 배율 1, 보정 0). `enemy_hp = max(1, ceil(대조 최대 HP × 현재 HP ÷ 현재 최대 HP))` — 남은 체력 **비율**을 유지. `flags = {}` (적별 실험 상태, 예: 골렘 갑옷 균열은 새 전투처럼 초기화).
  - 그대로 두는 것: 손패 순서, 플레이어 HP·방어, 턴 번호(적 행동 패턴 줄이 턴으로 정해진다), 등급(`enemy_tier`), 유물·전투당 유물 사용 기록·강화, 노출·화상·저주(플레이어가 이미 걸어 둔 효과로 보고 양쪽에 같게 둔다), 실험 설정.
- **계획 탐색**: 양쪽 모두 독립 복사본에서 그 정책의 함수(`Metrics.plan_for_state` = 기존 `_plan_for` 본문, greedy 는 `AutoPlayer.best_plan(data, state)`, survival 은 `best_plan(data, state, 4, 3.0, 1.5)`)를 그대로 부른다. 같은 손패면 탐색 순서가 같아 점수·동점 처리도 같다.
- **비교**: 슬롯 순서 + 카드 id / 기본 방어 / 빈 칸 + 융합 시작 위치·레시피 id. 손패 인덱스는 넣지 않으므로 같은 id 카드끼리 인덱스만 바뀐 것은 같은 계획이다.
- `simple` 정책은 적을 보지 않고 앞의 4장을 내므로 탐색이 없다 → `numerator/denominator/rate = null`, `kind = null:policy_without_search`.
- 평가 불가 사유: `no_contrast_enemy`(적이 1종뿐이거나 목록에 없음), `plan_unavailable`(계획을 못 구함). 이번 실행에서는 둘 다 0건이었다(`strategy_skipped` 행 없음).
- 읽는 법 주의: 대조 적은 원소만이 아니라 체력·방어·공격 패턴도 다르다. "원소 약점 때문에 바뀌었다"로 읽으면 안 되고 "적이 바뀌면 자동 정책의 최선 계획이 바뀐다"까지만 말할 수 있다.

### 9.5 실행 결과 (2026-12-09 실행, 시드 0~59, 회차 900개, 미완료 0)
**A 회귀 대조** (`baseline_check.json`): 기대 키 180(3정책 × 시드 0~59), `outcome`·`turns` 일치 180, 불일치 0, 누락 0, 중복 0 → `ok: true`. 참고 값으로 본 나머지 필드(`ms`, `p0_02` 제외)도 차이 0행. 계측을 켜도 현행 A 결과는 원기록과 같다.

**내부 검산** (`metrics.json` 의 `groups[].checks`, 15개 조합 전부 통과): 카드 제출 ≤ 손패 출현, 레시피별 합 = 전체 융합, 전략 변경 ≤ 유효 비교, 조합별 회차 합 = 종료 회차, CSV = JSON, 턴 기록(`*.turns.jsonl`)으로 Python 이 다시 센 값 = GDScript 카운터, 제출 턴 합 = `turns` 합, 계측 중 상태 변경 0, 재계산 불일치 0.

현행 A 의 값 (분자/분모는 `metrics.csv` 에 있다):

| 지표 | simple | greedy | survival |
|---|---|---|---|
| 승률 | 1/60 | 55/60 | 45/60 |
| 회차당 전투 턴 | 698/60 = 11.63 | 760/60 = 12.67 | 1152/60 = 19.20 |
| 융합 있는 턴 비중 | 241/698 | 495/760 | 594/1152 |
| 전략 변화율 | null (탐색 없음) | 614/760 = 0.808 | 1054/1152 = 0.915 |
| 유물 고유 조합 / 종료 회차 | 57/60 | 59/60 | 59/60 |

A 카드 사용률 (제출 장수 ÷ 손패 출현 장수):

| 카드 | simple | greedy | survival |
|---|---|---|---|
| fireball | 0.666 | 0.880 | 0.599 |
| flare | 0.689 | 0.909 | 0.646 |
| wave | 0.655 | 0.521 | 0.239 |
| erosion | 0.708 | 0.139 | 0.076 |
| gust | 0.676 | 0.659 | 0.354 |
| blade | 0.641 | 0.892 | 0.720 |
| wall | 0.647 | 0.791 | 0.848 |
| rock | 0.627 | 0.862 | 0.774 |
| heal | 0.691 | 0.316 | 0.414 |
| purify | 0.679 | 0.413 | 0.326 |
| mark | 0.646 | 0.385 | 0.181 |
| bolt | 0.669 | 0.808 | 0.446 |

A 융합 선택률 (레시피 ÷ 전체 융합; 분모 simple 255, greedy 558, survival 695):

| 레시피 | simple | greedy | survival |
|---|---|---|---|
| fire_wind | 43 | 0 | 0 |
| wind_fire | 43 | 144 | 129 |
| water_earth | 54 | 52 | 47 |
| dark_fire | 28 | 133 | 92 |
| fire_fire | 39 | 143 | 182 |
| earth_light | 48 | 86 | 245 |

- simple 의 카드 사용률이 전부 0.63~0.71 인 것은 "앞의 4장"만 내기 때문이다(6장 중 4장 = 0.667 근처). 카드 평가로 읽을 수 없다.
- 변형 4종(F_roles, D_relics, D_rewards, D_combined)의 같은 표는 `metrics.csv` 에 있다. 변형별 해석은 P0-03 에서 한다.

### 9.6 경계 사례 검사 (실행 명령과 기대값)
- `python automation/tools/aggregate_sim_p0_02.py --self-test` → `SELF-TEST: 43 passed, 0 failed`, 종료 코드 0. 파일을 만들지 않는다. 검사 내용: 같은 id 두 장·융합 재료 각각 집계(flare 2/2), 미선택 기본 id 의 0건 행(erosion 0/1 = 0.0, wind_fire 0건), 0분모(`never_dealt` 0/0 → JSON null, CSV `A,greedy,card_usage,never_dealt,base,0,0,,`), 같은 id 카드 인덱스 교환 = 같은 계획(변경 0), 융합만 다른 계획 = 다른 계획, 획득 순서가 다른 유물 조합 `[b,a]` = `[a,b]` = `a+b`, 타임아웃 분리, A 승패 불일치·턴 수 불일치·중복·누락 검출(`ok: false`), 원기록 없음·필드 없음(`ok: null`).
- `godot --headless --path . --script res://tests/test_p0_02.gd` → `RESULT: 171 passed, 0 failed`. 시뮬이 쓰는 것과 같은 `record_turn` 을 소형 입력에 돌린다. 기대값 예: 손패 `[flare, flare, gust, wall, heal, erosion]` + 계획 `flare·flare(융합) / 기본 방어 / 빈 칸` → `hand_seen.flare = 2`, `plan_cards.flare = 2`, 카드 합 2, `guard_slots = 1`, `empty_slots = 1`, `fusion_recipes = {fire_fire: 1}`. 대조 적: `flame_beast` 의 seq 0/1/2/3 → `lava_golem / undead_knight / abyss_wraith / lava_golem`. 정예 용암 골렘 대조 상태 = HP 390, 방어 11, 공격 +4. 계측 전후 실제 상태와 전투 RNG 상태가 같음.
- 집계 명령의 종료 코드도 직접 확인했다: 원기록 사본의 턴 수 1개를 바꾸면 종료 코드 1 + `mismatches` 에 그 행, 기준 폴더가 없으면 `ok: null` + 사유(종료 코드 0). 사본은 확인 후 지웠고 `captures/sim_v13` 은 건드리지 않았다.

### 9.7 확인하지 못한 것
- 사람 플레이에서의 카드·융합 선택, 재미, 화면 품질(이번 작업 범위 밖).
- 시드 0~59 밖의 표본, 변형 B / C 3종 / E (이번에 실행하지 않음. 같은 명령에 `--variant=` 만 바꾸면 된다).

## 10. P0-04 성장 유물 추가형 `growth_relics_add` (2026-12-09, 분기 `night/auto`)

기본 꺼짐 실험이다. 채택하지 않았고 기본 규칙 데이터(cards/fusions/enemies/rules/relics/dungeon.json)는 바꾸지 않았다.
아래 수치는 자동 정책의 결과다. 재미·구매 가치의 근거가 아니다. **실제 게임 화면 확인은 하지 못했다(10.7).**

### 10.1 무엇을 만들었나
- `data/experiments.json`: `default.growth_relics_add = false`, `growth_relics_add` 항목(정의는 `growth_relics` 를 그대로 쓴다는 표시만 있다. 수치는 새로 만들지 않았다).
- `scripts/core/game_data.gd`
  - `exp` 코드 기본값에 `growth_relics_add: false`.
  - 추가형: `_base_relics` 사본의 원래 `hook/when/limit/amount` 는 그대로 두고, `exp_def.growth_relics[id]` **같은 사전**을 `aux` 로 연결한다(복사 없음. 교체형은 같은 사전을 `merge` 한다 → 두 변형이 같은 정의를 본다). 설명은 "원래 설명 + 추가: 실험 설명".
  - 달의 목걸이는 추가형에서도 `available: true` 로 둔다(보상 후보 풀을 교체형과 같게 하려는 내 결정. 10.5 의 한계와 연결된다).
  - `set_experiments()` 가 `bool` 을 돌려준다. 두 플래그가 함께 켜진 입력은 **거부**: `false` 반환 + `exp_error` 사유, 이전 설정·데이터는 그대로.
  - `validate_relics()`: 두 플래그 동시 설정(현재 설정·JSON default), 성장 유물 정의의 훅·필수 키, 추가형에서 원래 훅이 바뀐 경우, aux 가 정의 사전을 가리키지 않는 경우를 오류로 보고.
- `scripts/core/battle_engine.gd`: `_relic_sum()` 이 유물마다 기존 효과(`hook`)와 보조 효과(`aux.hook`)를 각각 평가한다. 사용 기록 키는 기존 = 유물 id, 보조 = `aux:` + id 로 분리. 조건(`when`)을 통과하지 못하면 기록을 남기지 않는다. `resolve_turn()` 의 성장 훅 6곳은 교체형·추가형 공통 조건으로 묶었다. 추가형에서만 플레이어 이벤트에 `aux_relics`(보조 효과 발동 유물)가 붙는다. 기존 `relics` 는 기존 효과만 담는다.
- `scripts/ui/battle_screen.gd`: 유물 발동 표시에 `aux_relics` 도 포함(중복 제외). `scripts/main.gd`: `--exp=growth_relics_add` 토큰, 거부 시 창 제목에 사유.
- `tests/sim_exp.gd`: 변형 `D_relics_add`, `--metrics=1` 회차 행에 `p0_04`(보상 후보 제시·선택, 한 턴 최대 회복, 유물별 기존/보조 발동 횟수). 알 수 없는 변형·거부된 설정은 종료 코드 1.
- `automation/tools/aggregate_sim_p0_02.py`: P0-04 행(보상 선택률, 타임아웃, 회복량, 발동 횟수), `comparison.md`, 변형별 기준 대조. 입력에 `p0_04` 가 없으면 `metrics.csv`/`metrics.json` 은 종전과 같다 — P0-02 원자료를 다시 집계해 `captures/sim_p0_02/metrics.csv`, `metrics.json` 과 동일함을 확인했다(확인용 출력은 지웠다).

유물 6종의 원래 정의(`data/relics.json` 에서 확인, `tests/test_v13.gd` 의 `P04_ORIGINAL` 에 명시):

| 유물 | 원래 훅 | 수치 | 제한 | 조건 | 발동 위치 |
|---|---|---|---|---|---|
| phoenix_heart | damage_bonus | +8 | none | recipe = fire\|fire | 전투 엔진 |
| ember_shard | damage_bonus | +4 | turn | individual + fire | 전투 엔진 |
| frozen_heart | damage_bonus | +4 | turn | element = water | 전투 엔진 |
| jade_whistle | damage_bonus | +4 | turn | individual + wind | 전투 엔진 |
| sun_medallion | heal_bonus | +4 | turn | 없음 | 전투 엔진 |
| moon_pendant | weak_mult | 1.4 | none | element = dark + weak | 전투 엔진 |

6종 모두 전투 엔진 훅이다. 배분(RunState)·런(GameRun) 훅을 쓰는 유물은 6종 안에 없다. 그 경로는 "추가형을 켜도 배분·재배분·승리 골드·런 상태가 A 와 같다"만 테스트로 확인했다.

### 10.2 실행 명령 (프로젝트 루트, 실제로 실행한 것)
```
# ① 시뮬 9개 (변형 A / D_relics / D_relics_add × 정책 simple / greedy / survival). 지시서의 PowerShell 반복문과 같은 인자다.
#    실제 실행은 9개를 동시에 띄웠다(Git Bash, 조합마다 별도 프로세스·별도 출력 파일). 조합별 명령·종료 코드: captures/sim_p0_04/logs/<변형>__<정책>.log
"C:/tools/godot/Godot_v4.7.2-stable_win64_console.exe" --headless --path . --script res://tests/sim_exp.gd -- --variant=<변형> --policy=<정책> --from=0 --to=60 --out=captures/sim_p0_04/raw --metrics=1
# ② 집계 + 기준 대조 (종료 코드 0. 로그: captures/sim_p0_04/logs/aggregate.log)
python automation/tools/aggregate_sim_p0_02.py --input captures/sim_p0_04/raw --baseline captures/sim_v13 --out captures/sim_p0_04
# ③ 집계기 자체 검사
python automation/tools/aggregate_sim_p0_02.py --self-test
```
산출물(`captures/sim_p0_04/`, 4.2MB): `raw/`(회차 행·턴 기록·meta 27개), `logs/`(시뮬 9 + 집계 + 테스트 로그, 명령과 종료 코드 포함), `metrics.csv`, `metrics.json`, `comparison.md`(집계표), `baseline_check.json`(기준 대조).
원자료에서 재현되는 것: 승률·전투 턴 수·타임아웃(`outcome`, `turns`), 카드별 선택률·융합 사용률·전략 변화율(`p0_02`, 턴 기록으로 재계산 대조), 빌드 다양성(`relic_ids`), 보상 선택률(`p0_04.reward_offered/reward_taken`), 최대 회복량(`healed`, `p0_04.max_turn_heal`). 같은 원자료를 두 번 집계해 `metrics.csv`·`comparison.md` 가 바이트 단위로 같음을 확인했다.

### 10.3 기준 대조와 종료 안전성
- 새 A 180판: `captures/sim_v13` 의 A 기록과 (정책, 시드) 180개 전부, 양쪽에 있는 게임 결과 필드 28개 일치.
- 새 교체형(D_relics) 180판: `captures/sim_v13` 의 D_relics 기록과 180개 전부, 같은 28개 필드 일치. → 이번 엔진 수정이 A 와 교체형의 결과를 바꾸지 않았다.
- 추가형(D_relics_add): 기준 원기록이 없다 → `ok: null`(비교 대상 없음).
- 조합 9개 모두 시드 0~59 가 정확히 한 번씩(중복 0). 타임아웃 0 / 540. 집계기 내부 검산 전부 통과.

### 10.4 정책별 비교표 (7층 전체 회차, 시드 0~59, 조합당 60판)
| 정책 | 변형 | 승률 | 평균 전투 턴 | 타임아웃 | 융합 턴 비중 | 전략 변화율 | 빌드 다양성 | 회차 최대 회복량 | 회차 평균 회복량 | 한 턴 최대 회복 | A 대비 패→승 | A 대비 승→패 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| simple | A | 1.7% (1/60) | 11.63 | 0 | 34.5% (241/698) | null | 95.0% (57/60) | 152 | 59.37 | 36 | - | - |
| simple | D_relics | 1.7% (1/60) | 11.87 | 0 | 34.3% (244/712) | null | 95.0% (57/60) | 168 | 62.88 | 48 | 0 | 0 |
| simple | D_relics_add | 1.7% (1/60) | 11.93 | 0 | 34.2% (245/716) | null | 95.0% (57/60) | 168 | 64.48 | 48 | 0 | 0 |
| greedy | A | 91.7% (55/60) | 12.67 | 0 | 65.1% (495/760) | 80.8% (614/760) | 98.3% (59/60) | 120 | 43.17 | 32 | - | - |
| greedy | D_relics | 91.7% (55/60) | 12.72 | 0 | 65.7% (501/763) | 81.3% (620/763) | 100.0% (60/60) | 93 | 39.28 | 32 | 4 | 4 |
| greedy | D_relics_add | 95.0% (57/60) | 12.62 | 0 | 65.4% (495/757) | 81.1% (614/757) | 100.0% (60/60) | 93 | 41.23 | 32 | 4 | 2 |
| survival | A | 75.0% (45/60) | 19.20 | 0 | 51.6% (594/1152) | 91.5% (1054/1152) | 98.3% (59/60) | 164 | 69.92 | 32 | - | - |
| survival | D_relics | 68.3% (41/60) | 19.45 | 0 | 53.7% (627/1167) | 89.0% (1039/1167) | 100.0% (60/60) | 178 | 71.28 | 36 | 3 | 7 |
| survival | D_relics_add | 70.0% (42/60) | 18.85 | 0 | 53.8% (608/1131) | 89.3% (1010/1131) | 100.0% (60/60) | 178 | 68.20 | 36 | 5 | 8 |

- 카드별 선택률(12종), 융합 사용률(6종), 보상 선택률(30종, 제시 0회는 `null`)은 `captures/sim_p0_04/comparison.md` 에 있다. 보상은 자동 정책의 첫 후보 선택으로 집계했다(상점 구매 제외).
- "회차 최대 회복량"은 회차 행 `healed`(전투 중 회복 합)의 최대다. 승리 시 회복 유물의 회복은 기존 정의대로 `healed` 에 들어 있지 않다.

A 대비 같은 시드 승패 전환 (정책별, 시드 번호):

| 정책 | 변형 | 패→승 | 승→패 | 순변화 |
|---|---|---|---|---|
| simple | 교체형 | 0 | 0 | 0 |
| simple | 추가형 | 0 | 0 | 0 |
| greedy | 교체형 | 4 (11, 21, 36, 56) | 4 (1, 5, 34, 46) | 0 |
| greedy | 추가형 | 4 (11, 21, 36, 56) | 2 (1, 46) | +2 |
| survival | 교체형 | 3 (16, 34, 51) | 7 (2, 3, 13, 24, 41, 49, 54) | -4 |
| survival | 추가형 | 5 (7, 16, 27, 34, 51) | 8 (2, 3, 5, 13, 24, 41, 49, 54) | -3 |

교체형 대비 추가형(같은 시드): greedy 패→승 2(5, 34) / 승→패 0, survival 패→승 2(7, 27) / 승→패 1(5), simple 전환 없음.

성장 유물 발동 횟수 합 (기존 효과 / 보조 효과, 60회차 합. 교체형은 교체된 효과가 "기존" 칸에 잡힌다):

| 유물 | simple/A | simple/D_relics | simple/D_relics_add | greedy/A | greedy/D_relics | greedy/D_relics_add | survival/A | survival/D_relics | survival/D_relics_add |
|---|---|---|---|---|---|---|---|---|---|
| phoenix_heart | 3 / 0 | 0 / 0 | 1 / 0 | 16 / 0 | 4 / 0 | 12 / 3 | 22 / 0 | 2 / 0 | 14 / 2 |
| ember_shard | 10 / 0 | 12 / 0 | 18 / 13 | 11 / 0 | 5 / 0 | 18 / 14 | 12 / 0 | 13 / 0 | 22 / 20 |
| frozen_heart | 7 / 0 | 6 / 0 | 13 / 7 | 11 / 0 | 3 / 0 | 24 / 4 | 6 / 0 | 2 / 0 | 17 / 4 |
| jade_whistle | 12 / 0 | 15 / 0 | 15 / 15 | 21 / 0 | 30 / 0 | 34 / 30 | 32 / 0 | 55 / 0 | 54 / 51 |
| sun_medallion | 14 / 0 | 0 / 0 | 9 / 0 | 24 / 0 | 0 / 0 | 15 / 1 | 46 / 0 | 12 / 0 | 27 / 19 |
| moon_pendant | 0 / 0 | 27 / 0 | 0 / 27 | 0 / 0 | 44 / 0 | 0 / 44 | 0 / 0 | 30 / 0 | 0 / 30 |

### 10.5 해석 (가설로만 기록한다)
- **가설: "생존 정책 승률 하락의 원인은 기존 효과 소실이다."** 이번 자료는 이 가설을 지지하지 않는다. 기존 효과를 되살린 추가형의 survival 승률은 42/60 으로 교체형 41/60 보다 1판 많고, A 45/60 보다 3판 적다. 60판 표본에서 1판 차이는 우연과 구분되지 않는다(통계 검정은 하지 않았다).
- 확인한 사실: A 와 두 실험 변형은 **60개 시드 전부에서 종료 시 유물 조합이 다르다**(세 정책 모두 0/60 일치). 교체형과 추가형은 greedy·survival 60/60, simple 59/60 같다. 두 변형 모두 달의 목걸이를 보상 풀에 넣어 추첨 순서가 A 와 달라지기 때문이다.
- 따라서 "A 대비" 차이에는 유물 효과 변경과 보상 추첨 변화가 섞여 있다. 유물 효과만의 차이는 교체형 대 추가형 비교에서만 분리된다(위 전환 건수).
- 추측: survival 하락에는 보상 풀 변화(달의 목걸이 개방)의 몫이 있을 수 있다. 이번 실행으로는 가를 수 없다. 가르려면 달의 목걸이를 풀에서 뺀 채 추가형을 돌리는 대조가 필요하다(이번 지시 범위 밖이라 실행하지 않았다).
- 단일 턴 검증(10.6)은 "효과가 정의대로 발동한다"만 보여 준다. 7층 전체 회차 결과(10.4)와 서로의 근거로 쓰지 않았다.

### 10.6 테스트 (2026-12-09 실행, 로그: `captures/sim_p0_04/logs/test_*.log`)
| 항목 | 결과 | 종료 코드 | SCRIPT ERROR / Parse Error / ERROR |
|---|---|---|---|
| test_runner | 1,110 / 1,110 | 0 | 0 |
| test_v1 | 7,063 / 7,063 | 0 | 0 |
| test_exp (e11 추가) | 2,933 / 2,933 | 0 | 0 |
| test_v13 (P0-04 사례 추가) | 1,494 / 1,494 | 0 | 0 |
| test_p0_01 / test_p0_02 / test_p0_03 | 143 / 171 / 32 전부 통과 | 0 | 0 |
| 집계기 `--self-test` | 63 / 63 | 0 | 0 |

- `test_v13.gd` 단일 턴 고정 입력(유물별): 추가형에서 원래 효과와 보조 효과를 각각 피해·화상·노출·방해·방어 수치와 발동 기록(`relics` / `aux_relics`)으로 단언. 조건 불충족 시 횟수 미소비, 같은 턴 재발동 차단, 다음 턴 재사용, 원래 제한(turn / none) 보존, 예측과 실행의 이벤트·요약 일치를 포함한다. 같은 입력의 A·교체형 값도 함께 단언했다.
- 회복(태양의 휘장): HP 80 / 90 / 102 / 119(최대 직전) / 120(최대), 한 턴 4연속 회복, 융합 회복. 모든 이벤트에서 HP ≤ 120, 방어 전환은 턴당 1회·최대 6, 한 회복 이벤트에서 회복 훅·전환 훅 발동 기록이 각 1회, 요약 회복량 = 회복 이벤트 합.
- `test_exp.gd` e11: JSON·코드 기본 꺼짐, 동시 활성 거부(A·교체형·추가형 어느 상태에서든 이전 상태 유지), A → 교체형 → 추가형 → A 3회 반복 뒤 새 인스턴스와 데이터·대표 전투 동일, `exp_def` 불변.
- 새 검사가 실제로 잡는지: 보조 효과의 사용 기록 키를 기존 효과와 같게 바꾸면 test_v13 이 48건 실패함을 확인하고 되돌렸다.

### 10.7 확인하지 못한 것 / 사람 확인 필요
- **화면 확인 안 됨.** 추가형의 유물 설명(두 효과)이 보상 카드·툴팁에서 잘리는지 캡처하지 못했다. 창 실행은 세이브 폴더(`%APPDATA%\Godot`)를 쓰는데 이번 작업 규칙에서 금지된 위치라 실행하지 않았다. 참고 수치만: 기존 30종 중 가장 긴 설명은 45자, 추가형은 달의 목걸이 71자·비취 호각 63자·불사조의 심장 56자다. 잘림 위험이 있다고 본다(추측).
- 프레임 시간: 측정하지 않았다.
- 재미·구매 가치·다시 하고 싶은지·유물 획득 뒤 순서와 융합을 고민하는 재미·불필요한 계산 증가 여부: 사람 플레이로만 판단할 수 있다.
- 시드 0~59 밖의 표본, 달의 목걸이를 풀에서 뺀 추가형 대조.
