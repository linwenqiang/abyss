"""Register static field meshes without importing physics or mutating the base package."""
import base64

import json
from pathlib import Path
import struct
import xml.etree.ElementTree as ET
from PIL import Image

FIELD = Path(__file__).parent/'field'
MODELS = {134293101:'HollowCairnField',134293102:'AmberrootField',134293103:'AbyssBasalt'}
GROTTO=json.loads((FIELD/'grotto.json').read_bytes())
MODELS.update({134293104:'Veil',134293105:'Dew',134293106:'Fronds',134293107:'Crags',134293108:'Hearth'})
MOTION=json.loads((FIELD/'motion.json').read_bytes())
MODELS.update({134293109:'Wick',134293110:'Spark',134293111:'MistA',134293112:'MistB'})
MODELS[134293128]='Shelf'
RIM=json.loads((FIELD/'rim.json').read_bytes())
assert list(RIM)==[f'Rim{i}' for i in range(8)] and sum(RIM.values())<40000
MODELS.update({134293129+i:name for i,name in enumerate(RIM)})
MIX = '6fca116f-f66d-4f4e-8d5f-fe490db75f75'

# Split only at whole connected components, keeping the original one-piece
# sources for the static AO compiler. Each triangle stores its own three vertices.
WIND={}
for i in range(6):
    for j,source in enumerate(('Veil','Dew','Fronds')):
        mid=134293104+j if i==0 else 134293113+3*(i-1)+j
        name=source if i==0 else source+str(i)
        MODELS[mid]=name
        WIND[name]=(source,i)

def mesh_data(name):
    source,index=WIND.get(name,(name,0))
    data=(FIELD/(source+'.mesh')).read_bytes()
    n=dict(HollowCairnField=5880,AmberrootField=6820,AbyssBasalt=18,Shelf=32,**RIM,**GROTTO,**MOTION)[source]
    assert len(data)==126*n
    if name not in WIND:return data
    groups=(FIELD/(source+'.wind')).read_bytes()
    assert len(groups)==n and set(groups)==set(range(6))
    ids=[i for i,k in enumerate(groups) if k==index]
    def stream(start,stride):
        return b''.join(data[start+i*stride:start+(i+1)*stride] for i in ids)
    indices=b''.join(struct.pack('<3H',k,k+2,k+1) for k in range(0,len(ids)*3,3))
    return indices+stream(n*6,72)+stream(n*78,48)

