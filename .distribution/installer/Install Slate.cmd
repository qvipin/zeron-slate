@echo off
cd /d "%~dp0" || exit /b 1
where py >nul 2>&1
if errorlevel 1 (
    python install.py
) else (
    py -3 install.py
)
set "result=%ERRORLEVEL%"
if not "%result%"=="0" echo See README.txt for manual installation.
pause
exit /b %result%
