"""Build the authorized Native-9803. Smoke tests always run a new inactive-desktop copy."""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import uuid
from PIL import Image, ImageStat

import build
from evidence import sha
from verify_9201 import HERE, ROOT, shell
REPORT=ROOT/"outputs/V0.18/验真/9803"
VISION=HERE/"private/vision9803"

VERSION=Path('V0.18/Y3-Abyss-V018/Native-9803')
PROJECT='AbyssV018_9803'
SHORTCUT='开始试玩-V0.18建造师War3占格与稳模9803.lnk'
PS=[shell(),'-NoLogo','-NonInteractive','-NoProfile']
RELAY=r"""
function Write-AbyssLaunchRequest {
    param($FilePath,$WorkingDirectory,$ArgumentList,[switch]$PassThru)
    if (!$PassThru) { throw 'Session would not keep its game handle' }
    [IO.File]::WriteAllLines((Join-Path $PSScriptRoot 'launch.txt'),
        [string[]]@($FilePath,$WorkingDirectory,$ArgumentList,$env:__COMPAT_LAYER,$PWD.Path),
        [Text.UTF8Encoding]::new($false))
}
"""


def report_shortcut(base):
    result=subprocess.check_output([*PS,'-Command',r"""
$ErrorActionPreference = 'Stop'
$p = Join-Path (Get-Location) '开始试玩-V0.18建造师War3占格与稳模9803.lnk'
$l = (New-Object -ComObject WScript.Shell).CreateShortcut($p)
if (([BitConverter]::ToUInt32([IO.File]::ReadAllBytes($p),20) -band 0x2000) -or $l.Arguments) { throw 'Unexpected arguments or elevation' }
$l | Select-Object TargetPath,WorkingDirectory,IconLocation,WindowStyle,Description | ConvertTo-Json -Compress
"""],cwd=base,text=True,encoding='utf8')
    info=json.loads(result)
    assert Path(info['TargetPath'])==base/VERSION/'Play.cmd'
    assert Path(info['WorkingDirectory'])==base/VERSION
    assert info['IconLocation']==r'E:\y3\games\2.0\game\Engine\Binaries\Win64\Game_x64h.exe,0'
    assert info['WindowStyle']==7 and '9803' in info['Description']
    return info


def package(base,source):
    import gate_9803
    gate_9803.check()
    native=base/VERSION
    assert not (base/SHORTCUT).exists() and not native.exists()
    from soundbank import ensure_bank
    ensure_bank()
    scratch=HERE/'private'/('release_'+uuid.uuid4().hex)
    scratch.mkdir(parents=True)
    build.build(source,'9803',scratch=scratch)
    native.mkdir(parents=True)
    shutil.copytree(scratch/PROJECT,native/PROJECT)
    shutil.copyfile(HERE/'CampMix.cs',native/'CampMix.cs')
    manifest=json.loads((scratch/'9803.json').read_bytes())
    shutil.copytree(HERE/'samples',native/'samples')
    manifest['wav']={p.name:sha(p) for p in (native/'samples').glob('*.wav')}
    manifest['mix']=sha(native/'CampMix.cs')
    (native/'build.json').write_text(json.dumps(manifest,indent=2),'utf8')
    subprocess.run([*PS,'-File',HERE/'shortcut_9803.ps1','-Outputs',base,'-Build','9803'],cwd=ROOT,check=True)


def check(base):
    native=base/VERSION
    project=native/PROJECT
    assert not any(p.is_symlink() or p.is_junction() for p in [base,*native.parents,native,*native.rglob('*')])
    proof=json.loads((native/'build.json').read_bytes())
    assert proof['wav']=={p.name:sha(p) for p in (native/'samples').glob('*.wav')}=={p.name:sha(p) for p in (HERE/'samples').glob('*.wav')}
    assert proof['release']=='9803' and 'scene' not in proof and 'prefix' not in proof
    assert sha(native/'CampMix.cs')==proof['mix']==sha(HERE/'CampMix.cs')
    assert len(proof['textures'])==63
    mp=project/'maps/EntryMap'
    gmp,=mp.glob('*.gmp')
    assert gmp.stem=='128806564327450019242886388006699687737' and sha(gmp)==proof['gmp']
    assert proof['source']=={p.name:sha(p) for p in (HERE/'src').glob('*.lua')}
    assert proof['source']=={p.name:sha(p) for p in (mp/'script').glob('*.lua')}
    assert all(sha(project/p)==v for p,v in (proof['textures']|proof['monsters']).items())
    assert json.loads((project/'header.project').read_bytes())['project_name']=='AbyssV018'
    original=(HERE/'Play.cmd').read_text('ascii').replace('ABYSS_PWSH',str(shell()))
    assert (native/'Play.cmd').read_text('ascii').lower()==original.lower()
    launcher=(native/'QuitSession.ps1').read_text('utf8')
    assert launcher==(HERE/'QuitSession.ps1').read_text('utf8').replace('AbyssV04_TEMPLATE',PROJECT)
    info=report_shortcut(base)
    print('PASS verified',info,flush=True)
    return proof,info


