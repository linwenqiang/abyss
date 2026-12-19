$ErrorActionPreference = 'Stop'

function Watch-AbyssSession($Client, $Signal, $Token) {
    # Keep the original process handle. Never look up a PID or enumerate other games.
    $null = $Client.Handle
    while (!$Client.WaitForExit(300)) {
        if (![IO.File]::Exists($Signal)) { continue }
        try {
            if ([IO.FileInfo]::new($Signal).Length -ne 32 -or
                [IO.File]::ReadAllText($Signal) -cne $Token) { continue }
        } catch [IO.IOException] { continue }
        if ($Client.HasExited) { return }
        try {
            $Client.Refresh()
            $null = $Client.CloseMainWindow()
        } catch [InvalidOperationException] {
            if ($Client.HasExited) { return }
        }
        if (!$Client.WaitForExit(6000) -and !$Client.HasExited) {
            try { $Client.Kill() }
            catch [InvalidOperationException] { if (!$Client.HasExited) { throw } }
            if (!$Client.WaitForExit(3000)) { throw 'Game still running' }
        }
        return
    }
}

function Start-AbyssSession {
    $game = 'E:\y3\games\2.0\game\Engine\Binaries\Win64\Game_x64h.exe'
    $dir = Join-Path $PSScriptRoot 'AbyssSandboxC2'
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
    $client = Start-Process -FilePath $game -WorkingDirectory ([IO.Path]::GetDirectoryName($game)) -ArgumentList $opts -PassThru
    try { Watch-AbyssSession $client $signal $token }
    finally {
        $client.Dispose()
        if ([IO.File]::Exists($signal)) { [IO.File]::Delete($signal) }
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    try { Start-AbyssSession }
    catch {
        Add-Type -AssemblyName System.Windows.Forms
        $null = [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'Abyss Sandbox C2')
        exit 1
    }
}
