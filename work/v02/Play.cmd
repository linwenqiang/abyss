@echo off
setlocal DisableDelayedExpansion
set "__COMPAT_LAYER=RunAsInvoker"
set "GAME=E:\y3\games\2.0\game\Engine\Binaries\Win64"
set "MAP=%~dp0AbyssV02_TEMPLATE"
if not exist "%MAP%\maps\EntryMap\script\main.lua" exit /b 2
cd /d "%GAME%" || exit /b 3
"%GAME%\Game_x64h.exe" --dx11 --start=Python --python-args="type@editor_game,subtype@editor_game,editor_map_path@%MAP%,level_id@128806564327450019242886388006699687737,release@true,lua_dummy@sp ce" --plugin-config=Plugins-PyQt
