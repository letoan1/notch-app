<#
  Chụp notch và đảo (thu gọn, mở) ra PNG, như scripts/snapshots.sh bên Mac.
  Dùng thư mục dữ liệu tạm (ROOST_DATA_DIR), không đụng cài đặt thật.
  windows/scripts/snapshots.ps1 -Exe path\to\Roost.exe -Out snapshots
#>
param(
    [Parameter(Mandatory = $true)][string]$Exe,
    [string]$Out = "snapshots",
    [int]$WaitSeconds = 4
)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing, System.Windows.Forms

New-Item -ItemType Directory -Force -Path $Out | Out-Null
$Exe = (Resolve-Path $Exe).Path
$screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
Write-Host "Màn hình chính: $($screen.Width)x$($screen.Height)"

function Save-Region([string]$file, [int]$x, [int]$y, [int]$w, [int]$h) {
    $bmp = New-Object System.Drawing.Bitmap $w, $h
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($x, $y, 0, 0, (New-Object System.Drawing.Size $w, $h))
    $bmp.Save($file, [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $bmp.Dispose()
}

$cases = @(
    @{ Name = "notch-collapsed";  Args = @("--style", "notch") },
    @{ Name = "notch-expanded";   Args = @("--style", "notch", "--expanded") },
    @{ Name = "island-collapsed"; Args = @("--style", "island") },
    @{ Name = "island-expanded";  Args = @("--style", "island", "--expanded") },
    # Thử nghiệm: chỉ nền trong suốt theo alpha, không cắt vùng.
    @{ Name = "notch-expanded-alpha";    Args = @("--style", "notch", "--expanded", "--shape", "alpha") },
    # Kiểm tra: hình notch tô cam. Không thấy cam = Composition không vẽ, màu đen là nền cửa sổ.
    @{ Name = "notch-collapsed-debug";   Args = @("--style", "notch", "--debug-shape") },
    @{ Name = "notch-expanded-debug";    Args = @("--style", "notch", "--expanded", "--debug-shape") },
    @{ Name = "island-expanded-debug";   Args = @("--style", "island", "--expanded", "--debug-shape") }
)

foreach ($lang in @("vi", "en")) {
    foreach ($c in $cases) {
        $data = Join-Path ([System.IO.Path]::GetTempPath()) ("roost-snap-" + [guid]::NewGuid().ToString("N"))
        $env:ROOST_DATA_DIR = $data
        $argList = $c.Args + @("--lang", $lang, "--quit-after", ($WaitSeconds + 6))
        $p = Start-Process -FilePath $Exe -ArgumentList $argList -PassThru
        Start-Sleep -Seconds $WaitSeconds
        if ($p.HasExited) { Write-Warning "$($c.Name) ($lang): Roost thoát sớm, mã $($p.ExitCode)" }

        # Vùng giữa mép trên đủ chứa notch mở (620 DIP) ở tỉ lệ 150%.
        $w = [Math]::Min($screen.Width, 1000); $h = [Math]::Min($screen.Height, 320)
        $x = $screen.X + [int](($screen.Width - $w) / 2)
        $file = Join-Path $Out "$($c.Name)-$lang.png"
        Save-Region $file $x $screen.Y $w $h
        Write-Host "Đã chụp $file"

        if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
        $log = Join-Path $data "local\logs\roost.log"
        if (Test-Path $log) { Copy-Item $log (Join-Path $Out "$($c.Name)-$lang.log") }
        Remove-Item -Recurse -Force $data -ErrorAction SilentlyContinue
    }
}
Remove-Item Env:ROOST_DATA_DIR -ErrorAction SilentlyContinue
