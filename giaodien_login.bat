@echo off
chcp 65001 >nul
setlocal

set "SCRIPT_PATH=%~dp0build_project.ps1"

if not exist "%SCRIPT_PATH%" (
    echo Khong tim thay file build_project.ps1 tai: %SCRIPT_PATH%
    pause
    exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_PATH%"
if errorlevel 1 (
    echo Co loi xay ra khi tao du an.
    pause
    exit /b 1
)

echo.
echo Thanh cong! Thu muc du an da san sang tai D:\GIOLAO-SERVER-IOS
pause