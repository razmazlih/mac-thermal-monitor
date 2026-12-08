#Requires -Version 7.0
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repoRoot = Join-Path $PSScriptRoot '../..'
$setup = Join-Path $repoRoot 'dist/windows/ThermalMonitor-Windows-x64-Setup.exe'
$resultsDir = (New-Item -ItemType Directory -Force -Path (Join-Path $repoRoot 'dist/windows-smoke')).FullName
$report = Join-Path $resultsDir 'report.json'
$installDir = Join-Path $env:LOCALAPPDATA 'Programs/Thermal Monitor'
$app = Join-Path $installDir 'ThermalMonitor.exe'
$uninstaller = Join-Path $installDir 'unins000.exe'
$shortcut = Join-Path ([Environment]::GetFolderPath('Programs')) 'Thermal Monitor.lnk'
$startupKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$startupName = 'ThermalMonitorWindows'

function Test-StartupValue {
    if (-not (Test-Path -LiteralPath $startupKey)) {
        return $false
    }
    return (Get-Item -LiteralPath $startupKey).GetValueNames() -contains $startupName
}

if ((Test-Path -LiteralPath $installDir) -or (Test-Path -LiteralPath $shortcut) -or (Test-StartupValue)) {
    throw 'Use this smoke check on a clean Windows test machine without an existing Thermal Monitor installation.'
}
if (Test-Path -LiteralPath $report) {
    Remove-Item -LiteralPath $report
}

$expectedHash = ((Get-Content -LiteralPath "$setup.sha256" -Raw).Trim() -split '\s+')[0]
if ((Get-FileHash -LiteralPath $setup -Algorithm SHA256).Hash -ne $expectedHash) {
    throw 'The generated installer does not match its checksum.'
}

function Invoke-CheckedProcess([string] $FilePath, [string] $Arguments) {
    $process = Start-Process -FilePath $FilePath -ArgumentList $Arguments -PassThru -Wait
    if ($process.ExitCode -ne 0) {
        throw "$([IO.Path]::GetFileName($FilePath)) returned exit code $($process.ExitCode)."
    }
}

try {
    Invoke-CheckedProcess $setup "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /LOG=`"$(Join-Path $resultsDir 'install.log')`""
    if (-not (Test-Path -LiteralPath $app -PathType Leaf) -or -not (Test-Path -LiteralPath $shortcut -PathType Leaf)) {
        throw 'Installation did not create the application and its Start menu shortcut.'
    }

    try {
        Invoke-CheckedProcess $app "--smoke-test `"$report`""
    } catch {
        if (Test-Path -LiteralPath $report) {
            Get-Content -LiteralPath $report -Raw | Write-Host
        }
        throw
    }
    $checks = Get-Content -LiteralPath $report -Raw | ConvertFrom-Json
    if ($checks.passed -ne $true -or $checks.physicalMemoryBytes -le 0 -or
        $null -eq $checks.processorLoadPercent -or
        $checks.processorLoadPercent -lt 0 -or $checks.processorLoadPercent -gt 100) {
        throw "Windows smoke checks did not report usable memory and CPU measurements. See $report."
    }

    $checks | ConvertTo-Json -Depth 6
    if (-not (Test-Path -LiteralPath $startupKey)) {
        New-Item -Path $startupKey | Out-Null
    }
    # Exercise cleanup for a user who enabled automatic startup.
    Set-ItemProperty -LiteralPath $startupKey -Name $startupName -Value "`"$app`""
} finally {
    if (Test-Path -LiteralPath $uninstaller -PathType Leaf) {
        Invoke-CheckedProcess $uninstaller "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /LOG=`"$(Join-Path $resultsDir 'uninstall.log')`""
    }
}
if ((Test-Path -LiteralPath $app) -or (Test-Path -LiteralPath $shortcut)) {
    throw 'Uninstallation left the executable or Start menu shortcut behind.'
}
if (Test-StartupValue) {
    throw 'Uninstallation left the automatic startup entry behind.'
}
