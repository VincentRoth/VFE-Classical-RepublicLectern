<#
.SYNOPSIS
    Generates About\Preview.png (630x330) for a VFE Classical add-on of the Dibolic family:
    dark space and planet, the VFE Classical senator on the right, a small "VFE CLASSICAL" header,
    the mod name, a one-line subtitle and a small drawing that shows what the mod does.

.DESCRIPTION
    The same script is kept in each VFEClassical_* repository; the mod is picked from the folder name
    (or with -Mod). Reads the hero art of VFE Classical from the workshop (read-only).
    ASCII only on purpose (Windows PowerShell 5.1).
#>
[CmdletBinding()]
param(
    [string]$Mod  = '',
    [string]$Hero = 'C:\Program Files (x86)\Steam\steamapps\workshop\content\294100\2787850474\Textures\UI\HeroArt\NeronNeolithic.png',
    [string]$Out  = ''
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $Mod) { $Mod = (Split-Path -Leaf $root) -replace '^VFEClassical_', '' }
if (-not $Out) { $Out = Join-Path $root 'About\Preview.png' }

$defs = @{
    'PerkToggle'      = @{ Title = 'Senator Perk Toggle'; Sub = 'Switch senator perks on and off'; Motif = 'toggle' }
    'RepublicLectern' = @{ Title = 'Republic Lectern';    Sub = 'One hub for your Republics';      Motif = 'tabs' }
    'ThroughTheAges'  = @{ Title = 'Through the Ages';    Sub = 'Republics that follow your era';  Motif = 'eras' }
}
if (-not $defs.ContainsKey($Mod)) { throw "Unknown mod '$Mod' (expected: $($defs.Keys -join ', '))" }
$d = $defs[$Mod]

Add-Type -AssemblyName System.Drawing
$W = 630; $H = 330
$gold = [System.Drawing.Color]::FromArgb(235, 204, 160, 70)

function New-Color($a, $r, $g, $b) { [System.Drawing.Color]::FromArgb($a, $r, $g, $b) }

$bmp = New-Object System.Drawing.Bitmap $W, $H
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = 'AntiAlias'
$g.InterpolationMode = 'HighQualityBicubic'
$g.TextRenderingHint = 'AntiAlias'

# --- Space ------------------------------------------------------------------------------------------------
$bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush ((New-Object System.Drawing.Rectangle 0, 0, $W, $H)), (New-Color 255 5 7 18), (New-Color 255 26 18 36), 90
$g.FillRectangle($bg, 0, 0, $W, $H); $bg.Dispose()

$rng = New-Object System.Random 20261202
for ($i = 0; $i -lt 90; $i++) {
    $sx = $rng.Next(0, $W); $sy = $rng.Next(0, 230); $a = $rng.Next(70, 220); $r = $rng.Next(1, 3)
    $b = New-Object System.Drawing.SolidBrush (New-Color $a 255 255 245)
    $g.FillEllipse($b, $sx, $sy, $r, $r); $b.Dispose()
}

# Planet limb at the bottom, warm rim light.
$planet = New-Object System.Drawing.Drawing2D.GraphicsPath
$planet.AddEllipse(-160, 215, 950, 700)
$pgb = New-Object System.Drawing.Drawing2D.PathGradientBrush $planet
$pgb.CenterColor = New-Color 255 38 26 40
$pgb.SurroundColors = @((New-Color 255 16 12 26))
$pgb.FocusScales = New-Object System.Drawing.PointF 0.86, 0.86
$g.FillPath($pgb, $planet); $pgb.Dispose()
$rim = New-Object System.Drawing.Pen (New-Color 150 215 130 70), 2.5
$g.DrawPath($rim, $planet); $rim.Dispose()
$rim2 = New-Object System.Drawing.Pen (New-Color 55 215 130 70), 8
$g.DrawPath($rim2, $planet); $rim2.Dispose(); $planet.Dispose()

