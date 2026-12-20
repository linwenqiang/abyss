from pathlib import Path
import json,shutil,xml.etree.ElementTree as ET
W=Path(__file__).resolve().parent
def register_models(root):
    imported=W/'native32'
    index=json.loads((imported/'ids.json').read_bytes())
    assert set(index)=={'AbyssMast','AbyssBow'}
    ids=set(index.values())
    assert len(ids)==2
    ext=Path('custom/CustomImportRepo.local')
    repo=root/ext/'resource.repository'
    items=ET.parse(imported/ext/'resource.repository').findall('.//Item')
    data=repo.read_text(encoding='utf8')
    additions=[]
    for mid in sorted(ids):
        for folder in ['editormodel','model','resmodel']:
            f=Path('editor_table')/folder/(str(mid)+'.json')
            assert not (root/f).exists()
            shutil.copyfile(imported/f,root/f)
        for package in (imported/'custom/OriginalRes/model').glob('*.package'):
            if package.stem==next(k for k,v in index.items() if v==mid):
                shutil.copytree(package,root/package.relative_to(imported))
        group=[x for x in items if x.findtext('Package')=='custom_model/'+str(mid)]
        assert {'Mesh','Texture','Model','Material'}<={x.findtext('Type') for x in group}
        for x in group:
            guid=x.findtext('GUID')
            assert guid not in data
            folder,=list((imported/ext).glob('*/*/{'+guid+'}'))
            shutil.copytree(folder,root/folder.relative_to(imported))
            additions.append(ET.tostring(x,encoding='unicode'))
    repo.write_text(data.replace('</Items>',''.join(additions)+'</Items>'),encoding='utf8')
    return sorted(ids)
