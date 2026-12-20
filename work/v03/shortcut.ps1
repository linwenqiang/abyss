param(
    [Parameter(Mandatory)][string]$Outputs,
    [Parameter(Mandatory)][ValidatePattern('^[0-9]+$')][string]$Build,
    [ValidatePattern('^[0-9]+$')][string]$PreviousBuild
)
$ErrorActionPreference='Stop'
$root=(Resolve-Path -LiteralPath $Outputs).Path
$dir=Join-Path $root "V0.3/Y3-Abyss-V03/Native-$Build"
$target=Join-Path $dir 'Play.cmd'
$engine='E:\y3\games\2.0\game\Engine\Binaries\Win64\Game_x64h.exe'
$path=Join-Path $root '开始试玩-V0.3防线与重建.lnk'
$entry=$path
if(Test-Path -LiteralPath $entry){
    if(!$PreviousBuild -or $PreviousBuild -eq $Build){throw 'Existing shortcut'}
    $backup=Join-Path $root "V0.3/开始试玩-防线与重建-$PreviousBuild.lnk"
    $path=Join-Path $dir '开始试玩.lnk'
    if((Test-Path -LiteralPath $backup) -or (Test-Path -LiteralPath $path)){throw 'Existing backup or candidate'}
}
$cmd=Get-Content -LiteralPath $target -Raw
$guard=Get-Content -LiteralPath "$PSScriptRoot/../v02/Private30.cs" -Raw
if(!$guard.Contains((Get-FileHash -LiteralPath $engine).Hash)){throw 'Unknown client'}
$template=Get-Content -LiteralPath "$PSScriptRoot/../v02/Play.cmd" -Raw
if($cmd.Trim().Replace([string][char]13,'') -cne $template.Replace('AbyssV02_TEMPLATE',"AbyssV03_$Build").Trim().Replace([string][char]13,'') -or !$cmd.Contains('__COMPAT_LAYER=RunAsInvoker')){throw 'Launcher mismatch'}
$map=Join-Path $dir "AbyssV03_$Build/maps/EntryMap"
$manifest=Get-Content -LiteralPath "$dir/build.json" -Raw | ConvertFrom-Json
$gmp=Get-ChildItem -LiteralPath $map -Filter '*.gmp'
if(@($gmp).Count -ne 1 -or (Get-FileHash -LiteralPath $gmp.FullName).Hash -ne $manifest.gmp){throw 'Map mismatch'}
foreach($p in $manifest.source.PSObject.Properties){
    if((Get-FileHash -LiteralPath "$map/script/$($p.Name)").Hash -ne $p.Value){throw $p.Name}
}
$shell=New-Object -ComObject WScript.Shell
$link=$shell.CreateShortcut($path)
$link.TargetPath=$target
$link.WorkingDirectory=$dir
$link.IconLocation="$engine,0"
$link.Description="V0.3 防线与重建 · $Build"
$link.WindowStyle=7
$link.Save()
$read=$shell.CreateShortcut($path)
if($read.TargetPath -ne $target -or $read.Arguments -or $read.WorkingDirectory -ne $dir -or
    $read.IconLocation -ne "$engine,0" -or ([BitConverter]::ToUInt32([IO.File]::ReadAllBytes($path),20) -band 0x2000)){
    throw 'Shortcut mismatch or elevation requested'
}
if($entry -ne $path){
    $old=$shell.CreateShortcut($entry)
    $previous=Join-Path $root "V0.3/Y3-Abyss-V03/Native-$PreviousBuild"
    if($old.TargetPath -ne (Join-Path $previous 'Play.cmd') -or $old.WorkingDirectory -ne $previous -or $old.Arguments){
        throw 'Unrecognized previous shortcut'
    }
    $expected=(Get-FileHash -LiteralPath $path).Hash
    [IO.File]::Replace($path,$entry,$backup)
    if((Get-FileHash -LiteralPath $entry).Hash -ne $expected){throw 'Updated shortcut mismatch'}
    $read=$shell.CreateShortcut($entry)
}
$read | Select-Object FullName,TargetPath,Arguments,WorkingDirectory,IconLocation,Description
