$ErrorActionPreference = 'Stop'
try {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    if ($id.IsSystem -or ![Environment]::Is64BitProcess) { exit 1 }
    $root = Join-Path $env:LOCALAPPDATA 'PythonLabPilot'
    if ((Get-Content "$root\pilot.txt" -Raw).Trim() -ne 'PythonLabPilot-1.2.1') { exit 1 }
    $state = Get-Content "$root\last-success.json" -Raw | ConvertFrom-Json
    if ($state.package -ne '1.2.1' -or $state.runtime -notmatch '^pythoncore-3\.\d+-64$' -or
        $state.version -notmatch '^3\.\d+\.\d+$' -or $state.runtime -ne "pythoncore-$(([version]$state.version).ToString(2))-64") { exit 1 }
    $task = Get-ScheduledTask -TaskName ('PythonLab-Pilot-' + $id.User.Value) -TaskPath '\'
    $expected = '-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $root + '\Update.ps1" -Scheduled'
    if ($task.Actions.Count -ne 1 -or $task.Actions.Execute -ne "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -or
        $task.Actions.Arguments -ne $expected -or $task.State -eq 'Disabled' -or $task.Principal.RunLevel -ne 'Limited' -or
        !($task.Triggers | Where-Object { $_.Enabled -and $_.DaysInterval -eq 1 }) -or
        !(Test-Path -LiteralPath "$root\Update.ps1" -PathType Leaf) -or
        !(Test-Path -LiteralPath "$root\Uninstall.ps1" -PathType Leaf)) { exit 1 }
    if (!(Get-AppxPackage -Name PythonSoftwareFoundation.PythonManager) -or !(Test-Path -LiteralPath "$env:LOCALAPPDATA\Microsoft\WindowsApps\pymanager.exe" -PathType Leaf)) { exit 1 }
    $exe = Join-Path $env:LOCALAPPDATA "Python\$($state.runtime)\python.exe"
    if (!(Test-Path $exe -PathType Leaf) -or [version](Get-Item $exe).VersionInfo.ProductVersion -lt [version]$state.version) { exit 1 }
    Write-Output "PythonLab Pilot 1.2.1 installed. Last successful Python version $($state.version)"
    exit 0
} catch { exit 1 }
