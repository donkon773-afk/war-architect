@echo off
chcp 65001 >nul
echo Будет создана ОТДЕЛЬНАЯ копия текущей кампании (слот marsoc).
echo Исходные сохранения не изменяются. В копии девять исходных бойцов станут RHS MARSOC
echo и получат штатную экипировку MARSOC; их прежнее ванильное снаряжение в копию не переносится.
echo.
choice /C YN /M "Перевести в MARSOC SL и вашего персонажа (его текущее снаряжение в копии будет заменено)"
if errorlevel 2 (
  node "%~dp0tools\migrate-squad-marsoc.js" --slot marsoc
) else (
  node "%~dp0tools\migrate-squad-marsoc.js" --slot marsoc --include-player
)
pause
