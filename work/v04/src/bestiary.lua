-- 纯数据，构建与运行共读。距离为 cm，yaw 为物编弧度，朝向仍由 Y3 返回角度。
-- 已登记模型可复用。独立新资源另须登记原生包、补齐文件指纹。
local family={
    yaw=-math.pi/2, fps=24, deathSeconds=1.7,
    clips={walk='walk',idle='idle1',attack='attack1_x',death='die'},
    radius=70,reach=150,heroReach=110,barOffset=27,badgeOffset=-5,
    siege=1,attackSpeed=65,interval=1.35,
}
local kinds={
    fin={
        healthOffset=46,name='逐热镰鳍',pack='01_m1',model=134255819,size=.445,peak=11,top=75,rx=80,ry=106,
        hp=68,power=11,speed=345,armor=0,color={255,163,66},
        threat={active=2600},
    },
    ram={
        healthOffset=60,name='伏棘吞垒兽',pack='02_m2',model=134249948,size=.500,peak=15,top=165,rx=96,ry=120,
        hp=210,power=19,speed=165,armor=8,color={175,235,88},siege=2,
        threat={structure=250,durability=3,durabilityCap=900,seekEmpty=true},
    },
    bell={
        healthOffset=71,name='悬潮鸣囊',pack='03_m3',model=134266583,size=.565,peak=18,top=250,rx=82,ry=112,
        hp=105,power=13,speed=210,armor=1,color={70,224,255},ranged=true,reach=500,
        threat={nearby=190,fire=680,seekEmpty=true},
    },
    sac={
        healthOffset=51,name='过载爆囊',pack='05_m5',model=134272098,size=.368,peak=14,top=156,rx=86,ry=96,
        hp=70,power=9,speed=226,armor=0,color={255,92,38},threat={structure=600,seekEmpty=true},
    },
    eel={
        healthOffset=55,name='汲光灯鳗',pack='06_m6',model=134218397,skillClip='skill',size=.364,peak=15,top=170,rx=86,ry=110,
        hp=110,power=8,speed=325,armor=1,color={98,255,212},threat={active=4000},
    },
    boss={
        healthOffset=112,name='渊潮巨饕',pack='10_boss',model=134270756,size=1.010,peak=25,top=345,rx=225,ry=250,
        hp=780,power=28,speed=155,armor=5,color={255,52,89},siege=1.5,
        radius=145,reach=220,barOffset=54,threat={nearby=190,socket=230,seekEmpty=true},
        boss={
            first=4,
            phases={
                {threshold=1,label='破阵',skills={
                    {name='渊流冲撞',shape='line',length=620,half=205,trigger=425,windup=1.5,cooldown=3,structure=94,hero=75},
                    {name='吞潮蓄能',shape='circle',radius=680,trigger=600,windup=3.5,cooldown=4,structure=110,hero=88,energy=90},
                }},
                {threshold=.5,label='半血招群',summon={kind='fin',count=4},skills={
                    {name='裂潮唤群',shape='fan',angle=96,radius=535,trigger=425,windup=2,cooldown=5,structure=94,hero=75},
                    {name='吞潮蓄能',shape='circle',radius=680,trigger=600,windup=3.5,cooldown=4,structure=110,hero=88,energy=90},
                }},
            },
        },
    },
}
for id,k in pairs(kinds) do
    for name,default in pairs(family) do if k[name]==nil then k[name]=default end end
    k.id=id
end
return {
    kinds=kinds,default='fin',manual={hp=162,power=18,speed=210,armor=0},
    waves={{'fin','fin','ram'},{'ram','fin','bell','fin','sac'},{'ram','fin','bell','fin','ram','bell','eel','sac'}, {'boss'}},
    affixes={{'G','X'},{'Z','E',[5]='O'},{'F',[3]='C',[7]='L'},{'ZC'}},
}
