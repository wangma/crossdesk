@echo off
rem ============================================================================
rem  CrossDesk - Windows x64 build script (branch: win-amd64-v1.7.10, baseline v1.7.10)
rem
rem  Usage:
rem    build_win.bat            Configure + build (release)
rem    build_win.bat config     Configure only
rem    build_win.bat build      Build only (reuse existing config)
rem    build_win.bat clean      Clean build dir then configure + build
rem
rem  Output: build\windows\x64\release\wm-crossdesk.exe
rem
rem  Requirements:
rem    - Visual Studio 2022 (MSVC x64)
rem    - xmake >= 3.1.1 on PATH
rem    - CMake 3.29.6 + ninja 1.12.1 (see TOOLS_DIR below, or on PATH)
rem ============================================================================
setlocal enabledelayedexpansion

rem --- Source dir = this script's directory (works after clone anywhere) ------
set "SRC_DIR=%~dp0"
if "%SRC_DIR:~-1%"=="\" set "SRC_DIR=%SRC_DIR:~0,-1%"

rem --- Optional local toolchain overrides (edit if your paths differ) --------
rem   TOOLS_DIR: folder containing cmake329\ and ninja\ (optional)
rem   PKG_CACHE: xmake package cache dir (optional)
set "TOOLS_DIR=f:\MyGithub\_tools"
set "PKG_CACHE=f:\MyGithub\_pkgcache"
set "CROSSDESK_VERSION=1.7.10"

rem --- Visual Studio 2022 x64 environment -----------------------------------
set "VS_VCVARS=C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvarsall.bat"
if not exist "%VS_VCVARS%" (
    echo [ERROR] vcvarsall.bat not found: %VS_VCVARS%
    echo         Edit VS_VCVARS in this script to match your VS install.
    exit /b 1
)
call "%VS_VCVARS%" x64
if errorlevel 1 ( echo [ERROR] vcvarsall failed & exit /b 1 )

rem --- Pin CMake 3.29.6 + official ninja 1.12.1 (if present) -----------------
rem CMake 3.30/4.0 fail with "loading 'CMakeFiles\rules.ninja'" during the
rem compiler ABI try_compile in this environment.
if exist "%TOOLS_DIR%\cmake329\cmake-3.29.6-windows-x86_64\bin" (
    set "PATH=%TOOLS_DIR%\cmake329\cmake-3.29.6-windows-x86_64\bin;%PATH%"
)
if exist "%TOOLS_DIR%\ninja" (
    set "PATH=%TOOLS_DIR%\ninja;%PATH%"
)

cd /d "%SRC_DIR%"
if errorlevel 1 ( echo [ERROR] cannot cd to %SRC_DIR% & exit /b 1 )

set "ACTION=%~1"
if "%ACTION%"=="" set "ACTION=all"

if /i "%ACTION%"=="clean" (
    echo ==== cleaning build dir ====
    if exist build rmdir /s /q build
    set "ACTION=all"
)

echo ==== toolchain ====
where cmake & cmake --version | findstr /r "version"
where ninja & ninja --version
where cl

if defined PKG_CACHE (
    echo ==== xmake global pkg_searchdirs ====
    xmake g --pkg_searchdirs="%PKG_CACHE%"
)

if /i "%ACTION%"=="all" (
    echo ==== xmake configure ====
    xmake f -c -p windows -a x64 -m release --toolchain=msvc ^
        --CROSSDESK_VERSION=%CROSSDESK_VERSION% --USE_CUDA=false -y -v
    if errorlevel 1 ( echo [ERROR] xmake configure failed & exit /b 1 )
)

if /i "%ACTION%"=="all" goto do_build
if /i "%ACTION%"=="build" goto do_build
if /i "%ACTION%"=="config" goto done

:do_build
echo ==== xmake build ====
xmake build -y -v
if errorlevel 1 ( echo [ERROR] xmake build failed & exit /b 1 )

echo ==== done ====
echo Output: %SRC_DIR%\build\windows\x64\release\wm-crossdesk.exe
goto done

:done
endlocal
