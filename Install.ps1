$ErrorActionPreference = 'Stop'
try {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    if ($id.IsSystem -or ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Use an ordinary user session, without Run as administrator.' }
    if ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64' -or [Environment]::OSVersion.Version.Build -lt 22000) { throw 'Windows 11 x64 with 64-bit Windows PowerShell required.' }
    $root = Join-Path $env:LOCALAPPDATA 'PythonLabPilot'
    $taskName = 'PythonLab-Pilot-' + $id.User.Value
    $marker = Join-Path $root 'pilot.txt'
    if ((Test-Path -LiteralPath $root) -and (!(Test-Path -LiteralPath $marker) -or (Get-Content $marker -Raw).Trim() -notin @('PythonLabPilot-1.0','PythonLabPilot-1.1'))) { throw 'Existing folder is not owned by this package.' }
    if (-not (Get-AppxPackage -Name PythonSoftwareFoundation.PythonManager)) {
        Write-Host 'Installing Python Install Manager from python.org ...'
        Add-AppxPackage -AppInstallerFile 'https://www.python.org/ftp/python/pymanager/pymanager.appinstaller'
    }
    $aliasPath = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pymanager.exe'
    for ($i=0; $i -lt 15 -and !(Test-Path $aliasPath); $i++) { Start-Sleep -Seconds 1 }
    if (!(Test-Path $aliasPath)) { throw 'Enable pymanager.exe under Manage app execution aliases and retry.' }
    New-Item -Path $root -ItemType Directory -Force | Out-Null
    Set-Content -LiteralPath $marker -Value 'PythonLabPilot-1.1' -Encoding ASCII
    $file = Join-Path $root 'Update.ps1'
    Copy-Item -LiteralPath "$PSScriptRoot\Update.ps1" -Destination $file -Force
    $engine = "$PSHOME\powershell.exe"
    & $engine -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $file
    if ($LASTEXITCODE -ne 0) { throw "Initial update failed. See $root\history.log" }
    $action = New-ScheduledTaskAction -Execute $engine -Argument ('-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $file + '"')
    $trigger = New-ScheduledTaskTrigger -Daily -At '12:00'
    $principal = New-ScheduledTaskPrincipal -UserId $id.User.Value -LogonType Interactive -RunLevel Limited
    $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 20) -MultipleInstances IgnoreNew -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -RestartCount 2 -RestartInterval (New-TimeSpan -Minutes 30)
    Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Description 'PythonLab Pilot 1.1 - check CPython stable daily. No branch removal.' -Force | Out-Null
    Write-Host "READY $taskName at 12:00. Log: $root\history.log"
    exit 0
} catch { Write-Host "FAILED $($_.Exception.Message)"; exit 1 }
