<#
.SYNOPSIS
    Draws the Republic lectern textures (north / east / south, 128x128) and their CutoutComplex masks,
    in the style of Vanilla Factions Expanded - Classical (thick black silhouette, soft gradients, white marble).

.DESCRIPTION
    The lectern is modelled in 3D (cell units, z up, y towards the front) and projected like RimWorld's own
    buildings: the camera looks down at ~60 degrees above the horizon (estimated from the VFE Classical cement
    press: top circle ratio 0.86). On screen: x = u, y = v * sin(60) - z * cos(60), i.e. depths are shrunk to 0.87
    and heights to 0.5. The camera never turns: a rotated building is the same model turned (front towards
    the viewer for south, to the right for east, away for north; west is the east image mirrored by the game).
    Style (measured on VFEC textures): ~4 px black outline around the silhouette, thin inner lines, soft vertical
    gradients on faces, plain near-white stone (the eye goes to the desk, no relief at the foot), small gold and purple accents.
    Colour image: the structure is near-white so the stuff colour tints it; the scroll, the purple cloth and the
    gold trim keep their colour. Mask (_northm / _eastm / _southm): red = area tinted by the material, transparent =
    fixed colours. Drawn at 4x and reduced for clean edges.
    ASCII only on purpose (Windows PowerShell 5.1). Writes into Textures\Things\Building\RepublicLectern.
#>
[CmdletBinding()]
param(
    [string]$OutDir = '',
    [double]$Elevation = 60,
    [double]$ModelScale = 0.92,
    [double]$OutlinePx = 4,
    [double]$EmblemThick = 0.032,      # height of the Republic tokens above the desk (cell units)
    [double]$EmblemOutlinePx = 1.4,    # dark outline around each token
    [double]$ShadowDx = 1.6,           # cast shadow offset in final pixels (light from the front-left)
    [double]$ShadowDy = -0.9,
    [int]$ShadowAlpha = 110
)

$ErrorActionPreference = 'Stop'
if (-not $OutDir) { $OutDir = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'Textures\Things\Building\RepublicLectern' }
Add-Type -AssemblyName System.Drawing

$S = 4; $N = 128
$sinE = [Math]::Sin($Elevation * [Math]::PI / 180); $cosE = [Math]::Cos($Elevation * [Math]::PI / 180)
function C($r, $g, $b, $a = 255) { [System.Drawing.Color]::FromArgb($a, $r, $g, $b) }

$ink     = C 14 10 8
$stone   = C 240 238 232   # near-white marble, tinted by the material
$stoneSh = C 222 220 214
$stoneJ  = C 196 194 188   # brick joints
$top     = C 250 248 243
$gold    = C 220 176 74
$purple  = C 122 62 150
$paper   = C 246 238 212
$roll    = C 226 208 162
$text    = C 184 162 134

# ---------------- 3D model (cell units: x right, y front, z up) ----------------
$faces = New-Object System.Collections.ArrayList
# Faces added while CurGroup is set form one loose object: before its first face is painted, the renderer draws
# the group's cast shadow on what lies under it, then a thin dark outline around the whole group.
$script:CurGroup = $null

function Add-Face($pts, $hint, $col, $tint, $thin = $null) {
    $a = $pts[0]; $b = $pts[1]; $c = $pts[2]
    $u = @(($b[0] - $a[0]), ($b[1] - $a[1]), ($b[2] - $a[2])); $v = @(($c[0] - $a[0]), ($c[1] - $a[1]), ($c[2] - $a[2]))
    $n = @((($u[1] * $v[2]) - ($u[2] * $v[1])), (($u[2] * $v[0]) - ($u[0] * $v[2])), (($u[0] * $v[1]) - ($u[1] * $v[0])))
    $len = [Math]::Sqrt($n[0] * $n[0] + $n[1] * $n[1] + $n[2] * $n[2]); if ($len -eq 0) { return }
    $n = @(($n[0] / $len), ($n[1] / $len), ($n[2] / $len))
    if (($n[0] * $hint[0] + $n[1] * $hint[1] + $n[2] * $hint[2]) -lt 0) { $n = @((-$n[0]), (-$n[1]), (-$n[2])) }
    if ($null -eq $thin) { $thin = -not $tint }
    [void]$faces.Add(@{ P = $pts; N = $n; Col = $col; Tint = $tint; Thin = $thin; Group = $script:CurGroup })
}
function Add-Box([double]$x0, [double]$x1, [double]$y0, [double]$y1, [double]$z0, [double]$z1, $col, $tint) {
    Add-Face @(@($x0, $y0, $z1), @($x1, $y0, $z1), @($x1, $y1, $z1), @($x0, $y1, $z1)) @(0, 0, 1) $col $tint
    Add-Face @(@($x0, $y1, $z0), @($x1, $y1, $z0), @($x1, $y1, $z1), @($x0, $y1, $z1)) @(0, 1, 0) $col $tint
    Add-Face @(@($x0, $y0, $z0), @($x1, $y0, $z0), @($x1, $y0, $z1), @($x0, $y0, $z1)) @(0, -1, 0) $col $tint
    Add-Face @(@($x0, $y0, $z0), @($x0, $y1, $z0), @($x0, $y1, $z1), @($x0, $y0, $z1)) @(-1, 0, 0) $col $tint
    Add-Face @(@($x1, $y0, $z0), @($x1, $y1, $z0), @($x1, $y1, $z1), @($x1, $y0, $z1)) @(1, 0, 0) $col $tint
}

