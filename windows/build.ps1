<#
  Build bản Windows trên máy Windows (CI dùng .github/workflows/windows.yml).
  .\build.ps1 [-Arch x64|arm64] [-Run]
#>
param(
    [ValidateSet("x64", "arm64")][string]$Arch = $(if ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") { "arm64" } else { "x64" }),
    [switch]$Run
)
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

dotnet test tests/Roost.Tests/Roost.Tests.csproj -c Release
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$platform = if ($Arch -eq "arm64") { "ARM64" } else { "x64" }
$out = "out/Roost-win-$Arch"
dotnet publish src/Roost/Roost.csproj -c Release -r "win-$Arch" -p:Platform=$platform -o $out
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host "Xong: $out\Roost.exe"

if ($Run) { Start-Process "$out\Roost.exe" }
