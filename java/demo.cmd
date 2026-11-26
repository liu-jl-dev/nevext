@echo off
rem Run the Nevext Java demo program.
rem Compiles into java\.build first; the demo process runs in the caller's cwd
rem so relative file-path arguments keep working.
setlocal
where javac >nul 2>nul || (
  echo error: javac not found in PATH
  exit /b 1
)
set "ROOT=%~dp0"
set "BUILD=%ROOT%.build"
if not exist "%BUILD%" mkdir "%BUILD%"
pushd "%ROOT%"
javac -encoding UTF-8 --release 11 -d "%BUILD%" nevext\Nevext.java demo\Demo01.java
if errorlevel 1 (
  popd
  exit /b 1
)
popd
java -cp "%BUILD%" Demo01 %*
set "RC=%ERRORLEVEL%"
endlocal & exit /b %RC%
