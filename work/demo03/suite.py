from pathlib import Path
import subprocess,sys,tempfile
w=Path(__file__).resolve().parent
s=w/'unzip/Y3-Abyss-Demo03/Abyss03/maps/EntryMap/script'
lua=next((Path.home()/'.vscode/extensions').glob('actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe'))
def run(script,*args,cwd=s):
 r=subprocess.run([lua,script,*args],cwd=cwd,capture_output=True,timeout=30)
 print((r.stdout+r.stderr).decode('utf8','replace').strip())
 r.check_returncode()
 return r.stdout
with tempfile.TemporaryDirectory(dir=w) as folder:
 for step in ['write','read','corrupt','fallback']:
  run(w/'cam/test_store.lua',step,folder)
  if step=='read':
   data=run(w/'read_profile.lua',folder,cwd=w)
   assert b'seq=2' in data and b'1950' in data
  if step=='corrupt':assert b'seq=1' in run(w/'read_profile.lua',folder,cwd=w)
for wh in [('1920','1080'),('1366','768')]:
 with tempfile.TemporaryDirectory(dir=w) as folder:
  run(w/'cam/test_camera03.lua',folder,*wh)
run(w/'wall/test_wall.lua',s/'wall.lua')
print('PASS final package tests')
