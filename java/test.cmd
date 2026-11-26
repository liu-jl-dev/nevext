@echo off
rem Run the Nevext Java test suite.
rem Usage: test.cmd [name-substring | -v | --dump]   (see test/TestMain.java)
setlocal
where javac >nul 2>nul || (
  echo error: javac not found in PATH
  exit /b 1
)
set "ROOT=%~dp0"
set "BUILD=%ROOT%.build"
if not exist "%BUILD%" mkdir "%BUILD%"
pushd "%ROOT%"
javac -encoding UTF-8 --release 11 -d "%BUILD%" nevext\Nevext.java test\*.java
if errorlevel 1 (
  popd
  exit /b 1
)
java -cp "%BUILD%" TestMain %*
set "RC=%ERRORLEVEL%"
popd
endlocal & exit /b %RC%
