$ErrorActionPreference = 'Stop'

function Write-AbyssEvent($LogPath, $EventName) {
    try {
        [IO.File]::AppendAllText($LogPath, ([DateTime]::UtcNow.ToString('o')+' '+$EventName+[Environment]::NewLine))
    } catch { return }
}

function Watch-AbyssSession($Client, $Signal, $Token, $LogPath) {
    # Keep the original process handle. Never look up a PID or enumerate other games.
    if (!$Client.Handle) { throw 'No session handle' }
    Write-AbyssEvent $LogPath 'WATCH'
    while (!$Client.WaitForExit(300)) {
        if (![IO.File]::Exists($Signal)) { continue }
        try {
            if ([IO.FileInfo]::new($Signal).Length -ne 32 -or
                [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($Signal)) -cne $Token) { continue }
        } catch [IO.IOException] { continue }
        if ($Client.HasExited) { return }
        Write-AbyssEvent $LogPath 'CONFIRMED'
        try {
            $Client.Refresh()
            $null = $Client.CloseMainWindow()
        } catch [InvalidOperationException] {
            if ($Client.HasExited) { return }
        }
        if (!$Client.WaitForExit(6000) -and !$Client.HasExited) {
            Write-AbyssEvent $LogPath 'TIMEOUT'
            try { $Client.Kill() }
            catch [InvalidOperationException] { if (!$Client.HasExited) { throw } }
            if (!$Client.WaitForExit(3000) -and !$Client.HasExited) { throw 'Game still running' }
        }
        return
    }
}

function Start-AbyssSession {
    $game = 'E:\y3\games\2.0\game\Engine\Binaries\Win64\Game_x64h.exe'
    $dir = Join-Path $PSScriptRoot 'AbyssV04_TEMPLATE'
    $scriptDir = Join-Path $dir 'maps\EntryMap\script'
    if ($dir -match '[,@]') { throw 'Extract to a folder without comma or @.' }
    if (![IO.File]::Exists($game)) { throw 'Y3 2.0 not found.' }
    if (![IO.File]::Exists((Join-Path $scriptDir 'main.lua'))) { throw 'Extract the entire ZIP first.' }
    $null = [IO.Directory]::CreateDirectory((Join-Path $scriptDir '.log'))
    $token = [Guid]::NewGuid().ToString('N')
    $signal = Join-Path $scriptDir "abyss_quit_$token.txt"
    if ([IO.File]::Exists($signal)) { throw 'Session already exists.' }
    $opts = '--dx11 --start=Python --python-args="type@editor_game,subtype@editor_game,editor_map_path@' + $dir +
        ',level_id@128806564327450019242886388006699687737,release@true,lua_abyss_quit@' + $token +
        ',lua_dummy@sp ce" --plugin-config=Plugins-PyQt'
    $logPath = Join-Path $scriptDir '.log\abyss_exit.log'
    $client = $null
    $mix = $null
    $track = Join-Path $scriptDir "abyss_mix_$token.txt"
    $source = Join-Path $PSScriptRoot 'CampMix.cs'
    try {
        $client = Start-Process -FilePath $game -WorkingDirectory ([IO.Path]::GetDirectoryName($game)) -ArgumentList $opts -PassThru
        if ([IO.File]::Exists($source)) {
            try {
                Add-Type -Path $source
                $mix = [CampMix]::new()
                $mix.Load((Join-Path $PSScriptRoot 'samples'))
                $mix.Start($track,($env:ABYSS_TEST_SILENT -eq '1'))
            } catch { Write-AbyssEvent $logPath 'MIX_UNAVAILABLE' }
        }
        Watch-AbyssSession $client $signal $token $logPath
        Write-AbyssEvent $logPath 'EXIT'
    }
    catch {
        Write-AbyssEvent $logPath 'ERROR'
        throw
    }
    finally {
        if ($mix) {
            $mix.Dispose()
            Write-AbyssEvent $logPath "MIX $($mix.State) blocks=$($mix.Blocks) peak=$($mix.Peak)"
        }
        if ($client) { $client.Dispose() }
        if ([IO.File]::Exists($track)) { [IO.File]::Delete($track) }
        if ([IO.File]::Exists($signal)) { [IO.File]::Delete($signal) }
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    Start-AbyssSession
}
