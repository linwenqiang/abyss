$ErrorActionPreference='Stop'
$deadline=[DateTime]::UtcNow.AddSeconds(175)
$dir=$null
while([DateTime]::UtcNow -lt $deadline){
    if(Test-Path private/capture9643.log){ $dir=Get-Content private/capture9643.log -First 1; if($dir -and (Test-Path "$dir/90.session")){break} }
    Start-Sleep -Milliseconds 300
}
if(!$dir){throw 'Missing run'}
$session=Join-Path $dir '90.session'
if((Get-Content $session -Raw) -notmatch 'input=internal-scene-only'){throw 'No isolation'}
Add-Type -Path ./CampMix.cs
$stream=Join-Path $dir ('AbyssV02_90/maps/EntryMap/script/abyss_mix_'+('b'*32)+'.txt')
$m=[CampMix]::new()
$m.Start($stream,$true)
try {
    for($i=0;$i -lt 190;$i++){
        Start-Sleep -Milliseconds 1000
        if((Get-Content $session -Raw) -match 'closed=True'){break}
    }
} finally {$m.Dispose()}
if($m.State -ne 'played' -or $m.Blocks -lt 5000 -or $m.Peak -lt 1000){throw "$($m.State) $($m.Blocks) $($m.Peak)"}
"scene=$dir state=$($m.State) peakBeforeMute=$($m.Peak) silentBlocks=$($m.Blocks)"
