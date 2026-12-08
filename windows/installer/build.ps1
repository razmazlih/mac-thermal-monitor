#Requires -Version 7.0
[CmdletBinding()]
param(
    [string] $InnoCompiler
)

$ErrorActionPreference = 'Stop'
$repoRoot = Join-Path $PSScriptRoot '../..'
$project = Join-Path $repoRoot 'windows/ThermalMonitor/ThermalMonitor.csproj'
$outputDir = (New-Item -ItemType Directory -Force -Path (Join-Path $repoRoot 'dist/windows')).FullName
$setup = Join-Path $outputDir 'ThermalMonitor-Windows-x64-Setup.exe'

if (-not $InnoCompiler) {
    $command = Get-Command ISCC.exe -ErrorAction SilentlyContinue
    if ($command) {
        $InnoCompiler = $command.Source
    } else {
        $InnoCompiler = @(${env:ProgramFiles(x86)}, $env:ProgramFiles, "$env:LOCALAPPDATA\Programs") |
            Where-Object { $_ } |
            ForEach-Object {
                Join-Path $_ 'Inno Setup 7/ISCC.exe'
                Join-Path $_ 'Inno Setup 6/ISCC.exe'
            } |
            Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } |
            Select-Object -First 1
    }
}
if (-not $InnoCompiler -or -not (Test-Path -LiteralPath $InnoCompiler -PathType Leaf)) {
    throw 'ISCC.exe is required. Install Inno Setup 6.3 or later, or provide its path with -InnoCompiler.'
}
$InnoCompiler = (Resolve-Path -LiteralPath $InnoCompiler).Path

$version = (& dotnet msbuild $project -nologo -getProperty:Version | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $version -notmatch '^\d+\.\d+\.\d+$') {
    throw "Expected a three-part application version from $project, received '$version'."
}
$publishDir = (New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) "ThermalMonitor-$([guid]::NewGuid())")).FullName

try {
    & dotnet publish $project -c Release -r win-x64 --self-contained true -o $publishDir `
        -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -p:DebugType=None
    if ($LASTEXITCODE -ne 0) {
        throw "dotnet publish failed with exit code $LASTEXITCODE."
    }
    if (-not (Test-Path -LiteralPath (Join-Path $publishDir 'ThermalMonitor.exe') -PathType Leaf)) {
        throw 'The published application executable is missing.'
    }

    & $InnoCompiler "/DAppVersion=$version" "/DPublishDir=$publishDir" "/O$outputDir" (Join-Path $PSScriptRoot 'ThermalMonitor.iss')
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $setup -PathType Leaf)) {
        throw "Installer compilation failed with exit code $LASTEXITCODE."
    }

    $hash = Get-FileHash -LiteralPath $setup -Algorithm SHA256
    "$($hash.Hash.ToLowerInvariant())  $([IO.Path]::GetFileName($setup))" |
        Set-Content -LiteralPath "$setup.sha256" -Encoding ascii
    Write-Host "Installer: $setup"
} finally {
    Remove-Item -LiteralPath $publishDir -Recurse -Force
}