# --- Senator (right) --------------------------------------------------------------------------------------
$imgH = [System.Drawing.Image]::FromFile($Hero)
try {
    $scale = 0.64
    $hw = [int]($imgH.Width * $scale); $hh = [int]($imgH.Height * $scale)
    $g.DrawImage($imgH, (New-Object System.Drawing.Rectangle 300, (-10), $hw, $hh))
}
finally { $imgH.Dispose() }

# Darken the left so the text is always readable.
$shade = New-Object System.Drawing.Drawing2D.LinearGradientBrush ((New-Object System.Drawing.Rectangle 0, 0, 400, $H)), (New-Color 235 4 6 14), (New-Color 0 4 6 14), 0
$g.FillRectangle($shade, 0, 0, 400, $H); $shade.Dispose()

# --- Text -------------------------------------------------------------------------------------------------
$fontName = 'Arial Rounded MT Bold'
if (-not ((New-Object System.Drawing.Text.InstalledFontCollection).Families | Where-Object { $_.Name -eq $fontName })) { $fontName = 'Arial' }
$family = New-Object System.Drawing.FontFamily $fontName
$bold = [int][System.Drawing.FontStyle]::Bold

function Draw-Text($text, $size, $x, $y, $width, $color, $outlinePx) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $fmt = New-Object System.Drawing.StringFormat
    $path.AddString($text, $family, $bold, [single]$size, (New-Object System.Drawing.RectangleF $x, $y, $width, 200), $fmt)
    if ($outlinePx -gt 0) {
        $pen = New-Object System.Drawing.Pen (New-Color 220 0 0 0), ([single]$outlinePx)
        $pen.LineJoin = 'Round'
        $g.DrawPath($pen, $path); $pen.Dispose()
    }
    $br = New-Object System.Drawing.SolidBrush $color
    $g.FillPath($br, $path); $br.Dispose(); $path.Dispose()
}

$x0 = 34
# Header with a short gold rule.
$rule = New-Object System.Drawing.Pen $gold, 2
$g.DrawLine($rule, $x0, 40, $x0 + 26, 40)
Draw-Text 'VFE CLASSICAL' 13 ($x0 + 34) 30 260 $gold 0
# Title: as large as fits on at most two lines in 320 px.
$size = 40
$measure = [System.Drawing.Graphics]::FromImage((New-Object System.Drawing.Bitmap 1, 1))
$lines = 2
while ($size -gt 24) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddString($d.Title, $family, $bold, [single]$size, (New-Object System.Drawing.RectangleF 0, 0, 320, 400), (New-Object System.Drawing.StringFormat))
    $b = $path.GetBounds(); $path.Dispose()
    if ($b.Height -le ($size * 2.7) -and $b.Width -le 330) { break }
    $size -= 2
}
$measure.Dispose()
Draw-Text $d.Title $size $x0 58 330 ([System.Drawing.Color]::White) ($size / 6)
$titleBottom = 58 + $size * 2.6
$g.DrawLine($rule, $x0, [int]($titleBottom + 6), $x0 + 70, [int]($titleBottom + 6)); $rule.Dispose()
Draw-Text $d.Sub 15 $x0 ($titleBottom + 14) 330 (New-Color 235 220 216 205) 2

# --- Motif (bottom left) ----------------------------------------------------------------------------------
$my = 262
function Rounded($x, $y, $w, $h, $r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $p.AddArc($x, $y, $r, $r, 180, 90); $p.AddArc($x + $w - $r, $y, $r, $r, 270, 90)
    $p.AddArc($x + $w - $r, $y + $h - $r, $r, $r, 0, 90); $p.AddArc($x, $y + $h - $r, $r, $r, 90, 90)
    $p.CloseFigure(); return $p
}
function Fill-Path($p, $color) { $br = New-Object System.Drawing.SolidBrush $color; $g.FillPath($br, $p); $br.Dispose() }
function Stroke-Path($p, $color, $w) { $pen = New-Object System.Drawing.Pen $color, $w; $g.DrawPath($pen, $p); $pen.Dispose() }

