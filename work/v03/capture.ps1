# Only a verified, non-interactive private copy is eligible.
param([Parameter(Mandatory)][ValidatePattern('^[0-9]+$')][string]$Build)
$ErrorActionPreference='Stop'
$dir=Join-Path $PSScriptRoot "private/AbyssV03_$Build"
$manifest=Get-Content -LiteralPath "$PSScriptRoot/private/$Build.json" -Raw | ConvertFrom-Json
$log="$PSScriptRoot/private/$Build.session"
if(Test-Path -LiteralPath $log){throw 'A fresh private copy is required'}
foreach($path in $PSScriptRoot,"$PSScriptRoot/private",$dir){
    if((Get-Item -LiteralPath $path).Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)){throw 'Unexpected directory link'}
}
$mp=Join-Path $dir 'maps/EntryMap'
$gmp=Get-ChildItem -LiteralPath $mp -Filter '*.gmp'
if(@($gmp).Count -ne 1 -or (Get-FileHash -LiteralPath $gmp.FullName).Hash -ne $manifest.gmp){throw 'Build mismatch'}
if(Get-ChildItem -LiteralPath "$mp/script/.log" -Force){throw 'Not a fresh test copy'}
if($manifest.scene -notmatch '^d[1-6]\.lua$|^p1\.lua$'){throw 'No approved replay'}
foreach($entry in $manifest.scripts.PSObject.Properties){
    if((Get-FileHash -LiteralPath "$mp/script/$($entry.Name)").Hash -ne $entry.Value){throw 'Script mismatch'}
}
Add-Type -Path "$PSScriptRoot/../v02/Private30.cs"
$before=$env:__COMPAT_LAYER
try {
    $env:__COMPAT_LAYER='RunAsInvoker'
    [Private30]::Run($dir,$false)
} finally {
    $env:__COMPAT_LAYER=$before
}
