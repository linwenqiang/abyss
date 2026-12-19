from pathlib import Path
w=Path(__file__).parent
src=(w/'QuitSession.ps1').read_text(encoding='ascii').split('if ($MyInvocation')[0]
src=src.replace('$PSScriptRoot','$env:ABYSS_ROOT').replace('"abyss_quit_$token.txt"', "('abyss_quit_'+$token+'.txt')").replace('"',"' + [char]34 + '")
lines=[]
for line in src.splitlines():
    line=line.strip()
    if not line or line.startswith('#'):continue
    if lines and (lines[-1].endswith(('{','-or','+')) or line.startswith(('}', 'catch ', 'finally '))):
        lines[-1]+=' '+line
    else:lines.append(line)
cmd='; '.join(lines)+'; Start-AbyssSession'
assert '"' not in cmd and len(cmd)<7000
batch=r'''@echo off
setlocal DisableDelayedExpansion
set "ABYSS_ROOT=%~dp0"
set "ABYSS_CMD=%~f0"
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if "%~1"=="session" goto session
"%PS%" -NoLogo -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop'; Start-Process -FilePath $env:ABYSS_CMD -ArgumentList 'session' -WindowStyle Hidden -Verb RunAs"
if not errorlevel 1 exit /b 0
echo Unable to start the Y3 game session.
pause
exit /b 1
:session
"%PS%" -NoLogo -NoProfile -NonInteractive -Command "try { COMMAND } catch { Add-Type -AssemblyName System.Windows.Forms; $null=[System.Windows.Forms.MessageBox]::Show($_.Exception.Message,'Abyss Sandbox C2'); exit 1 }"
exit /b %errorlevel%
'''.replace('COMMAND',cmd)
(w/'Play.cmd').write_text(batch,encoding='ascii',newline='\r\n')
