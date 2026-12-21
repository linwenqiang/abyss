"""Replay the F8 panel against the V02 native UI adapter at five viewport sizes."""
from pathlib import Path
import sys
import subprocess
import tempfile

here = Path(__file__).resolve().parent
adapter = (here.parent / 'v02/verify.py').read_text(encoding='utf8').split("HARNESS = r'''", 1)[1]
adapter = adapter.split("local camStore = require", 1)[0]
lua = next((Path.home() / '.vscode/extensions').glob('actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe'))
with tempfile.TemporaryDirectory(dir=here) as tmp:
    case = Path(tmp) / 'panel.lua'
    case.write_text(adapter + (here / 'panel_test.lua').read_text(encoding='utf8'), encoding='utf8')
    for w, h in [(1672,941),(1280,720),(1024,768),(2560,1440),(2560,1080)]:
        subprocess.run([lua, case, 'local', '-', here / 'src/?.lua', str(w), str(h), tmp],
                       cwd=sys.argv[1], check=True)
    if len(sys.argv)>2:
        # Optional design-pixel export for offline review. No screenshots or Y3 files used.
        from PIL import Image, ImageDraw, ImageFont
        from functools import lru_cache
        import csv
        import shutil

        @lru_cache(None)
        def font(size):
            return ImageFont.truetype('msyh.ttc',size)

        for table in Path(tmp).glob('*.tsv'):
            out=Path(sys.argv[2])/table.stem
            out.mkdir(parents=True,exist_ok=True)
            shutil.copyfile(table,out/'layers.tsv')
            with table.open(encoding='utf8') as data:
                rows=list(csv.DictReader(data,delimiter='\t'))
            panel=Image.new('RGBA',(534,int(rows[0]['frame'])))
            for i,row in enumerate(rows):
                x,y,w,h=(round(float(row[k])) for k in ['x','y','w','h'])
                color=tuple(bytes.fromhex(row['color']))+(int(row['alpha']),)
                if row['text']:
                    layer=Image.new('RGBA',(w,h))
                    align={'左':'l','中':'m','右':'r'}[row['align']]
                    ImageDraw.Draw(layer).text({'l':(0,h/2),'r':(w,h/2),'m':(w/2,h/2)}[align],
                        row['text'],fill=color,font=font(int(row['size'])),anchor=align+'m')
                else:
                    layer=Image.new('RGBA',(w,h),color)
                layer.save(out/f'{i:03}.png')
                panel.alpha_composite(layer,(x,y))
            panel.save(out/'composite.png')