def smoke(base,proof,info,dest,launcher_only=False):
    VISION.mkdir(parents=True,exist_ok=True)
    for name in ['Private30.cs','Window.cs','Probe.csproj']:
        text=(HERE.parent/'y3-vision'/name).read_text('utf8')
        from mix_guard import instrument
        from silent_guard import silent
        text=silent(name,instrument(VISION,name,text))
        (VISION/name).write_text(text.replace('wood=8 wave=1 prep=24','wood=8 ecology=').replace('prep=24','ecology').replace('9305','9803').replace('V0.13','V0.18').replace('V013','V018'),'utf8')
    subprocess.run(['dotnet','build','Probe.csproj','-c','Release','-o','bin/app','-p:NuGetAudit=false'],cwd=VISION,check=True)
    native=base/VERSION
    from private_run import private_run
    with private_run(smoke=True) as (folder, evidence_dir):
        print('Isolated launch copy',folder,flush=True)
        game=folder/PROJECT
        shutil.copytree(native/PROJECT,game,ignore=shutil.ignore_patterns('.log','abyss_quit_*.txt'))
        mp=game/'maps/EntryMap'
        (mp/'script/.log').mkdir()
        assert proof['source']=={p.name:sha(p) for p in (mp/'script').glob('*.lua')}
        assert all(sha(game/p)==v for p,v in (proof['textures']|proof['monsters']).items())
        shutil.copytree(native/'samples',folder/'samples')
        shutil.copyfile(native/'CampMix.cs',folder/'CampMix.cs')
        entry=folder/'Play.cmd'
        shutil.copyfile(native/'Play.cmd',entry)
        assert sha(entry)==sha(native/'Play.cmd')
        relay=folder/'QuitSession.ps1'
        script=(native/'QuitSession.ps1').read_text('utf8')
        assert script.count('Start-Process -FilePath')==1 and script.count('        Watch-AbyssSession')==1
        # This copy only records what would be passed to Start-Process. No direct game creation in the shell.
        script=script.replace('Start-Process -FilePath','Write-AbyssLaunchRequest -FilePath')
        script=script.replace('        if ([IO.File]::Exists($source))','        return\n        if ([IO.File]::Exists($source))')
        assert 'Start-Process' not in script
        relay.write_text(RELAY+script,encoding='utf8',newline='\n')
        mode='--check-9803' if launcher_only else '--launch-9803'
        from idle_y3 import wait_idle
        wait_idle()
        subprocess.run(['dotnet',VISION/'bin/app/Probe.dll',folder,proof['gmp'].upper(),mode,
                        sha(entry).upper(),sha(relay).upper()],cwd=ROOT,check=True)
        session=(folder/'9803.session').read_text('utf8')
        assert 'entry=Play.cmd' in session and 'PLAY Native-9803' in session
        if launcher_only:
            assert 'workWindows=0 empty=True closed=True' in session and 'pid=' not in session
            print('PASS launcher dry run, no Y3 started')
            return
        assert 'PLAY verified=Native-9803' in session
        assert 'input=internal-scene-only' in session and 'workWindows=0 empty=True closed=True' in session
        log=mp/'script/.log/lua_player01_test_account1.log'
        text=log.read_text('utf8')
        assert not re.search(r'\[\s*error\s*\]|FRAME_ERROR|HUD_ERROR|PANEL_ERROR|stack traceback:',text,re.I)
        assert 'AUDIO_OFF' in text and '[CombatSound]' not in text and 'PCM silent state=played' in session
        assert 'BOOT V0.18.2 · Native-9803' in text and 'READY round=1' in text and 'wood=8 ecology=' in text
        assert 'EDGE_SAMPLE' not in text and 'HALF_SCREEN' not in text,'Unexpected edge panning without input'
        rows=(folder/'window.csv').read_text().strip().splitlines()
        assert len(rows)>3 and all(row.endswith(',2560,1440') for row in rows)
        last=folder/f'p{int(rows[-1].split(",")[0]):03d}.png'
        with Image.open(last) as image:
            assert image.size==(2560,1440) and max(ImageStat.Stat(image).stddev)>8
        dest.mkdir(exist_ok=False,parents=True)
        for item in ('9803.session','window.csv'):
            shutil.copyfile(folder/item,dest/item)
        shutil.copyfile(last,dest/'启动窗口.png')
        shutil.copyfile(log,dest/'engine.log')
        record={'session':folder.name,'shortcut':info,'gmp':proof['gmp'],'commit':proof['commit'],
                'shortcut_sha256':sha(base/SHORTCUT),'cmd_sha256':sha(entry),
                'sessionScript_sha256':sha(native/'QuitSession.ps1'),'relay_sha256':sha(relay),
                'screenshot_sha256':sha(last),'firstWorld':'READY round=1','windowSample':last.name}
        (dest/'launch.json').write_text(json.dumps(record,indent=2,ensure_ascii=False),encoding='utf8')
        print('PASS fresh Native-9803, immutable project, private cmd and guarded Y3',dest)


if __name__=='__main__':
    if not __debug__:
        raise RuntimeError('Assertions must be enabled')
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--outputs',type=Path,default=ROOT.parent/'outputs')
    parser.add_argument('action',choices=('package','check','smoke','rehearse'))
    args=parser.parse_args()
    rehearsal=args.action=='rehearse'
    base=HERE/'private'/('trial_'+uuid.uuid4().hex) if rehearsal else ROOT/'outputs'
    if args.action in ('package','rehearse'):
        package(base,args.outputs.resolve())
    manifest,link=check(base)
    if args.action in ('smoke','rehearse'):
        smoke(base,manifest,link,base/'试启动' if rehearsal else REPORT/'启动复验')
