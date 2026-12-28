"""Original, seeded material synthesis. All timing in seconds."""
from pathlib import Path
import numpy as np,soundfile as sf
from scipy.signal import butter,sosfilt,fftconvolve
root=Path(__file__).resolve().parent/"samples"
root.mkdir(exist_ok=True)
R=48000
rng=np.random.default_rng(170027)
U=rng.uniform
def time(d):return np.arange(round(d*R))/R
def peak(x):return x/(abs(x).max()+1e-12)
def band(x,l,h):return sosfilt(butter(3,[l,h],fs=R,btype='bandpass',output='sos'),x)
def noise(t,l,h):
    x=band(rng.normal(size=len(t)),l,h)
    return x/(np.std(x)+1e-12)
def env(t,a,d):return -np.expm1(-t/a)*np.exp(-t/d)
def put(x,delay,grain,g=1):
    i=round(delay*R); n=min(len(grain),len(x)-i)
    if n>0:x[i:i+n]+=grain[:n]*g
def chirp(t,f):return np.sin(np.cumsum(f)*2*np.pi/R)
def rub(t,lo,hi,speed):
    return noise(t,lo,hi)*np.clip(.68+.36*noise(t,speed,3*speed),.03,1.7)
def shell(base,life,texture):
    t=time(life*7)
    x=0
    for p in (1,1.41,2.06,2.9,4.83,6.73):
        if p*base<11900:x+=chirp(t,base*p*U(.93,1.07)*(1+.01*noise(t,60,240)))*env(t,.00015,life/p**.4)/p**.4
    return peak(x+texture*noise(t,1050,10400)*env(t,.00011,life*.47))
def wet(x,offset,density,scale):
    for _ in range(density):
        a=U(.001,.23);f=U(300,2600)*scale
        t=time(U(.012,.057))
        y=chirp(t,f*(1+U(.05,.7)*(t/t[-1])**.7+.04*noise(t,20,230)))
        put(x,offset+a,(y+.53*noise(t,f*.72,f*1.5))*env(t,.00072,t[-1]*.17),U(.04,.22)*np.exp(-6*a))
def room(x,mix,length):
    t=time(length);ir=noise(t,140,4200)*env(t,.004,length*.18)
    ir[:int(.017*R)]=0
    for delay,g in [(.019,.44),(.034,-.3),(.059,.17),(.087,-.11)]:
        ir[int(delay*R)]+=g*np.linalg.norm(ir)
    return x+mix*fftconvolve(x,ir/np.linalg.norm(ir))[:len(x)]
def body(t,f,d):
    rumble=rub(t,48,176,22)
    return (chirp(t,f*(.72+1.49*np.exp(-t/.026))+.04*f*noise(t,31,95))+.56*rumble+.18*noise(t,185,550))*env(t,.007,d)
def membrane(x,at,scale):
    # Separating fluid film, lobes break into small clustered air pockets.
    for j in range(9):
        start=at+U(0,.16)
        f=scale*U(290,930)
        for n in range(5):
            t=time(.043);d=U(.002,.006)
            pitch=f*(1+.28*n)*(1+U(.3,1.2)*np.sin(t*92))
            q=chirp(t,pitch*(1+noise(t,95,230)*.07))
            q+=.53*noise(t,.79*f,1.48*f)
            put(x,start+n*d,q*env(t,.00038,d*1.52),U(.085,.29))
    for start in [at+.045,at+.12,at+.202]:
        t=time(.09)
        x0=U(520,1280)*scale
        z=chirp(t,x0*(1+.72*np.sin(50*t)+.04*noise(t,20,97)))
        put(x,start,z*env(t,.001,.011),.185)
