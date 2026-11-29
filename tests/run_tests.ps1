# Runs every game test, then checks that Godot prints no errors or warnings for any
# script or scene (with the debugger on, like the editor does). An error or warning that
# Godot prints while a test runs is a problem too, even if every check passed.
#
# Usage (PowerShell):   & "C:\Users\PC\Godot\fishing-game\tests\run_tests.ps1"
#
# The tests never touch your real fish collection or your key settings: they use test files
# in user:// (test_*.cfg) instead, e.g.
# user://test_fish_collection.cfg and delete it afterwards.
param([string]$GodotExe = "C:\Program Files\Godot\Godot.exe.exe")

$projectDir = Split-Path $PSScriptRoot -Parent
$projectArg = "`"$projectDir`""
$tempDir = [System.IO.Path]::GetTempPath()
$outFile = Join-Path $tempDir "fishing_test_out.txt"
$errFile = Join-Path $tempDir "fishing_test_err.txt"
$noise = 'HRESULT|get_system_dir|Godot Engine|D3D12|^\s*$|GDScript backtrace|^\s+\[\d\]'
$problems = 0

foreach ($testName in 'test_world.gd', 'test_collection.gd', 'test_fishing.gd', 'test_standalone.gd', 'test_menu.gd', 'test_map.gd', 'test_moves.gd', 'test_timer.gd', 'test_maps.gd', 'test_progress.gd', 'test_settings.gd', 'test_round.gd', 'test_audio.gd', 'test_obstacles.gd', 'test_sfx.gd', 'test_credits.gd') {
	$testFile = Join-Path $PSScriptRoot $testName
	# Parse check first (a script error under --debug would wait forever in the debugger).
	Start-Process $GodotExe -ArgumentList @('--headless', '--path', $projectArg, '--check-only', '--script', "`"$testFile`"") `
		-NoNewWindow -Wait -RedirectStandardOutput $outFile -RedirectStandardError $errFile
	$parse = Get-Content $outFile, $errFile | Where-Object { $_ -match 'ERROR|Parse|SCRIPT' -and $_ -notmatch $noise }
	if ($parse) { "== $testName : SCRIPT ERROR"; $parse; $problems++; continue }
	# Fixed 60 fps so frame counts in the tests are real seconds.
	$proc = Start-Process $GodotExe -ArgumentList @('--headless', '--fixed-fps', '60', '--path', $projectArg, '--script', "`"$testFile`"") `
		-NoNewWindow -PassThru -RedirectStandardOutput $outFile -RedirectStandardError $errFile
	if (-not $proc.WaitForExit(420000)) { $proc.Kill(); "== $testName : TIMED OUT"; $problems++; continue }
	$lines = Get-Content $outFile
	$pass = @($lines | Where-Object { $_ -like 'PASS*' }).Count
	$fail = @($lines | Where-Object { $_ -like 'FAIL*' })
	# Errors and warnings Godot prints while the test runs (stderr) count as problems too.
	# The "   at: ..." line under each one is shown but not counted again.
	$errLines = @(Get-Content $errFile | Where-Object { $_ -notmatch $noise })
	$errCount = @($errLines | Where-Object { $_ -notmatch '^\s+at: ' }).Count
	"== $testName : $pass passed, $($fail.Count) failed" + $(if ($errCount) { ", $errCount error/warning line(s)" } else { "" })
	$fail
	$errLines | Select-Object -First 10
	$problems += $fail.Count + $errCount
}

"== Loading every script and scene with the debugger (prints any GDScript warning)"
$proc = Start-Process $GodotExe -ArgumentList @('--headless', '--debug', '--path', $projectArg, '--script', "`"$(Join-Path $PSScriptRoot 'load_all.gd')`"") `
	-NoNewWindow -PassThru -RedirectStandardOutput $outFile -RedirectStandardError $errFile
if (-not $proc.WaitForExit(120000)) { $proc.Kill(); "TIMED OUT"; $problems++ }
$extra = @(Get-Content $outFile, $errFile | Where-Object { $_ -notmatch "^--- loading|checked \d+ files|$noise" })
$extra
$problems += $extra.Count

"== Running every scene for 5 seconds with the debugger"
$scenes = Get-ChildItem $projectDir -Recurse -Filter *.tscn | Where-Object { $_.FullName -notmatch '\\\.godot\\' } |
	ForEach-Object { 'res://' + $_.FullName.Substring($projectDir.Length + 1).Replace('\', '/') }
foreach ($scene in $scenes) {
	$proc = Start-Process $GodotExe -ArgumentList @('--headless', '--debug', '--path', $projectArg, "`"$scene`"", '--quit-after', '300') `
		-NoNewWindow -PassThru -RedirectStandardOutput $outFile -RedirectStandardError $errFile
	if (-not $proc.WaitForExit(60000)) { $proc.Kill(); "$scene : TIMED OUT"; $problems++; continue }
	$out = @(Get-Content $outFile, $errFile | Where-Object { $_ -notmatch $noise })
	if ($out.Count) { "$scene :"; $out | Select-Object -Unique -First 6; $problems += $out.Count }
}
"$($scenes.Count) scenes checked."

$testSave = Join-Path $env:APPDATA "Godot\app_userdata\Fishing game\test_fish_collection.cfg"
if (Test-Path $testSave) { [System.IO.File]::Delete($testSave) }
if ($problems -eq 0) { "ALL GOOD: every test passed and Godot printed no errors or warnings." }
else { "$problems problem(s) found (see above)." }
