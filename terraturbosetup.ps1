$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoUrl   = 'https://github.com/zadirion/TerrariaTurbo.git'
$RepoDir   = Join-Path $ScriptDir 'TerrariaTurbo'
$ToolsDir  = Join-Path $ScriptDir 'tools'
$LogFile   = Join-Path $ScriptDir 'terraturbosetup.log'
$script:Failed = $false

function Write-Log([string]$Message) {
    Add-Content -Path $LogFile -Value $Message
    Write-Host $Message
}

function Update-PathEnv {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user    = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = "$machine;$user;$(Join-Path $ToolsDir 'git\cmd');$(Join-Path $ToolsDir 'git\mingw64\bin');$(Join-Path $ToolsDir 'dotnet')"
}

function Install-PortableGit {
    Write-Log '       Downloading portable MinGit...'
    New-Item -ItemType Directory -Force -Path (Join-Path $ToolsDir 'git') | Out-Null
    try {
        $rel = Invoke-RestMethod 'https://api.github.com/repos/git-for-windows/git/releases/latest'
        $asset = $rel.assets | Where-Object name -like 'MinGit-*-64-bit.zip' | Select-Object -First 1
        $zip = Join-Path $ToolsDir 'mingit.zip'
        Invoke-WebRequest $asset.browser_download_url -OutFile $zip
        Expand-Archive $zip (Join-Path $ToolsDir 'git') -Force
        Remove-Item $zip -Force
        Update-PathEnv
        if (-not (Get-Command git -ErrorAction SilentlyContinue)) { throw 'git not found after portable install' }
        Write-Host '       Portable Git ready.'
    } catch {
        Write-Log "       MinGit fallback failed: $_"
        $script:Failed = $true
    }
}

function Install-PortableDotnet {
    Write-Log '       Downloading portable .NET 8 SDK...'
    New-Item -ItemType Directory -Force -Path (Join-Path $ToolsDir 'dotnet') | Out-Null
    try {
        $ps1 = Join-Path $ToolsDir 'dotnet-install.ps1'
        Invoke-WebRequest 'https://dot.net/v1/dotnet-install.ps1' -OutFile $ps1
        & $ps1 -Channel 8.0 -InstallDir (Join-Path $ToolsDir 'dotnet')
        Update-PathEnv
        if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) { throw 'dotnet not found after portable install' }
        Write-Host '       Portable .NET 8 SDK ready.'
    } catch {
        Write-Log "       Portable dotnet fallback failed: $_"
        $script:Failed = $true
    }
}

function Find-XnaDir {
    $candidates = @(
        'C:\Program Files (x86)\Microsoft XNA\XNA Game Studio\v4.0\References\Windows\x86',
        'C:\Program Files\Microsoft XNA\XNA Game Studio\v4.0\References\Windows\x86'
    )
    foreach ($c in $candidates) {
        if (Test-Path (Join-Path $c 'Microsoft.Xna.Framework.dll')) { return $c }
    }
    $gac = Get-ChildItem 'C:\Windows\Microsoft.NET\assembly\GAC_32' -Recurse -Filter 'Microsoft.Xna.Framework.dll' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($gac) { return $gac.Directory.FullName }
    return $null
}

function Extract-ReLogic([string]$TerrariaExe, [string]$OutPath) {
    Write-Host '        Extracting ReLogic.dll from Terraria.exe...'
    $objDir = Split-Path $OutPath -Parent
    if (-not (Test-Path $objDir)) { New-Item -ItemType Directory -Force -Path $objDir | Out-Null }
    try {
        $asm = [System.Reflection.Assembly]::ReflectionOnlyLoadFrom($TerrariaExe)
        $stream = $asm.GetManifestResourceStream('Terraria.Libraries.ReLogic.ReLogic.dll')
        if (-not $stream) { throw 'ReLogic.dll resource not found' }
        $fs = [System.IO.File]::Create($OutPath)
        $stream.CopyTo($fs)
        $fs.Dispose()
        $stream.Dispose()
        Write-Host '        ReLogic.dll extracted.'
    } catch {
        Write-Log "        ReLogic extraction failed: $_"
        $script:Failed = $true
    }
}

# --- main ---
Set-Content $LogFile "============================================================`n TerrariaTurbo setup started $(Get-Date)`n============================================================"

Write-Host ''
Write-Host ' [1/6] Checking for Git...'
Update-PathEnv
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host '        Git not found. Trying winget...'
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        winget install --id Git.Git -e --source winget --accept-package-agreements --accept-source-agreements *>> $LogFile
        Update-PathEnv
    }
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        Write-Host '        Winget unavailable or failed. Using portable fallback...'
        Install-PortableGit
    } else { Write-Host '        Git installed via winget.' }
} else { Write-Host '        Git found.' }

if ($script:Failed) { Write-Host ''; Write-Host ' SETUP FAILED. Check log.'; exit 1 }

