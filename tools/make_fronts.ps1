# Writes the front-of-boat layers for Idle and Hook (fishing line + hook only), man at (Ox, Oy).
param([int]$Ox = 5, [int]$Oy = -16, [string]$OutDir)
. "$PSScriptRoot\front_lib.ps1"
$root = "C:\Users\PC\Godot\fishing-game"
$boat = Get-BoatProfile "$root\3 Objects\Boat.png"
$keep = @('A7ACBA', 'D01946')   # fishing line grey, hook red
foreach ($pair in @(@('SteamMan_fish.png', 'SteamMan_fish_front.png'), @('SteamMan_hook.png', 'SteamMan_hook_front.png'))) {
  $img = New-FrontLayer "$root\2 Character animation\$($pair[0])" $keep $Ox $Oy $boat
  $n = 0; for ($y = 0; $y -lt $img.Height; $y++) { for ($x = 0; $x -lt $img.Width; $x++) { if ($img.GetPixel($x, $y).A -gt 0) { $n++ } } }
  $img.Save("$OutDir\$($pair[1])", [System.Drawing.Imaging.ImageFormat]::Png); $img.Dispose()
  "$($pair[1]): $n pixels"
}
