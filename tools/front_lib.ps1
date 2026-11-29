# Shared helpers: build a "front of the boat" layer for a 48x48-frame sprite sheet.
# A pixel goes in front if it is one of $KeepHex colours (or an outline pixel 4-adjacent to one)
# AND, at the man's position (ox, oy relative to the boat centre), it lies over the boat at or
# below the boat's top edge in that column.
Add-Type -AssemblyName System.Drawing

function Get-BoatProfile([string]$BoatPath) {
  $b = New-Object System.Drawing.Bitmap $BoatPath
  $top = @{}
  for ($x = 0; $x -lt $b.Width; $x++) { for ($y = 0; $y -lt $b.Height; $y++) { if ($b.GetPixel($x, $y).A -gt 0) { $top[$x] = $y; break } } }
  $res = @{ top = $top; w = $b.Width; h = $b.Height }
  $b.Dispose(); return $res
}

function New-FrontLayer([string]$SheetPath, [string[]]$KeepHex, [int]$Ox, [int]$Oy, $Boat) {
  $src = New-Object System.Drawing.Bitmap $SheetPath
  $wid = $src.Width; $hei = $src.Height
  $out = New-Object System.Drawing.Bitmap $wid, $hei, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $hx = New-Object 'string[,]' $hei, $wid
  for ($y = 0; $y -lt $hei; $y++) { for ($x = 0; $x -lt $wid; $x++) {
    $c = $src.GetPixel($x, $y); $hx[$y, $x] = $(if ($c.A -eq 0) { '' } else { '{0:X2}{1:X2}{2:X2}' -f $c.R, $c.G, $c.B }) } }
  $bw = $Boat.w; $bh = $Boat.h
  for ($y = 0; $y -lt $hei; $y++) { for ($x = 0; $x -lt $wid; $x++) {
    $fx = $x % 48
    # boat-local position of this pixel
    $lx = $fx - 24 + $Ox; $ly = $y - 24 + $Oy
    $col = $lx + [int]($bw / 2)
    if ($col -lt 0 -or $col -ge $bw -or -not $Boat.top.ContainsKey($col)) { continue }
    $topLocal = $Boat.top[$col] - [int]($bh / 2)
    if ($ly -lt $topLocal) { continue }
    $px = $hx[$y, $x]; $take = $false
    if ($KeepHex -contains $px) { $take = $true }
    elseif ($px -eq '25131A') {
      $take = (($y -gt 0) -and ($KeepHex -contains $hx[($y - 1), $x])) -or
              (($y -lt $hei - 1) -and ($KeepHex -contains $hx[($y + 1), $x])) -or
              (($fx -gt 0) -and ($KeepHex -contains $hx[$y, ($x - 1)])) -or
              (($fx -lt 47) -and ($KeepHex -contains $hx[$y, ($x + 1)]))
    }
    if ($take) { $out.SetPixel($x, $y, $src.GetPixel($x, $y)) }
  } }
  $src.Dispose(); return $out
}
