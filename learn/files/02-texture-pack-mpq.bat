@echo off
REM ==================================================================
REM  02-texture-pack-mpq.bat
REM  Build a patch-<X>.MPQ from a staging folder using MPQEditor's CLI.
REM
REM  Why a .bat?  MPQEditor.exe ships a command-line (/console) mode that
REM  is the most reliable way to script MPQ creation on Windows without
REM  clicking through the GUI.  This wraps the three commands you need:
REM     new   -> create an empty v1 (WotLK-compatible) archive
REM     add   -> recursively add a folder, preserving internal paths
REM     close -> flush and finalize
REM
REM  USAGE:
REM     02-texture-pack-mpq.bat  C:\path\MPQEditor.exe  .\staging  patch-Z.MPQ
REM
REM  ARGS:
REM     %1 = full path to MPQEditor.exe (from the 00-tools folder)
REM     %2 = staging folder whose CONTENTS become the MPQ's internal tree
REM          (e.g. staging\Creature\Murloc\MurlocSkinGreen.blp)
REM     %3 = output MPQ name. Pick the HIGHEST letter not already used so
REM          your patch loads LAST and wins:  patch-Z.MPQ
REM ==================================================================

setlocal
set MPQEDITOR=%~1
set STAGING=%~2
set OUTPUT=%~3

if "%MPQEDITOR%"=="" goto :usage
if "%STAGING%"==""  goto :usage
if "%OUTPUT%"==""   set OUTPUT=patch-Z.MPQ

if not exist "%MPQEDITOR%" (
    echo [ERROR] MPQEditor not found: %MPQEDITOR%
    exit /b 1
)
if not exist "%STAGING%" (
    echo [ERROR] Staging folder not found: %STAGING%
    exit /b 1
)

REM Remove any stale archive so we always build clean.
if exist "%OUTPUT%" del /q "%OUTPUT%"

echo Creating %OUTPUT% (MPQ v1, WotLK-compatible) ...
"%MPQEDITOR%" /console "%OUTPUT%" new v1

echo Adding contents of %STAGING% (internal paths preserved) ...
REM The trailing \* tells MPQEditor to add the folder recursively and
REM keep the relative path of each file as its internal MPQ path.
"%MPQEDITOR%" /console "%OUTPUT%" add "%STAGING%\*" /r /auto

echo Compacting + closing ...
"%MPQEDITOR%" /console "%OUTPUT%" compact
"%MPQEDITOR%" /console "%OUTPUT%" close

echo.
echo Done -> %OUTPUT%
echo Copy it into your game's Data\ folder and launch (4GB-patched Wow.exe recommended).
goto :eof

:usage
echo Usage: 02-texture-pack-mpq.bat ^<MPQEditor.exe^> ^<stagingFolder^> [patch-Z.MPQ]
exit /b 1