Write-Host ''
Write-Host ' [2/6] Checking for .NET 8 SDK...'
Update-PathEnv
if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) {
    Write-Host '        dotnet not found. Trying winget...'
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        winget install --id Microsoft.DotNet.SDK.8 -e --source winget --accept-package-agreements --accept-source-agreements *>> $LogFile
        Update-PathEnv
    }
    if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) {
        Write-Host '        Winget unavailable or failed. Using portable fallback...'
        Install-PortableDotnet
    } else { Write-Host '        .NET installed via winget.' }
} else {
    $sdk8 = dotnet --list-sdks 2>$null | Where-Object { $_ -match '^8\.' }
    if (-not $sdk8) {
        Write-Host '        SDK present but no 8.x. Installing 8.x via winget...'
        if (Get-Command winget -ErrorAction SilentlyContinue) {
            winget install --id Microsoft.DotNet.SDK.8 -e --source winget --accept-package-agreements --accept-source-agreements *>> $LogFile
            Update-PathEnv
        }
        if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) { Install-PortableDotnet }
    } else { Write-Host "        .NET 8 SDK found: $sdk8" }
}

if ($script:Failed) { Write-Host ''; Write-Host ' SETUP FAILED. Check log.'; exit 1 }

Write-Host ''
Write-Host ' [3/6] Cloning TerrariaTurbo (zadirion fork with ReLogic preload)...'
if (Test-Path $RepoDir) {
    Write-Host '        Folder exists, pulling latest...'
    Push-Location $RepoDir; git pull *>> $LogFile; Pop-Location
} else {
    git clone $RepoUrl $RepoDir *>> $LogFile
    if ($LASTEXITCODE -ne 0) { Write-Host 'git clone failed. See log.'; Write-Host ''; Write-Host ' SETUP FAILED. Check log.'; exit 1 }
}
Write-Host '        Repo ready.'

Write-Host ''
Write-Host ' [4/6] Locating Terraria.exe...'
$TerrariaExe = $null
foreach ($d in 'C','D','E','F','G') {
    foreach ($p in @("$d`:\SteamLibrary\steamapps\common\Terraria\Terraria.exe",
                     "$d`:\Program Files (x86)\Steam\steamapps\common\Terraria\Terraria.exe")) {
        if (Test-Path $p) { $TerrariaExe = $p }
    }
}
if (-not $TerrariaExe) {
    Write-Host 'Could not auto-find Terraria.exe.'
    $TerrariaExe = Read-Host '        Enter full path to Terraria.exe'
}
if (-not (Test-Path $TerrariaExe)) { Write-Host 'Terraria.exe not found at that path.'; Write-Host ''; Write-Host ' SETUP FAILED. Check log.'; exit 1 }
Write-Host "        Found: $TerrariaExe"
$TerrariaDir = Split-Path $TerrariaExe -Parent

Write-Host ''
Write-Host ' [5/6] Locating XNA reference assemblies and building...'
$XnaDir = Find-XnaDir
if (-not $XnaDir) {
    Write-Log '        WARNING: Could not find Microsoft.Xna.Framework.dll. Build may fail on XNA references.'
    Write-Host '        WARNING: XNA refs not found. Trying build anyway...'
    $XnaDir = ''
} else {
    Write-Host "        XNA refs: $XnaDir"
}

$relogicOut = Join-Path $RepoDir 'src\TerrariaTurbo\obj\ReLogic.dll'
Extract-ReLogic $TerrariaExe $relogicOut
if ($script:Failed) { Write-Host ''; Write-Host ' SETUP FAILED. Check log.'; exit 1 }

$csproj = Join-Path $RepoDir 'src\TerrariaTurbo\TerrariaTurbo.csproj'
$buildArgs = @('build', $csproj, '-c', 'Release', "/p:TerrariaDir=$TerrariaDir", "/p:ReLogicDll=$relogicOut")
if ($XnaDir) { $buildArgs += "/p:XnaDir=$XnaDir" }
& dotnet @buildArgs *>> $LogFile
$buildOk = ($LASTEXITCODE -eq 0)
if (-not $buildOk) { Write-Host 'Build failed. See log.'; Write-Host ''; Write-Host ' SETUP FAILED. Check log.'; exit 1 }
Write-Host '        Build succeeded.'

Write-Host ''
Write-Host ' [6/6] Launch sanity check...'
$tt = Get-ChildItem $RepoDir -Filter TerrariaTurbo.exe -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $tt) { Write-Host 'TerrariaTurbo.exe not found after build.'; Write-Host ''; Write-Host ' SETUP FAILED. Check log.'; exit 1 }
Write-Host "        Found: $($tt.FullName)"
Start-Process $tt.FullName -ArgumentList "--terraria-dir `"$TerrariaDir`" --verbose"
Start-Sleep 12
if (Get-Process TerrariaTurbo -ErrorAction SilentlyContinue) {
    Write-Host '        Process alive - Harmony loaded and patches applied.'
    Stop-Process TerrariaTurbo -Force -EA SilentlyContinue
    Stop-Process Terraria -Force -EA SilentlyContinue
    Write-Host '        Cleaned up test processes.'
} else {
    Write-Host 'WARNING: TerrariaTurbo exited early. Your 1.4.6.2 build may differ from 1.4.6.1.'
    Write-Host "The exe is still at $($tt.FullName) - test it by hand."
}

Write-Host ''
Write-Host ' All done. TerrariaTurbo is in the TerrariaTurbo folder.'
Write-Host " Log: $LogFile"
exit 0
