from pathlib import Path
import sys,re
w=Path(__file__).resolve().parent
sys.path.insert(0,str(w.parent))
from handoff import merge_f7
items=merge_f7('03.3.2',[
 ['before','进图按 B，选木墙','可一直准备，不会自动来怪'],
 ['duration','在建造列表加减施工时长','F8 秒数同步，施工快慢有变'],
 ['chain','放墙，完工后再点别处','列表不收起，能连放两节'],
 ['amount','顶栏选 2 只，等待设 0 秒','按空格立即出现两只'],
 ['switch','右键第一只，再右键第二只','换目标后只打第二只'],
 ['again','按 R 重开','墙和怪清空，恢复 5 木']])
assert len(items)==6 and all(len(c)<=15 for row in items for c in row)
def read(p):
    return (w.parent/'v011'/p).read_text(encoding='utf-8-sig').replace('0331','0332').replace('03.3.1','03.3.2')
s=read('src/checklist.lua')
s=s[:s.index('local items=')]+'local items={\n'+''.join("    {'%s','%s','%s'},\n"%tuple(row) for row in items)+s[s.index('}\nlocal marks'):]
(w/'src/checklist.lua').write_text(s,encoding='utf8')
s=read('report/read_feedback.py')
s=s[:s.index('ITEMS =')]+ 'ITEMS = (\n'+''.join('    '+repr((a[0],a[1]))+',\n' for a in items)+')\n'+s[s.index('\n\ndef parse'):]
(w/'report').mkdir(exist_ok=True)
(w/'report/read_feedback.py').write_text(s,encoding='utf8')
