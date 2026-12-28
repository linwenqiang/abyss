"""Extract only registered runtime dependencies, never editor sources or Blend files."""
from pathlib import Path
import json, shutil, sys, xml.etree.ElementTree as ET
from monsters import ASSETS,HERE,REPO,PACKS,entries,digest
src=Path(sys.argv[1]).resolve()
assert 'workWindows=0 empty=True closed=True' in (src/'editor.session').read_text()
ids=json.loads((src/'ids.json').read_bytes())
assert ids=={k:PACKS[k] for k in ('05_m5','06_m6')}
old=json.loads((HERE/'monsters.json').read_bytes())
new={}
for key,mid in PACKS.items():
    base=src/'AbyssV02_editor' if key in ids else Path('F:/AIspace/来自深渊-3D工具与源资产/monsters-stage1/assets')/key/'native'
    dest=ASSETS/key
    repo=ET.Element('Root')
    items=ET.SubElement(repo,'Items')
    paths=[Path('custom/Char')/str(mid)]
    for e in entries(base):
        if e.findtext('Package')!=f'custom_model/{mid}':continue
        items.append(e)
        folder,=(base/REPO.parent).glob('*/*/{'+e.findtext('GUID')+'}')
        paths.append(folder.relative_to(base))
    assert len(items)==9
    (dest/REPO.parent).mkdir(exist_ok=True,parents=True)
    ET.ElementTree(repo).write(dest/REPO,encoding='utf-8',xml_declaration=True)
    files=[p.relative_to(base) for folder in paths for p in (base/folder).rglob('*') if p.is_file() and p.suffix!='.org']
    files.extend(Path('editor_table')/table/f'{mid}.json' for table in ('model','editormodel','resmodel'))
    for rel in files:
        assert rel.suffix not in ('.fbx','.tga','.blend','.org')
        if key not in ids: assert digest(base/rel)==old[(Path(key)/rel).as_posix()]
        (dest/rel).parent.mkdir(exist_ok=True,parents=True)
        shutil.copyfile(base/rel,dest/rel)
    xml=''.join(p.read_text('utf8') for p in dest.rglob('resource.xml'))
    assert all(s in xml for s in ['T4H_B4H','tBaseMap','tNormalMap','tMixMap'])
    for p in dest.rglob('*'):
        if p.is_file():new[p.relative_to(ASSETS).as_posix()]=digest(p)
    print(key,mid,len(items),'GUIDs, T4H_B4H, 3 material slots')
(HERE/'monsters.json').write_bytes((json.dumps(new,indent=2,sort_keys=True)+'\n').encode())
