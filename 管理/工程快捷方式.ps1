$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$w=New-Object -ComObject WScript.Shell
Get-ChildItem -LiteralPath (Join-Path $root outputs) -Recurse -Filter '开始试玩*.lnk' | ForEach-Object {
    $link=$w.CreateShortcut($_.FullName)
    if ($link.Arguments -notmatch 'editor_map_path@(.+?)\\outputs\\([^,]+),') {throw $_.Name}
    $prev=$Matches[1]
    $target=Join-Path $root "outputs\$($Matches[2])"
    if (!(Test-Path -LiteralPath "$target\header.project") -or !(Test-Path -LiteralPath $link.TargetPath)) {throw $target}
    $argsNew=$link.Arguments.Replace($prev,$root)
    if ($argsNew -ne $link.Arguments) {
        $link.Arguments=$argsNew
        $link.Save()
    }
    if ($w.CreateShortcut($_.FullName).Arguments -cne $argsNew) {throw $_.Name}
    Write-Output "OK $($_.Name)"
}
