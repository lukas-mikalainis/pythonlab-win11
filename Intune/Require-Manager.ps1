# Intune additional requirement. Run as the signed-in user, x64, Integer equals 1.
$ErrorActionPreference = 'Stop'
try {
    $aliasPath = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pymanager.exe'
    if ([Environment]::Is64BitProcess -and ![Security.Principal.WindowsIdentity]::GetCurrent().IsSystem -and
        (Get-AppxPackage -Name PythonSoftwareFoundation.PythonManager -ErrorAction Stop) -and
        (Test-Path -LiteralPath $aliasPath -PathType Leaf)) {
        Write-Output 1
        exit 0
    }
    Write-Output 0
    exit 0
} catch {
    exit 1
}
