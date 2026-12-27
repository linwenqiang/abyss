import sys, tempfile, time, unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch
import tkinter as tk
sys.path.insert(0,str(Path(__file__).resolve().parent))
import board, reader

class Reading(unittest.TestCase):
    def test_all(self):
        cards=board.current_scene.collect()
        for c in cards:
            with self.subTest(key=c['key']):
                state,parts,photos,docs=reader.content(c,cards,lambda link:board.safe_asset(board.pathref(link)))
                self.assertTrue(state and parts)
                for photo in photos:self.assertTrue(board.safe_asset(board.pathref(photo['img'])))
                for path in docs:
                    if path.suffix!='.mp4':self.assertTrue(reader.original(path))
                if c['key'] in reader.TOWER:self.assertIn('暂用',state)
        print('verified',len(cards),'cards')

    def test_switch(self):
        root=tk.Tk()
        root.withdraw()
        self.addCleanup(root.destroy)
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            b=board.Board(root,base=Path(tmp))
            camera=b.camera()
            with patch('os.startfile') as launch:
                for c in b.project:
                    x,y=b.center(c)
                    with patch.object(b,'tool',return_value=None):
                        b.double(SimpleNamespace(x=x,y=y))
                    self.assertEqual(c['key'],b.reader.key)
                    self.assertIn(c['title'],b.reader.text.get('1.0','end'))
                b.open_card(b.bykey['rule-tower'])
                r=b.reader
                self.assertIn('暂用',r.text.get('1.0','end'))
                self.assertIn('2 木',r.text.get('1.0','end'))
                r.picture(1)
                r.task.result(timeout=5)
                time.sleep(.03)
                root.update()
                self.assertTrue(r.photo)
                r.enlarge()
                self.assertTrue(r.zoom)
                r.escape()
                self.assertTrue(r.key)
                r.escape()
                self.assertFalse(r.key)
                self.assertEqual(camera,b.camera())
                launch.assert_not_called()
if __name__=='__main__':unittest.main()
