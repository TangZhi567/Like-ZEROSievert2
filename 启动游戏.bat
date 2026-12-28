@echo off
rem 灰松林 GREYPINE：双击直接启动游戏（不用打开 Godot 编辑器）
rem 如果 Godot 不在下面这个位置，用记事本把这一行的路径改掉即可。
setlocal
if not defined GREYPINE_GODOT set "GREYPINE_GODOT=D:\soft\Godot\Godot_v4.6.2-stable_win64\Godot_v4.6.2-stable_win64.exe"
if exist "%GREYPINE_GODOT%" goto run
echo 找不到 Godot 4.6.2：
echo   %GREYPINE_GODOT%
echo 请用记事本打开这个 bat，把 GREYPINE_GODOT= 后面的路径改成你电脑上 Godot 的位置。
pause
exit /b 1
:run
rem 项目目录就是这个 bat 所在的文件夹（路径末尾补一个点，免得反斜杠把引号转义掉）
start "" "%GREYPINE_GODOT%" --path "%~dp0." %*