def register(root,repo):
    assert MOTION==dict(Wick=256,Spark=80,MistA=1456,MistB=1456)
    assert set(GROTTO.values()) and sum(GROTTO.values())<70000
    assert set(GROTTO)=={'Veil','Dew','Fronds','Crags','Hearth'}
    import bundle
    folder=root/'custom/CustomImportRepo.local'
    samples=[e for e in repo.findall('.//Item') if e.findtext('Package')=='custom_model/134234139'
             and e.findtext('Type')!='CollisionShape']
    assert len(samples)==5
    paths=[]
    for mid,name in MODELS.items():
        data=mesh_data(name)
        count=len(data)//42
        assert 0<count<65536 and count%3==0
        vertices=list(struct.iter_unpack('<3f12x',data[2*count:26*count]))
        box=[fn(axis) for fn in (min,max) for axis in zip(*vertices)]
        extent=[(b-a)/2 for a,b in zip(box,box[3:])]
        volume=[a+d for a,d in zip(box,extent)]+extent+[2*max(extent)]
        mapping={s:bundle.guid(name+s) for s in [MIX,*[i.findtext('GUID') for i in samples]]}
        mapping.update({'134234139':str(mid),'AbyssPebbles':name})
        def translate(text):
            for a,b in mapping.items():
                text=text.replace(a,b)
            return text
        def write(path,blob):
            path.parent.mkdir(exist_ok=True,parents=True)
            assert not path.exists()
            path.write_bytes(blob)
            paths.append(path)
        for index,sample in enumerate([*samples,next(i for i in samples if i.findtext('Name').endswith('BaseMap'))]):
            mix=index==len(samples)
            typ=sample.findtext('Type')
            old=sample.findtext('GUID')
            item=ET.fromstring(translate(ET.tostring(sample,encoding='unicode')))
            if mix:
                item.find('GUID').text=mapping[MIX]
                item.find('Name').text=item.findtext('Name').replace('BaseMap','MixMap')
            guid=item.findtext('GUID')
            path=folder/typ/guid[:2]/('{'+guid+'}')
            if typ=='Texture':
                slot={'tBaseMap':'d','tNormalMap':'n','tMixMap':'m'}[item.findtext('Name').split('_')[-1]]
                source='Rim' if name in RIM else WIND.get(name,(name,0))[0]
                tex=FIELD/(source+'_'+slot+'.png')
                item.find('Annotation/MD5').text=bundle.md5(tex.read_bytes())
                item.find('Annotation/SourcePath').text=tex.name
                with Image.open(tex) as im:
                    write(path/'texture',bundle.texture(im.convert('RGBA')))
            else:
                xml=ET.fromstring(translate((folder/typ/old[:2]/('{'+old+'}')/'resource.xml').read_text('utf8')))
                for key in ('VertexCount','IndexCount','IndicesCount','VerticesCount','NumVertices','NumFaces'):
                    for e in xml.iter(key):
                        e.text=str(count//3 if key=='NumFaces' else count)
                for key,vec in [('BoundingVolume',volume),('BoundingBox',box),('BoundBox',box)]:
                    for e in xml.iter(key):
                        e.text='('+','.join(map(str,vec))+')'
                        if 'rawdata' in e.attrib:
                            e.set('rawdata',base64.b64encode(struct.pack('<%df'%len(vec),*vec)).decode())
                if typ=='Mesh':
                    ann=item.find('Annotation')
                    ann.remove(ann.find('Anno'))
                    assert xml.findtext('.//VertexFormat/Element[@index="1"]')=='T4H_B4H'
                    for e,n in zip(xml.iter('StreamSize'),[24,16,0,0,2],strict=True):
                        e.text=str(count*n)
                    write(path/'resource.data',data)
                if typ=='Material':
                    assert {e.findtext('Name'):e.findtext('Value') for e in xml.findall('.//Parameters/Element')}['tMixMap']==mapping[MIX]
                write(path/'resource.xml',ET.tostring(xml,encoding='utf-8',xml_declaration=True))
            write(path/'resource.meta',ET.tostring(item))
            repo.find('Items').append(item)
        for kind in ('editormodel','model','resmodel'):
            parent=root/'editor_table'/kind
            table=json.loads(translate((parent/'134234139.json').read_text('utf8')))
            if kind=='model':
                table['box']['items']=box
                table['physics_meshes']=[]
            if kind=='editormodel':
                table['md5']=bundle.md5(data)
            write(parent/f'{mid}.json',json.dumps(table,indent=4).encode())
    return paths


def verify(root,repo):
    for mid,name in MODELS.items():
        items=[i for i in repo if i.findtext('Package')==f'custom_model/{mid}']
        assert len(items)==6
        def file(item,filename):
            guid=item.findtext('GUID')
            return root/'custom/CustomImportRepo.local'/item.findtext('Type')/guid[:2]/('{'+guid+'}')/filename
        table=json.loads((root/f'editor_table/model/{mid}.json').read_bytes())
        assert table['physics_meshes']==[] and table['model_id']==mid
        mesh,=[i for i in items if i.findtext('Type')=='Mesh']
        xml=ET.parse(file(mesh,'resource.xml'))
        assert xml.findtext('.//VertexFormat/Element[@index="1"]')=='T4H_B4H'
        n=int(xml.findtext('.//VertexCount'))
        data=file(mesh,'resource.data').read_bytes()
        assert len(data)==42*n and data==mesh_data(name)
        if name=='AbyssBasalt':
            # World-space shadows must stay aligned with the prop batches.
            assert n==54
            triangles=list(struct.iter_unpack('<3f4x2f',data[2*n:26*n]))
            for idx in range(0,n,3):
                a,b,c=triangles[idx:idx+3]
                def area(i,j):
                    return abs((b[i]-a[i])*(c[j]-a[j])-(c[i]-a[i])*(b[j]-a[j]))
                assert area(3,4)>0 and area(0,2)>0
            for x,h,z,u,v in struct.iter_unpack('<3f4x2f',data[2*n:26*n]):
                assert abs(h-.012)<1e-6
                for pos,uv in [(x,u),(-z,v)]:
                    assert abs(uv-(pos+30)/60)<1e-6
        if name=='Shelf':
            assert n==96
            for x,h,z,u,v in struct.iter_unpack('<3f4x2f',data[2*n:26*n]):
                assert abs(h-.006)<1e-6 and x%30==z%30==0 and u in (0,1) and v in (0,1)
            for i in range(0,n,6):
                pane=list(struct.iter_unpack('<3f4x2f',data[2*n+i*24:2*n+(i+6)*24]))
                assert len({(x-u*30,-z-v*30) for x,_,z,u,v in pane})==1
        assert max(struct.unpack_from('<%dH'%n,data))<n
        for t in struct.iter_unpack('<8h',data[n*26:]):
            for v in (t[:3],t[4:7]):
                assert .998<sum(x*x for x in v)/32766**2<1.002
        material,=[i for i in items if i.findtext('Type')=='Material']
        slots={e.findtext('Name'):e.findtext('Value') for e in ET.parse(file(material,'resource.xml')).findall('.//Parameters/Element')}
        assert set(slots)=={'tBaseMap','tNormalMap','tMixMap'}
        for slot,guid in slots.items():
            texture,=[i for i in items if i.findtext('GUID')==guid and i.findtext('Name').endswith(slot)]
            size=512 if name in RIM else 256 if name in GROTTO or name in MOTION or name in WIND else (2048 if name=='AbyssBasalt' else 1024)
            assert struct.unpack_from('<HH',file(texture,'texture').read_bytes(),12)==(size,size)
        print('PASS',name,mid,n//3,'triangles, T4H_B4H and three PBR slots')
