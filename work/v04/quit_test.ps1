$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$lua = (Get-ChildItem "$HOME/.vscode/extensions/actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe" | Select-Object -First 1).FullName
$root = 'stage/quit check ' + [guid]::NewGuid().ToString('N')
$map = "$root\AbyssV04_TEMPLATE"
$sc = "$map\maps\EntryMap\script"
$null=New-Item -ItemType Directory -Path $sc
Copy-Item src\quit.lua "$sc\main.lua"
(Get-Content -Raw QuitSession.ps1).Replace('if (![IO.File]::Exists($game))','if ($false)').Replace('Start-Process','Test-Launch') | Set-Content "$root\QuitSession.ps1" -Encoding ascii
. ".\$root\QuitSession.ps1"
function Test-Launch {
    param($FilePath,$WorkingDirectory,$ArgumentList,[switch]$PassThru)
    if (!$PassThru -or $ArgumentList -notmatch 'editor_map_path@([^,]+),.*lua_abyss_quit@([a-f0-9]{32}),') { throw 'args' }
    if ($Matches[1] -ne (Resolve-Path $map).Path) {throw 'map path'}
    $token=$Matches[2]
    $signal="$sc\abyss_quit_$token.txt"
    & $lua quit_test.lua src/quit.lua $sc $token
    if ($LASTEXITCODE -ne 0 -or [IO.File]::ReadAllText((Resolve-Path $signal).Path) -cne $token) { throw 'lua signal' }
    if ($mode -eq 'wrong') { Set-Content -LiteralPath $signal ('z'*32) -NoNewline -Encoding ascii }
    if ($mode -eq 'partial') { Set-Content -LiteralPath $signal $token.Substring(0,31) -NoNewline -Encoding ascii }
    if ($mode -eq 'launchFail') { throw 'launch failed' }
    $c=[pscustomobject]@{Handle=101;HasExited=$false;Closed=0;Killed=0;Ticks=0;Mode=$mode}
    $c | Add-Member ScriptMethod WaitForExit {param($ms)
        $this.Ticks++
        if ($ms -eq 300) {return $this.Ticks -ge 2}
        if ($this.Mode -eq 'race') { $this.HasExited=$true }
        return (($ms -eq 3000 -and $this.Mode -ne 'stuck') -or $this.Mode -eq 'normal')
    }
    $c | Add-Member ScriptMethod Refresh {}
    $c | Add-Member ScriptMethod CloseMainWindow {$this.Closed++}
    $c | Add-Member ScriptMethod Kill {$this.Killed++}
    $c | Add-Member ScriptMethod Dispose {$this.Handle=0}
    $script:last=$c
    return $c
}
foreach ($mode in 'normal','hung','wrong','partial','race','stuck','launchFail') {
    $script:last=$null
    $failed=$false
    try { Start-AbyssSession } catch {
        if ($_.Exception.Message -notin 'Game still running','launch failed') { throw }
        $failed=$true
    }
    if ($failed -ne ($mode -in 'stuck','launchFail')) {throw $mode}
    $confirmed=$mode -notin 'wrong','partial','launchFail'
    $forced=$mode -in 'hung','stuck'
    if ($mode -ne 'launchFail' -and (!$last -or $last.Handle -or $last.Closed -ne [int]$confirmed -or $last.Killed -ne [int]$forced)) {throw $mode}
    $file="$sc\.log\abyss_exit.log"
    $events=(Get-Content -LiteralPath $file) -replace '^\S+ ',''
    if (($events -contains 'CONFIRMED') -ne $confirmed -or ($events -contains 'TIMEOUT') -ne $forced -or ($events -contains 'ERROR') -ne $failed -or ($events -contains 'EXIT') -eq $failed) {throw "log $mode"}
    Remove-Item -LiteralPath $file
    if (Get-ChildItem -LiteralPath $sc -Filter 'abyss_quit*') {throw 'stale'}
    Write-Output "PASS $mode"
}
Write-AbyssEvent $sc 'NO_ACCESS'
Remove-Item -LiteralPath "$sc\main.lua","$root\QuitSession.ps1"
foreach ($folder in "$sc\.log",$sc,"$map\maps\EntryMap","$map\maps",$map,$root) {
    [IO.Directory]::Delete((Resolve-Path $folder).Path)
}
