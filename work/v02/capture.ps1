param([ValidatePattern("^[0-9]+$")][string]$Build)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class TrialWindow {
[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h,IntPtr insert,int x,int y,int w,int height,int flags);
[DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h,ref System.Drawing.Point pt);
[DllImport("user32.dll")] public static extern bool GetCursorPos(out System.Drawing.Point pt);
[DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y);
[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h,int msg,int w,int l);
[DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr hwnd, out System.Drawing.Rectangle rc);
[DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hwnd,IntPtr hdc,uint flags);
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
}
'@ -ReferencedAssemblies System.Drawing.Primitives
[void][TrialWindow]::SetProcessDPIAware()

$game='E:\y3\games\2.0\game\Engine\Binaries\Win64\Game_x64h.exe'
$dir=(Resolve-Path "$PSScriptRoot/stage/AbyssV02_$Build").Path
if (Get-Process Game_x64h -ErrorAction SilentlyContinue) { throw 'Y3 already running' }
if (!(Test-Path "$dir/maps/EntryMap/script/field_hud.lua")) { throw 'Missing trial' }
$opts='--dx11 --start=Python --python-args="type@editor_game,subtype@editor_game,editor_map_path@'+$dir+',level_id@128806564327450019242886388006699687737,release@true,lua_dummy@sp ce" --plugin-config=Plugins-PyQt'
$psi=New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName=$game
$psi.Arguments=$opts
$psi.WorkingDirectory=[IO.Path]::GetDirectoryName($game)
$psi.UseShellExecute=$false
$psi.EnvironmentVariables['__COMPAT_LAYER']='RunAsInvoker'
$logs="$dir/maps/EntryMap/script/.log"
if(Get-ChildItem $logs -Filter '*.log'){throw 'Use a fresh build for each run'}
$proc=[Diagnostics.Process]::Start($psi)
$folder=New-Item -ItemType Directory "$PSScriptRoot/frames$Build" -Force
$logs="$dir/maps/EntryMap/script/.log"
function Save-ClientFrame([string]$name){
    $proc.Refresh()
    $hwnd=$proc.MainWindowHandle
    $r=[Drawing.Rectangle]::Empty
    if(!$hwnd -or ![TrialWindow]::GetClientRect($hwnd,[ref]$r) -or $r.Width -lt 700){throw 'Y3 window not ready'}
    $im=[Drawing.Bitmap]::new($r.Width,$r.Height)
    $g=[Drawing.Graphics]::FromImage($im)
    $dc=$g.GetHdc()
    $ok=[TrialWindow]::PrintWindow($hwnd,$dc,3)
    $g.ReleaseHdc($dc)
    if(!$ok){throw 'Y3 PrintWindow failed'}
    $im.Save("$folder/$name.png",[Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose()
    $im.Dispose()
    Write-Output "$name $r"
}
Write-Output "PID $($proc.Id) | $dir"
try {
    for($i=0;$i -lt 130;$i++){
        if($proc.HasExited){throw "Y3 exited $($proc.ExitCode)"}
        if(Get-ChildItem $logs -Filter '*.log' | Select-String -Pattern 'READY round=' -Quiet){break}
        Start-Sleep -Milliseconds 500
    }
    Start-Sleep -Seconds 2
    $proc.Refresh()
    $handle=$proc.MainWindowHandle
    if(!$handle){throw 'No client handle'}
    [void][TrialWindow]::SetWindowPos($handle,[IntPtr]::Zero,0,0,1672,941,6)
    Start-Sleep -Milliseconds 950
    Save-ClientFrame 'fold'
    [void][TrialWindow]::PostMessage($proc.MainWindowHandle,256,119,0x420001)
    Start-Sleep -Milliseconds 90
    [void][TrialWindow]::PostMessage($proc.MainWindowHandle,257,119,-1069416447)
    Start-Sleep -Milliseconds 1100
    Save-ClientFrame 'tune'
    if([TrialWindow]::GetForegroundWindow() -eq $handle) {
        $size=[Drawing.Rectangle]::Empty
        [void][TrialWindow]::GetClientRect($handle,[ref]$size)
        $s=[Math]::Min($size.Width/1672,$size.Height/941)
        $x=[int]($size.Width-492*$s)
        $y=[int](246*$s)
        $pt=[Drawing.Point]::new($x,$y)
        $old=[Drawing.Point]::Empty
        [void][TrialWindow]::GetCursorPos([ref]$old)
        [void][TrialWindow]::ClientToScreen($handle,[ref]$pt)
        [void][TrialWindow]::SetCursorPos($pt.X,$pt.Y)
        Start-Sleep -Milliseconds 160
        $pos=$x+65536*$y
        [void][TrialWindow]::PostMessage($handle,513,1,$pos)
        Start-Sleep -Milliseconds 90
        [void][TrialWindow]::PostMessage($handle,514,0,$pos)
        $now=[Drawing.Point]::Empty
        [void][TrialWindow]::GetCursorPos([ref]$now)
        if($now -eq $pt){[void][TrialWindow]::SetCursorPos($old.X,$old.Y)}
        Start-Sleep -Milliseconds 620
        Save-ClientFrame 'camera'
    }
} finally {
    if(!$proc.HasExited){[void]$proc.CloseMainWindow()
        if(!$proc.WaitForExit(4500)){
            $instance=Get-CimInstance Win32_Process -Filter "ProcessId=$($proc.Id)"
            if($instance.Name -eq 'Game_x64h.exe' -and $instance.CommandLine.Contains("editor_map_path@$dir,")){
                Stop-Process -InputObject $proc
            }
        }}
}
