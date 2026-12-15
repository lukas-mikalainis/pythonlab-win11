$ErrorActionPreference = 'Stop'
try {
    if (![Environment]::Is64BitProcess -and [Environment]::Is64BitOperatingSystem) {
        & "$env:SystemRoot\Sysnative\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $PSCommandPath
        exit $LASTEXITCODE
    }
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    if ($id.IsSystem -or ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Use an ordinary user session, without Run as administrator.' }
    if ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64' -or [Environment]::OSVersion.Version.Build -lt 22000) { throw 'Windows 11 x64 with 64-bit Windows PowerShell required.' }
    $root = Join-Path $env:LOCALAPPDATA 'PythonLabPilot'
    $taskName = 'PythonLab-Pilot-' + $id.User.Value
    $marker = Join-Path $root 'pilot.txt'
    if ((Test-Path -LiteralPath $root) -and (!(Test-Path -LiteralPath $marker) -or (Get-Content $marker -Raw).Trim() -notin @('PythonLabPilot-1.0','PythonLabPilot-1.1','PythonLabPilot-1.2','PythonLabPilot-1.2.1'))) { throw 'Existing folder is not owned by this package.' }
    $aliasPath = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pymanager.exe'
    if (!(Get-AppxPackage -Name PythonSoftwareFoundation.PythonManager) -or !(Test-Path -LiteralPath $aliasPath -PathType Leaf)) {
        throw 'Python Install Manager is required. Deploy it separately through Intune and enable pymanager.exe for this user.'
    }
    $previous = Get-ScheduledTask -TaskName $taskName -TaskPath '\' -ErrorAction SilentlyContinue
    if ($previous.State -eq 'Running') { throw 'Update in progress. Retry installation later.' }
    New-Item -Path $root -ItemType Directory -Force | Out-Null
    Set-Content -LiteralPath $marker -Value 'PythonLabPilot-1.2.1' -Encoding ASCII
    $file = Join-Path $root 'Update.ps1'
    Copy-Item -LiteralPath "$PSScriptRoot\Update.ps1" -Destination $file -Force
    Copy-Item -LiteralPath "$PSScriptRoot\Uninstall.ps1" -Destination "$root\Uninstall.ps1" -Force
    $engine = "$PSHOME\powershell.exe"
    & $engine -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $file
    if ($LASTEXITCODE -ne 0) { throw "Initial update failed. See $root\history.log" }
    $action = New-ScheduledTaskAction -Execute $engine -Argument ('-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $file + '" -Scheduled')
    $trigger = New-ScheduledTaskTrigger -Daily -At '12:00'
    $principal = New-ScheduledTaskPrincipal -UserId $id.User.Value -LogonType Interactive -RunLevel Limited
    $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 20) -MultipleInstances IgnoreNew -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -RestartCount 2 -RestartInterval (New-TimeSpan -Minutes 30)
    Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Description 'PythonLab Pilot 1.2.1 - daily CPython updates. Retire this task if Manager is removed.' -Force | Out-Null
    Write-Host "READY $taskName at 12:00. Log: $root\history.log"
    exit 0
} catch { Write-Host "FAILED $($_.Exception.Message)"; exit 1 }
