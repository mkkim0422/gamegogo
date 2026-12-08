# 연출 리소스 교체 규격 (모션·VFX) — v1.2

새 모션·VFX 원본이 오면 **코드를 고치지 않고** `assets/renewal/presentation.json` 에 폴더만 적어 교체한다.
이 파일은 연출 목록이며 규칙 데이터가 아니다(판정에 쓰이지 않는다).

## 1. 크기 (캐릭터와 이펙트는 서로 독립)

```json
"actor_scale": {"player": 0.75, "normal": 0.80, "elite": 0.85, "boss": 0.85},
"vfx_power":   {"basic": 1.15, "fusion": 1.10}
```
- `actor_scale`: 기준 키(주인공 470px, 일반 430, 정예 450, 보스 480 @1080p)에 곱한다. 손·명중점·그림자·방벽 위치가 함께 다시 계산된다.
- `vfx_power`: 마법 이펙트 그림·빛·충격파 크기 배율. 캐릭터 크기를 바꿔도 변하지 않는다.

## 2. 마법 VFX 세트

폴더에 `00.png, 01.png, …` 와 `profile.json` 을 넣고 목록에 등록한다.

```json
"vfx": {"blade": {"dir": "res://assets/renewal/fx/blade", "mode": "generic"}}
```

`profile.json` (화염구와 같은 형식):
```json
{"frame_size": [448, 448], "element": "wind", "scale": 1.0, "duration_ms": 1050, "damage_event_ms": 650,
 "phases": [
  {"name": "charge", "frames": [0,1,2,3], "start_ms": 0,   "end_ms": 400,  "anchor": "caster_hand", "pivot": [220,230]},
  {"name": "travel", "frames": [4,5,6],   "start_ms": 400, "end_ms": 650,  "anchor": "interpolate_hand_to_target", "pivot": [325,215]},
  {"name": "impact", "frames": [7,8,9,10,11], "start_ms": 650, "end_ms": 1050, "anchor": "target_hit_then_ground", "pivot": [230,230]}]}
```
- `anchor`: `caster_hand`(손끝) / `interpolate_hand_to_target`(손→명중점 이동) / `target_hit`(적 몸통 앞) / `target_hit_then_ground` / `target_ground`(적 발밑) / `caster_ground`(내 발밑) / `caster_center`(내 몸 중심) / `caster_front_ground`(내 앞 바닥 — 방벽)
- `pivot`: 프레임 안에서 anchor 에 놓일 점(px).
- `damage_event_ms`: 이 시점에 이미 확정된 판정 결과(피해 숫자·HP·피격)를 화면에 반영한다. 연출은 피해를 계산하지 않는다.
- `mode`: `generic` = 프로파일대로 재생(새 세트의 기본) / `bespoke` = 그 마법 전용으로 짠 연출이 프레임만 가져다 쓴다(현재 화염구만).
- 프레임은 투명 배경 PNG. 캐릭터를 그려 넣지 않는다. 프레임 수·단계 수는 자유.
- 등록되지 않은 마법은 기존 연출(또는 임시 공통 연출)로 나온다.

## 3. 캐릭터 모션 클립

```json
"actors": {"lava_golem": {"clips": {
  "attack": {"dir": "res://assets/renewal/motion/lava_golem/attack", "count": 10, "fps": 12,
             "content_h": 420, "foot": [256, 500], "cue_frame": 6},
  "hit":    {"dir": "…", "count": 5, "fps": 14, "content_h": 420, "foot": [256, 500]}}}}
```
- 동작 이름: `idle`(반복) / `cast` / `guard` / `hit` / `attack` / `die` / `defeat`. 주인공 id 는 `player`, 적은 `data/enemies.json` 의 id.
- `content_h`: 원본 프레임에서 캐릭터의 키(px). 화면 키에 맞춰 자동으로 배율을 잡는다.
- `foot`: 프레임 안의 발(접지) 위치. 모든 프레임에서 같은 점이어야 한다.
- `cue_frame`: 발동(타격) 프레임. 그 **직전 프레임에서 멈춰 기다렸다가** 마법 발사·타격 판정 시점에 맞춰 이어서 재생한다 → 그림과 판정 시점이 어긋나지 않는다.
- `hand`(cast 전용, 선택): 발동 프레임의 손끝 위치. 투사체가 여기서 출발한다.
- 클립이 등록된 동작은 **연속 프레임으로 재생**하고, 등록되지 않은 동작만 임시 모션(한 장 그림을 밀고 기울이기)으로 남는다.
- 임시 모션은 최종 품질 **불합격** 상태다. 어떤 동작이 임시인지는 `slice.tscn --mode=comp` 출력의 "동작" 줄(`clip` / `fallback`)로 확인한다.

## 4. 확인 방법
```
godot --path . --resolution 1280x720 res://scenes/slice.tscn -- --mode=comp --tag=test --out=captures/slice/test
#   --scale=0.75,0.80,0.85   주인공,일반,보스 배율 덮어쓰기      --power=1.15,1.10  이펙트 배율 덮어쓰기
#   --pres=<json 파일>        presentation.json 일부를 덮어써 시험 (프로젝트에 넣기 전 후보 검수)
```
