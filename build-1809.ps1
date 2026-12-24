# Run from the root of the patched source tree:
#   powershell -ExecutionPolicy Bypass -File .\build-1809.ps1 -Official C:\pv-extracted
# -Official = folder holding the extracted files of the official 5.1.10 x64 installer.
param([Parameter(Mandatory)][string]$Official)
$ErrorActionPreference = 'Stop'
$publish = "$PWD\src\bin\win-x64\publish"

$projects = 'ProtonVPN.Client','ProtonVPN.Service','ProtonVPN.WireGuardService','ProtonVPN.Launcher',
            'ProtonVPN.TlsVerify','ProtonVPN.RestoreInternet','ProtonVPN.NrptWatchdog'
foreach ($name in $projects) {
    $proj = Get-ChildItem src -Recurse -Filter "$name.csproj" | Select-Object -First 1
    if (-not $proj) { throw "Project not found: $name" }
    dotnet publish $proj.FullName -c Release -r win-x64 -p:Platform=x64 --self-contained true -o $publish
    if ($LASTEXITCODE) { throw "Publish failed: $name" }
}

# Proton's build script downloads these from a private server, so take them from the official release.
$deps = @{
    ''          = 'proton_vpn_ipv6chaos.dll','proton_srp_cffi.dll','proton_vpn_binary_status.dll'
    'Resources' = 'ProtonVPN.IPFilter.dll','ProtonVPN.NetworkUtil.dll','ProtonVPN.InstallActions.dll',
                  'ProtonVPN.InstallActions.x86.dll','LocalAgent.dll'
}
foreach ($dir in $deps.Keys) {
    $dest = Join-Path $publish $dir
    New-Item -ItemType Directory -Force $dest | Out-Null
    foreach ($file in $deps[$dir]) {
        $src = Get-ChildItem $Official -Recurse -Filter $file | Select-Object -First 1
        if (-not $src) { throw "Missing from official files: $file" }
        Copy-Item $src.FullName $dest -Force
    }
}

# Unsigned local installer: drop the signing directives and set the real version.
$utf8 = New-Object Text.UTF8Encoding $true
foreach ($iss in 'Setup\SetupBase.iss','Setup\Setup.x64.iss') {
    $path = "$PWD\$iss"
    $text = [IO.File]::ReadAllText($path)
    $text = $text -replace '(?m)^SignTool=.*$', '' -replace '\bsignonce\b', ''
    $text = $text -replace '#define MyAppVersion "[^"]*"', '#define MyAppVersion "5.1.10"'
    [IO.File]::WriteAllText($path, $text, $utf8)
}
$env:BUILD_PATH = 'src/bin/win-x64/publish'
& "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe" Setup\Setup.x64.iss
if ($LASTEXITCODE) { throw 'Installer build failed' }
Write-Host 'Done. Installer is in Setup\Installers'
