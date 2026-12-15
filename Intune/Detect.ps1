$ErrorActionPreference = 'Stop'
try {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    if ($id.IsSystem) { exit 1 }
    $root = Join-Path $env:LOCALAPPDATA 'PythonLabPilot'
    if ((Get-Content "$root\pilot.txt" -Raw).Trim() -ne 'PythonLabPilot-1.1') { exit 1 }
    $state = Get-Content "$root\last-success.json" -Raw | ConvertFrom-Json
    if ($state.package -ne '1.1' -or $state.runtime -notmatch '^pythoncore-3\.\d+-64$') { exit 1 }
    $task = Get-ScheduledTask -TaskName ('PythonLab-Pilot-' + $id.User.Value) -TaskPath '\'
    if ($task.Actions.Arguments -notlike '*-ExecutionPolicy Bypass *' -or $task.State -eq 'Disabled' -or $task.Principal.RunLevel -ne 'Limited' -or
        $task.Actions.Arguments -notlike "*$root\Update.ps1*" -or !(Test-Path "$root\Update.ps1" -PathType Leaf)) { exit 1 }
    if (!(Test-Path "$env:LOCALAPPDATA\Microsoft\WindowsApps\pymanager.exe")) { exit 1 }
    $exe = Join-Path $env:LOCALAPPDATA "Python\$($state.runtime)\python.exe"
    if (!(Test-Path $exe -PathType Leaf) -or [version](Get-Item $exe).VersionInfo.ProductVersion -lt [version]$state.version) { exit 1 }
    Write-Output "PythonLab Pilot 1.1 installed. Last successful Python version $($state.version)"
    exit 0
} catch { exit 1 }
