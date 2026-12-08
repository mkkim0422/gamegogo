# ELEMENTAL (Godot 4.7)

올린 시각: 2026-12-09 06:35

| 무엇 | 어디 |
|---|---|
| 야간 무인 개발 결과 보고서 | `automation/MORNING_REPORT.md` |
| 야간 개발 코드 (검수 통과 커밋) | 브랜치 `night/auto` (태그 `night-ok-*`) |
| v1.3 기준 코드 | 브랜치 `v13` (이 브랜치), v1.2 는 태그 `v1.2` |
| v1.3 개발 보고서 | `docs/DEV_REPORT.md` |
| 실행 빌드 (압축 조각) | `dist/` — 합치는 법은 `dist/README.md` |
| 대표 전투 영상 (720p, 소리 포함) | `captures/v13/video/battle_v13_720p60.mp4` |
| 크기·VFX·모션 비교 자료 | `captures/v13/` |
| 시뮬레이션 결과 | `captures/sim_v13/`, `captures/sim/` |
| 작업별 지시서·검수 판정·테스트 로그 | `automation/runs/<작업 ID>/` |
| 무인 개발 관리자 | `automation/orchestrator.py`, 기준 `automation/DIRECTOR_CONTEXT.md`, 큐 `automation/TASK_QUEUE.json`, 상태 `automation/STATE.json` |

## 주의
- `night/auto` 는 `v13`·`main` 에 병합되지 않았다. 규칙 변경은 전부 기본 꺼짐 실험이다.
- '검수 통과'는 AI 검수와 자동 테스트 기준이다. 재미·조작감은 사람이 플레이해야 확인된다.
- 올리지 않은 것: Godot 캐시(`.godot/`), 에이전트 원시 출력(`*_raw.*`), v1.2 이전 영상, 사용자 세이브.
