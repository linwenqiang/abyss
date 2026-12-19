from pathlib import Path
import subprocess,os,tempfile
w=Path(__file__).resolve().parent
text=(w/'Play.cmd').read_text(encoding='ascii')
launcher,session=[s.split(' -Command "',1)[1][:-1] for s in text.splitlines() if ' -Command "' in s]
ps=Path(os.environ['SystemRoot'])/'System32/WindowsPowerShell/v1.0/powershell.exe'
def run(cmd,env):
    subprocess.run([ps,'-NonInteractive','-NoProfile','-Command',cmd],env=env,cwd=w,check=True,timeout=10)
with tempfile.TemporaryDirectory(dir=w,prefix='test [a] & b ') as d:
    sc=Path(d)/'AbyssSandboxC3/maps/EntryMap/script'
    sc.mkdir(parents=True)
    (sc/'main.lua').touch()
    env=dict(os.environ,ABYSS_ROOT=d,ABYSS_CMD=str(Path(d)/'Play.cmd'))
    assert launcher.count('Start-Process')==session.count('Start-Process')==1
    run("function Test-Launch {param($FilePath,$ArgumentList,$WindowStyle,$Verb) if ($Verb -ne 'RunAs' -or $ArgumentList -ne 'session' -or $FilePath -cne $env:ABYSS_CMD) { throw 'launch' }}; "+launcher.replace('Start-Process','Test-Launch'),env)
    tests=(w/'quit_test.ps1').read_text(encoding='ascii')
    mock='function Test-Launch {'+tests.split('function Test-Launch {',1)[1].split('Remove-Item -LiteralPath "$sc',1)[0]
    mock=mock.replace('(Resolve-Path $map).Path','(Resolve-Path -LiteralPath $map).Path').replace('(Resolve-Path $signal).Path','$signal')
    preamble="""$lua = (Get-ChildItem "$HOME/.vscode/extensions/actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe" | Select-Object -First 1).FullName
$map=Join-Path $env:ABYSS_ROOT 'AbyssSandboxC3'
$sc=Join-Path $map 'maps/EntryMap/script'
"""
    check=session.replace('Start-Process','Test-Launch').replace('if (![IO.File]::Exists($game))','if ($false)').split(' catch { Add-Type')[0]+' catch { throw }'
    assert check.endswith('; Start-AbyssSession } catch { throw }')
    run(preamble+check.replace('; Start-AbyssSession } catch { throw }','; '+mock+' } catch { throw }'),env)
    assert not list(sc.glob('abyss_quit*'))
