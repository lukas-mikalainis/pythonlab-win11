$ErrorActionPreference = 'Stop'
try {
    if (![Environment]::Is64BitProcess -and [Environment]::Is64BitOperatingSystem) {
        & "$env:SystemRoot\Sysnative\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $PSCommandPath
        exit $LASTEXITCODE
    }
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    if ($id.IsSystem) { throw 'User context required.' }
    $root = Join-Path $env:LOCALAPPDATA 'PythonLabPilot'
    $taskName = 'PythonLab-Pilot-' + $id.User.Value
    $task = Get-ScheduledTask -TaskName $taskName -TaskPath '\' -ErrorAction SilentlyContinue
    if ($task) {
        if ($task.Actions.Arguments -notlike "*$root\Update.ps1*") { throw 'Unexpected task action.' }
        if ($task.State -eq 'Running') { throw 'Wait for the running update to finish and try again.' }
        Unregister-ScheduledTask -TaskName $taskName -TaskPath '\' -Confirm:$false
    }
    $mark = Join-Path $root 'pilot.txt'
    if ((Test-Path -LiteralPath $mark) -and (Get-Content $mark -Raw).Trim() -in @('PythonLabPilot-1.0','PythonLabPilot-1.1','PythonLabPilot-1.2')) {
        foreach ($file in 'Update.ps1','last-success.json','last-success.json.tmp','manager.txt','history.log','history.log.old','cleanup.json','cleanup.json.tmp','pilot.txt') {
            $p = Join-Path $root $file
            if (Test-Path $p -PathType Leaf) { Remove-Item -LiteralPath $p -Force }
        }
        if (-not (Get-ChildItem -LiteralPath $root -Force)) { Remove-Item -LiteralPath $root }
    }
    Write-Host 'Pilot removed. Your Python installations and Manager are kept.'
    exit 0
} catch { Write-Host "FAILED $($_.Exception.Message)"; exit 1 }
