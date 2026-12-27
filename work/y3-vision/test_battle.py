"""Replay the archived C05 burst without launching Y3."""
import unittest
from pathlib import Path
from unittest.mock import patch
from timeline import verify_battle, parse, decode
from verify import read

folder=Path(__file__).resolve().parents[2]/'outputs/美术/专项调研/Y3战斗观察P1'

class Battle(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data=verify_battle(folder)
        cls.log=(folder/'engine.txt').read_text('utf8')
        cls.tag=cls.data['meta']['tag']

    def test_same_time_different_state(self):
        a,b=self.data['states'][54:56]
        self.assertEqual(a['t'],b['t'])
        self.assertEqual([s['objects']['enemy']['hp'] for s in (a,b)],[132,117])

    def test_y_axis(self):
        self.assertEqual(self.data['states'][33]['objects']['bow']['py'],729.04)

    def test_wrong_target(self):
        log=self.log.replace('10000514 10000515 15','10000514 10000001 15',1)
        with self.assertRaisesRegex(ValueError,'wrong attacker'):
            parse(log,self.tag)

    def test_damage(self):
        with self.assertRaisesRegex(ValueError,'damage mismatch'):
            parse(self.log.replace('15 162.00 147.00','15 162.00 148.00'),self.tag)

    def test_missing_state(self):
        with self.assertRaisesRegex(ValueError,'state sequence'):
            parse(self.log.replace('P1STATE 30 ','OMIT 30 '),self.tag)

    def test_wrong_run(self):
        with self.assertRaisesRegex(ValueError,'wrong run'):
            decode(read(folder/'e2.png'),'p0_000000000000')

    def test_damaged_bit(self):
        im=read(folder/'e2.png')
        class Flip:
            def getpixel(self,pos):
                if pos==(312+12*32,44):
                    return (255,16,192)
                return im.getpixel(pos)
        with self.assertRaisesRegex(ValueError,'damaged marker'):
            decode(Flip(),self.tag)

    def test_first_vs_decoded(self):
        data=self.data
        frame=data['engine'][4]
        self.assertEqual(data['windows'][frame['first']]['state'],70)
        self.assertEqual(data['windows'][frame['window']]['state'],67)
        self.assertEqual(data['excluded'],['p001.png','p002.png'])
        self.assertEqual([e['exact'] for e in data['engine']],[False,False,False,True,True])

    def test_missing_capture(self):
        def lookup(path):
            if path.name=='e3.png': raise FileNotFoundError(path)
            return read(path)
        with patch('timeline.read',lookup),self.assertRaises(FileNotFoundError):
            verify_battle(folder)

if __name__=='__main__':
    unittest.main()
