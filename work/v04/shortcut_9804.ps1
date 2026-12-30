param(
    [Parameter(Mandatory)][string]$Outputs,
    [Parameter(Mandatory)][ValidatePattern('^[0-9]+$')][string]$Build,
    [ValidatePattern('^[0-9]+$')][string]$PreviousBuild
)
$ErrorActionPreference='Stop'
$root=(Resolve-Path -LiteralPath $Outputs).Path
$version='V0.18'
$code='V018'
$title='建造师War3模型占位'
if($Build -eq '9901'){
    if($PreviousBuild){throw 'Candidate requires an independent shortcut'}
    $version='V0.19'
    $code='V019'
    $title='打击同步'
}
if($Build -eq '10006'){
    if($PreviousBuild){throw 'Candidate requires an independent shortcut'}
    $version='V0.21'
    $code='V021'
    $title='稳血稳字全景版'
}
if($Build -eq '10007'){
    if($PreviousBuild){throw 'Candidate requires an independent shortcut'}
    $version='V0.22'
    $code='V022'
    $title='流畅主角与灯鳗'
}
$dir=Join-Path $root "$version/Y3-Abyss-$code/Native-$Build"
$target=Join-Path $dir 'Play.cmd'
$engine='E:\y3\games\2.0\game\Engine\Binaries\Win64\Game_x64h.exe'
$path=Join-Path $root "开始试玩-$version$title$Build.lnk"
$entry=$path
if(Test-Path -LiteralPath $entry){
    if(!$PreviousBuild -or $PreviousBuild -eq $Build){throw 'Existing shortcut'}
    $history=Join-Path $root '历史试玩入口'
    [void][IO.Directory]::CreateDirectory($history)
    $backup=Join-Path $history "开始试玩-调试台与自由构筑-$PreviousBuild.lnk"
    $path=Join-Path $dir '开始试玩.lnk'
    if((Test-Path -LiteralPath $backup) -or (Test-Path -LiteralPath $path)){throw 'Existing backup or candidate'}
}
$guard=Get-Content -LiteralPath "$PSScriptRoot/../v02/Private30.cs" -Raw
if(!$guard.Contains((Get-FileHash -LiteralPath $engine).Hash)){throw 'Unknown client'}
$template=Get-Content -LiteralPath "$PSScriptRoot/Play.cmd" -Raw
if(!(Test-Path -LiteralPath $target)){
    $launcher=$template.Replace('ABYSS_PWSH',(Get-Command pwsh.exe).Source)
    [IO.File]::WriteAllText($target,$launcher.Replace("`r","").Replace("`n","`r`n"),[Text.Encoding]::ASCII)
}
$cmd=Get-Content -LiteralPath $target -Raw
if($cmd.Trim().Replace([string][char]13,'') -cne $template.Replace('ABYSS_PWSH',(Get-Command pwsh.exe).Source).Trim().Replace([string][char]13,'') -or !$cmd.Contains('__COMPAT_LAYER=RunAsInvoker')){throw 'Launcher mismatch'}
$watch=Get-Content -LiteralPath "$PSScriptRoot/QuitSession.ps1" -Raw
if(!(Test-Path -LiteralPath "$dir/QuitSession.ps1")){
    [IO.File]::WriteAllText("$dir/QuitSession.ps1",$watch.Replace('AbyssV04_TEMPLATE',"Abyss${code}_$Build"))
}
if((Get-Content -LiteralPath "$dir/QuitSession.ps1"  -Raw) -cne $watch.Replace('AbyssV04_TEMPLATE',"Abyss${code}_$Build")){throw 'Session mismatch'}
$map=Join-Path $dir "Abyss${code}_$Build/maps/EntryMap"
$manifest=Get-Content -LiteralPath "$dir/build.json" -Raw | ConvertFrom-Json
$gmp=Get-ChildItem -LiteralPath $map -Filter '*.gmp'
if(@($gmp).Count -ne 1 -or (Get-FileHash -LiteralPath $gmp.FullName).Hash -ne $manifest.gmp){throw 'Map mismatch'}
foreach($p in $manifest.source.PSObject.Properties){
    if((Get-FileHash -LiteralPath "$map/script/$($p.Name)").Hash -ne $p.Value){throw $p.Name}
}
foreach($p in @($manifest.textures.PSObject.Properties)+@($manifest.monsters.PSObject.Properties)){
    if((Get-FileHash -LiteralPath "$dir/Abyss${code}_$Build/$($p.Name)").Hash -ne $p.Value){throw $p.Name}
}
$shell=New-Object -ComObject WScript.Shell
$link=$shell.CreateShortcut($path)
$link.TargetPath=$target
$link.WorkingDirectory=$dir
$link.IconLocation="$engine,0"
$link.Description="$version $title · $Build"
$link.WindowStyle=7
$link.Save()
$read=$shell.CreateShortcut($path)
if($read.TargetPath -ne $target -or $read.Arguments -or $read.WorkingDirectory -ne $dir -or
    $read.IconLocation -ne "$engine,0" -or ([BitConverter]::ToUInt32([IO.File]::ReadAllBytes($path),20) -band 0x2000)){
    throw 'Shortcut mismatch or elevation requested'
}
if($entry -ne $path){
    $old=$shell.CreateShortcut($entry)
    $previous=Join-Path $root "V0.18/Y3-Abyss-V018/Native-$PreviousBuild"
    if($old.TargetPath -ne (Join-Path $previous 'Play.cmd') -or $old.WorkingDirectory -ne $previous -or $old.Arguments){
        throw 'Unrecognized previous shortcut'
    }
    $expected=(Get-FileHash -LiteralPath $path).Hash
    [IO.File]::Replace($path,$entry,$backup)
    if((Get-FileHash -LiteralPath $entry).Hash -ne $expected){throw 'Updated shortcut mismatch'}
    $read=$shell.CreateShortcut($entry)
}
$read | Select-Object FullName,TargetPath,Arguments,WorkingDirectory,IconLocation,Description
