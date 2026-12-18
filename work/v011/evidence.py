from pathlib import Path
from collections import Counter
import re,hashlib
w=Path(__file__).resolve().parent
old=w.parents[1]/'outputs/Y3-Abyss-Demo0330/Abyss0330/maps/EntryMap/script'
s=next((old/'.log').glob('lua_player*.log')).read_text(encoding='utf8')
lines=[l.split('[Abyss0330] ',1)[1] for l in s.splitlines() if '[Abyss0330] ' in l]
print('Prior 0330 log sha256',hashlib.sha256(s.encode()).hexdigest())
print('BUILD',Counter(re.search('success=(\\w+)',l)[1] for l in lines if l.startswith('BUILD ')))
print('PLACEMENT',Counter(l.split('why=')[-1] for l in lines if l.startswith('PLACE ')))
print('MODEL_UNAVAILABLE',len(re.findall('MODEL_UNAVAILABLE',s)))
print('ACTUAL prior attacks')
for l in lines:
    if l.startswith(('INCOMING round=4','HIT round=4','END round=4','PLACE round=1 x=-210.3')):print(l)
print('NEW four hits to kill',48*3,48*4,'HP',162)
print('NEW six unhealed volleys to fall',320-18*3*5,320-18*3*6)
print('OLD three unhealed volleys to fall',160-18*3*2,160-18*3*3)

