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
