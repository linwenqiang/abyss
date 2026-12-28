$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/../../../outputs").Path
$native=Join-Path $root 'V0.14-pipeline/Y3-Abyss-BoneWhale/Native-9501'
$target=(Resolve-Path "$native/Play.cmd").Path
$entry=Join-Path $root '开始试玩-寒渊骨鲸流水线靶场9501.lnk'
$engine='E:\y3\games\2.0\game\Engine\Binaries\Win64\Game_x64h.exe'
$project=Join-Path $native 'AbyssV014_9501/maps/EntryMap'
$proof=Get-Content "$native/build.json" -Raw | ConvertFrom-Json
if ((Get-FileHash (Get-ChildItem "$project/*.gmp").FullName).Hash -ne $proof.gmp) {throw 'GMP mismatch'}
$ws=New-Object -ComObject WScript.Shell
$link=$ws.CreateShortcut($entry)
$link.TargetPath=$target
$link.WorkingDirectory=$native
$link.IconLocation="$engine,0"
$link.WindowStyle=7
$link.Description='寒渊骨鲸 · 右键移动，空格攻击，R 重试'
$link.Save()
$r=$ws.CreateShortcut($entry)
if($r.TargetPath -ne $target -or $r.WorkingDirectory -ne $native -or $r.Arguments -or
   $r.IconLocation -ne "$engine,0" -or ([BitConverter]::ToUInt32([IO.File]::ReadAllBytes($entry),20) -band 0x2000)){
    throw 'Shortcut mismatch'
}
$r | Select-Object TargetPath,WorkingDirectory,IconLocation
