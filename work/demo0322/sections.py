from pathlib import Path
import sys,zstandard,struct,json
root=Path(__file__).resolve().parent.parent/'demo0321'
sys.path.insert(0,str(root/'audit'))
from check import parse
_,parts=parse(next((root/'Abyss0321/maps/EntryMap').glob('*.gmp')).read_bytes())
for k,(_,body,other) in parts.items():
    for b in (body,other):
        if not b: continue
        try:b=zstandard.ZstdDecompressor().decompress(b)
        except:pass
        for token in (b'r1cmd',b'ui/134',b'134240046',struct.pack('>I',134240046),struct.pack('<I',134240046),b'CommandHUD',b'editor_icon',b'134249213'):
            i=b.find(token)
            if i>=0: print(k,len(b),b[:12],token,b[max(i-14,0):i+26])
        if k in (8,91):print('section',k,len(b),b[:120])
from check import unpack
print(parts[116][0],parts[116][1][:14])
dep=unpack(parts[116]);print(dep.keys(),type(dep['editor_icon']),len(dep['editor_icon']))
print('icons',dep['editor_icon'][:5]);print('matches',set(json.loads((root/'Abyss0321/maps/EntryMap/cloudresdependence.json').read_bytes())['editor_icon']['items'])==set(dep['editor_icon']))
ui=unpack(parts[10]);print(ui.keys())
for k,v in ui.items():print(k,type(v),str(v)[:170])
print('sample',str(json.loads((root/'Abyss0321/maps/EntryMap/ui/CommandHUD.json').read_bytes()))[:360])
print('tail',dep['editor_icon'][-6:])
print('diff',set(json.loads((root/'Abyss0321/maps/EntryMap/cloudresdependence.json').read_bytes())['editor_icon']['items'])^set(dep['editor_icon']))
def walk(a):
 if a.get('clip_enabled') or a.get('name') in ('mini_map','mini_map_o','mini_map_1'):
    print(a['name'],str({k:v for k,v in a.items() if k!='children'})[:700])
 for u in a.get('children',[]):walk(u)
for node in ui['ui_data']:
 print(node.get('name'))
 walk(node)
print('sample block',{k:v for k,v in ui['ui_data'][0]['children'][0].items() if k!='children'})