def hit(i):
    t=time([.51,.57,.47][i]);x=np.zeros_like(t)
    for j in range([6,10,4][i]):
        a=0 if j==0 else rng.exponential(.016)
        put(x,a,shell([980,680,1250][i]*U(.76,1.29),U(.004,.015),.9),1.67 if not j else U(.26,.77))
    put(x,.009,body(t,[111,89,139][i],.054),1.09)
    put(x,.019,rub(t,220,1230,78)*env(t,.005,.047),.47)
    put(x,.045,rub(t,690,5000,39)*env(t,.018,.055),.17)
    wet(x,.032,[78,54,102][i],[1,.73,1.18][i])
    membrane(x,[.057,.080,.041][i],[.91,.69,1.21][i])
    return room(np.tanh(x*1.15),.115,.32)
def alarm():
    t=time(1.46);x=np.zeros_like(t)
    # Two unequal vacuum pulls and a rough, accelerating tension crest.
    for start,d,g in [(0,.26,1),(.255,.87,1.18)]:
        q=time(d);f=q/d
        suction=(rub(q,165,760,23)*.68+rub(q,1240,4850,55)*.19)
        put(x,start,suction*np.sin(f*np.pi)**.8*(.4+f),g)
    for a in [0,.245,.882]:
        put(x,a,shell(430,.034,.4),.78)
        wet(x,a,42,.72)
    membrane(x,.015,.76)
    membrane(x,.34,.61)
    pulse=(.55+.45*np.sin(2*np.pi*(7*t+6*t*t)))**1.8
    tension=np.clip(t/.82,0,1)**.7*np.clip((1.32-t)/.38,0,1)**2
    for ratio in [1,1.035,1.88,2.75,4.13]:
        f=(65+68*t**1.4+15*np.sin(10*t))*ratio*(1+.062*noise(t,8,42))
        x+=chirp(t,f)*(.7+pulse)*tension*.49/ratio**.65
    for a in np.cumsum(np.geomspace(.107,.024,18)):
        put(x,a,shell(U(280,660),.019,.37),.25+.47*a)
    x+=rub(t,320,1420,13)*tension*.21
    x+=noise(t,38,98)*env(t,.055,.37)*.63
    return room(np.tanh(x*.88),.28,.61)
def ram():
    t=time(1.25);x=body(t,76,.146)*1.85
    for a in (.001,.017,.051,.078):
        put(x,a,shell(U(188,355),U(.024,.05),.65),U(.75,1.65))
    x+=rub(t,83,940,19)*env(t,.0006,.093)*.94
    for _ in range(65):
        a=U(.056,.79)
        put(x,a,shell(U(420,2600),U(.003,.017),.8),U(.11,.44)*np.exp(-3.5*a))
    wet(x,.11,32,.71)
    return room(np.tanh(x*.96),.29,.82)
def camp():
    t=time(13)
    x=0
    for l,h,g in [(34,86,.55),(91,175,.28),(197,320,.13),(380,825,.056),(920,2060,.024)]:
        x+=noise(t,l,h)*g*(.72+.22*np.sin(U(.6,1.5)*t+U(0,6))+.11*np.sin(U(2,3)*t))
    x+=rub(t,205,1330,1.2)*.043
    # Equal-power overlap, continuation after the discarded head.
    z=x[R:].copy();theta=np.linspace(0,np.pi/2,R)
    z[-R:]=z[-R:]*np.cos(theta)+x[:R]*np.sin(theta)
    return z
def ember():
    t=time(.89);x=rub(t,280,4600,25)*env(t,.016,.26)*.028
    for a,g in [(0,.67),(.013,.24),(.092,.43),(.309,1),(.328,.53),(.555,.14)]:
        put(x,a,shell(U(480,1430),U(.002,.011),1.56),g)
        put(x,a,noise(t,350,1090)*env(t,.0007,.009),.32*g)
    return room(x,.12,.19)
def save(k,x):
    if k!='camp':
        x=band(x,32,14000);x[-960:]*=np.linspace(1,0,960)
    sf.write(root/(k+'.wav'),peak(x)*.78,R,subtype='PCM_16')
