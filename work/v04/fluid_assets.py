"""Apply the approved animation-only delta after validating the pinned baseline."""
from pathlib import Path
import copy,hashlib,json,shutil,sys
from xml.etree import ElementTree as ET
HERE=Path(__file__).resolve().parent
SOURCE=HERE/'fluid'

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def install(root,manifest):
    sys.path.insert(0,str(HERE.parent/'entity-pipeline'))
    from anim_tracks import Clip,audit
    from checks import animation
    expected=json.loads((SOURCE/'approved.json').read_bytes())
    changed={}
    def register(path):
        key=path.relative_to(root).as_posix()
        changed[key]=digest(path)
        assert changed[key]==expected[key],key
    mesh,=(root/'custom/CustomImportRepo.local/Mesh/4b').glob('*4ba99416*/resource.data')
    assert digest(mesh)=='bf013101c11792a458e46012988547b2aa42d0992a952a19f0e1ea7576100526'
    skin=(SOURCE/'134218397/skin.bin').read_bytes()
    assert len(skin)==146600
    mesh.write_bytes(mesh.read_bytes()[:841000]+skin)
    register(mesh)
    for mid,rig,scale,required,names in [
        ('134255026','human',1.28,'build',['idle1','walk','attack_x','build','die','hurt']),
        ('134218397','snake',.364,'skill',['walk','attack1_x','skill','hurt'])]:
        folder=root/'custom/Char'/mid
        skeleton=folder/'base.skeleton'
        model=root/'editor_table/model'/(mid+'.json')
        meta=json.loads(model.read_bytes())
        tree=ET.parse(skeleton)
        clips={e.findtext('name'):e for e in tree.findall('anim')}
        for name in names:
            target=folder/(name+'.anim')
            shutil.copyfile(SOURCE/mid/target.name,target)
            meta['anims'][name]=mid+'/'+target.name
            if name not in clips:
                clips[name]=copy.deepcopy(clips['walk'])
                tree.getroot().append(clips[name])
            item=clips[name]
            item.find('name').text=name
            item.find('res').text='/'+target.name
            item.find('durationMS').text=str(Clip(target).ms)
        tree.write(skeleton,encoding='utf8')
        model.write_text(json.dumps(meta,indent=4),'utf8')
        register(skeleton)
        register(model)
        assert len(clips)==len(meta['anims'])==6
        for item in ET.parse(skeleton).findall('anim'):
            name=item.findtext('name')
            assert meta['anims'][name]==mid+item.findtext('res')
            path=folder/(name+'.anim')
            register(path)
            clip=Clip(path)
            assert clip.ms==int(item.findtext('durationMS'))
            if rig=='human': assert len(set(clip.bones)-{'Armature'})==18
        errors=animation({'rig':rig,'required_clips':[required]},
            {'form':{'anim_dir':folder,'scale':scale},'behavior':{'skill_clips':['skill'] if rig=='snake' else []}})
        assert not errors,errors
        manifest[rig]=audit(folder,rig,scale,[required])
        assert not manifest[rig]['errors']
    assert changed==expected
    manifest['monsters'].update(changed)
