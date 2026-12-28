# Render a deterministic cue sheet through the shipped synthesis path, with no device.
param([Parameter(Mandatory)][string]$Out)
$ErrorActionPreference='Stop'
Add-Type -Path "$PSScriptRoot/CampMix.cs"
$mix=[CampMix]::new()
$events=@{0='camp';150='wood';180='wood';215='build';260='shot';269='hurt';279='shot';288='hurt';298='shot';307='death';345='ram';384='blast';428='charge';473='burst';528='expose';563='snap';605='fin';645='bell'}
$bytes=720*480*2
$stream=[IO.BinaryWriter]::new([IO.File]::Create($Out))
try {
    $stream.Write([Text.Encoding]::ASCII.GetBytes('RIFF'))
    $stream.Write([int]($bytes+36))
    $stream.Write([Text.Encoding]::ASCII.GetBytes('WAVEfmt '))
    $stream.Write([int]16)
    $stream.Write([int16]1)
    $stream.Write([int16]1)
    $stream.Write([int]24000)
    $stream.Write([int]48000)
    $stream.Write([int16]2)
    $stream.Write([int16]16)
    $stream.Write([Text.Encoding]::ASCII.GetBytes('data'))
    $stream.Write([int]$bytes)
    $buf=[byte[]]::new(960)
    for($i=0;$i -lt 720;$i++){
        if ($events.ContainsKey($i)) { $mix.Cue($events[$i]) }
        $pcm=$mix.Render()
        [Buffer]::BlockCopy($pcm,0,$buf,0,960)
        $stream.Write($buf)
    }
    "peak=$($mix.Peak) duration=14.4s"
} finally { $stream.Dispose() }
