param([string]$Master,[string]$Candidate,[string]$OutputPath,[string]$Regions)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
try {
    $original = [Drawing.Bitmap]::new($Master)
    $draft = [Drawing.Bitmap]::new($Candidate)
    if ($original.Size -ne $draft.Size) { throw '尺寸不同，禁止拉伸或裁切' }
    $canvas = [Drawing.Graphics]::FromImage($draft)
    $canvas.CompositingMode = [Drawing.Drawing2D.CompositingMode]::SourceCopy
    foreach ($box in (ConvertFrom-Json -InputObject $Regions)) {
        $rect = [Drawing.Rectangle]::new($box[0],$box[1],$box[2],$box[3])
        $canvas.SetClip($rect)
        $canvas.DrawImageUnscaled($original,0,0)
    }
    $canvas.Dispose()
    $canvas = $null
    $stream = [IO.File]::Open($OutputPath,[IO.FileMode]::CreateNew)
    $draft.Save($stream,[Drawing.Imaging.ImageFormat]::Png)
} finally {
    foreach ($item in @($stream,$canvas,$draft,$original)) {
        if ($null -ne $item) { $item.Dispose() }
    }
}
