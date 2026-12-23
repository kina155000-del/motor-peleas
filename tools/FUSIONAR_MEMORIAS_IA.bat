@echo off
setlocal
cd /d "%~dp0"
if exist "%~dp0Fusionador-Memorias-IA.exe" (
  "%~dp0Fusionador-Memorias-IA.exe" %*
  goto resultado
)
where py >nul 2>nul
if not errorlevel 1 (
  py -3 "%~dp0merge_ai_memories.py" %*
  goto resultado
)
where python >nul 2>nul
if not errorlevel 1 (
  python "%~dp0merge_ai_memories.py" %*
  goto resultado
)
echo No se encontro Python 3 ni el ejecutable. Instala Python 3.10 o posterior con Tcl/Tk.
if "%~1"=="" pause
exit /b 1
:resultado
set "result=%errorlevel%"
if not "%result%"=="0" (
  echo.
  echo No se pudo completar la fusion. Revisa el mensaje anterior.
  if "%~1"=="" pause
)
exit /b %result%
