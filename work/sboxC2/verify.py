from pathlib import Path
import sys, subprocess, tempfile
sys.stdout.reconfigure(encoding="utf-8")
W=Path(__file__).resolve().parent
R=W.parents[1]
base=R/'outputs/Y3-Abyss-Demo0332/Abyss0332/maps/EntryMap/script'
src=(Path(sys.argv[1]).resolve() if len(sys.argv)>1 else W/'src')
cwd=src if (src/'y3').exists() else base
qa=W.parent/'v012/qa'
lua=next((Path.home()/'.vscode/extensions').glob('actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe'))
adapter=(qa/'adapter-release.lua').read_text(encoding='utf8').split('local function tap(x,y)')[0]
adapter=adapter.replace("assert(path==arg[9]","assert(path:sub(1,#arg[9]+1)==arg[9]..'/' or path==arg[9]")
adapter=adapter.replace('dofile(main)',(W/'runtime.lua').read_text(encoding='utf8')+'\ndofile(main)')
adapter+='\n'+(W/'journey.lua').read_text(encoding='utf8')
adapter+='\n'+(W/'actions_checks.lua').read_text(encoding='utf8')
adapter+='\n'+(W/'hud_checks.lua').read_text(encoding='utf8')
adapter+='\n'+(W/'lab_checks.lua').read_text(encoding='utf8')
(W/'adapter.lua').write_text(adapter,encoding='utf8')
for platform in ['local','sync']:
    for width,height in [(1920,1080),(2560,1440),(1366,768),(1024,768),(2560,1080)]:
        with tempfile.TemporaryDirectory(dir=W) as tmp:
            cmd=[lua,W/'adapter.lua',W.parent/'duel/review/probe.lua',platform,src/'main.lua',src/'?.lua',str(width),str(height),'new',qa/'hud.lua',tmp,'sandbox','release']
            task=subprocess.run(cmd,cwd=cwd,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=35)
            out=task.stdout.decode('utf8',errors='replace')
            (W/f'{platform}-{width}-{height}.log').write_text(out,encoding='utf8')
            if task.returncode:
                print(out[-2300:]);sys.exit(1)
            assert 'PASS build menu actions' in out and 'PASS sandbox journey' in out and 'PASS confirmed exit dispatched once' in out and 'PASS camera dismissed' in out
            print(platform,width,height,sum(line.startswith('PASS ') for line in out.splitlines()),'passed')
