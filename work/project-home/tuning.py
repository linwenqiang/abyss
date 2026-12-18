"""Local, non-modal camera settings. No dependency on studio or project data."""
import json
from pathlib import Path
import tempfile
import tkinter as tk


# label, default, minimum, maximum, slider increment, display format
FIELDS = {
    'step':        ('每格缩放', 8,    1,   25,  0.5,  '{:g}%'),
    'sensitivity': ('滚轮倍率', 1.0,  0.1, 3,   0.05, '{:.2f} ×'),
    'smooth':      ('缩放过渡', 120,  0,   400, 10,   '{:g} ms'),
    'ease':        ('缓出强度', 0.45, 0,   1,   0.05, '{:.0%}'),
    'travel':      ('定位过渡', 240,  0,   800, 10,   '{:g} ms'),
}


class Tuning:
    def __init__(self, base):
        self.path = Path(base) / 'board-tuning.json'
        self.window = self._pending = None
        self._variables = {}
        self._dirty = False
        try:
            saved = json.loads(self.path.read_text(encoding='utf-8-sig'))
        except (OSError, ValueError, RecursionError):
            saved = {}
        for key, (_, default, low, high, increment, _) in FIELDS.items():
            value = saved.get(key) if isinstance(saved, dict) else None
            if type(value) not in (int, float) or not low <= value <= high:
                value = default
            # Keep the stored value and the slider thumb on the same tick.
            value = round(round(value / increment) * increment, 2)
            setattr(self, key, value)

    def _flush(self):
        if self._pending is not None:
            self.window.after_cancel(self._pending)
            self._pending = None
        if not self._dirty:
            return
        data = {key: getattr(self, key) for key in FIELDS}
        temp = None
        try:
            with tempfile.NamedTemporaryFile('w', encoding='utf-8', dir=self.path.parent,
                                             prefix='.board-tuning-', delete=False) as stream:
                temp = Path(stream.name)
                json.dump(data, stream, indent=2, allow_nan=False)
            temp.replace(self.path)
        except (OSError, ValueError):
            if temp:
                try:
                    temp.unlink(missing_ok=True)
                except OSError:
                    pass
            if self.window:
                self._status.config(text='保存失败，本次仍可用', fg='#a34c22')
        else:
            self._dirty = False
            if self.window:
                self._status.config(text='已保存到本机', fg='#62738b')

    def _changed(self, key, label):
        value = self._variables[key].get()
        label.config(text=FIELDS[key][-1].format(value))
        if value == getattr(self, key):
            return
        setattr(self, key, value)
        self._dirty = True
        self._status.config(text='已生效', fg='#62738b')
        if self._pending is not None:
            self.window.after_cancel(self._pending)
        self._pending = self.window.after(250, self._flush)

    def reset(self):
        for key, (_, default, *_) in FIELDS.items():
            if key in self._variables:
                self._variables[key].set(default)
            else:
                setattr(self, key, default)
        self._dirty = True
        self._flush()

    def close(self, event=None):
        if self.window is not None:
            self._flush()
            for var in self._variables.values():
                for modes,token in var.trace_info():
                    var.trace_remove(modes,token)
            self.window.destroy()
            self.window = None
            self._variables.clear()
            self._status=None
        return 'break'

    def toggle(self, root):
        if self.window is not None:
            return self.close()
        win = self.window = tk.Toplevel(root)
        win.withdraw()
        win.title('画板 · 缩放与定位')
        win.transient(root)
        win.resizable(False, False)
        win.protocol('WM_DELETE_WINDOW', self.close)
        win.bind('<F8>', self.close)
        win.bind('<Escape>', self.close)
        win.config(bg='white', padx=16, pady=12)
        font = ('Microsoft YaHei UI', 10)
        muted, blue = '#62738b', '#3368e9'
        tk.Label(win, text='拖动即生效，过渡设为 0 可关闭动画', font=font,
                 bg='white', fg=muted).grid(row=0, columnspan=3, sticky='w', pady=(0, 8))
        for row, (key, (name, _, low, high, increment, fmt)) in enumerate(FIELDS.items(), 1):
            tk.Label(win, text=name, font=font, bg='white', fg='#192b47').grid(row=row, column=0)
            value = getattr(self, key)
            label = tk.Label(win, text=fmt.format(value), font=font, width=8,
                             bg='white', fg=blue, anchor='e')
            label.grid(row=row, column=2)
            variable = tk.IntVar if isinstance(increment, int) else tk.DoubleVar
            var = self._variables[key] = variable(win, value)
            slider = tk.Scale(win, variable=var, from_=low, to=high, resolution=increment,
                              showvalue=False, orient='horizontal', length=164, width=12,
                              sliderlength=16, bg=blue, activebackground='#224fbf',
                              highlightbackground='white', troughcolor='#e7edf6',
                              sliderrelief='flat', relief='flat', bd=0, takefocus=True)
            slider.grid(row=row, column=1, padx=8, pady=7)
            var.trace_add('write', lambda *_, k=key, l=label: self._changed(k, l))
        footer = tk.Frame(win, bg='white')
        footer.grid(row=len(FIELDS)+1, columnspan=3, sticky='ew', pady=(10, 0))
        self._status = tk.Label(footer, text='自动保存到本机', font=font, bg='white', fg=muted)
        self._status.pack(side='left')
        for title, action in [('关闭', self.close), ('恢复默认', self.reset)]:
            tk.Button(footer, text=title, command=action, relief='flat', bg='#eef4ff',
                      fg=blue, font=font, padx=8).pack(side='right', padx=(6, 0))
        if self._dirty:
            self._flush()
        if root.winfo_viewable():
            win.update_idletasks()
            x = root.winfo_rootx() + root.winfo_width() - win.winfo_reqwidth() - 24
            y = root.winfo_rooty() + 50
            win.geometry(f'+{max(0, x)}+{max(0, y)}')
            win.deiconify()
        return 'break'
