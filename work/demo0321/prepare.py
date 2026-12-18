from pathlib import Path
import shutil
w=Path(__file__).resolve().parent
base=w.parent/'demo032'
src=w/'src'
def raw(file):return file.read_text(encoding='utf-8-sig')
def put(f,s):f.write_text(s,encoding='utf8')
s=raw(base/'src/checklist.lua')
s=raw(w/'feedback.lua')+s[s.index('local function layout()'):s.index("    title=text(bg,")]+raw(w/'layout.lua')
put(src/'checklist.lua',s.replace('function M.init(owner)','function M.init(owner,getContext)').replace('    player=owner','    player,diagnose=owner,getContext'))
s=raw(base/'src/main.lua')
s=s[:s.index('-- 只在本图')]+raw(w/'window.lua')+s[s.index('local function live'):]
put(src/'main.lua',s.replace('Abyss032]', 'Abyss0321]').replace('pcall(checklist.init,player)','pcall(checklist.init,player,feedbackContext)'))
s=raw(base/'build.py').replace('Abyss032','Abyss0321').replace('Demo032','Demo0321').replace('905188176','905188177')
s=s.replace("assert not list(target.rglob('*.log'))","assert not list(target.rglob('abyss_checklist*')) and not list(target.rglob('*.log'))")
put(w/'build.py',s)
shutil.copyfile(base/'pack.cjs',w/'pack.cjs')
if (w/'cam/camera02.lua').exists():shutil.copyfile(w/'cam/camera02.lua',src/'camera02.lua')
