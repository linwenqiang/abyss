"""当前生产画布。旧账本、旧项目卡片和个人画布互相独立。"""
import home
import design_atlas
from version_scene import BLUE,GREEN,SLATE,AMBER

HOME=(-12,-5,1812,903)

def collect():
    out=[]
    root=home.OUT/'美术'
    version=root/'V0.2'
    ui=version/'29-界面送审01'
    tower=version/'31-射击塔送审01'
    terrain=root/'地形探索'
    def add(key,group,title,x,y,w,h,style,lines,**attrs):
        if group=='探索':x-=2040
        c=dict(key=key,group=group,title=title,tag=group,lines=lines,detail=lines,
               x=x,y=y,w=w,h=h,style=style,link='',img='',path=None,**attrs)
        out.append(c)
        return c
    def heading(key,group,code,title,y,sub,tone=BLUE):
        add(key,group,title,0,y,1800,76,'heading',[code,title,sub],code=code,headline=title,sub=sub,tone=tone)
    def photo(group,f,title,foot,x,y,w,h,tone=GREEN,doc=None):
        if not f.is_file():return
        c=add(group+'-'+f.relative_to(root).as_posix(),group,title,x,y,w,h,'picture',
              [foot,str(f.relative_to(home.ROOT))],caption=title,foot=foot,tone=tone)
        c.update(path=f,img=home.ref(f),link=home.ref(doc) if doc else '')
    def status(key,x,y,w,h,title,tag,tone,*lines,doc=None):
        c=add(key,'主线',title,x,y,w,h,'status',[tag,*lines],caption=title,foot=tag,tone=tone)
        if doc:c['link']=home.ref(doc)
    design_atlas.populate(add,photo)
    heading('now','主线','06','V0.2 · 界面重做与可建射击塔',0,'#27   ·   3 / 6 子单已关闭')
    photo('主线',version/'30-实机对照09/实机-对局.png','对局调试 · 隔离实机 09','实机待签字',0,96,1076,647,AMBER,doc=ui/'还原清单.md')
    status('active30',1104,96,696,206,'#30  界面开发','进行中',BLUE,
           '已从 V0.1 派生 work/v02，重做调试台和角色界面。',
           '历史回归 348/348，四档分辨率共八组重放通过。',
           '实机三页已取图。F8 补建材与视觉仍待核验。')
    status('accepted',1104,322,696,190,'#28 规范  ·  #29 界面  ·  #31 射击塔','已合入',GREEN,
           'PR #46、#47 已合并。八张设计图通过本轮评审。',
           '塔造型本版暂用，保留后续替换空间。')
    status('f8-32',1104,532,696,211,'#32  射击塔接入','等待 #30',AMBER,
           '2 木 · 3×3 格 · 可穿行 · 最近目标 · 每秒一击',
           'F8 补 10 建材、调伤害（15）、调射程（600 cm）。',
           '新增两项调节需验证索敌、射程圈同步和防误触。')
    status('baseline',0,767,882,124,'V0.1  当前试玩基线','隔离可玩',GREEN,
           '采木、建墙、守三波。按 F8 调试，右上角重开。双击查看试玩说明。',doc=home.OUT/'V0.1-新架构验证版-试玩清单.md')
    status('bundle33',910,767,890,124,'#33  回归与独立封包','等待 #32',SLATE,
           '核齐 L0–L2 结果与五组 L3 对照。实机视觉由制作人签字。')
    heading('signed-ui','界面','07','调试台与角色界面',966,'#29   ·   3 张通过',GREEN)
    for i,(name,title) in enumerate([('10B-折叠','默认折叠'),('10A-对局','对局调试'),('10A-镜头','镜头与窗口')]):
        photo('界面',ui/(name+'.png'),title,name[:3],i*608,1060,584,370,doc=ui/'还原清单.md')
    heading('signed-tower','射击塔','08','射击塔与战场反馈',1490,'#31   ·   5 张通过   /   本版暂用',GREEN)
    for i,name in enumerate(['01-同框','02-可建','03-禁建','04-选中','05-图标']):
        x,y,w,h=[(0,1584,886,540),(910,1584,434,284),(1366,1584,434,284),(910,1890,434,284),(1366,1890,434,284)][i]
        photo('射击塔',tower/(name+'.png'),['4200 视距同框','可建','禁建','选中','图标五态'][i],
              ['离线设计','青色实线','红色虚线','射程圈','防卫'][i],x,y,w,h,doc=tower/'还原清单.md')
    heading('terrain','探索','05','四人一局与地形探索',0,'视觉候选   ·   未计入正式进度',AMBER)
    shots=sorted((terrain/'四人一局-01').glob('[0-9][0-9]-*.png'))
    movie=terrain/'四人一局-01/退潮之后.mp4'
    for i,f in enumerate(shots):
        photo('探索',f,f.stem.replace('-','  ·  '),'分镜 · 双击查看短片' if i==0 and movie.is_file() else '分镜',
              i%2*912,94+i//2*560,888,536,AMBER,doc=movie if i==0 else None)
    y=94+((len(shots)+1)//2)*560
    for i,f in enumerate(sorted((terrain/'雨隙三种生态-02').glob('[0-9][0-9]-*.png'))):
        photo('探索',f,f.stem[3:],'生态候选',i*608,y,584,370,AMBER)
    for card in out:
        if card['key']=='active30':
            card['detail'] = [*card['lines'],'12 月 21 日 · 09 号隔离构建。折叠、对局和镜头三张实机截图已核对取证记录。尚无制作人实机签字。']
        if card.get('source'):
            card['summary']=design_atlas.OVERVIEW.get(card['key'].removeprefix('rule-'),card.get('foot'))
            card['detail'] = [*card['lines'],card.get('extra',''),'依据 · '+card['source']]
            card['lines'] = list(card['detail'])
    return out
