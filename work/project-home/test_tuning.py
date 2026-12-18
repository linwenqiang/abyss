"""Exercise native controls off screen and save only inside isolated copies."""
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import tkinter as tk
import unittest
from unittest.mock import patch

from tuning import Tuning


DEFAULTS = dict(step=8, sensitivity=1.0, smooth=120, ease=0.45, travel=240)


class CameraSettings(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory(dir=Path(__file__).resolve().parent)
        self.addCleanup(temp.cleanup)
        self.base = Path(temp.name)
        self.studio = self.base / 'board-studio.json'
        self.studio.write_bytes(b'untouched')
        self.tune = Tuning(self.base)
        self.path = self.base / 'board-tuning.json'

    def tearDown(self):
        self.assertEqual(self.studio.read_bytes(), b'untouched')
        self.assertFalse(list(self.base.glob('.board-tuning-*')))

    def read(self):
        loaded = Tuning(self.base)
        return {k: getattr(loaded, k) for k in DEFAULTS}

    def panel(self):
        self.root = tk.Tk()
        self.root.withdraw()
        self.addCleanup(self.root.destroy)
        self.addCleanup(self.tune.close)
        self.tune.toggle(self.root)
        self.root.update()
        win = self.tune.window
        self.assertFalse(win.winfo_viewable())
        self.assertIsNone(win.grab_current())
        for key in ('<F8>', '<Escape>'):
            self.assertTrue(win.bind(key))
        scales = [item for item in win.winfo_children() if isinstance(item, tk.Scale)]
        self.assertEqual(len(scales), len(DEFAULTS))
        return dict(zip(DEFAULTS, scales))

    def test_defaults_and_no_write_on_open(self):
        self.assertEqual(self.read(), DEFAULTS)
        self.panel()
        self.tune.toggle(self.root)
        self.assertIsNone(self.tune.window)
        self.assertFalse(self.path.exists())

    def test_bad_data_recovers_per_field_without_overwriting(self):
        for raw in (b'{', b'\xff', b'null', b'[]', b'{"step":false,"ease":NaN,'
                    b'"travel":1e999,"smooth":-1,"sensitivity":"3"}'):
            self.path.write_bytes(raw)
            self.assertEqual(self.read(), DEFAULTS)
            self.assertEqual(self.path.read_bytes(), raw)
        self.path.write_text('{"step":15,"ease":1.1,"travel":0,"smooth":null,"close":42}')
        self.assertEqual(self.read(), dict(DEFAULTS, step=15, travel=0))

    def test_live_changes_save_and_reset(self):
        scales = self.panel()
        updated = dict(step=10.5, sensitivity=1.15, smooth=0, ease=0.75, travel=0)
        for key, value in updated.items():
            scales[key].set(value)
            self.assertEqual(getattr(self.tune, key), value)
        self.root.after(350, self.root.quit)
        self.root.mainloop()
        self.assertEqual(self.read(), updated)
        self.tune.reset()
        self.assertEqual(self.read(), DEFAULTS)
        self.assertEqual({k: s.get() for k, s in scales.items()}, DEFAULTS)

    def test_rapid_close_flushes_and_reopens(self):
        self.panel()['ease'].set(0)
        self.tune.close()
        self.tune.close()
        self.assertEqual(self.read(), dict(DEFAULTS, ease=0))
        self.tune.toggle(self.root)
        self.assertEqual(self.tune._variables['ease'].get(), 0)
        self.assertEqual(self.root.tk.call('after', 'info'), '')

    def test_failed_replace_keeps_previous_settings_and_retries(self):
        self.path.write_text(json.dumps(DEFAULTS))
        scales = self.panel()
        with patch.object(Path, 'replace', side_effect=PermissionError):
            scales['travel'].set(600)
            self.tune._flush()
            self.assertEqual(self.read(), DEFAULTS)
            self.assertEqual(self.tune.travel, 600)
            self.assertIn('保存失败', self.tune._status.cget('text'))
        self.tune.close()
        self.assertEqual(self.read(), dict(DEFAULTS, travel=600))


if __name__ == '__main__':
    unittest.main()