def ensure_bank():
    # WAVs are generated build artifacts. Check every filename demanded by the player.
    import subprocess,sys,re
    code=(root.parent/'CampMix.cs').read_text('utf8')
    expected=set(re.findall(r'"([a-z0-9]+)"',code.split('foreach(string key in new[]{')[1].split('}')[0]))
    assert len(expected)==40
    if any(not (root/(name+'.wav')).is_file() for name in expected):
        subprocess.run([sys.executable,'-B',__file__],check=True)
    assert {p.stem for p in root.glob('*.wav')}==expected

if __name__=='__main__':
    for i in range(3):save('hit'+str(i+1),hit(i))
    for key,fn in [('warning',alarm),('ram',ram),('camp',camp),('ember',ember)]:save(key,fn())
    # Materials: damp wood, resonant carapace, fractured crystal, collapsing gas.
    def strike(f,d,grit,wetness=0):
        t=time(d)
        x=body(t,max(68,f*.24),d*.137)*.83
        put(x,0,shell(f,d*.055,grit),1.4)
        for j in range(11):
            put(x,U(.006,d*.35),shell(f*U(.65,2.8),U(.003,.014),grit),U(.04,.41))
        if wetness:membrane(x,.009,wetness)
        return room(x,.18,d*.65)
    for name,f,d,g,w in [('wood',412,.25,.48,0),('shot',926,.21,1.2,.92),
            ('fin',435,.31,.81,.6),('bell',635,.56,.25,.7),('snap',1230,.36,.74,1),
            ('death',268,.62,.56,.49),('injury',315,.66,.53,.55),('eel',830,.41,.31,1.1)]:
        for i in ('','b'):
            x=strike(f*U(.87,1.12),d,g,w)
            t=time(d)
            if name=='shot':x+=rub(t,1120,5800,27)*env(t,.001,.03)*.62
            if name in ('injury','death'):x+=rub(t,88,660,15)*env(t,.034,.17)
            save(name+i,x)
    for name,parts in dict(build=[239,391,177],slot=[642,944,1560],insert=[935,453],
            ore=[1133,1810],expose=[175,744,1360],cut=[1710,730,243],
            breakwall=[280,216,147,118],overload=[317,510,268],
            win=[268,493,729,1080],lose=[317,162,91],wave=[151,184]).items():
        long=name in ('win','lose','wave')
        t=time(2.1 if long else .86)
        x=np.zeros_like(t)
        for j,f in enumerate(parts):
            offset=j*(.232 if long else .069)
            put(x,offset,strike(f,.52,.36,.71 if name in ('cut','overload','insert') else 0),.77)
            if long or name in ('ore','slot','expose'):
                put(x,offset,shell(f,.28 if long else .105,.13),.74)
        if long:x+=rub(t,82,680,18)*env(t,.16,.45)*.44
        if name=='breakwall':x+=ram()[:len(t)]*.78
        if name=='cut':put(x,0,rub(t,730,4900,27)*env(t,.002,.075),.83)
        save(name,room(x,.35,.68))
    for name,f in [('blast',96),('burst',63)]:
        t=time(1.18);x=body(t,f,.218)*1.52
        x+=rub(t,80,1120,22)*env(t,.002,.164)*1.33
        for j in range(4):membrane(x,.053*j,.52+j*.19)
        put(x,.004,shell(300,.068,1.32),1.4)
        save(name,room(x,.34,.81))
    t=time(1.2);x=rub(t,360,2130,27)*.21*t
    for j,a in enumerate([0,.48,.81,1.035]):
        put(x,a,strike(530+165*j,.16,.6,1),.71+j*.15)
    save('fuse',x)
    for name,f,d in [('charge',128,.75),('fan',217,1.16),('line',104,1.24)]:
        t=time(d);q=t/d
        x=(rub(t,90,570,21)+rub(t,610,3040,36)*.39)*np.sin(np.pi*q)**.78
        for a in ([0,.17,.36] if name=='fan' else [0,.31]):
            put(x,a,shell(f,.121,.42),1.7)
        if name!='charge':x+=alarm()[:len(t)]*.58
        save(name,room(x,.18,.37))
