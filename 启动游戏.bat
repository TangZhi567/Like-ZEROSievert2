@echo off
rem 灰松林 GREYPINE：双击直接启动游戏（无需先打开 Godot 编辑器）
rem 查找顺序：环境变量 GREYPINE_GODOT → PATH 中的 godot → 各盘符常见安装位置
setlocal
cd /d "%~dp0"
if defined GREYPINE_GODOT if exist "%GREYPINE_GODOT%" goto run
for %%G in (godot.exe godot4.exe) do (
    for /f "delims=" %%P in ('where %%G 2^>nul') do (
        if not defined GREYPINE_GODOT set "GREYPINE_GODOT=%%P"
    )
)
if defined GREYPINE_GODOT goto run
for %%D in (C D E F G H) do (
    for %%P in (
        "%%D:\soft\Godot\Godot_v4.8-stable_win64\Godot_v4.8-stable_win64.exe"
        "%%D:\Godot\editor\Godot_v4.8-stable_win64.exe"
        "%%D:\Godot\Godot_v4.8-stable_win64\Godot_v4.8-stable_win64.exe"
        "%%D:\Godot\Godot_v4.8-stable_win64.exe"
        "%%D:\Program Files\Godot\Godot_v4.8-stable_win64.exe"
    ) do (
        if not defined GREYPINE_GODOT if exist "%%~P" set "GREYPINE_GODOT=%%~P"
    )
)
if defined GREYPINE_GODOT goto run
echo.
echo 找不到 Godot 4.8。
echo 请先安装 Godot 4.8（标准版），或者把下面的路径改成你本机的 Godot 4.8 exe 完整路径后重新双击本文件：
echo   set "GREYPINE_GODOT=D:\Godot\Godot_v4.8-stable_win64.exe"
echo 也可以设置同名环境变量 GREYPINE_GODOT 后再双击本文件。
echo.
pause
exit /b 1
:run
rem 项目目录就是本 bat 所在文件夹；末尾补一个点避免路径末尾反斜杠把引号转义掉
start "" "%GREYPINE_GODOT%" --path "%~dp0." %*