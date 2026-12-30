"""Register static field meshes without importing physics or mutating the base package."""
import base64

import json
from pathlib import Path
import struct
import xml.etree.ElementTree as ET
from PIL import Image

FIELD = Path(__file__).parent/'field'
import field_chunks as chunks
MODELS={134293114:'CairnReady',134293115:'CairnDenied',134293111:'Bastion',134293112:'Prism',134293113:'Resonator',134293101:'HollowCairnField',134293102:'AmberrootField',134293108:'Hearth',
        134293109:'Wick',134293110:'Spark',134293128:'Tile'}
MODELS.update({134294000+i:'Local'+str(134294000+i) for i in range(len(chunks.anchors))})
MODELS.update({134295000+i:'Basin'+str(i) for i in range(4)})
MODELS.update({134295010+i:'Dust'+str(i) for i in range(4)})
MIX='6fca116f-f66d-4f4e-8d5f-fe490db75f75'

import biome
if (FIELD.parent/'src/fusion_layout.lua').exists():
    import polished
    polished.install(chunks,MODELS)
    import crystal_socket
    crystal_socket.install(chunks,MODELS)
elif biome.V: biome.install(chunks,MODELS)

def mesh_data(name):
    if name in ('CairnReady','CairnDenied'): name='HollowCairnField'
    if name in chunks.meshes:return chunks.meshes[name]
    return (FIELD/(name+'.mesh')).read_bytes()

def register(root,repo):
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
                im=chunks.texture(name,slot)
                item.find('Annotation/MD5').text=bundle.md5(im.tobytes())
                item.find('Annotation/SourcePath').text=name+'_'+slot+'.png'
                write(path/'texture',bundle.texture(im))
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
        if name.startswith('Plate'):
            ix,iy=divmod(int(name[5:]),5)
            assert n==6*(1+(ix in (0,4)))*(1+(iy in (0,4)))
            def reflected(a,i):
                if abs(a)<=15:return a
                assert abs(a)==24 and i==(0 if a<0 else 4)
                return (30-abs(a))*(1 if a>0 else -1)
            for x,h,z,u,v in struct.iter_unpack('<3f4x2f',data[2*n:26*n]):
                assert abs(h-.012)<1e-6 and abs(reflected(x,ix)/32+.5-u)<1e-6 and abs(.5-reflected(z,iy)/32-v)<1e-6
        if name.startswith('Distant'):
            assert n==24
            for x,h,z,u,v in struct.iter_unpack('<3f4x2f',data[2*n:26*n]):
                assert abs(x) in (14.5,40) and abs(z) in (14.5,40)
                assert abs(h-.006)<1e-6 and abs(x*12/1024+.5-u)<1e-6 and abs(.5-z*12/1024-v)<1e-6
        if name=='Tile' or name in chunks.tiles:
            assert n==96 if name=='Tile' else n>=6
            for x,h,z,u,v in struct.iter_unpack('<3f4x2f',data[2*n:26*n]):
                if name=='Tile':
                    assert (x/30-u)%1==0 and (-z/30-v)%1==0
                else:
                    dx,dz=chunks.tiles[name]
                    assert abs((x+dx+30)/60-u)<1e-5 and abs((30-z-dz)/60-v)<1e-5
                assert abs(h-(.006 if name=='Tile' else .012))<1e-6
        assert max(struct.unpack_from('<%dH'%n,data))<n
        for t in struct.iter_unpack('<8h',data[n*26:]):
            for v in (t[:3],t[4:7]):
                assert .998<sum(x*x for x in v)/32766**2<1.002
        material,=[i for i in items if i.findtext('Type')=='Material']
        slots={e.findtext('Name'):e.findtext('Value') for e in ET.parse(file(material,'resource.xml')).findall('.//Parameters/Element')}
        assert set(slots)=={'tBaseMap','tNormalMap','tMixMap'}
        for slot,guid in slots.items():
            texture,=[i for i in items if i.findtext('GUID')==guid and i.findtext('Name').endswith(slot)]
            size=chunks.texture(name,{'tBaseMap':'d','tNormalMap':'n','tMixMap':'m'}[slot]).size
            assert struct.unpack_from('<HH',file(texture,'texture').read_bytes(),12)==size
        print('PASS',name,mid,n//3,'triangles, T4H_B4H and three PBR slots')
