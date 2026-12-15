param([switch]$ManagerMissing)
$ErrorActionPreference = 'Stop'
try {
    if (![Environment]::Is64BitProcess -and [Environment]::Is64BitOperatingSystem) {
        if ($ManagerMissing) { throw 'Expected the x64 scheduled task.' }
        & "$env:SystemRoot\Sysnative\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $PSCommandPath
        exit $LASTEXITCODE
    }
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    if ($id.IsSystem) { throw 'User context required.' }
    $root = Join-Path $env:LOCALAPPDATA 'PythonLabPilot'
    $taskName = 'PythonLab-Pilot-' + $id.User.Value
    $mark = Join-Path $root 'pilot.txt'
    $exists = Test-Path -LiteralPath $root
    if ($exists) {
        if ((Get-Item -LiteralPath $root -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Refusing a linked Pilot directory.' }
        $version = (Get-Content -LiteralPath $mark -Raw).Trim()
        if ($version -notin @('PythonLabPilot-1.0','PythonLabPilot-1.1','PythonLabPilot-1.2','PythonLabPilot-1.2.1')) { throw 'Unknown Pilot folder.' }
    }
    $task = Get-ScheduledTask -TaskPath '\' -ErrorAction Stop | Where-Object TaskName -eq $taskName
    if ($ManagerMissing) {
        $expected = '-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $root + '\Update.ps1" -Scheduled'
        if (!$exists -or $version -ne 'PythonLabPilot-1.2.1' -or $PSScriptRoot -ne $root -or
            $task.State -ne 'Running' -or $task.Actions.Count -ne 1 -or $task.Actions.Arguments -ne $expected -or
            $task.Actions.Execute -ne "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe") {
            throw 'Cannot confirm the running PythonLab task.'
        }
        # A query error, a disabled alias or a returning package must never trigger removal.
        if ((Get-AppxPackage -Name PythonSoftwareFoundation.PythonManager -ErrorAction Stop) -or
            (Test-Path -LiteralPath "$env:LOCALAPPDATA\Microsoft\WindowsApps\pymanager.exe" -ErrorAction Stop)) {
            throw 'Manager absence could not be confirmed.'
        }
    }
    if ($task) {
        if ($task.Actions.Count -ne 1 -or !$task.Actions.Arguments.Contains('"' + $root + '\Update.ps1"')) { throw 'Unexpected task action.' }
        if (!$ManagerMissing -and $task.State -eq 'Running') { throw 'Wait for the running update to finish and try again.' }
        Unregister-ScheduledTask -TaskName $taskName -TaskPath '\' -Confirm:$false
    }
    if ($exists) {
        foreach ($file in 'Update.ps1','Uninstall.ps1','last-success.json','last-success.json.tmp','manager.txt','history.log','history.log.old','cleanup.json','cleanup.json.tmp','pilot.txt') {
            $p = Join-Path $root $file
            if (Test-Path $p -PathType Leaf) { Remove-Item -LiteralPath $p -Force }
        }
        if (-not (Get-ChildItem -LiteralPath $root -Force)) { Remove-Item -LiteralPath $root }
    }
    Write-Host 'PythonLab removed. No Python runtimes or Manager packages were removed by PythonLab.'
    exit 0
} catch { Write-Host "FAILED $($_.Exception.Message)"; exit 1 }
