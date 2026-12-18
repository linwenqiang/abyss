"""首次登记的事实快照，只能对空队列执行。日常不用本文件。"""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import handoff as h

entries = [
    ('Y3-美术', 'ui-console', '试玩控制台', '01a2850e-6e95-7e51-8839-20ee9d57053b',
     ['美术/试玩控制台-04-整屏.png', '美术/试玩控制台-04-设计说明.md', '美术/试玩控制台-02-交互说明.md'],
     '04 稿试小圆角，沿用 02 的交互。可继续调，选定后再备料。清单和调试面板尚未合入。'),
    ('Y3-美术', 'ui-hud-03', '英雄底栏 03', '01a284e2-1956-74a0-82d1-cdced71f6dec',
     ['美术/战斗界面-03-整屏.png', '美术/英雄底栏-03.png'],
     '已认可功能分区。底栏本身仍是静态候选，采用后再拆分头像、底板和动态数值。'),
    ('Y3-策划', 'plan-building-01', '建造玩法 · 第一次对照', '01a284fc-a48d-7551-903d-255ccd8fab2c',
     ['主策划/建造-第一次玩法验证.md'],
     '讨论备用。是否继续试墙位对回血的影响，先看世界观和玩家动机。没有开发排期。'),
    ('Y3-角色与模型', 'model-builder-03', '建筑者 03 样模', '01a284ee-cffd-7e13-a4be-0b36291606f5',
     ['美术/角色/建筑者/03/模型验证与交接.md', '美术/角色/建筑者/建筑者-03-验证包.zip'],
     '原始样模与离线检查。验证施工挥锤、战斗和死亡须分别看动作映射。'),
]

if __name__ == '__main__':
    assert h.current() == h.LEAD
    with h.edit(initial=True) as db:
        for owner, key, name, turn, paths, note in entries:
            h.transition(db, dict(id=key, title=name, rev=0, action='送审', turn=turn,
                                 files=['outputs/' + p for p in paths], note=note), h.LEAD, owner)
        h.transition(db, dict(id='model-builder-03', rev=1, action='确认', scope='隔离验证',
                             turn='01a28505-1377-7412-82ef-4a309368b8c2',
                             note='原窗口获准做隔离副本试看。验证结论由角色窗口留证，不授权替换正式版或复用一次性许可。'),
                     h.LEAD, 'Y3-角色与模型')
