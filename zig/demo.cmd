@echo off
rem Zig demo 入口：用 build.zig 构建到 .zig-out 后运行 demo01。
rem 无参数解析内置示例；传文件路径则解析该文件（UTF-8）。
rem 退出码：0 解析成功，1 有词法 / 语法错误，2 文件打不开。
setlocal
set ZIG_EXE=zig
if defined ZIG set ZIG_EXE=%ZIG%
pushd "%~dp0"
%ZIG_EXE% build --build-file build.zig --prefix .zig-out > "%TEMP%\nevext-zig-build.log" 2>&1
if errorlevel 1 (
  type "%TEMP%\nevext-zig-build.log"
  popd
  exit /b 1
)
.zig-out\bin\demo01.exe %*
set RC=%ERRORLEVEL%
popd
exit /b %RC%
