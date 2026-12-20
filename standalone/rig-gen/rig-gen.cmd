@echo off
rem CharacterStudio rig-gen：读模板 → 出精灵表 + 清单 → 校验
rem 需要 PATH 里有 python 与 Godot 4.8（仅 --check 时不需要 Godot）
setlocal
cd /d "%~dp0.."
python rig-gen\rig_gen.py %*
exit /b %ERRORLEVEL%
