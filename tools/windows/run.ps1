# Builds the GMChromecast demo with Igor and runs its autotest (Igor config Autotest). Must run in the desktop session
# (see task.ps1). Usage: run.ps1 -Root <repo folder> -Work <scratch folder>
param([string]$Root = (Resolve-Path "$PSScriptRoot\..\..").Path, [string]$Work = 'C:\gmx\gmchromecast\work')
$ErrorActionPreference = 'Continue'
$proj = "$Root\source\GMChromecast_gml\GMChromecast.yyp"
$out = "$Work\out"
New-Item -ItemType Directory -Force $Work, $out | Out-Null
Get-ChildItem $out -File | Remove-Item -Force
$rtRoot = 'C:\ProgramData\GameMakerStudio2\Cache\runtimes'
$rt = (Get-ChildItem $rtRoot -Directory -Filter 'runtime-*' | Sort-Object { [version]($_.Name -replace 'runtime-', '') } -Descending | Select-Object -First 1).FullName
$igor = Join-Path $rt 'bin\igor\windows\x64\Igor.exe'
$runner = Join-Path $rt 'windows\x64\Runner.exe'
$uf = Get-ChildItem "$env:APPDATA\GameMakerStudio2" -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'licence.plist') } | Select-Object -First 1
"runtime: $rt"
# a stale Igor cache runs old GML: always start clean
Remove-Item -Recurse -Force "$Work\cache", "$Work\temp", "$Work\game.zip" -ErrorAction SilentlyContinue
$bin = "$Work\bin"
Remove-Item -Recurse -Force $bin -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $bin | Out-Null
Push-Location $Work
& $igor -j=8 "--project=$proj" "--rp=$rt" "--uf=$($uf.FullName)" "--cache=$Work\cache" "--temp=$Work\temp" "--of=$bin\game.win" "--tf=$Work\game.zip" --config=Autotest -r=VM -- windows PackageZip *> "$out\igor.log"
Pop-Location
if (-not (Test-Path "$Work\game.zip")) {
    'COMPILE FAILED'
    Select-String -Path "$out\igor.log" -Pattern 'error|Error' | ForEach-Object { $_.Line } | Select-Object -Unique -First 40
    Get-Content "$out\igor.log" -Tail 25
    exit 1
}
'build ok'
Expand-Archive "$Work\game.zip" -DestinationPath $bin -Force
Get-ChildItem $bin -Filter *.dll | ForEach-Object { "  bin: $($_.Name) $($_.Length)" }
$save = Join-Path $env:LOCALAPPDATA 'GMChromecast'
Get-ChildItem $save -Filter 'gmchromecast_autotest_*' -ErrorAction SilentlyContinue | Remove-Item -Force
$p = Start-Process -FilePath $runner -ArgumentList "-game `"$bin\data.win`" -debugoutput `"$out\runner.log`"" -WorkingDirectory $bin -PassThru
# the receiver page in a real browser, without a window: the test writes its address when it is ready
$edge = $null; $profile = "$Work\edge_gmchromecast"
for ($i = 0; $i -lt 2400 -and -not $p.HasExited; $i++) {
    Start-Sleep -Milliseconds 250
    if (Select-String -Quiet -Path "$out\runner.log" -Pattern 'ERROR in' -ErrorAction SilentlyContinue) { break }
    if (-not $edge -and (Test-Path "$save\gmchromecast_autotest_page.txt")) {
        Start-Sleep -Milliseconds 300
        $url = (Get-Content "$save\gmchromecast_autotest_page.txt" -Raw).Trim()
        if ($url -like 'http://127.0.0.1:*') {
            # MediaRouter off: Edge must not look for TVs in the network
            $edge = Start-Process "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe" -PassThru -ArgumentList '--headless=new', "--user-data-dir=$profile", '--no-first-run', '--disable-features=MediaRouter,DialMediaRouteProvider', '--window-size=1280,720', $url
            "browser: $url"
        }
    }
}
if (-not $p.HasExited) { $p.Kill(); 'TIMEOUT' }
Get-CimInstance Win32_Process -Filter "Name='msedge.exe'" | Where-Object { $_.CommandLine -like '*edge_gmchromecast*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
"exit code: $($p.ExitCode)"
Get-ChildItem $save -Filter 'gmchromecast_autotest_*' -ErrorAction SilentlyContinue | Copy-Item -Destination $out
if (Test-Path "$out\gmchromecast_autotest_log.txt") { Get-Content "$out\gmchromecast_autotest_log.txt" } else { 'NO gmchromecast_autotest_log.txt' }
Select-String -Path "$out\runner.log" -Pattern 'ERROR|exception|Exception|not found|failed to load' | ForEach-Object { $_.Line } | Select-Object -First 30
