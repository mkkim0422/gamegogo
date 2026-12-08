@echo off
chcp 65001 >nul
cd /d "%~dp0"
if exist STOP del STOP
echo ELEMENTAL 무인 개발을 시작합니다. (최대 6시간, 중단: STOP_NIGHT_DEV.bat)
start "ELEMENTAL night dev" /min cmd /c "python -I orchestrator.py run >> logs\console.txt 2>&1"
timeout /t 5 >nul
python -I orchestrator.py status
pause
