"""Version evidence must be both attributable and still verifiable."""
import hashlib
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
from unittest.mock import patch
import unittest

BASE=Path(__file__).resolve().parent
sys.path.insert(0,str(BASE))
import board as b

class Evidence(unittest.TestCase):
    def setUp(self):
        folder=TemporaryDirectory(dir=BASE)
        self.addCleanup(folder.cleanup)
        root=Path(folder.name)
        self.out=root/'outputs'
        self.out.mkdir()
        self.view=patch.multiple(b.home,ROOT=root,OUT=self.out)
        self.view.start()
        self.addCleanup(self.view.stop)

    def item(self,kind,owner='开发',state='已接入',ver='0.1'):
        file=self.out/('V'+ver)/(kind+'.png')
        file.parent.mkdir(exist_ok=True)
        b.Image.new('RGB',(72,48),'red').save(file)
        digest=hashlib.sha256(file.read_bytes()).hexdigest()
        key='draft' if state=='待确认' else 'artifacts'
        return dict(id=kind,owner='Y3-'+owner,state=state,title='V'+ver+' · '+kind,
                    **{key:{file.relative_to(self.out.parent).as_posix():digest}})

    def test_target_survives_approval(self):
        for state in ('待确认','已确认','已接入'):
            stock=[self.item('据点整屏','美术',state)]
            self.assertEqual(b.evidence(stock,'V0.1')['target']['state'],state)
            self.assertFalse(b.evidence(stock,'V0.10'))

    def test_stages_are_independent(self):
        items=[self.item('研制过程图',state='已确认'),self.item('实机截图'),self.item('整屏','美术','待确认')]
        stages=b.evidence(items,'V0.1')
        self.assertEqual(set(stages),{'target','wip','final'})
        Path(stages['final']['path']).write_bytes(b'changed')
        self.assertEqual(set(b.evidence(items,'V0.1')),{'target','wip'})
        self.assertEqual(b.evidence(items,''),{})

    def test_no_sample_as_final(self):
        for stock in [self.item('实机截图','美术'),self.item('实机截图',state='待确认'),
                      self.item('实机截图',state='已确认'),self.item('实机截图',state='已撤回'),
                      self.item('独立副本实机截图'),dict(self.item('实机截图'),scope='隔离验证'),
                      dict(self.item('实机截图'),title='V0.10 测试'),self.item('实机截图',ver='0.10')]:
            self.assertFalse(b.evidence([stock],'V0.1'))

if __name__=='__main__':unittest.main(verbosity=2)
