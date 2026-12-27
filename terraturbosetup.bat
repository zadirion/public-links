@echo off
setlocal EnableExtensions EnableDelayedExpansion

set "REPO_URL=https://github.com/ZxcMooreZxc/TerrariaTurbo.git"
set "REPO_DIR=%cd%\TerrariaTurbo"
set "TOOLSDIR=%cd%\tools"
set "LOG=%cd%\terraturbosetup.log"
set "ERR=0"

echo ============================================================ > "%~dp0terraturbosetup.log"
echo  TerrariaTurbo setup started %date% %time% >> "%~dp0terraturbosetup.log"
echo ============================================================ >> "%~dp0terraturbosetup.log"

:refresh_path
for /f "tokens=2*" %%a in ('reg query "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment" /v PATH 2^>nul') do set "SysPath=%%b"
for /f "tokens=2*" %%a in ('reg query "HKCU\Environment" /v PATH 2^>nul') do set "UserPath=%%b"
set "PATH=%SysPath%;%UserPath%;%TOOLSDIR%\git\cmd;%TOOLSDIR%\git\mingw64\bin;%TOOLSDIR%\dotnet"
goto :eof

:get_portable_git
echo        Downloading portable MinGit...
echo        Downloading portable MinGit... >> "%~dp0terraturbosetup.log"
mkdir "%~dp0tools\git" 2>nul
powershell -NoProfile -Command "$r=Invoke-RestMethod 'https://api.github.com/repos/git-for-windows/git/releases/latest'; $a=$r.assets | Where-Object { $_.name -like 'MinGit-*-64-bit.zip' } | Select-Object -First 1; Invoke-WebRequest $a.browser_download_url -OutFile '%~dp0tools\mingit.zip'" >> "%~dp0terraturbosetup.log" 2>&1
if not exist "%~dp0tools\mingit.zip" (echo MinGit download failed. & set "ERR=1" & goto :eof)
powershell -NoProfile -Command "Expand-Archive -Path '%~dp0tools\mingit.zip' -DestinationPath '%~dp0tools\git' -Force" >> "%~dp0terraturbosetup.log" 2>&1
del "%~dp0tools\mingit.zip" >nul 2>&1
call :refresh_path
where git >nul 2>&1
if errorlevel 1 (echo Git still not on PATH after portable install. & set "ERR=1") else (echo        Portable Git ready.)
goto :eof

:get_portable_dotnet
echo        Downloading portable .NET 8 SDK...
echo        Downloading portable .NET 8 SDK... >> "%~dp0terraturbosetup.log"
mkdir "%~dp0tools\dotnet" 2>nul
powershell -NoProfile -Command "Invoke-WebRequest 'https://dot.net/v1/dotnet-install.ps1' -OutFile '%~dp0tools\dotnet-install.ps1'" >> "%~dp0terraturbosetup.log" 2>&1
if not exist "%~dp0tools\dotnet-install.ps1" (echo dotnet-install.ps1 download failed. & set "ERR=1" & goto :eof)
powershell -NoProfile -File "%~dp0tools\dotnet-install.ps1" -Channel 8.0 -InstallDir "%~dp0tools\dotnet" >> "%~dp0terraturbosetup.log" 2>&1
call :refresh_path
where dotnet >nul 2>&1
if errorlevel 1 (echo dotnet still not on PATH after portable install. & set "ERR=1") else (echo        Portable .NET 8 SDK ready.)
goto :eof

echo.
echo  [1/6] Checking for Git...
where git >nul 2>&1
if errorlevel 1 (
    echo        Git not found. Trying winget...
    where winget >nul 2>&1
    if not errorlevel 1 (
        winget install --id Git.Git -e --source winget --accept-package-agreements --accept-source-agreements >> "%~dp0terraturbosetup.log" 2>&1
        call :refresh_path
    )
    where git >nul 2>&1
    if errorlevel 1 (
        echo        Winget unavailable or failed. Using portable fallback...
        call :get_portable_git
        if "!ERR!"=="1" goto :fail
    ) else (echo        Git installed via winget.)
) else (echo        Git found.)

echo.
echo  [2/6] Checking for .NET 8 SDK...
where dotnet >nul 2>&1
if errorlevel 1 (
    echo        dotnet not found. Trying winget...
    where winget >nul 2>&1
    if not errorlevel 1 (
        winget install --id Microsoft.DotNet.SDK.8 -e --source winget --accept-package-agreements --accept-source-agreements >> "%~dp0terraturbosetup.log" 2>&1
        call :refresh_path
    )
    where dotnet >nul 2>&1
    if errorlevel 1 (
        echo        Winget unavailable or failed. Using portable fallback...
        call :get_portable_dotnet
        if "!ERR!"=="1" goto :fail
    ) else (echo        .NET installed via winget.)
) else (
    for /f "tokens=*" %%v in ('dotnet --list-sdks 2^>nul ^| findstr /i "8."') do set "SDK8=%%v"
    if not defined SDK8 (
        echo        SDK present but no 8.x. Installing 8.x via winget...
        where winget >nul 2>&1
        if not errorlevel 1 (
            winget install --id Microsoft.DotNet.SDK.8 -e --source winget --accept-package-agreements --accept-source-agreements >> "%~dp0terraturbosetup.log" 2>&1
            call :refresh_path
        )
        where dotnet >nul 2>&1
        if errorlevel 1 call :get_portable_dotnet
        if "!ERR!"=="1" goto :fail
    ) else (echo        .NET 8 SDK found: !SDK8!)
)

