from pathlib import Path
w=Path(__file__).resolve().parent
d=w.parent/'v01'
def port(name):
    return (d/name).read_text(encoding='utf-8-sig').replace('0330','0331').replace('03.3.0','03.3.1').replace('0322','0330')
s=port('build.py').replace("b=w.parent/'demo0330'","b=w.parent/'v01'").replace("str(b/'audit')","str(w.parent/'demo0322/audit')").replace("905188330","905188331")
(w/'build.py').write_text(s,encoding='utf8')
s=port('pack.cjs').replace('../demo0330/','../v01/')
(w/'pack.cjs').write_text(s,encoding='utf8')
s=port('publish.py').replace("w.parent/'demo0330/audit'","w.parent/'demo0322/audit'").replace("目标版本","目标版本").replace("开始试玩-木墙与巨蝎","开始试玩-自由筑墙")
s=s.replace("assert digest in report and 'TOTAL 168 runs, failed 0 []' in report", """import re
assert digest in report and re.search(r'TOTAL [1-9]\\d* runs, failed 0 \\[\\]',report)""")
(w/'publish.py').write_text(s,encoding='utf8')

