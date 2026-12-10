<#
  Đo CPU và RAM của Roost đang chạy lúc rảnh, so với ngưỡng (như scripts/perf-check.sh bên Mac).
  Chạy khi notch đang thu gọn và KHÔNG đụng chuột / bàn phím trong lúc đo.
  powershell -ExecutionPolicy Bypass -File perf-check.ps1 [-Samples 30]
#>
param(
    [int]$Samples = 30,
    [double]$MaxCpuPercent = 0.5,
    [int]$MaxRamMB = 120
)
$ErrorActionPreference = "Stop"

$proc = Get-Process -Name Roost -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $proc) { Write-Error "Roost chưa chạy. Mở Roost.exe rồi chạy lại." }

$cores = [Environment]::ProcessorCount
Write-Host "Đo $Samples giây, máy có $cores luồng CPU. Đừng đụng chuột..."
$counter = "\Process($($proc.ProcessName))\% Processor Time"
$values = (Get-Counter -Counter $counter -SampleInterval 1 -MaxSamples $Samples).CounterSamples |
    ForEach-Object { $_.CookedValue / $cores }

$avg = ($values | Measure-Object -Average).Average
$max = ($values | Measure-Object -Maximum).Maximum
$proc.Refresh()
$ramMB = [Math]::Round($proc.WorkingSet64 / 1MB)

$cpuOk = $avg -le $MaxCpuPercent
$ramOk = $ramMB -le $MaxRamMB
Write-Host ("CPU trung bình: {0:0.00}% (cao nhất {1:0.00}%), ngưỡng {2}%: {3}" -f $avg, $max, $MaxCpuPercent, ($(if ($cpuOk) { "ĐẠT" } else { "VƯỢT" })))
Write-Host ("RAM: {0} MB, ngưỡng {1} MB: {2}" -f $ramMB, $MaxRamMB, ($(if ($ramOk) { "ĐẠT" } else { "VƯỢT" })))
Write-Host ("Windows {0}, {1}" -f [Environment]::OSVersion.Version, $env:PROCESSOR_ARCHITECTURE)
if (-not ($cpuOk -and $ramOk)) { exit 1 }