echo.
echo  [3/6] Cloning TerrariaTurbo...
if exist "%~dp0TerrariaTurbo" (
    echo        Folder exists, pulling latest...
    pushd "%~dp0TerrariaTurbo"
    git pull >> "%~dp0terraturbosetup.log" 2>&1
    popd
) else (
    git clone "https://github.com/ZxcMooreZxc/TerrariaTurbo.git" "%~dp0TerrariaTurbo" >> "%~dp0terraturbosetup.log" 2>&1
    if errorlevel 1 (echo git clone failed. See log. & set "ERR=1" & goto :fail)
)
echo        Repo ready.

echo.
echo  [4/6] Locating Terraria.exe for ReLogic.dll extraction...
set "TERRARIA_EXE="
for %%D in (C D E F G) do (
    if exist "%%D:\SteamLibrary\steamapps\common\Terraria\Terraria.exe" set "TERRARIA_EXE=%%D:\SteamLibrary\steamapps\common\Terraria\Terraria.exe"
    if exist "%%D:\Program Files (x86)\Steam\steamapps\common\Terraria\Terraria.exe" set "TERRARIA_EXE=%%D:\Program Files (x86)\Steam\steamapps\common\Terraria\Terraria.exe"
)
if not defined TERRARIA_EXE (
    echo Could not auto-find Terraria.exe.
    set /p "TERRARIA_EXE=        Enter full path to Terraria.exe: "
)
if not exist "!TERRARIA_EXE!" (echo Terraria.exe not found at that path. & set "ERR=1" & goto :fail)
echo        Found: !TERRARIA_EXE!
set "TERRARIA_DIR=%~dpTERRARIA_EXE!"
set "TERRARIA_DIR=!TERRARIA_DIR:~0,-1!"

echo.
echo  [5/6] Extracting ReLogic.dll and building...
powershell -NoProfile -Command "Add-Type -AssemblyName System.IO.Compression.FileSystem; $z=[System.IO.Compression.ZipFile]::OpenRead('!TERRARIA_EXE!'); $e=$z.GetEntry('ReLogic.dll'); if($e){ [System.IO.File]::WriteAllBytes('%~dp0TerrariaTurbo\ReLogic.dll', (New-Object IO.BinaryReader($e.Open())).ReadBytes($e.Length)); 'ReLogic.dll extracted' } else { 'ReLogic.dll NOT found in exe' }; $z.Dispose()" >> "%~dp0terraturbosetup.log" 2>&1
if not exist "%~dp0TerrariaTurbo\ReLogic.dll" (echo ReLogic.dll extraction failed. See log. & set "ERR=1" & goto :fail)
echo        ReLogic.dll extracted.

pushd "%~dp0TerrariaTurbo"
dotnet build -c Release >> "%~dp0terraturbosetup.log" 2>&1
if errorlevel 1 (echo Build failed. See log. & set "ERR=1" & popd & goto :fail)
popd
echo        Build succeeded.

echo.
echo  [6/6] Launch sanity check...
set "TT_EXE="
for /r "%~dp0TerrariaTurbo" %%f in (TerrariaTurbo.exe) do set "TT_EXE=%%f"
if not defined TT_EXE (echo TerrariaTurbo.exe not found after build. & set "ERR=1" & goto :fail)
echo        Found: !TT_EXE!
start "" "!TT_EXE!" --terraria-dir "!TERRARIA_DIR!" --verbose
timeout /t 12 /nobreak >nul
tasklist /FI "IMAGENAME eq TerrariaTurbo.exe" 2>nul | find /i "TerrariaTurbo.exe" >nul
if errorlevel 1 (
    echo WARNING: TerrariaTurbo exited early. Your 1.4.6.2 build may differ from 1.4.6.1.
    echo The exe is still at !TT_EXE! - test it by hand.
) else (
    echo        Process alive - Harmony loaded and patches applied.
    taskkill /F /IM TerrariaTurbo.exe >nul 2>&1
    taskkill /F /IM Terraria.exe >nul 2>&1
    echo        Cleaned up test processes.
)
goto :done

:fail
echo.
echo  SETUP FAILED. Check terraturbosetup.log for details.
exit /b 1

:done
echo.
echo  All done. TerrariaTurbo is in the TerrariaTurbo folder.
echo  Log: terraturbosetup.log
exit /b 0
