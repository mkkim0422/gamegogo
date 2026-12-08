@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo stop > STOP
echo 정지 요청을 남겼습니다. 진행 중인 단계를 끊고 마지막 정상 상태로 되돌린 뒤 종료합니다. (최대 약 10초 + 정리 시간)
timeout /t 20 >nul
python -I orchestrator.py status
pause
