# -*- coding: utf-8 -*-
"""야간 개발이 끝나면 결과를 GitHub 에 올린다 (사용자 지시 2026-12-09).
- 야간 실행(night.lock)이 끝날 때까지 기다린다. 실행 중인 관리자는 건드리지 않는다.
- v13 에 결과물(보고서·상태·로그·검수 자료·빌드 압축)을 커밋하고 v13, night/auto, main, 태그를 올린다.
- force push 하지 않는다. main 에 병합하지 않는다.
사용: python publish_when_done.py [--now]
"""
import datetime, os, shutil, subprocess, sys, time, zipfile
from pathlib import Path

for _s in (sys.stdout, sys.stderr):
    try:
        _s.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

AUTO = Path(__file__).resolve().parent
PROJECT = AUTO.parent
REMOTE = "https://github.com/mkkim0422/gamegogo"
LOG = AUTO / "logs" / "publish.log"
RESULT = AUTO / "PUBLISH_RESULT.md"
PART = 45 * 1024 * 1024


def log(m):
    LOG.parent.mkdir(exist_ok=True)
    line = "[%s] %s" % (datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S"), m)
    with open(LOG, "a", encoding="utf-8") as f:
        f.write(line + "\n")
    print(line, flush=True)


def git(args, check=True, timeout=3600):
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0")
    r = subprocess.run(["git"] + args, cwd=str(PROJECT), capture_output=True, env=env, timeout=timeout)
    out = (r.stdout + r.stderr).decode("utf-8", "replace").strip()
    if check and r.returncode != 0:
        raise RuntimeError("git %s 실패: %s" % (" ".join(args[:3]), out[-600:]))
    return out


def pid_alive(pid):
    r = subprocess.run(["tasklist", "/FI", "PID eq %d" % pid, "/NH"], capture_output=True)
    return str(pid).encode() in r.stdout


def night_running():
    lock = AUTO / "night.lock"
    if not lock.exists():
        return False
    try:
        return pid_alive(int(lock.read_text().strip()))
    except Exception:
        return False


def zip_split(src_dir, name, out_dir):
    """빌드 폴더를 압축하고 GitHub 파일 한도(100MB)를 피해 45MB 조각으로 나눈다."""
    if not src_dir.exists() or not any(src_dir.glob("*.exe")):
        return []
    out_dir.mkdir(parents=True, exist_ok=True)
    for old in out_dir.glob(name + ".zip.*"):
        old.unlink()
    z = out_dir / (name + ".zip")
    with zipfile.ZipFile(z, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for f in sorted(src_dir.iterdir()):
            if f.is_file():
                zf.write(f, f.name)
    assert zipfile.ZipFile(z).testzip() is None
    parts = []
    with open(z, "rb") as f:
        i = 1
        while True:
            b = f.read(PART)
            if not b:
                break
            p = out_dir / ("%s.zip.%03d" % (name, i))
            p.write_bytes(b)
            parts.append(p.name)
            i += 1
    z.unlink()
    return parts


def main():
    if "--now" not in sys.argv:
        log("야간 실행 종료 대기 시작")
        t0 = time.time()
        while night_running() and time.time() - t0 < 8 * 3600:
            time.sleep(60)
        time.sleep(90)  # 관리자가 보고서·빌드를 마무리할 시간
        if night_running():
            log("8시간이 지나도 야간 실행이 끝나지 않음 — 올리지 않고 종료")
            return 1
    notes = []
    branch = git(["rev-parse", "--abbrev-ref", "HEAD"])
    if branch != "v13":
        raise RuntimeError("본 프로젝트가 v13 브랜치가 아님: " + branch)
    # 1) 빌드 압축 (조각)
    dist = PROJECT / "dist"
    b_prev = zip_split(PROJECT / "build" / "windows", "ELEMENTAL_v13_build", dist)
    b_new = zip_split(AUTO / "builds" / "latest", "ELEMENTAL_night_build", dist)
    (dist / "README.md").write_text(
        "# 실행 빌드 (Windows)\n\nGitHub 파일 한도(100MB) 때문에 압축을 45MB 조각으로 나눴다.\n\n"
        "합치기 (Windows 명령 프롬프트, 이 폴더에서):\n\n```\ncopy /b ELEMENTAL_v13_build.zip.001+ELEMENTAL_v13_build.zip.002+ELEMENTAL_v13_build.zip.003 ELEMENTAL_v13_build.zip\n```\n\n"
        "(조각 수에 맞게 `+` 로 이어 붙인다. night 빌드도 같은 방법.) 압축을 풀고 `ELEMENTAL_alpha.exe` 또는 `ELEMENTAL_night.exe` 실행.\n\n"
        "- `ELEMENTAL_v13_build.zip.*` : 이전 정상 빌드 (v1.3, 브랜치 v13) — 조각 %d개\n"
        "- `ELEMENTAL_night_build.zip.*` : 야간 무인 개발 결과 빌드 (브랜치 night/auto) — %s\n"
        % (len(b_prev), ("조각 %d개" % len(b_new)) if b_new else "없음 (합격한 작업이 없었거나 내보내기 실패)"), encoding="utf-8")
    # 2) 최상위 안내
    mr = AUTO / "MORNING_REPORT.md"
    (PROJECT / "README.md").write_text(
        "# ELEMENTAL (Godot 4.7)\n\n올린 시각: %s\n\n"
        "| 무엇 | 어디 |\n|---|---|\n"
        "| 야간 무인 개발 결과 보고서 | `automation/MORNING_REPORT.md` |\n"
        "| 야간 개발 코드 (검수 통과 커밋) | 브랜치 `night/auto` (태그 `night-ok-*`) |\n"
        "| v1.3 기준 코드 | 브랜치 `v13` (이 브랜치), v1.2 는 태그 `v1.2` |\n"
        "| v1.3 개발 보고서 | `docs/DEV_REPORT.md` |\n"
        "| 실행 빌드 (압축 조각) | `dist/` — 합치는 법은 `dist/README.md` |\n"
        "| 대표 전투 영상 (720p, 소리 포함) | `captures/v13/video/battle_v13_720p60.mp4` |\n"
        "| 크기·VFX·모션 비교 자료 | `captures/v13/` |\n"
        "| 시뮬레이션 결과 | `captures/sim_v13/`, `captures/sim/` |\n"
        "| 작업별 지시서·검수 판정·테스트 로그 | `automation/runs/<작업 ID>/` |\n"
        "| 무인 개발 관리자 | `automation/orchestrator.py`, 기준 `automation/DIRECTOR_CONTEXT.md`, 큐 `automation/TASK_QUEUE.json`, 상태 `automation/STATE.json` |\n\n"
        "## 주의\n- `night/auto` 는 `v13`·`main` 에 병합되지 않았다. 규칙 변경은 전부 기본 꺼짐 실험이다.\n"
        "- '검수 통과'는 AI 검수와 자동 테스트 기준이다. 재미·조작감은 사람이 플레이해야 확인된다.\n"
        "- 올리지 않은 것: Godot 캐시(`.godot/`), 에이전트 원시 출력(`*_raw.*`), v1.2 이전 영상, 사용자 세이브.\n" % datetime.datetime.now().strftime("%Y-%m-%d %H:%M"),
        encoding="utf-8")
    # 3) 결과물 스테이징 (무시 규칙에 걸린 것은 강제 추가, 원시 출력은 제외)
    git(["add", "-A"])
    forced = ["automation/STATE.json", "automation/logs", "automation/runs", "captures/v13", "dist"]
    for f in forced:
        if (PROJECT / f).exists():
            git(["add", "-f", f])
    git(["reset", "-q", "--", "automation/logs/console.txt"], check=False)
    for pat in ("automation/runs/*_raw.*", "automation/runs/*dev_raw.json", "automation/night.lock", "automation/STOP"):
        git(["rm", "-r", "-q", "--cached", "--ignore-unmatch", pat], check=False)
    # 100MB 초과 파일이 스테이징돼 있으면 빼고 기록한다
    for line in git(["diff", "--cached", "--name-only", "-z"]).split("\0"):
        p = PROJECT / line
        if line and p.is_file() and p.stat().st_size > 95 * 1024 * 1024:
            git(["rm", "-q", "--cached", "--", line], check=False)
            notes.append("100MB 한도로 제외: %s (%dMB)" % (line, p.stat().st_size // 1048576))
    if git(["diff", "--cached", "--name-only"]):
        git(["commit", "-q", "-m", "야간 무인 개발 결과물 정리 (보고서·상태·로그·검수 자료·빌드 압축)\n\nCo-Authored-By: Claude Fable 5.2 <noreply@anthropic.com>"])
    log("커밋: " + git(["log", "--oneline", "-1"]))
    # 4) 올리기 (v13 을 먼저 올려 기본 브랜치로)
    refs = ["v13"] + [b for b in ("night/auto", "main") if git(["branch", "--list", b])]
    for ref in refs:
        for attempt in range(3):
            try:
                log("push %s: %s" % (ref, git(["push", REMOTE, "%s:%s" % (ref, ref)])[-300:]))
                break
            except Exception as e:
                log("push %s 실패(%d): %s" % (ref, attempt + 1, e))
                time.sleep(30)
        else:
            notes.append("브랜치 %s 올리기 실패" % ref)
    try:
        log("push tags: " + git(["push", REMOTE, "--tags"])[-300:])
    except Exception as e:
        notes.append("태그 올리기 실패: %s" % e)
    # 5) 검증: 원격 해시 = 로컬 해시
    remote = {}
    for line in git(["ls-remote", REMOTE]).splitlines():
        h, _, r = line.partition("\t")
        remote[r] = h
    rows, ok = [], True
    for ref in refs:
        lh = git(["rev-parse", ref])
        same = remote.get("refs/heads/" + ref) == lh
        ok = ok and same
        rows.append("| %s | %s | %s | %s |" % (ref, lh[:10], remote.get("refs/heads/" + ref, "없음")[:10], "일치" if same else "**불일치**"))
    tags_local = [t for t in git(["tag"]).splitlines() if t]
    tags_missing = [t for t in tags_local if "refs/tags/" + t not in remote]
    left = git(["status", "--short"])
    RESULT.write_text("\n".join([
        "# GitHub 올리기 결과", "", "시각: %s" % datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S"), "저장소: %s (공개 저장소)" % REMOTE, "",
        "## 판정: %s" % ("원격과 로컬 일치" if ok and not tags_missing and not notes else "확인 필요"), "",
        "| 브랜치 | 로컬 | 원격 | 결과 |", "|---|---|---|---|"] + rows + [
        "", "- 태그 %d개 중 원격에 없는 것: %s" % (len(tags_local), ", ".join(tags_missing) or "없음"),
        "- 빌드 조각: v13 %d개, night %d개" % (len(b_prev), len(b_new)),
        "- 올린 뒤 커밋되지 않고 남은 파일: %s" % (("%d개" % len(left.splitlines())) if left else "없음"),
        "- 추적 파일 수(v13): %s" % len(git(["ls-files"]).splitlines()),
        "", "## 문제·제외 항목"] + (["- " + n for n in notes] or ["- 없음"]) + [
        "", "## 올리지 않은 것 (의도)", "- `.godot/` 캐시, 에이전트 원시 출력(`*_raw.*`, `dev_raw.json`), `build/`·`automation/builds/` 원본(대신 `dist/` 조각), v1.2 이전 영상, 사용자 세이브·인증 정보"]) + "\n", encoding="utf-8")
    log("완료: " + ("일치" if ok else "불일치 있음"))
    return 0 if ok else 2


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as e:
        log("오류: %r" % (e,))
        RESULT.write_text("# GitHub 올리기 결과\n\n**실패**: %r\n\n로그: automation/logs/publish.log\n" % (e,), encoding="utf-8")
        sys.exit(1)
