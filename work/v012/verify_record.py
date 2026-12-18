import sys,re,json,hashlib
from pathlib import Path
w=Path(__file__).resolve().parent
sys.path.insert(0,str(w.parent))
import iteration as it
o=it.out
d=json.loads((w.parent/'iterations/03.3.2.json').read_text(encoding='utf8'))
check=lambda f: f.read_text(encoding='utf-8-sig')
rep=o/'生产记录-03.3.2.md'
assert it.report(d)==check(rep)
assert it.experience({})[2].startswith('未单独记录')
bad=d['experience'].copy()
del bad['counterexample']
try:it.experience({'experience':bad})
except ValueError as e:assert 'counterexample' in str(e)
else:raise AssertionError('missing counterexample not detected')
for match in re.findall(r'\]\(([^)]*)\)',check(rep)+check(o/'来自深渊-版本清单.md').split('## 旧版本留档')[0]):
    assert (o/match).exists(),match
assert (o/'Y3-Abyss-Demo0332/Abyss0332/maps/EntryMap/script/main.lua').read_bytes()==(w/'src/main.lua').read_bytes()
assert hashlib.sha256((o/d['archive']).read_bytes()).hexdigest() in check(rep)
assert '03.3.2' in check(o/'项目协作/Y3-开发.md')
print('PASS record incl missing counterexample case, links, release main and SHA')
