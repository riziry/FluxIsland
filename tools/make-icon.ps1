# Generates FluxIsland.ico (16-256 px, PNG-compressed entries); build.rs embeds it in the exe and the
# setup, and the Qt bridge uses it for the windows and the tray.
# The mark is the one in the README banner and the video (tools/media/stills.html, compose.html) and
# in Settings (qml/components/BrandMark.qml): a light screen, its top holding the island (a black
# pill) and the island's bubble. All in units of the icon's side s:
#     screen  inset 0.02, radius 0.225, white -> #e4e4e9 top to bottom, a #c9c9d1 edge
#     island  0.5 x 0.18 at y 0.12, its bubble (radius 0.068) 0.035 to its right, the pair centred
# At 32 px and below the shapes snap to whole pixels (and the island grows a little) to stay crisp.
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File tools\make-icon.ps1 [-Preview <png>]
param([string] $Preview)
Add-Type -AssemblyName System.Drawing
$out = Join-Path (Split-Path $PSScriptRoot -Parent) 'FluxIsland.ico'

function Hex([string]$h, [int]$a = 255) {
    [Drawing.Color]::FromArgb($a, [Convert]::ToInt32($h.Substring(1, 2), 16), [Convert]::ToInt32($h.Substring(3, 2), 16), [Convert]::ToInt32($h.Substring(5, 2), 16))
}

function RoundRect([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $p = New-Object Drawing.Drawing2D.GraphicsPath
    $d = [Math]::Min(2 * $r, [Math]::Min($w, $h))
    $p.AddArc($x, $y, $d, $d, 180, 90); $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90); $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure(); return $p
}

function Draw([int]$s) {
    $bmp = New-Object Drawing.Bitmap $s, $s, ([Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.PixelOffsetMode = 'HighQuality'; $g.CompositingQuality = 'HighQuality'
    $small = $s -le 32
    # the screen: its 1 px edge on half pixels at small sizes, so it's one crisp line
    $edgeW = [Math]::Max(1.0, $s * 0.012)
    $inset = if ($small) { 0.5 } else { $s * 0.02 + $edgeW / 2 }
    $side = $s - 2 * $inset
    $screen = RoundRect $inset $inset $side $side ($s * 0.225)
    $sky = New-Object Drawing.Drawing2D.LinearGradientBrush ([Drawing.PointF]::new(0, $inset)), ([Drawing.PointF]::new(0, $inset + $side)), (Hex '#ffffff'), (Hex '#e4e4e9')
    $g.FillPath($sky, $screen)
    $g.DrawPath((New-Object Drawing.Pen (Hex $(if ($small) { '#b9b9c2' } else { '#c9c9d1' })), $edgeW), $screen)
    # the island and its bubble, centred as a pair near the top
    if ($small) {
        $pw = [Math]::Round($s * 0.5); $ph = [Math]::Max(3, [Math]::Round($s * 0.2))
        $bd = [Math]::Max(2, [Math]::Round($s * 0.15)); $gap = [Math]::Max(1, [Math]::Round($s * 0.04))
        $py = [Math]::Max(2, [Math]::Round($s * 0.14))
        $px = [Math]::Floor(($s - ($pw + $gap + $bd)) / 2)
    } else {
        $pw = $s * 0.5; $ph = $s * 0.18; $bd = $s * 0.136; $gap = $s * 0.035; $py = $s * 0.12
        $px = ($s - ($pw + $gap + $bd)) / 2
    }
    $ink = New-Object Drawing.SolidBrush (Hex '#0b0b0d')
    $g.FillPath($ink, (RoundRect $px $py $pw $ph ($ph / 2)))
    $g.FillEllipse($ink, ($px + $pw + $gap), ($py + $ph / 2 - $bd / 2), $bd, $bd)
    $g.Dispose(); return $bmp
}

$sizes = 16, 20, 24, 32, 40, 48, 64, 128, 256
$pngs = foreach ($s in $sizes) { $b = Draw $s; $ms = New-Object IO.MemoryStream; $b.Save($ms, [Drawing.Imaging.ImageFormat]::Png); $b.Dispose(); , $ms.ToArray() }

$fs = [IO.File]::Create($out); $w = New-Object IO.BinaryWriter $fs
$w.Write([UInt16]0); $w.Write([UInt16]1); $w.Write([UInt16]$sizes.Count)
$off = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $s = $sizes[$i]; $d = if ($s -ge 256) { 0 } else { $s }
    $w.Write([byte]$d); $w.Write([byte]$d); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([UInt16]1); $w.Write([UInt16]32); $w.Write([UInt32]$pngs[$i].Length); $w.Write([UInt32]$off)
    $off += $pngs[$i].Length
}
foreach ($p in $pngs) { $w.Write($p) }
$w.Close()
"wrote $out"

if ($Preview) {
    # every size side by side at 1:1 on a dark and a light strip
    $W = [int](($sizes | Measure-Object -Sum).Sum + 12 * ($sizes.Count + 1)); $H = [int](2 * (256 + 24))
    $sheet = New-Object Drawing.Bitmap ([int]$W), ([int]$H)
    $sg = [Drawing.Graphics]::FromImage($sheet)
    $sg.FillRectangle((New-Object Drawing.SolidBrush (Hex '#1c1c22')), 0, 0, $W, $H / 2)
    $sg.FillRectangle((New-Object Drawing.SolidBrush (Hex '#f3f3f3')), 0, $H / 2, $W, $H / 2)
    foreach ($row in 0, 1) {
        $cx = 12
        foreach ($s in $sizes) { $b = Draw $s; $sg.DrawImage($b, $cx, $row * ($H / 2) + 12 + (256 - $s) / 2, $s, $s); $b.Dispose(); $cx += $s + 12 }
    }
    $sg.Dispose(); $sheet.Save($Preview); $sheet.Dispose()
    "preview $Preview"
}
