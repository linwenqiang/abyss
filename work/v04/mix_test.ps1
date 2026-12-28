$ErrorActionPreference='Stop'
Add-Type -Path "$PSScriptRoot/CampMix.cs"
$keys='shot','wood','build','hurt','death','charge','blast','burst','ram','fin','bell','snap','expose','camp'
foreach($key in $keys) {
    $m=[CampMix]::new()
    $m.Cue($key)
    for($i=0;$i -lt 60;$i++) { $null=$m.Render() }
    if($m.Peak -lt 20 -or $m.Peak -gt 10500) {throw "Peak for $key"}
    Write-Output "$key peak=$($m.Peak)"
}
$track=[IO.Path]::GetTempFileName()
try {
    [IO.File]::WriteAllText($track,"camp`n")
    $m=[CampMix]::new()
    $m.Start($track,$true)
    Start-Sleep -Milliseconds 200
    if ($m.Peak -gt 500) {throw 'unexpected camp level'}
    [IO.File]::AppendAllText($track,"build`n")
    Start-Sleep -Milliseconds 300
    if ($m.Peak -lt 1500) {throw 'build missed after EOF'}
    [IO.File]::AppendAllText($track,"burst`n")
    Start-Sleep -Milliseconds 300
    if ($m.Peak -lt 3400) {throw 'burst missed after EOF'}
    $m.Dispose()
    if($m.State -ne 'played' -or $m.Blocks -lt 6 -or $m.Peak -lt 100) {throw "Silent output failure $($m.State)"}
    Write-Output "PASS waveOut silent render peak=$($m.Peak) blocks=$($m.Blocks)"
} finally { [IO.File]::Delete($track) }
