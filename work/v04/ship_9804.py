"""Build the authorized Native-9804. Smoke tests always run a new inactive-desktop copy."""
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
def configure(tag):
    global TAG, LABEL, CODE, REPORT, VISION, VERSION, PROJECT, SHORTCUT, BOOT
    assert tag in ('9804','9901','10006','10007')
    TAG=tag
    LABEL,title,BOOT=('V0.19','打击同步','V0.19') if tag=='9901' else ('V0.18','建造师War3模型占位','V0.18.3')
    if tag=='10006':LABEL,title,BOOT='V0.21','稳血稳字全景版','V0.21'
    if tag=='10007':LABEL,title,BOOT='V0.22','流畅主角与灯鳗','V0.22'
    CODE=LABEL.replace('.','')
    REPORT=ROOT/f'outputs/{LABEL}/验真/{TAG}'
    VISION=HERE/f'private/vision{TAG}'
    VERSION=Path(f'{LABEL}/Y3-Abyss-{CODE}/Native-{TAG}')
    PROJECT=f'Abyss{CODE}_{TAG}'
    SHORTCUT=f'开始试玩-{LABEL}{title}{TAG}.lnk'


configure('9804')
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
$p = Join-Path (Get-Location) 'SHORTCUT_FILE'
$l = (New-Object -ComObject WScript.Shell).CreateShortcut($p)
if (([BitConverter]::ToUInt32([IO.File]::ReadAllBytes($p),20) -band 0x2000) -or $l.Arguments) { throw 'Unexpected arguments or elevation' }
$l | Select-Object TargetPath,WorkingDirectory,IconLocation,WindowStyle,Description | ConvertTo-Json -Compress
""".replace("SHORTCUT_FILE",SHORTCUT)],cwd=base,text=True,encoding='utf8')
    info=json.loads(result)
    assert Path(info['TargetPath'])==base/VERSION/'Play.cmd'
    assert Path(info['WorkingDirectory'])==base/VERSION
    assert info['IconLocation']==r'E:\y3\games\2.0\game\Engine\Binaries\Win64\Game_x64h.exe,0'
    assert info['WindowStyle']==7 and TAG in info['Description']
    return info


def package(base,source,scratch=None):
    import gate_9804
    if TAG in ('10006','10007'):
        checks=json.loads((REPORT/'offline/checks.json').read_bytes())
        assert len(checks)==23 and not any(checks.values())
        assert gate_9804.inputs()==json.loads((REPORT/'offline/inputs.json').read_bytes())
        assert not subprocess.check_output(['git','status','--porcelain','--','src'],cwd=HERE)
    elif TAG=='9804':
        gate_9804.check()
    else:
        from candidate_9901 import gate
        gate(REPORT)
    native=base/VERSION
    assert not (base/SHORTCUT).exists() and not native.exists()
    from soundbank import ensure_bank
    ensure_bank()
    if scratch is None:
        scratch=HERE/'private'/('release_'+uuid.uuid4().hex)
        scratch.mkdir(parents=True)
    build.build(source,TAG,scratch=scratch)
    native.mkdir(parents=True)
    if TAG=='9901':
        from candidate_9901 import documents
        for path in documents:
            (native/path).parent.mkdir(parents=True,exist_ok=True)
            shutil.copyfile(ROOT/path,native/path)
    shutil.copytree(scratch/PROJECT,native/PROJECT)
    shutil.copyfile(HERE/'CampMix.cs',native/'CampMix.cs')
    manifest=json.loads((scratch/f'{TAG}.json').read_bytes())
    shutil.copytree(HERE/'samples',native/'samples')
    manifest['wav']={p.name:sha(p) for p in (native/'samples').glob('*.wav')}
    manifest['mix']=sha(native/'CampMix.cs')
    (native/'build.json').write_text(json.dumps(manifest,indent=2),'utf8')
    subprocess.run([*PS,'-File',HERE/'shortcut_9804.ps1','-Outputs',base,'-Build',TAG],cwd=ROOT,check=True)


def check(base):
    native=base/VERSION
    project=native/PROJECT
    assert not any(p.is_symlink() or p.is_junction() for p in [base,*native.parents,native,*native.rglob('*')])
    proof=json.loads((native/'build.json').read_bytes())
    assert proof['wav']=={p.name:sha(p) for p in (native/'samples').glob('*.wav')}=={p.name:sha(p) for p in (HERE/'samples').glob('*.wav')}
    # The preview and placed skins must all use the same shipped geometry.
    if TAG in ('10006','10007'):
        import hashlib,field_assets
        digest=hashlib.sha256(field_assets.mesh_data('CrystalSocket')).hexdigest()
        assert len(proof['wav'])==40
    else:digest=sha(HERE/'field/HollowCairnField.mesh')
    assert list(proof['monsters'].values()).count(digest)==3
    assert proof['release']==TAG and 'scene' not in proof and 'prefix' not in proof
    assert sha(native/'CampMix.cs')==proof['mix']==sha(HERE/'CampMix.cs')
    assert len(proof['textures'])==(64 if TAG in ('10006','10007') else 63)
    mp=project/'maps/EntryMap'
    gmp,=mp.glob('*.gmp')
    assert gmp.stem=='128806564327450019242886388006699687737' and sha(gmp)==proof['gmp']
    assert proof['source']=={p.name:sha(p) for p in (HERE/'src').glob('*.lua')}
    assert proof['source']=={p.name:sha(p) for p in (mp/'script').glob('*.lua')}
    assert all(sha(project/p)==v for p,v in (proof['textures']|proof['monsters']).items())
    assert json.loads((project/'header.project').read_bytes())['project_name']=='Abyss'+CODE
    original=(HERE/'Play.cmd').read_text('ascii').replace('ABYSS_PWSH',str(shell()))
    assert (native/'Play.cmd').read_text('ascii').lower()==original.lower()
    launcher=(native/'QuitSession.ps1').read_text('utf8')
    assert launcher==(HERE/'QuitSession.ps1').read_text('utf8').replace('AbyssV04_TEMPLATE',PROJECT)
    if TAG=='9901':
        from candidate_9901 import documents
        assert len(proof['wav'])==40
        assert all(sha(ROOT/path)==sha(native/path) for path in documents)
    info=report_shortcut(base)
    print('PASS verified',info,flush=True)
    return proof,info


def smoke(base,proof,info,dest,launcher_only=False,early_capture=None,session=None):
    VISION.mkdir(parents=True,exist_ok=True)
    for name in ['Private30.cs','Window.cs','Probe.csproj']:
        text=(HERE.parent/'y3-vision'/name).read_text('utf8')
        from mix_guard import instrument
        from silent_guard import silent
        text=silent(name,instrument(VISION,name,text))
        if early_capture:text=early_capture(name,text)
        (VISION/name).write_text(text.replace('wood=8 wave=1 prep=24','wood=8 ecology=').replace('prep=24','ecology').replace('9305',TAG).replace('V0.13',LABEL).replace('V013',CODE),'utf8')
    subprocess.run(['dotnet','build','Probe.csproj','-c','Release','-o','bin/app','-p:NuGetAudit=false'],cwd=VISION,check=True)
    native=base/VERSION
    from contextlib import nullcontext
    from private_run import private_run
    # A caller-supplied session remains owned by the caller through filmstrip export.
    scope = nullcontext((session, session)) if session is not None else private_run(smoke=not early_capture)
    with scope as (folder, _):
        assert folder.resolve().parent==(HERE/'private').resolve() and folder.name.startswith('p0_') and not any(folder.iterdir())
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
        mode=f'--check-{TAG}' if launcher_only else f'--launch-{TAG}'
        from idle_y3 import wait_idle
        wait_idle()
        subprocess.run(['dotnet',VISION/'bin/app/Probe.dll',folder,proof['gmp'].upper(),mode,
                        sha(entry).upper(),sha(relay).upper()],cwd=ROOT,check=True)
        session=(folder/f'{TAG}.session').read_text('utf8')
        assert 'entry=Play.cmd' in session and f'PLAY Native-{TAG}' in session
        if launcher_only:
            assert 'workWindows=0 empty=True closed=True' in session and 'pid=' not in session
            print('PASS launcher dry run, no Y3 started')
            return
        assert f'PLAY verified=Native-{TAG}' in session
        assert all(x in session for x in ('-nosound','lua_abyss_silent=1','ABYSS_TEST_SILENT=1'))
        assert 'input=internal-scene-only' in session and 'workWindows=0 empty=True closed=True' in session
        log=mp/'script/.log/lua_player01_test_account1.log'
        text=log.read_text('utf8')
        assert not re.search(r'\[\s*error\s*\]|FRAME_ERROR|HUD_ERROR|PANEL_ERROR|stack traceback:',text,re.I)
        assert 'AUDIO_OFF' in text and '[CombatSound]' not in text and 'PCM silent state=played' in session
        assert f'BOOT {BOOT} · Native-{TAG}' in text and 'READY round=1' in text and 'wood=8 ecology=' in text
        assert 'EDGE_SAMPLE' not in text and 'HALF_SCREEN' not in text,'Unexpected edge panning without input'
        rows=(folder/'window.csv').read_text().strip().splitlines()
        assert len(rows)>3 and all(row.endswith(',2560,1440') for row in rows)
        last=folder/f'p{int(rows[-1].split(",")[0]):03d}.png'
        with Image.open(last) as image:
            assert image.size==(2560,1440) and max(ImageStat.Stat(image).stddev)>8
        dest.mkdir(exist_ok=False,parents=True)
        for item in (f'{TAG}.session','window.csv'):
            shutil.copyfile(folder/item,dest/item)
        shutil.copyfile(last,dest/'启动窗口.png')
        shutil.copyfile(log,dest/'engine.log')
        record={'session':folder.name,'shortcut':info,'gmp':proof['gmp'],'commit':proof['commit'],
                'shortcut_sha256':sha(base/SHORTCUT),'cmd_sha256':sha(entry),
                'sessionScript_sha256':sha(native/'QuitSession.ps1'),'relay_sha256':sha(relay),
                'screenshot_sha256':sha(last),'firstWorld':'READY round=1','windowSample':last.name}
        (dest/'launch.json').write_text(json.dumps(record,indent=2,ensure_ascii=False),encoding='utf8')
        print(f'PASS fresh Native-{TAG}, immutable project, private cmd and guarded Y3',dest)


if __name__=='__main__':
    if not __debug__:
        raise RuntimeError('Assertions must be enabled')
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--outputs',type=Path,default=ROOT.parent/'outputs')
    parser.add_argument('action',choices=('package','check','smoke','rehearse'))
    parser.add_argument('--tag',choices=('9804','9901','10006','10007'),default='9804')
    args=parser.parse_args()
    configure(args.tag)
    rehearsal=args.action=='rehearse'
    base=HERE/'private'/('trial_'+uuid.uuid4().hex) if rehearsal else ROOT/'outputs'
    if args.action in ('package','rehearse'):
        package(base,args.outputs.resolve())
    manifest,link=check(base)
    if args.action in ('smoke','rehearse'):
        smoke(base,manifest,link,base/'试启动' if rehearsal else REPORT/'启动复验')
