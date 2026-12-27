"""Read-only fixture tests. Negative cases modify only temporary copies of text."""
import unittest
from pathlib import Path
from unittest.mock import patch
from verify import read, verify

archive = Path(__file__).resolve().parents[2]/'outputs/美术/专项调研/Y3视觉V1'
sample = archive/'复测'

class Vision(unittest.TestCase):
    def test_old_border(self):
        with self.assertRaisesRegex(ValueError,'2560x1421'):
            read(next((archive/'旧错').glob('*.png')))

    def test_valid_dynamic_difference(self):
        for folder in (sample,archive/'2K'):
            pairs=verify(folder)
            self.assertEqual(len(pairs),4)
            self.assertTrue(any(not pair['exact'] for pair in pairs))

    def check_failure(self,changes,error):
        original=Path.read_text
        def substitute(path,*args,**kwargs):
            data=original(path,*args,**kwargs)
            return changes[path.name](data) if path.name in changes else data
        with patch.object(Path,'read_text',substitute),self.assertRaisesRegex(ValueError,error):
            verify(sample)

    def test_client(self):
        self.check_failure({'window.csv':lambda s:s.replace('2560,1440','2560,1421')},'client size')

    def test_camera(self):
        move=lambda s:s.replace('-925.0','-745.0')
        self.check_failure({'camera.txt':move,'engine.txt':move},'camera mismatch 3')

    def test_rock_at_same_position(self):
        self.check_failure({'engine.txt':lambda s:s.replace('134255334','134223103')},'model mismatch')

    def test_no_pair(self):
        self.check_failure({'window.csv':lambda s:s.split(',4,')[0].rsplit('\n',1)[0]},'no window sample after shot 4')

    def test_engine(self):
        self.check_failure({'engine.txt':lambda s:s.replace('P0SIZE 2 2560 1440','P0SIZE 2 2560 1421')},'engine size')

    def test_isolation(self):
        self.check_failure({'90.session':lambda s:s.replace('workWindows=0','workWindows=1')},'isolation')

if __name__=='__main__':
    unittest.main()
