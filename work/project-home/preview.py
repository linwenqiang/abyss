"""用实际画板渲染器输出示例。视角、便签、贴图、连线只写入临时工作区。"""
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

BASE = Path(__file__).resolve().parent
sys.path.insert(0, str(BASE))
import board as b


def main():
    with TemporaryDirectory(dir=BASE) as temp:
        view = b.Board(base=Path(temp), size=(1440, 900))
        view.render().save(BASE / '画板预览.png')
        view.width, view.height = 1800, 1050
        view.fit()
        view.render().save(BASE / '画板全貌.png')

        view.width, view.height = 1600, 900
        view.command('gallery')
        view.render().save(BASE / '交付对照.png')
        view.width, view.height = 2560, 1369
        view.command('home')
        view.render().save(BASE / '画板大屏.png')
        art = b.home.OUT / '美术'
        hero = art / '角色/建筑者/建筑者-02-三视图.png'
        scene = art / 'V0.1/第1稿/据点-01-整屏.png'
        if not (hero.is_file() and scene.is_file()):
            print('示例图未齐，跳过创作示例')
            return
        view.width, view.height = 1366, 820
        view.command('studio')
        a = view.insert('image', hero, view.world(104, 235))
        n = view.insert('note', '建筑者的背影\n俯视时，能不能一眼从背包和锤子认出队友？', view.world(552, 239), 'yellow')
        m = view.insert('note', '两个人守北门\n如果我转身去修墙，队友能看清我正在修哪一段吗？', view.world(485, 520), 'mint')
        c = view.insert('image', scene, view.world(877, 439))
        for src, dst in [(a, n), (n, m), (m, c)]:
            assert view.connect(src, dst)
        view.command('pick')
        view.render().save(BASE / '创作示例.png')


if __name__ == '__main__':
    main()
