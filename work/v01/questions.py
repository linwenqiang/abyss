from pathlib import Path
import sys
w=Path(__file__).resolve().parent
sys.path.insert(0,str(w.parent))
from handoff import merge_f7
items=merge_f7('03.3.0',[
 ['start','Esc 收起，1 或 3，空格','30 秒后从东侧来敌'],
 ['build','B → Q，左键点绿色格','走近施工，完工才扣 1 木'],
 ['axis','R 重开，首节按 T 换向','接两端，比较绕路与首伤'],
 ['target','选 3 开局，右键点指定怪','三只主动追，死一只继续'],
 ['fight','战中 B 建造，右键取消','施工时仍受击，取消不扣木'],
 ['reset','连按 R 后再空格开始','满血 5 木，无旧墙旧怪']])
assert len(items)==6 and all(len(c)<=15 for row in items for c in row)
def read(p):
    return (w.parent/'demo0322'/p).read_text(encoding='utf-8-sig').replace('0322','0330').replace('03.2.2','03.3.0')
s=read('src/checklist.lua')
s=s[:s.index('local items=')]+'local items={\n'+''.join("    {'%s','%s','%s'},\n"%tuple(row) for row in items)+s[s.index('}\nlocal marks'):]
(w/'src/checklist.lua').write_text(s,encoding='utf8')
s=read('report/read_feedback.py')
s=s[:s.index('ITEMS =')]+ 'ITEMS = (\n'+''.join('    '+repr((a[0],a[1]))+',\n' for a in items)+')\n'+s[s.index('\n\ndef parse'):]
(w/'report').mkdir(exist_ok=True)
(w/'report/read_feedback.py').write_text(s,encoding='utf8')

