@echo off
rem Zig 测试入口：用 build.zig 构建到 .zig-out 后运行。
rem 筛选：test.cmd Conformance.C0    dump：test.cmd --dump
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
.zig-out\bin\nevext_test.exe %*
set RC=%ERRORLEVEL%
popd
exit /b %RC%
