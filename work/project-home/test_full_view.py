"""Replay a full production board without Tk or personal state."""
from pathlib import Path
import sys, tempfile, unittest
from time import perf_counter
from unittest.mock import patch
sys.path.insert(0,str(Path(__file__).resolve().parent))
import board

class FullView(unittest.TestCase):
    def test_cached_pan_and_zoom(self):
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            b=board.Board(base=Path(tmp),size=(2560,1369))
            b.overview()
            print('cards',len(b.project),flush=True)
            def frame():
                start=perf_counter()
                b.render()
                return round((perf_counter()-start)*1000,1)
            print('cold ms',frame(),flush=True)
            misses=[]
            for mode in ('idle','pan','zoom'):
                b.quick=mode!='idle'
                b.animation=mode=='zoom'
                frame()
                times=[]
                with patch.object(board.v,'card_image',wraps=board.v.card_image) as draw,patch.object(b,'preview_tile',wraps=b.preview_tile) as resize:
                    for i in range(3):
                        b.ox+=2
                        if mode=='zoom':b.z*=1.008
                        times.append(frame())
                    print(mode,times,'redraws',draw.call_count,'previews',resize.call_count,flush=True)
                    misses.append((draw.call_count,resize.call_count if mode!='zoom' else 0))
            with patch.object(board.v,'card_image',wraps=board.v.card_image) as draw:
                b.z=.331
                print('detail transition ms',frame(),'redraws',draw.call_count)
                self.assertEqual(draw.call_count,0,'do not typeset all details on a wheel frame')
            b.animation=None
            b.quick=False
            frame()
            self.assertIn(('rule-aim',1),b.cache)
            self.assertEqual(misses,[(0,0)]*3,'stationary content should survive consecutive full frames')
if __name__=='__main__':unittest.main()
