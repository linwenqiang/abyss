$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$lua = (Get-ChildItem "$HOME/.vscode/extensions/actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe" | Select-Object -First 1).FullName
$root = 'quit check ' + [guid]::NewGuid().ToString('N')
$map = "$root\AbyssSandboxC2"
$sc = "$map\maps\EntryMap\script"
$null=New-Item -ItemType Directory -Path $sc
Copy-Item src\quit.lua "$sc\main.lua"
Copy-Item QuitSession.ps1 $root
. ".\$root\QuitSession.ps1"
function Start-Process {
    param($FilePath,$WorkingDirectory,$ArgumentList,[switch]$PassThru)
    if (!$PassThru -or $ArgumentList -notmatch 'editor_map_path@([^,]+),.*lua_abyss_quit@([a-f0-9]{32}),') { throw 'args' }
    if ($Matches[1] -ne (Resolve-Path $map).Path) {throw 'map path'}
    $token=$Matches[2]
    $signal="$sc\abyss_quit_$token.txt"
    & $lua quit_test.lua src/quit.lua $sc $token
    if ($LASTEXITCODE -ne 0 -or [IO.File]::ReadAllText((Resolve-Path $signal).Path) -cne $token) { throw 'lua signal' }
    if ($mode -eq 'wrong') { Set-Content $signal ('0'*32) -NoNewline -Encoding ascii }
    $c=[pscustomobject]@{Handle=101;HasExited=$false;Closed=0;Killed=0;Ticks=0;Mode=$mode}
    $c | Add-Member ScriptMethod WaitForExit {param($ms)
        $this.Ticks++
        if ($ms -eq 300) {return $this.Ticks -ge 2}
        return ($ms -eq 3000 -or $this.Mode -eq 'normal')
    }
    $c | Add-Member ScriptMethod Refresh {}
    $c | Add-Member ScriptMethod CloseMainWindow {$this.Closed++}
    $c | Add-Member ScriptMethod Kill {$this.Killed++}
    $c | Add-Member ScriptMethod Dispose {}
    $script:last=$c
    return $c
}
foreach ($mode in 'normal','hung','wrong') {
    Start-AbyssSession
    if ($last.Closed -ne [int]($mode -ne 'wrong') -or $last.Killed -ne [int]($mode -eq 'hung')) {throw $mode}
    if (Get-ChildItem "$sc\abyss_quit*") {throw 'stale'}
    Write-Output "PASS $mode"
}
Remove-Item -LiteralPath "$sc\main.lua","$root\QuitSession.ps1"
foreach ($folder in "$sc\.log",$sc,"$map\maps\EntryMap","$map\maps",$map,$root) {
    [IO.Directory]::Delete((Resolve-Path $folder).Path)
}
