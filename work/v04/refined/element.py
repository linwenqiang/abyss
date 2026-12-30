from run import *
if len(sys.argv)>1:
    report=report/sys.argv[1]
    report.mkdir(exist_ok=True,parents=True)
for skill in ['design-principles','project-goals','empirical-research']:
    tool=Path.home()/'.agents/skills'/skill/'scripts/elemental.py'
    r=subprocess.run([sys.executable,'-B','-X','utf8',tool,'check'],cwd=here.parents[1],stdout=subprocess.PIPE,stderr=subprocess.STDOUT,check=True)
    (report/(skill+'.log')).write_bytes(r.stdout)
    print(skill,r.stdout.decode('utf8')[-220:])