# Reading desk plane: high at the back, low at the front.
$yBack = -0.17; $yFront = 0.21; $zBack = 1.00; $zFront = 0.84; $thick = 0.055; $dw = 0.27
function DeskZ($y) { $zBack + ($zFront - $zBack) * (($y - $yBack) / ($yFront - $yBack)) }
function Add-DeskBox([double]$x0, [double]$x1, [double]$y0, [double]$y1, [double]$h, $col) {
    $z0a = DeskZ $y0; $z0b = DeskZ $y1
    Add-Face @(@($x0, $y0, ($z0a + $h)), @($x1, $y0, ($z0a + $h)), @($x1, $y1, ($z0b + $h)), @($x0, $y1, ($z0b + $h))) @(0, 0, 1) $col $false
    Add-Face @(@($x0, $y1, $z0b), @($x1, $y1, $z0b), @($x1, $y1, ($z0b + $h)), @($x0, $y1, ($z0b + $h))) @(0, 1, 0) $col $false
    Add-Face @(@($x0, $y0, $z0a), @($x1, $y0, $z0a), @($x1, $y0, ($z0a + $h)), @($x0, $y0, ($z0a + $h))) @(0, -1, 0) $col $false
    Add-Face @(@($x0, $y0, $z0a), @($x0, $y1, $z0b), @($x0, $y1, ($z0b + $h)), @($x0, $y0, ($z0a + $h))) @(-1, 0, 0) $col $false
    Add-Face @(@($x1, $y0, $z0a), @($x1, $y1, $z0b), @($x1, $y1, ($z0b + $h)), @($x1, $y0, ($z0a + $h))) @(1, 0, 0) $col $false
}
function Add-DeskQuad([double]$x0, [double]$x1, [double]$y0, [double]$y1, [double]$lift, $col) {
    Add-Face @(@($x0, $y0, ((DeskZ $y0) + $lift)), @($x1, $y0, ((DeskZ $y0) + $lift)), @($x1, $y1, ((DeskZ $y1) + $lift)), @($x0, $y1, ((DeskZ $y1) + $lift))) @(0, 0, 1) $col $false
}
# Thin quad on a front-facing plane (y = const): brick joints and trims.
function Add-FrontQuad([double]$x0, [double]$x1, [double]$y, [double]$z0, [double]$z1, $col, $tint) {
    Add-Face @(@($x0, $y, $z0), @($x1, $y, $z0), @($x1, $y, $z1), @($x0, $y, $z1)) @(0, 1, 0) $col $tint $true
}

