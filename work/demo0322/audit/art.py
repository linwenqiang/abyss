"""Independent checks against approved art bytes and original project, with no builder import."""
import ast, hashlib, io, json, re, struct
from pathlib import Path
from xml.etree import ElementTree as ET
from PIL import Image

ROOT=Path(__file__).resolve().parents[3]
ENTRY='maps/EntryMap/'
REPO='custom/CustomImportRepo.local/'
ICON_SET=set(range(134280000,134280037))
CLIPS={'portrait_clip','hp_clip'}
def dep(a,b):
    new=a.pop('editor_icon')
    old=b.pop('editor_icon')
    if isinstance(old,dict):
        new,old=new['items'],old['items']
    assert a==b and set(new)-set(old)==ICON_SET and len(new)==len(old)+37 and set(old)<=set(new)
def ui(name,cur,old):
    found={}
    def strip(now,orig,path):
        x,y=now.pop('children',[]),orig.pop('children',[])
        if path in ['GameHUD.mini_map','GameHUD.mini_map.mini_map_o','GameHUD.mini_map.mini_map_o.mini_map_1']:
            assert not now.get('open_adapter')
            for key in ('open_adapter','is_scale9_enable','cap_insets'):
                orig.pop(key,None)
                now.pop(key,None)
        assert now==orig,(path,{k for k in set(now)|set(orig) if now.get(k)!=orig.get(k)})
        for n in list(x):
            if n['name'] in CLIPS:
                assert name=='CommandHUD' and n.get('clip_enabled') and n['name'] not in found
                assert n['type']==7 and n['swallow_touches']==False and n['visible']==False
                size=n['size']
                dims=(size['items'] if isinstance(size,dict) else size[:2])
                assert dims==([140,124] if n['name']=='portrait_clip' else [356,20])
                found[n['name']]=n
                x.remove(n)
        assert len(x)==len(y),(path,len(x),len(y))
        for n,o in zip(x,y):strip(n,o,path+'.'+n['name'])
    strip(cur,old,name)
    assert set(found)==(CLIPS if name=='CommandHUD' else set())
    return found
def sections(a,b):
    dep(a[116],b[116])
    now,orig=a[10],b[10]
    x,y=now.pop('ui_data'),orig.pop('ui_data')
    assert now==orig and len(x)==len(y)
    for n,o in zip(x,y):
        ui(n['name'],n,o)
def texture(buf,png):
    size=png.size
    assert struct.unpack_from('<HH',buf,12)==size==struct.unpack_from('<HH',buf,44)
    assert struct.unpack_from('<I',buf,32)[0]==len(buf)-32
    assert struct.unpack_from('<I',buf,40)[0]==len(buf)-40
    assert buf[56:60]==b'ZZZ4'
    length=struct.unpack_from('<I',buf,60)[0]
    assert length==4*size[0]*size[1]
    inp=io.BytesIO(buf[64:])
    decoded=bytearray()
    def length_of(n):
        if n==15:
            while True:
                b=inp.read(1)[0]
                n+=b
                if b!=255:break
        return n
    while token:=inp.read(1):
        n=length_of(token[0]>>4)
        literal=inp.read(n)
        assert len(literal)==n
        decoded.extend(literal)
        offset=inp.read(2)
        if not offset:break
        d=int.from_bytes(offset,'little')
        n=4+length_of(token[0]&15)
        assert len(offset)==2 and 0<d<=len(decoded) and len(decoded)+n<=length
        while n>0:
            chunk=decoded[-d:][:n] if d<n else decoded[len(decoded)-d:len(decoded)-d+n]
            decoded.extend(chunk)
            n-=len(chunk)
    assert decoded==png.convert('RGBA').tobytes(), 'Decoded texture bytes differ from supplied pixels'
def verify(cur,old):
    files={'editor_table/resicon.json',REPO+'resource.repository',ENTRY+'cloudresdependence.json'}
    def values(k):
        return json.loads(cur[k]),json.loads(old[k])
    dep(*values(ENTRY+'cloudresdependence.json'))
    for key in ('CommandHUD','GameHUD'):
        file=ENTRY+'ui/'+key+'.json'
        ui(key,*values(file))
        files.add(file)
    for mode in ('','res_'):
        file='custom/folder_info/custom_'+mode+'icon_folder_info.py'
        files.add(file)
        def parsed(buf):
            line=ast.parse(buf)
            assert len(line.body)==2
            assert all(isinstance(x,ast.Assign) and len(x.targets)==1 for x in line.body)
            assert [x.targets[0].id for x in line.body]==['_reload_all','data']
            assert ast.literal_eval(line.body[0].value) is True
            return ast.literal_eval(line.body[1].value)
        x,y=parsed(cur[file]),parsed(old[file])
        for key in ICON_SET: x['d'].pop('ui/'+str(key) if mode else key)
        assert x==y
    def repo(data):
        items=ET.fromstring(data).findall('.//Item')
        guids=[i.findtext('GUID') for i in items]
        assert len(set(guids))==len(items)
        return {g:ET.tostring(i).strip() for g,i in zip(guids,items)}
    entries=repo(cur[REPO+'resource.repository'])
    original=repo(old[REPO+'resource.repository'])
    icons,previous=values('editor_table/resicon.json')
    expected={f.stem:f.read_bytes() for tag in ('控制台04','战斗03') for f in (ROOT/'outputs/美术'/('接入-'+tag)/'png').glob('*.png')}
    assert len(expected)==37
    bindings=cur[ENTRY+'script/ui_images.lua'].decode('utf8')
    for key in sorted(ICON_SET):
        file=f'editor_table/editoricon/{key}.json'
        files.add(file)
        entry=json.loads(cur[file])
        stem=entry['name']
        assert stem.startswith('aby322_') and entry['res_name']==stem+'.png'
        link=f'ui/{key}'
        data=icons.pop(link)
        assert entry['key']==data['default_editor_id']==key
        assert data['key']==entry['path']==data['path']==link
        assert data['name']==stem
        sub='custom/OriginalRes/icon/'+stem+'.package/'
        meta=json.loads(cur[sub+'meta.json'])
        src=cur[sub+entry['res_name']]
        files.update([sub+'meta.json',sub+entry['res_name']])
        assert meta['id']==key and meta['source_path']==entry['res_name']
        [(name,_)]=[(n,v) for n,v in expected.items() if v==src]
        expected.pop(name)
        assert re.search(r'\b'+name+r'\s*=\s*'+str(key)+r'\b',bindings),(key,name)
        [item]=[ET.fromstring(s) for s in entries.values() if ET.fromstring(s).findtext('Name')==str(key)]
        guid=item.findtext('GUID')
        sub=REPO+'Texture/'+guid[:2]+'/{'+guid+'}/'
        assert item.findtext('Package')=='ui' and item.findtext('Class')=='Texture2D'
        assert item.findtext('Annotation/MD5')==hashlib.md5(src).hexdigest()
        files.update([sub+'resource.meta',sub+'texture'])
        assert ET.tostring(ET.fromstring(cur[sub+'resource.meta'])).strip()==entries.pop(guid)
        with Image.open(io.BytesIO(src)) as img:
            assert img.mode in (('RGB','RGBA') if name=='portrait' else ('RGBA',)) and entry['size']==f'{img.width}X{img.height}'
            texture(cur[sub+'texture'],img)
    assert not expected and entries==original and icons==previous
    print('PASS 37 approved PNG byte matches and decoded RGBA texture matches, metadata, icon references, UI and map dependency delta')
    return files
