# Builds the "in front of the boat" layer for the Row sheet.
# Keeps, from row $FromRow down, the original pixels of the oar and the arm/hand holding it:
#   wood  #895A45, sleeve #FFD569, glove #D1851E
# plus original outline pixels (#25131A) that are 4-adjacent to those (this reproduces the
# artist's thin 1-px outline exactly). Vest/hat (#3D253B), shirt (#CAE6F5) and skin are dropped,
# so the torso stays behind the hull.
param([string]$SrcPath, [string]$DstPath, [int]$FromRow = 30)
Add-Type -AssemblyName System.Drawing
$src = New-Object System.Drawing.Bitmap $SrcPath
$W = $src.Width; $H = $src.Height
$out = New-Object System.Drawing.Bitmap $W, $H, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)

$keep = @('895A45', 'FFD569', 'D1851E')
$LINE = '25131A'
$hex = New-Object 'string[,]' $H, $W
for ($y = 0; $y -lt $H; $y++) { for ($x = 0; $x -lt $W; $x++) {
  $c = $src.GetPixel($x, $y)
  $hex[$y, $x] = $(if ($c.A -eq 0) { '' } else { '{0:X2}{1:X2}{2:X2}' -f $c.R, $c.G, $c.B }) } }

function IsKeep($yy, $xx) {
  if ($yy -lt 0 -or $yy -ge $H -or $xx -lt 0 -or $xx -ge $W) { return $false }
  # do not let a pixel see across into the next 48-px frame
  return ($keep -contains $hex[$yy, $xx])
}

$n = 0
for ($y = $FromRow; $y -lt $H; $y++) { for ($x = 0; $x -lt $W; $x++) {
  $px = $hex[$y, $x]; $take = $false   # (not $h: PowerShell names ignore case, $h would clobber $H)
  if ($keep -contains $px) { $take = $true }
  elseif ($px -eq $LINE) {
    $fx = $x % 48
    $take = (IsKeep ($y - 1) $x) -or (IsKeep ($y + 1) $x) -or
            (($fx -gt 0) -and (IsKeep $y ($x - 1))) -or (($fx -lt 47) -and (IsKeep $y ($x + 1)))
  }
  if ($take) { $out.SetPixel($x, $y, $src.GetPixel($x, $y)); $n++ }
} }
$src.Dispose()
$out.Save($DstPath, [System.Drawing.Imaging.ImageFormat]::Png); $out.Dispose()
"kept $n pixels from row $FromRow down"
