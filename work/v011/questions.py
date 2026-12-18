from pathlib import Path
import sys,re
w=Path(__file__).resolve().parent
sys.path.insert(0,str(w.parent))
from handoff import merge_f7
items=merge_f7('03.3.1',[
 ['start','开着面板按 3，再按空格','不用关面板就能开局'],
 ['delay','F8 试玩调试，立即来敌','不用等倒计时就能开打'],
 ['build','B → Q，分两处放墙','每节能按 T 转向，怪会绕路'],
 ['cost','调施工时长，放墙再右键','落位扣木，取消退回'],
 ['target','鼠标移到巨蝎，再点右键','出现攻击提示，打中那只'],
 ['reset','按 R 重开，看地图和木料','墙和怪消失，木料恢复到 5']])
assert len(items)==6 and all(len(c)<=15 for row in items for c in row)
def read(p):
    return (w.parent/'v01'/p).read_text(encoding='utf-8-sig').replace('0330','0331').replace('03.3.0','03.3.1')
s=read('src/checklist.lua')
s=s[:s.index('local items=')]+'local items={\n'+''.join("    {'%s','%s','%s'},\n"%tuple(row) for row in items)+s[s.index('}\nlocal marks'):]
s=s.replace('^(.+)%?', '^(.-)%?').replace('return assert(root):gsub', "assert(root and root~='','script_path')\n    return root:gsub")
s=s.replace("local stored=pcall(save)", """local stored,err=pcall(save)
    if log and log.info then
        log.info(('[Abyss0331] FEEDBACK row=%s marks=%s saved=%s error=%s'):format(
            tostring(i or 'reset'),table.concat(marks),tostring(stored),tostring(err or '-'):sub(1,160)))
    end""")
(w/'src/checklist.lua').write_text(s,encoding='utf8')
s=read('report/read_feedback.py')
s=s[:s.index('ITEMS =')]+ 'ITEMS = (\n'+''.join('    '+repr((a[0],a[1]))+',\n' for a in items)+')\n'+s[s.index('\n\ndef parse'):]
(w/'report').mkdir(exist_ok=True)
(w/'report/read_feedback.py').write_text(s,encoding='utf8')
