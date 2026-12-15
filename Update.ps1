$ErrorActionPreference = 'Stop'
$root = Join-Path $env:LOCALAPPDATA 'PythonLabPilot'
$manager = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pymanager.exe'
$history = Join-Path $root 'history.log'
$state = Join-Path $root 'last-success.json'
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
    $items | Where-Object { $_.id -eq $RuntimeId -and $_.company -eq 'PythonCore' }
}
try {
    $user = [Security.Principal.WindowsIdentity]::GetCurrent()
    if ($user.IsSystem -or ([Security.Principal.WindowsPrincipal]$user).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Use an unelevated user session.' }
    if ((Test-Path -LiteralPath $history) -and (Get-Item $history).Length -gt 2MB) { Move-Item -LiteralPath $history -Destination "$history.old" -Force }
    Write-PilotLog 'START'
    if (-not (Test-Path -LiteralPath $manager)) { throw 'Python Install Manager alias unavailable.' }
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
    $current = @(Get-PilotRuntime $runtimeId)
    if ($current.Count -ne 1 -or [version]$current[0].'sort-version' -lt $target) { throw 'Target version missing.' }
    $exe = [IO.Path]::GetFullPath($current[0].executable)
    if ($exe -ne (Join-Path $env:LOCALAPPDATA "Python\$runtimeId\python.exe")) { throw 'Unexpected Python install directory.' }
    $version = & $exe -I -S -c 'import platform,ssl,sqlite3,venv;print(platform.python_version())'
    if ($LASTEXITCODE -ne 0 -or $version -ne $current[0].'sort-version') { throw 'Interpreter check failed.' }
    [pscustomobject]@{package='1.0';version=$version;runtime=$runtimeId;checked=(Get-Date -Format o)} | ConvertTo-Json | Set-Content -LiteralPath "$state.tmp" -Encoding UTF8
    Move-Item -LiteralPath "$state.tmp" -Destination $state -Force
    Write-PilotLog "SUCCESS Python $version"
    exit 0
} catch {
    Write-PilotLog "FAIL $($_.Exception.Message)"
    exit 1
}