# Plinth (two steps) and column
Add-Box -0.29 0.29 -0.24 0.24 0.00 0.05 $stoneSh $true
Add-Box -0.24 0.24 -0.19 0.19 0.05 0.10 $stone $true
Add-Box -0.15 0.15 -0.11 0.11 0.10 0.74 $stone $true
# Gold band at the foot of the column and gold medallion with a purple heart
Add-FrontQuad -0.15 0.15 0.1115 0.10 0.125 $gold $false
$disc = @(); for ($i = 0; $i -lt 24; $i++) { $t = $i * 2 * [Math]::PI / 24; $disc += , @((0.06 * [Math]::Cos($t)), 0.1125, (0.43 + 0.06 * [Math]::Sin($t))) }
Add-Face $disc @(0, 1, 0) $gold $false
$disc2 = @(); for ($i = 0; $i -lt 20; $i++) { $t = $i * 2 * [Math]::PI / 20; $disc2 += , @((0.028 * [Math]::Cos($t)), 0.1135, (0.43 + 0.028 * [Math]::Sin($t))) }
Add-Face $disc2 @(0, 1, 0) $purple $false
# Gold band under the desk
Add-FrontQuad -0.15 0.15 0.1115 0.70 0.72 $gold $false
# The same two gold bands on the back (north view) and on the sides (east view; west is its mirror)
foreach ($zb in @(@(0.10, 0.125), @(0.70, 0.72))) {
    Add-Face @(@(-0.15, -0.1115, $zb[0]), @(0.15, -0.1115, $zb[0]), @(0.15, -0.1115, $zb[1]), @(-0.15, -0.1115, $zb[1])) @(0, -1, 0) $gold $false $true
    Add-Face @(@(0.1515, -0.11, $zb[0]), @(0.1515, 0.11, $zb[0]), @(0.1515, 0.11, $zb[1]), @(0.1515, -0.11, $zb[1])) @(1, 0, 0) $gold $false $true
    Add-Face @(@(-0.1515, -0.11, $zb[0]), @(-0.1515, 0.11, $zb[0]), @(-0.1515, 0.11, $zb[1]), @(-0.1515, -0.11, $zb[1])) @(-1, 0, 0) $gold $false $true
}

# Desk slab: sides, back, front, top
Add-Face @(@(-$dw, $yBack, $zBack), @(-$dw, $yFront, $zFront), @(-$dw, $yFront, ($zFront - $thick)), @(-$dw, $yBack, ($zBack - $thick))) @(-1, 0, 0) $stoneSh $true
Add-Face @(@($dw, $yBack, $zBack), @($dw, $yFront, $zFront), @($dw, $yFront, ($zFront - $thick)), @($dw, $yBack, ($zBack - $thick))) @(1, 0, 0) $stoneSh $true
Add-Face @(@(-$dw, $yBack, $zBack), @($dw, $yBack, $zBack), @($dw, $yBack, ($zBack - $thick)), @(-$dw, $yBack, ($zBack - $thick))) @(0, -1, 0) $stoneSh $true
Add-Face @(@(-$dw, $yFront, $zFront), @($dw, $yFront, $zFront), @($dw, $yFront, ($zFront - $thick)), @(-$dw, $yFront, ($zFront - $thick))) @(0, 1, 0) $stoneSh $true
Add-Face @(@(-$dw, $yBack, $zBack), @($dw, $yBack, $zBack), @($dw, $yFront, $zFront), @(-$dw, $yFront, $zFront)) @(0, 0, 1) $top $true

# Open scroll: sheet, two rolls, text lines
Add-DeskQuad -0.17 0.17 0.012 0.158 0.004 $paper
Add-DeskBox -0.215 -0.17 0.010 0.162 0.03 $roll
Add-DeskBox 0.17 0.215 0.010 0.162 0.03 $roll
$lineEnds = @{ 0.040 = 0.085; 0.082 = 0.105; 0.124 = 0.085 }   # first line as short as the third
foreach ($ly in 0.040, 0.082, 0.124) { Add-DeskQuad -0.125 $lineEnds[$ly] $ly ($ly + 0.012) 0.007 $text }

