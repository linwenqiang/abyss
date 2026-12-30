"""Stage unmodified 9901 gameplay and the same private camera probe in a sibling copy."""
import shutil,subprocess,sys,os
from pathlib import Path
here=Path(__file__).resolve().parents[1]
root=here.parents[1]
probe=here.parent/'unifiedcontrol'
out=root/'outputs/V0.20/验真/10001/control'
os.environ.update(PYTHONUTF8='1',ABYSS_TEST_SILENT='1',ABYSS_BIOME='0')
probe.mkdir()
for file in here.iterdir():
    if file.is_file() and file.suffix in ('.py','.lua','.cs','.json','.ps1'):shutil.copyfile(file,probe/file.name)
for name in ['src','field','ui_v4_slices','samples']:
    shutil.copytree(here/name,probe/name)
(probe/'src/fusion_layout.lua').unlink(missing_ok=True)
for name in ['panel_test.lua','slices_test.py','biome.py','field_assets.py']:
    (probe/name).write_bytes(subprocess.check_output(['git','show',f'c8be32f:work/v04/{name}'],cwd=here))
for p in (probe/'src').glob('*.lua'):
    p.write_bytes(subprocess.check_output(['git','show',f'c8be32f:work/v04/src/{p.name}'],cwd=here).replace(b'\r\n',b'\n').replace(b'\n',b'\r\n') if b'\r\n' in p.read_bytes() else subprocess.check_output(['git','show',f'c8be32f:work/v04/src/{p.name}'],cwd=here))
os.chdir(probe)
sys.path.insert(0,str(probe))
from verify_9804 import offline
offline('9901',out)
assert 'a1cf9bd90db9c6040d7c315d27ba5c139dc07b8e66bd6d6663cc33f70e179687' in (out/'offline/L0.log').read_text('utf8')
for name,tag in [('fusion','1000100'),('bench','1000101')]:
    subprocess.run([sys.executable,'-B','build.py',tag,'--outputs',root.parent/'outputs','--scene',name+'_scene.lua'],check=True)
    subprocess.run([sys.executable,'-B','capture_9804.py',tag],check=True)
