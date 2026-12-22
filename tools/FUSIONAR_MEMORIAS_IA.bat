@echo off
setlocal
cd /d "%~dp0"
where py >nul 2>nul
if %errorlevel%==0 (
  py -3 "merge_ai_memories.py"
) else (
  python "merge_ai_memories.py"
)
if errorlevel 1 (
  echo.
  echo No se pudo fusionar. Comprueba que Python 3 este instalado.
  pause
)
endlocal
