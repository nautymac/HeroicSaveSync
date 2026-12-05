#requires -Version 5.1
# Draws the Heroic Save Sync icon: blue tile + white cloud + sync arrows
#   powershell -ExecutionPolicy Bypass -File Make-Icon.ps1 [-Preview sheet.png]   ->  ..\HeroicSaveSync.ico
param([string]$Preview)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$ToolDir = Split-Path $PSScriptRoot -Parent
$IcoPath = Join-Path $ToolDir 'HeroicSaveSync.ico'

function New-RoundRect([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = 2 * $r
    $p.AddArc($x, $y, $d, $d, 180, 90)
    $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    return $p
}

# Arrow head (triangle) at angle $deg on the circle, pointing clockwise
function Add-ArrowHead($g, $brush, [float]$cx, [float]$cy, [float]$rad, [float]$deg, [float]$size) {
    $a = $deg * [Math]::PI / 180
    $px = $cx + $rad * [Math]::Cos($a); $py = $cy + $rad * [Math]::Sin($a)
    $tx = -[Math]::Sin($a); $ty = [Math]::Cos($a)          # clockwise tangent
    $nx = [Math]::Cos($a);  $ny = [Math]::Sin($a)          # outward normal
    $tip   = New-Object System.Drawing.PointF(($px + $tx * $size), ($py + $ty * $size))
    $left  = New-Object System.Drawing.PointF(($px + $nx * $size * 0.85 - $tx * $size * 0.15), ($py + $ny * $size * 0.85 - $ty * $size * 0.15))
    $right = New-Object System.Drawing.PointF(($px - $nx * $size * 0.85 - $tx * $size * 0.15), ($py - $ny * $size * 0.85 - $ty * $size * 0.15))
    $g.FillPolygon($brush, [System.Drawing.PointF[]]@($tip, $left, $right))
}

function New-IconBitmap([int]$s) {
    $bmp = New-Object System.Drawing.Bitmap($s, $s, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.PixelOffsetMode = 'HighQuality'; $g.Clear([System.Drawing.Color]::Transparent)
    $m = [float]($s * 0.04)

    # tile
    $tile = New-RoundRect $m $m ($s - 2 * $m) ($s - 2 * $m) ([float]($s * 0.22))
    $grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush((New-Object System.Drawing.PointF(0, 0)), (New-Object System.Drawing.PointF($s, $s)),
        [System.Drawing.Color]::FromArgb(255, 40, 140, 235), [System.Drawing.Color]::FromArgb(255, 10, 80, 170))
    $g.FillPath($grad, $tile)

    # cloud
    $cloud = New-Object System.Drawing.Drawing2D.GraphicsPath
    $cloud.FillMode = 'Winding'
    $u = [float]$s
    $cloud.AddEllipse($u * 0.15, $u * 0.44, $u * 0.30, $u * 0.30)   # left
    $cloud.AddEllipse($u * 0.29, $u * 0.22, $u * 0.42, $u * 0.42)   # middle (large)
    $cloud.AddEllipse($u * 0.54, $u * 0.38, $u * 0.32, $u * 0.32)   # right
    $cloud.AddPath((New-RoundRect ($u * 0.15) ($u * 0.52) ($u * 0.71) ($u * 0.22) ($u * 0.11)), $false)
    $white = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
    $g.FillPath($white, $cloud)

    # sync arrows (inside the cloud: two arcs + arrow heads)
    $blue = [System.Drawing.Color]::FromArgb(255, 15, 95, 190)
    $cx = $u * 0.50; $cy = $u * 0.555; $rad = $u * 0.125
    $pw = [float][Math]::Max(1.6, $u * 0.045)
    $pen = New-Object System.Drawing.Pen($blue, $pw)
    $pen.StartCap = 'Flat'; $pen.EndCap = 'Flat'
    $rect = New-Object System.Drawing.RectangleF(($cx - $rad), ($cy - $rad), (2 * $rad), (2 * $rad))
    $g.DrawArc($pen, $rect, 200, 125)
    $g.DrawArc($pen, $rect, 20, 125)
    $hb = New-Object System.Drawing.SolidBrush($blue)
    $head = [float][Math]::Max(2.2, $u * 0.075)
    Add-ArrowHead $g $hb $cx $cy $rad 325 $head
    Add-ArrowHead $g $hb $cx $cy $rad 145 $head

    $g.Dispose()
    return $bmp
}

$sizes = 256, 128, 64, 48, 40, 32, 24, 20, 16
$pngs = @()
foreach ($s in $sizes) {
    $bmp = New-IconBitmap $s
    $ms = New-Object IO.MemoryStream
    $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    $pngs += , $ms.ToArray()
}

# ICO file: header + directory entries + PNG data
$fs = [IO.File]::Create($IcoPath); $w = New-Object IO.BinaryWriter($fs)
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $s = $sizes[$i]; $b = if ($s -ge 256) { 0 } else { $s }
    $w.Write([byte]$b); $w.Write([byte]$b); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$pngs[$i].Length); $w.Write([uint32]$offset)
    $offset += $pngs[$i].Length
}
foreach ($p in $pngs) { $w.Write($p) }
$w.Close()
Write-Host "Icon written: $IcoPath"

if ($Preview) {
    # preview sheet at every size (light and dark background)
    $W = 0; foreach ($s in $sizes) { $W += $s + 16 }
    $H = 2 * (256 + 32)
    $sheet = New-Object System.Drawing.Bitmap($W, $H)
    $g = [System.Drawing.Graphics]::FromImage($sheet)
    $g.Clear([System.Drawing.Color]::White)
    $g.FillRectangle((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(32, 32, 32))), 0, 288, $W, 288)
    $x = 8
    foreach ($s in $sizes) {
        $b = New-IconBitmap $s
        $g.DrawImageUnscaled($b, $x, 16); $g.DrawImageUnscaled($b, $x, 288 + 16)
        $b.Dispose(); $x += $s + 16
    }
    $g.Dispose(); $sheet.Save($Preview); $sheet.Dispose()
}
