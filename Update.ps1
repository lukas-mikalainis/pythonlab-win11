[CmdletBinding(DefaultParameterSetName='Update')]
param(
    [Parameter(ParameterSetName='Update')][switch]$Scheduled,
    [Parameter(Mandatory,ParameterSetName='Approve')][string]$ApproveRemoval,
    [Parameter(Mandatory,ParameterSetName='Cancel')][switch]$CancelRemoval
)
$ErrorActionPreference = 'Stop'
$root = Join-Path $env:LOCALAPPDATA 'PythonLabPilot'
$manager = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pymanager.exe'
$history = Join-Path $root 'history.log'
$state = Join-Path $root 'last-success.json'
$approval = Join-Path $root 'cleanup.json'
function Write-PilotLog([string]$Line) {
    $message = "$(Get-Date -Format o)  $Line"
    Add-Content -LiteralPath $history -Encoding UTF8 -Value $message
    Write-Host $message
}
function Invoke-PilotManager([string[]]$Params) {
    Write-PilotLog "pymanager $Params"
    $errFile = Join-Path $root 'manager.txt'
    try {
        $ErrorActionPreference = 'Continue'
        $lines = & $manager @Params 2> $errFile
        $result = $LASTEXITCODE
    } finally { $ErrorActionPreference = 'Stop' }
    if ($result -ne 0) { throw "Manager error $result. $lines $(Get-Content $errFile -Tail 4)" }
    return ($lines -join [Environment]::NewLine)
}
function Get-PilotRuntime([string]$RuntimeId) {
    $data = Invoke-PilotManager @('list','--only-managed','--format=json')
    $items = (ConvertFrom-Json -InputObject $data).versions
    if ($null -eq $items) { throw 'No inventory received.' }
    $matchesById = @($items | Where-Object { $_.id -eq $RuntimeId })
    if ($matchesById.Count -gt 1 -or ($matchesById.Count -eq 1 -and $matchesById[0].company -ne 'PythonCore')) {
        throw 'Unexpected or ambiguous runtime identity.'
    }
    $matchesById
}
function Confirm-PilotRuntime([string]$RuntimeId, [version]$Minimum) {
    $current = @(Get-PilotRuntime $RuntimeId)
    if ($current.Count -ne 1 -or $current[0].'sort-version' -notmatch '^3\.\d+\.\d+$' -or
        [version]$current[0].'sort-version' -lt $Minimum -or
        $RuntimeId -ne "pythoncore-$(([version]$current[0].'sort-version').ToString(2))-64") { throw 'Target version missing.' }
    $exe = Join-Path $env:LOCALAPPDATA "Python\$RuntimeId\python.exe"
    if ($current[0].executable -ne $exe) { throw 'Unexpected Python install directory.' }
    $actual = & $exe -I -S -c 'import platform,ssl,sqlite3,venv;print(platform.python_version())'
    if ($LASTEXITCODE -ne 0 -or $actual -ne $current[0].'sort-version') { throw 'Interpreter check failed.' }
    return $actual
}
function Get-RemovalCandidate([string]$Exact, [version]$Keep) {
    if ($Exact -notmatch '\A3\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\z' -or ([version]$Exact).Minor -ge $Keep.Minor) {
        throw 'Specify an exact version from an older branch, e.g. 3.14.11.'
    }
    $oldId = "pythoncore-$(([version]$Exact).ToString(2))-64"
    $old = @(Get-PilotRuntime $oldId)
    $base = Join-Path $env:LOCALAPPDATA 'Python'
    $prefix = Join-Path $base $oldId
    $exe = Join-Path $prefix 'python.exe'
    if ($old.Count -ne 1 -or $old[0].'sort-version' -ne $Exact -or $old[0].prefix -ne $prefix -or $old[0].executable -ne $exe) {
        throw 'Exact managed runtime not found at its expected path.'
    }
    foreach ($path in $base,$prefix,$exe) {
        if ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked runtime path refused.' }
    }
    $file = Get-Item -LiteralPath $exe
    if ([version]$file.VersionInfo.ProductVersion -ne [version]$Exact) { throw 'Runtime file version mismatch.' }
    [pscustomobject]@{
        id=$oldId; version=$Exact; path=$exe; sha256=(Get-FileHash -LiteralPath $exe).Hash
        created=$file.CreationTimeUtc.ToString('o'); sid=$user.User.Value
    }
}
function Invoke-ApprovedRemoval([string]$KeepId, [version]$Keep) {
    if (!(Test-Path -LiteralPath $approval -PathType Leaf)) { return 'none' }
    $request = Get-Content -LiteralPath $approval -Raw | ConvertFrom-Json
    $age = [datetime]::UtcNow - ([datetime]::Parse($request.approved)).ToUniversalTime()
    if ($age.TotalDays -ge 7 -or $age.TotalSeconds -lt 0) {
        Remove-Item -LiteralPath $approval
        Write-PilotLog 'SKIP cleanup approval expired.'
        return 'expired'
    }
    try {
        $candidate = Get-RemovalCandidate $request.version $Keep
        foreach ($field in 'id','version','path','sha256','created','sid') {
            if ($candidate.$field -cne $request.$field) { throw 'Runtime identity changed.' }
        }
    } catch {
        Remove-Item -LiteralPath $approval
        throw "Cleanup approval cancelled. $($_.Exception.Message)"
    }
    if (Get-Process | Where-Object { $_.ProcessName -like 'python*' }) {
        Write-PilotLog 'SKIP cleanup while Python is running. Will retry on next scheduled check.'
        return 'busy'
    }
    # Consume before uninstall so a later reinstall cannot inherit this approval.
    Remove-Item -LiteralPath $approval
    Invoke-PilotManager @('uninstall','--yes','--by-id',$candidate.id) | Out-Null
    if (@(Get-PilotRuntime $candidate.id).Count -ne 0 -or (Test-Path -LiteralPath $candidate.path)) {
        throw 'Cleanup could not be verified.'
    }
    Confirm-PilotRuntime $KeepId $Keep | Out-Null
    Write-PilotLog "REMOVED $($candidate.version) and verified $KeepId"
    return 'removed'
}
try {
    $user = [Security.Principal.WindowsIdentity]::GetCurrent()
    if ($user.IsSystem -or ([Security.Principal.WindowsPrincipal]$user).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Use an unelevated user session.' }
    if (![Environment]::Is64BitProcess -or $env:PROCESSOR_ARCHITECTURE -ne 'AMD64') { throw 'Use x64 Windows PowerShell.' }
    if ((Get-Content -LiteralPath "$root\pilot.txt" -Raw).Trim() -ne 'PythonLabPilot-1.2.1') { throw 'Install PythonLab 1.2.1 first.' }
    $mutex = [Threading.Mutex]::new($false, "Global\PythonLab-Pilot-$($user.User.Value)")
    try { $locked = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $locked = $true }
    if (!$locked) { throw 'PythonLab is already running.' }
    if ((Test-Path -LiteralPath $history) -and (Get-Item $history).Length -gt 2MB) { Move-Item -LiteralPath $history -Destination "$history.old" -Force }
    Write-PilotLog "START $($PSCmdlet.ParameterSetName) scheduled=$Scheduled x64=$([Environment]::Is64BitProcess)"
    if ($CancelRemoval) {
        if (Test-Path -LiteralPath $approval) { Remove-Item -LiteralPath $approval }
        Write-PilotLog 'Cleanup approval cleared.'
        exit 0
    }
    $package = Get-AppxPackage -Name PythonSoftwareFoundation.PythonManager -ErrorAction Stop
    if (!$package -and $Scheduled -and !(Test-Path -LiteralPath $manager -ErrorAction Stop)) {
        Write-PilotLog 'Manager missing. Rechecking before removing PythonLab.'
        Start-Sleep -Seconds 10
        & "$root\Uninstall.ps1" -ManagerMissing
        if ($LASTEXITCODE -ne 0) { throw 'Automatic uninstall declined or failed.' }
        exit 0
    }
    if (!$package -or !(Test-Path -LiteralPath $manager -PathType Leaf)) { throw 'Python Install Manager or pymanager.exe unavailable.' }
    if ($PSCmdlet.ParameterSetName -eq 'Approve') {
        if (Test-Path -LiteralPath $approval) { throw 'Cancel the pending approval first.' }
        $last = Get-Content -LiteralPath $state -Raw | ConvertFrom-Json
        $keepVersion = Confirm-PilotRuntime $last.runtime ([version]$last.version)
        $candidate = Get-RemovalCandidate $ApproveRemoval ([version]$keepVersion)
        $candidate | Add-Member -NotePropertyName approved -NotePropertyValue ([datetime]::UtcNow.ToString('o'))
        $candidate | ConvertTo-Json | Set-Content -LiteralPath "$approval.tmp" -Encoding UTF8
        Move-Item -LiteralPath "$approval.tmp" -Destination $approval
        Write-PilotLog "APPROVED $ApproveRemoval for one scheduled removal within 7 days."
        exit 0
    }
    $feed = Invoke-PilotManager @('list','--online','--one','--format=json','default')
    $latest = @((ConvertFrom-Json -InputObject $feed).versions)
    if ($latest.Count -ne 1 -or $latest[0].company -ne 'PythonCore' -or
        $latest[0].'sort-version' -notmatch '^3\.\d+\.\d+$' -or $latest[0].url -notlike 'https://www.python.org/ftp/python/*') {
        throw 'Unexpected release. Check the manager source and default tag.'
    }
    $target = [version]$latest[0].'sort-version'
    $runtimeId = "pythoncore-$($target.ToString(2))-64"
    if ($latest[0].id -ne $runtimeId) { throw 'Expected regular stable x64 CPython.' }
    Write-PilotLog "Selected $runtimeId $target"
    $before = @(Get-PilotRuntime $runtimeId)
    if ($before.Count -eq 0) {
        Invoke-PilotManager @('install','--yes',"$target-64") | Out-Null
    } elseif ($before.Count -ne 1 -or $before[0].'sort-version' -notmatch '^3\.\d+\.\d+$') {
        throw 'Unexpected installed runtime. Check manually.'
    } elseif ([version]$before[0].'sort-version' -lt $target) {
        Invoke-PilotManager @('install','--yes','--update',"$target-64") | Out-Null
    } else { Write-PilotLog 'Already current.' }
    $version = Confirm-PilotRuntime $runtimeId $target
    $cleanup = 'not-requested'
    if ($Scheduled) { $cleanup = Invoke-ApprovedRemoval $runtimeId ([version]$version) }
    [pscustomobject]@{package='1.2.1';version=$version;runtime=$runtimeId;checked=(Get-Date -Format o);cleanup=$cleanup} | ConvertTo-Json | Set-Content -LiteralPath "$state.tmp" -Encoding UTF8
    Move-Item -LiteralPath "$state.tmp" -Destination $state -Force
    Write-PilotLog "SUCCESS Python $version"
    exit 0
} catch {
    if ($locked) { Write-PilotLog "FAIL $($_.Exception.Message)" } else { Write-Host "FAIL $($_.Exception.Message)" }
    exit 1
} finally {
    if ($locked) { $mutex.ReleaseMutex() }
    if ($mutex) { $mutex.Dispose() }
}
