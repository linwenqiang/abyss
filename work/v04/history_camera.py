"""Replay the same edge directions in historical private copies. Never move the system cursor."""
from pathlib import Path
import sys,subprocess,shutil,uuid,re
from build import check, repack, MAP

here=Path(__file__).resolve().parent
root=Path(sys.argv[1]).resolve()
versions={'0332':('Y3-Abyss-Demo0332/Abyss0332','498d4edb36b2053b902376dfc2a8cdb25267fbf65f181e4180b7d36098d012d8'),
          '6612':('V0.3/Y3-Abyss-V03/Native-6612/AbyssV03_6612','f4dfbce016e12f09dc0b1494c80eeb24fb4e92c0cde442a1975a60b44682ea1e')}
for version,(path,sha) in versions.items():
    base=root/'outputs'/path
    original,=(base/MAP).glob('*.gmp')
    assert check.sha(original.read_bytes())==sha
    assert all(not p.is_symlink() and not p.is_junction() for p in [base,*base.rglob('*')])
    from private_run import private_run
    with private_run(version+"_") as (folder, evidence_dir):
        dest=folder/'AbyssV02_90'
        shutil.copytree(base,dest,ignore=shutil.ignore_patterns('.log','*.log','abyss_*.*'))
        sc=dest/MAP/'script'
        (sc/'.log').mkdir()
        main=sc/'main.lua'
        code=main.read_text(encoding='utf8')
        assert code.count('    fitWindow(false)')==1
        code=code.replace('    fitWindow(false)','    -- isolated viewport')
        main.write_text(code+"""
y3.timer.wait(12,function()
    trace('ISOLATED_COMPLETE camera')
end)
""",encoding='utf8')
        cam=sc/'camera02.lua'
        code=cam.read_text(encoding='utf8')
        start=code.index('local function mouse()')
        end=code.index('\nend',start)
        code=code[:start]+"""local function mouse()
    local t=y3.game.current_game_run_time()+15
    if t>=20 and t<20.5 then return .994,.5 end
    if t>=20.5 and t<21 then return .006,.5 end
    if t>=22 and t<22.5 then return .994,.994 end
    if t>=23 and t<26 then return .994,.5 end
    return .5,.5"""+code[end:]
        code,n=re.subn(r'y3.camera.set_moving_with_mouse\(player,(?:edgeArmed and )?not [^\n]+','y3.camera.set_moving_with_mouse(player,false)',code)
        assert n==1
        assert code.count('settings=solo and store.load() or store.default()')==1
        cam.write_text(code.replace('settings=solo and store.load() or store.default()','settings=store.default();settings.speed=3;settings.distance=4200'),encoding='utf8')
        repack(dest,original)
        gmp=(dest/MAP/original.name).read_bytes()
        before=check.parse(original.read_bytes())[1]
        after=check.parse(gmp)[1]
        assert [k for k in before if before[k]!=after[k]]==[88]
        check.match_scripts(check.script_hashes(after[88][1]),check.inventory(dest))
        print(evidence_dir,flush=True)
        if '--run' in sys.argv:
            subprocess.run(['dotnet',root/'work/y3-vision/bin/app/Probe.dll',folder,check.sha(gmp).upper()],check=True)
            assert 'workWindows=0 empty=True closed=True' in (folder/'90.session').read_text()
            log=(sc/'.log/lua_player01_test_account1.log').read_text(encoding='utf8')
            assert 'ISOLATED_COMPLETE camera' in log
            print('\n'.join(s for s in log.splitlines() if 'EDGE_SAMPLE' in s))
