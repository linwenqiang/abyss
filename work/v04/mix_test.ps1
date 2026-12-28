$ErrorActionPreference='Stop'
Add-Type -Path "$PSScriptRoot/CampMix.cs"
$keys='shot','wood','build','hurt','death','charge','blast','burst','ram','fin','bell','snap','expose','camp'
foreach($key in $keys) {
    $m=[CampMix]::new()
    $m.Load((Join-Path $PSScriptRoot 'samples'))
    $m.Cue($key)
    for($i=0;$i -lt 60;$i++) { $null=$m.Render() }
    if($m.Peak -lt 20 -or $m.Peak -gt 17200) {throw "Peak for $key"}
    Write-Output "$key peak=$($m.Peak)"
}
$track=[IO.Path]::GetTempFileName()
try {
    [IO.File]::WriteAllText($track,"camp`n")
    $m=[CampMix]::new()
    $m.Load((Join-Path $PSScriptRoot 'samples'))
    $m.Start($track,$true)
    Start-Sleep -Milliseconds 200
    if ($m.Peak -gt 1100) {throw 'unexpected camp level'}
    [IO.File]::AppendAllText($track,"build`n")
    Start-Sleep -Milliseconds 300
    if ($m.Peak -lt 1500) {throw 'build missed after EOF'}
    [IO.File]::AppendAllText($track,"burst`n")
    Start-Sleep -Milliseconds 300
    if ($m.Peak -lt 3400) {throw 'burst missed after EOF'}
    $m.Dispose()
    if($m.State -ne 'played' -or $m.Blocks -lt 6 -or $m.Peak -lt 100) {throw "Silent output failure $($m.State)"}
    Write-Output "PASS memory-only silent render peak=$($m.Peak) blocks=$($m.Blocks)"
} finally { [IO.File]::Delete($track) }
foreach($file in Get-ChildItem "$PSScriptRoot/samples/*.wav"){
    $m=[CampMix]::new()
    $m.Load((Join-Path $PSScriptRoot 'samples'))
    $key=$file.BaseName
    if($key -match '^hit|^(fin|injury|death|shot|snap|wood|bell|eel)b$'){continue}
    $m.Cue($key)
    1..80 | ForEach-Object { $null=$m.Render() }
    if($m.Peak -lt 50 -or $m.Peak -gt 17200){throw $key}
}
$m=[CampMix]::new()
$m.Load((Join-Path $PSScriptRoot 'samples'))
$m.Cue('camp')
1..30|ForEach-Object {$m.Cue('hurt')}
$m.Cue('charge')
$m.Cue('warning')
$m.Cue('injury')
$null=$m.Render()
if ($m.Hits -ne 1 -or $m.Warnings -ne 1 -or [Math]::Abs($m.MinimumGain-.63095734) -gt .00001){throw 'priority'}
$m.Cue('cancel')
$m.Cue('camp')
if (($m.Render()|Measure-Object -Maximum).Maximum -gt 90){throw 'restart tail'}
'PASS 30:1 priority -4dB reset and bank'