switch ($d.Motif) {
    'toggle' {
        # Three perk switches: on, off, on.
        $states = @($true, $false, $true)
        for ($i = 0; $i -lt 3; $i++) {
            $px = $x0 + $i * 62
            $p = Rounded $px $my 48 24 24
            if ($states[$i]) { Fill-Path $p (New-Color 255 95 170 105) } else { Fill-Path $p (New-Color 255 70 70 80) }
            Stroke-Path $p (New-Color 200 0 0 0) 1.5
            $kx = if ($states[$i]) { $px + 26 } else { $px + 2 }
            $br = New-Object System.Drawing.SolidBrush (New-Color 255 245 242 235)
            $g.FillEllipse($br, $kx, $my + 2, 20, 20); $br.Dispose(); $p.Dispose()
        }
    }
    'tabs' {
        # The lectern itself (its south texture, tinted like marble), then a small window with three tabs.
        $texDir = Join-Path $root 'Textures\Things\Building\RepublicLectern'
        $wx = $x0
        if (Test-Path (Join-Path $texDir 'RepublicLectern_south.png')) {
            $tc = [System.Drawing.Bitmap]::FromFile((Join-Path $texDir 'RepublicLectern_south.png'))
            $tm = [System.Drawing.Bitmap]::FromFile((Join-Path $texDir 'RepublicLectern_southm.png'))
            $tinted = New-Object System.Drawing.Bitmap 128, 128
            $wood = @(226, 228, 238)   # marble
            for ($px = 0; $px -lt 128; $px++) { for ($py = 0; $py -lt 128; $py++) {
                $p = $tc.GetPixel($px, $py); $f = $tm.GetPixel($px, $py).A / 255.0
                $tinted.SetPixel($px, $py, [System.Drawing.Color]::FromArgb($p.A,
                    [int]($p.R * (1 - $f + $f * $wood[0] / 255)), [int]($p.G * (1 - $f + $f * $wood[1] / 255)), [int]($p.B * (1 - $f + $f * $wood[2] / 255))))
            } }
            $g.DrawImage($tinted, (New-Object System.Drawing.Rectangle ($x0 - 6), 214, 112, 112))
            $tc.Dispose(); $tm.Dispose(); $tinted.Dispose()
            $wx = $x0 + 112
        }
        $win = Rounded $wx ($my + 6) 140 40 6
        Fill-Path $win (New-Color 210 24 26 36); Stroke-Path $win $gold 1.5; $win.Dispose()
        for ($i = 0; $i -lt 3; $i++) {
            $tx = $wx + 8 + $i * 43
            $tab = Rounded $tx ($my - 6) 39 18 5
            if ($i -eq 0) { Fill-Path $tab $gold } else { Fill-Path $tab (New-Color 255 74 70 84) }
            $tab.Dispose()
        }
        for ($i = 0; $i -lt 3; $i++) {
            $br = New-Object System.Drawing.SolidBrush (New-Color 200 200 196 186)
            $g.FillRectangle($br, $wx + 12, $my + 16 + $i * 9, 90 - $i * 16, 3); $br.Dispose()
        }
    }
    'eras' {
        # Four ascending steps, the era ladder.
        for ($i = 0; $i -lt 4; $i++) {
            $sx = $x0 + $i * 40; $sh = 14 + $i * 11
            $p = Rounded $sx ($my + 44 - $sh) 34 $sh 5
            $a = 120 + $i * 45
            Fill-Path $p (New-Color 255 ([int](60 + $i * 38)) ([int](80 + $i * 30)) ([int](110 + $i * 22)))
            Stroke-Path $p (New-Color $a 204 160 70) 1.5; $p.Dispose()
        }
        $arrow = New-Object System.Drawing.Pen (New-Color 235 204 160 70), 2.5
        $arrow.EndCap = 'ArrowAnchor'
        $g.DrawLine($arrow, $x0 + 2, $my + 2, $x0 + 158, $my - 14); $arrow.Dispose()
    }
}

$g.Dispose()
$dir = Split-Path $Out -Parent
if (-not (Test-Path $dir)) { New-Item -ItemType Directory $dir | Out-Null }
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Host "Written: $Out"