# The three Republic emblems on the upper part of the desk: West, Centre, East (left to right), in the colour of
# their faction (VFEC colorSpectrum: western 0.79/0.30/0.30, central 0.39/0.48/0.38, eastern 0.34/0.39/0.76,
# lightened a little to read at this size). Own pictograms: flat portico, pediment, dome.
# Each emblem is a loose token lying on the desk: its parts are extruded $EmblemThick above the desk plane,
# visible side walls in a darker shade first, then all the top caps (coplanar, so parts join cleanly).
$script:EmblemParts = $null
function Add-DeskPoly($pts2, $lift, $col) {
    if ($null -ne $script:EmblemParts) { [void]$script:EmblemParts.Add(@{ P = $pts2; Col = $col }); return }
    $p3 = @(); foreach ($q in $pts2) { $p3 += , @($q[0], $q[1], ((DeskZ $q[1]) + $lift)) }
    Add-Face $p3 @(0, 0, 1) $col $false
}
function Add-Extruded($parts, [double]$h) {
    foreach ($part in $parts) {
        $p = $part.P; $n = $p.Count; $area = 0.0
        for ($i = 0; $i -lt $n; $i++) { $a = $p[$i]; $b = $p[($i + 1) % $n]; $area += $a[0] * $b[1] - $b[0] * $a[1] }
        $sg = if ($area -ge 0) { 1 } else { -1 }
        $wc = C ([int]($part.Col.R * 0.62)) ([int]($part.Col.G * 0.62)) ([int]($part.Col.B * 0.62))
        for ($i = 0; $i -lt $n; $i++) {
            $a = $p[$i]; $b = $p[($i + 1) % $n]
            $za = DeskZ $a[1]; $zb = DeskZ $b[1]
            $hint = @(($sg * ($b[1] - $a[1])), ($sg * -($b[0] - $a[0])), 0)
            Add-Face @(@($a[0], $a[1], $za), @($b[0], $b[1], $zb), @($b[0], $b[1], ($zb + $h)), @($a[0], $a[1], ($za + $h))) $hint $wc $false $true
        }
    }
    foreach ($part in $parts) {
        $p3 = @(); foreach ($q in $part.P) { $p3 += , @($q[0], $q[1], ((DeskZ $q[1]) + $h)) }
        Add-Face $p3 @(0, 0, 1) $part.Col $false
    }
}
function Add-Emblem([double]$cx, $col, [string]$kind) {
    $hw = 0.066; $yb = -0.038; $hh = 0.122; $lift = $EmblemThick
    $script:CurGroup = "emblem_$kind"; $script:EmblemParts = New-Object System.Collections.ArrayList
    $dark = C ([int]($col.R * 0.78)) ([int]($col.G * 0.78)) ([int]($col.B * 0.78))
    function Pt([double]$a, [double]$b) { , @(($cx + $a * $hw), ($yb - $b * $hh)) }
    Add-DeskPoly @((Pt -1 0), (Pt 1 0), (Pt 1 0.13), (Pt -1 0.13)) $lift $col                      # base
    $cols = if ($kind -eq 'east') { @(-0.72, -0.24, 0.24, 0.72) } else { @(-0.62, 0.0, 0.62) }
    $cw = if ($kind -eq 'east') { 0.17 } else { 0.21 }
    $top = if ($kind -eq 'east') { 0.50 } else { 0.66 }                                             # the east portico is lower: more room for the dome
    foreach ($a in $cols) { Add-DeskPoly @((Pt ($a - $cw) 0.13), (Pt ($a + $cw) 0.13), (Pt ($a + $cw) $top), (Pt ($a - $cw) $top)) $lift $dark }
    $eb = if ($kind -eq 'east') { 0.60 } else { 0.78 }
    Add-DeskPoly @((Pt -1 $top), (Pt 1 $top), (Pt 1 $eb), (Pt -1 $eb)) $lift $col                  # entablature
    if ($kind -eq 'central') { Add-DeskPoly @((Pt -1 0.78), (Pt 1 0.78), (Pt 0 1.0)) $lift $col }  # pediment
    if ($kind -eq 'east') {                                                                         # tall dome on a darker rim
        $light = C ([Math]::Min(255, [int]($col.R * 1.16))) ([Math]::Min(255, [int]($col.G * 1.16))) ([Math]::Min(255, [int]($col.B * 1.16)))
        $dome = @((Pt -0.94 0.66), (Pt 0.94 0.66))
        for ($k = 1; $k -le 10; $k++) { $t = $k * [Math]::PI / 11; $dome += , (Pt (0.94 * [Math]::Cos($t)) (0.66 + 0.34 * [Math]::Sin($t))) }
        [array]::Reverse($dome)
        Add-DeskPoly $dome $lift $light
        Add-DeskPoly @((Pt -0.94 $eb), (Pt 0.94 $eb), (Pt 0.94 0.66), (Pt -0.94 0.66)) $lift $dark   # rim
    }
    $parts = $script:EmblemParts; $script:EmblemParts = $null
    Add-Extruded $parts $lift
    $script:CurGroup = $null
}
Add-Emblem -0.185 (C 214 84 84) 'west'
Add-Emblem 0.0 (C 118 148 114) 'central'
Add-Emblem 0.185 (C 100 116 214) 'east'

