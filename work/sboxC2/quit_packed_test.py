from pathlib import Path
import subprocess,os,tempfile
w=Path(__file__).resolve().parent
text=(w/'Play.cmd').read_text(encoding='ascii')
launcher,session=[s.split(' -Command "',1)[1][:-1] for s in text.splitlines() if ' -Command "' in s]
ps=Path(os.environ['SystemRoot'])/'System32/WindowsPowerShell/v1.0/powershell.exe'
def run(cmd,env):
    subprocess.run([ps,'-NonInteractive','-NoProfile','-Command',cmd],env=env,cwd=w,check=True,timeout=10)
with tempfile.TemporaryDirectory(dir=w,prefix='test [a] & b ') as d:
    sc=Path(d)/'AbyssSandboxC2/maps/EntryMap/script'
    sc.mkdir(parents=True)
    (sc/'main.lua').touch()
    env=dict(os.environ,ABYSS_ROOT=d,ABYSS_CMD=str(Path(d)/'Play.cmd'))
    assert launcher.count('Start-Process')==session.count('Start-Process')==1
    run("function Test-Launch {param($FilePath,$ArgumentList,$WindowStyle,$Verb) if ($Verb -ne 'RunAs' -or $ArgumentList -ne 'session' -or $FilePath -cne $env:ABYSS_CMD) { throw 'launch' }}; "+launcher.replace('Start-Process','Test-Launch'),env)
    mock=(w/'quit_test.ps1').read_text(encoding='ascii').split('function Start-Process')[1].split('foreach ($mode')[0]
    preamble="""$lua = (Get-ChildItem "$HOME/.vscode/extensions/actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe" | Select-Object -First 1).FullName
$map=Join-Path $env:ABYSS_ROOT 'AbyssSandboxC2'
$sc=Join-Path $map 'maps/EntryMap/script'
function Test-Launch """+mock.replace('(Resolve-Path $map).Path','(Resolve-Path -LiteralPath $map).Path').replace('(Resolve-Path $signal).Path','$signal').replace('Set-Content $signal','Set-Content -LiteralPath $signal')
    check=session.replace('Start-Process','Test-Launch').split(' catch { Add-Type')[0]+' catch { throw }'
    run(preamble+"foreach ($mode in 'normal','hung','wrong') {"+check+"; if ($last.Closed -ne [int]($mode -ne 'wrong') -or $last.Killed -ne [int]($mode -eq 'hung')) {throw $mode}; Write-Output $mode }",env)
    assert not list(sc.glob('abyss_quit*'))
