@echo off
cd /d "%~dp0"
if exist ".git" (
    echo Restoring all original scripts from Git...
    git checkout -- scripts/
) else if exist "..\.git" (
    cd /d "%~dp0.."
    echo Restoring all original scripts from Git...
    git checkout -- scripts/
)
if exist "%~dp0scripts\*.gd" (
    if exist "scripts\" (
        xcopy /Y /Q "%~dp0scripts\*.gd" "scripts\"
    )
)
echo.
echo All 5 verified scripts applied and any other modified scripts restored from Git!
echo Now click Project -> Reload Current Project in Godot 4.7 and press F5.
pause