# Purple runner over the front edge (swallow-tailed), with a gold stripe
Add-DeskQuad -0.055 0.055 0.158 $yFront 0.009 $purple
$zf = $zFront + 0.009; $yf = $yFront + 0.009
Add-Face @(@(-0.055, $yf, $zf), @(0.055, $yf, $zf), @(0.055, $yf, 0.745), @(0.0, $yf, 0.70), @(-0.055, $yf, 0.745)) @(0, 1, 0) $purple $false
Add-Face @(@(-0.055, ($yf + 0.002), 0.79), @(0.055, ($yf + 0.002), 0.79), @(0.055, ($yf + 0.002), 0.775), @(-0.055, ($yf + 0.002), 0.775)) @(0, 1, 0) $gold $false

# ---------------- Canvas helpers ----------------
function New-Canvas {
    $c = New-Object PSObject -Property @{
        Col = New-Object System.Drawing.Bitmap ($N * $S), ($N * $S)
        Msk = New-Object System.Drawing.Bitmap ($N * $S), ($N * $S)
    }
    $c | Add-Member -NotePropertyName GC -NotePropertyValue ([System.Drawing.Graphics]::FromImage($c.Col))
    $c | Add-Member -NotePropertyName GM -NotePropertyValue ([System.Drawing.Graphics]::FromImage($c.Msk))
    foreach ($gg in @($c.GC, $c.GM)) { $gg.SmoothingMode = 'AntiAlias'; $gg.ScaleTransform($S, $S) }
    $c.GM.CompositingMode = 'SourceCopy'
    $c
}
# Pass 1: the black silhouette (every face, expanded by half the outline width).
function Silhouette($c, $pts) {
    $br = New-Object System.Drawing.SolidBrush $ink
    $c.GC.FillPolygon($br, $pts); $br.Dispose()
    $pen = New-Object System.Drawing.Pen $ink, ([single]$OutlinePx); $pen.LineJoin = 'Round'
    $c.GC.DrawPolygon($pen, $pts); $pen.Dispose()
}
# Pass 2: the face, with a soft vertical gradient and a thin inner line.
function Face($c, $pts, $col1, $col2, $tinted, $thin) {
    $minY = 1e9; $maxY = -1e9; foreach ($p in $pts) { if ($p.Y -lt $minY) { $minY = $p.Y }; if ($p.Y -gt $maxY) { $maxY = $p.Y } }
    if (($maxY - $minY) -gt 1) {
        $rect = New-Object System.Drawing.RectangleF 0, ([single]$minY), 1, ([single]($maxY - $minY))
        $br = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, $col1, $col2, 90
    } else { $br = New-Object System.Drawing.SolidBrush $col1 }
    $c.GC.FillPolygon($br, $pts); $br.Dispose()
    $mc = if ($tinted) { C 255 0 0 } else { C 0 0 0 0 }
    $bm = New-Object System.Drawing.SolidBrush $mc
    $c.GM.FillPolygon($bm, $pts); $bm.Dispose()
    $w = if ($thin) { 0.8 } else { 1.2 }
    $alpha = if ($thin) { 170 } else { 230 }
    $lc = if ($thin) { C ([int]($col1.R * 0.5)) ([int]($col1.G * 0.5)) ([int]($col1.B * 0.5)) $alpha } else { C 30 22 18 $alpha }
    $pen = New-Object System.Drawing.Pen $lc, $w; $pen.LineJoin = 'Round'
    $c.GC.DrawPolygon($pen, $pts); $pen.Dispose()
    $pm = New-Object System.Drawing.Pen (C 0 0 0 0), $w; $pm.LineJoin = 'Round'
    $c.GM.DrawPolygon($pm, $pts); $pm.Dispose()
}
# Under a loose object: its cast shadow (union of its faces, offset, semi-transparent; colour image only, the
# surface below keeps its mask so the shadow is tinted with it), then a thin dark outline around it.
function Group-Under($c, $polys) {
    $reg = New-Object System.Drawing.Region
    $reg.MakeEmpty()
    foreach ($a in $polys) {
        $gp = New-Object System.Drawing.Drawing2D.GraphicsPath
        $gp.AddPolygon([System.Drawing.PointF[]]$a); $reg.Union($gp); $gp.Dispose()
    }
    $m = New-Object System.Drawing.Drawing2D.Matrix
    $m.Translate([single]$ShadowDx, [single]$ShadowDy)
    $reg.Transform($m); $m.Dispose()
    $sb = New-Object System.Drawing.SolidBrush (C 40 28 20 $ShadowAlpha)
    $c.GC.FillRegion($sb, $reg); $sb.Dispose(); $reg.Dispose()
    $ib = New-Object System.Drawing.SolidBrush $ink
    $pen = New-Object System.Drawing.Pen $ink, ([single]$EmblemOutlinePx); $pen.LineJoin = 'Round'
    foreach ($a in $polys) { $c.GC.FillPolygon($ib, [System.Drawing.PointF[]]$a); $c.GC.DrawPolygon($pen, [System.Drawing.PointF[]]$a) }
    $ib.Dispose(); $pen.Dispose()
}
function Save-Canvas($c, $name) {
    foreach ($pair in @(@($c.Col, $name), @($c.Msk, ($name + 'm')))) {
        $small = New-Object System.Drawing.Bitmap $N, $N
        $gs = [System.Drawing.Graphics]::FromImage($small)
        $gs.InterpolationMode = 'HighQualityBicubic'; $gs.PixelOffsetMode = 'HighQuality'; $gs.CompositingMode = 'SourceCopy'
        $gs.DrawImage($pair[0], 0, 0, $N, $N); $gs.Dispose()
        $small.Save((Join-Path $OutDir ("RepublicLectern_" + $pair[1] + ".png")), [System.Drawing.Imaging.ImageFormat]::Png)
        $small.Dispose(); $pair[0].Dispose()
    }
    $c.GC.Dispose(); $c.GM.Dispose()
}

