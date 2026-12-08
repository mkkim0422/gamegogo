# 실행 빌드 (Windows)

GitHub 파일 한도(100MB) 때문에 압축을 45MB 조각으로 나눴다.

합치기 (Windows 명령 프롬프트, 이 폴더에서):

```
copy /b ELEMENTAL_v13_build.zip.001+ELEMENTAL_v13_build.zip.002+ELEMENTAL_v13_build.zip.003 ELEMENTAL_v13_build.zip
```

(조각 수에 맞게 `+` 로 이어 붙인다. night 빌드도 같은 방법.) 압축을 풀고 `ELEMENTAL_alpha.exe` 또는 `ELEMENTAL_night.exe` 실행.

- `ELEMENTAL_v13_build.zip.*` : 이전 정상 빌드 (v1.3, 브랜치 v13) — 조각 3개
- `ELEMENTAL_night_build.zip.*` : 야간 무인 개발 결과 빌드 (브랜치 night/auto) — 조각 3개