# Object frame -> view frame (u right, v towards the viewer, z up) for a given rotation.
function To-View($p, $view) {
    switch ($view) {
        'south' { return @($p[0], $p[1], $p[2]) }
        'north' { return @((-$p[0]), (-$p[1]), $p[2]) }
        'east'  { return @($p[1], $p[0], $p[2]) }
    }
}
$light = @(-0.35, 0.45, 0.82); $ll = [Math]::Sqrt($light[0] * $light[0] + $light[1] * $light[1] + $light[2] * $light[2])
function Shade($col, $f) {
    C ([Math]::Min(255, [int]($col.R * $f))) ([Math]::Min(255, [int]($col.G * $f))) ([Math]::Min(255, [int]($col.B * $f)))
}

function Render-View($view) {
    $drawn = @(); $minY = 1e9; $maxY = -1e9
    foreach ($f in $faces) {
        $nrm = To-View $f.N $view
        if (($nrm[1] * $cosE + $nrm[2] * $sinE) -le 0.001) { continue }
        $pts = @()
        foreach ($p in $f.P) {
            $q = To-View $p $view
            $sx = 64 + $q[0] * $N * $ModelScale
            $sy = ($q[1] * $sinE - $q[2] * $cosE) * $N * $ModelScale
            $pts += , @($sx, $sy)
            if ($sy -lt $minY) { $minY = $sy }; if ($sy -gt $maxY) { $maxY = $sy }
        }
        $dot = ($nrm[0] * $light[0] + $nrm[1] * $light[1] + $nrm[2] * $light[2]) / $ll
        $br = 0.70 + 0.34 * [Math]::Max(0, $dot)
        if (-not $f.Tint) { $br = 0.88 + 0.12 * $br }
        $drawn += , @{ Pts = $pts; C1 = (Shade $f.Col ($br * 1.04)); C2 = (Shade $f.Col ($br * 0.90)); Tint = $f.Tint; Thin = $f.Thin; Group = $f.Group }
    }
    $shift = 64 - ($minY + $maxY) / 2
    $c = New-Canvas
    $all = @()
    foreach ($d in $drawn) {
        $arr = @(); foreach ($pt in $d.Pts) { $arr += New-Object System.Drawing.PointF ([single]$pt[0]), ([single]($pt[1] + $shift)) }
        $all += , @{ A = $arr; D = $d }
    }
    foreach ($e in $all) { if (-not $e.D.Thin) { Silhouette $c $e.A } }
    $groupsDone = @{}
    foreach ($e in $all) {
        $g = $e.D.Group
        if ($g -and -not $groupsDone.ContainsKey($g)) {
            $groupsDone[$g] = $true
            Group-Under $c @($all | Where-Object { $_.D.Group -eq $g } | ForEach-Object { , $_.A })
        }
        Face $c $e.A $e.D.C1 $e.D.C2 $e.D.Tint $e.D.Thin
    }
    Save-Canvas $c $view
}

foreach ($v in 'south', 'north', 'east') { Render-View $v }
Write-Host "Written to: $OutDir (elevation $Elevation)"
