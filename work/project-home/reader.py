"""Read-only board inspector. Keep reading state separate from canvas coordinates."""
import json
import os
import re
import tkinter as tk
from tkinter import messagebox
from concurrent.futures import ThreadPoolExecutor
from PIL import Image, ImageTk
import home
from design_atlas import SOURCES

TOWER = {'rule-tower','rule-model','rule-tower-art','rule-circle','rule-damage','scale-射击塔','f8-32'}
UI = {'rule-hud','rule-panel','rule-debug','rule-hero','active30'}
RELATED = {
    '世界':'aim middle pressure', '探索':'worldmap camp coop',
    '美术':'actors size', '界面':'panel hud debug', '主线':'approval quality',
    '射击塔':'tower damage circle model tower-art order',
}
POOL = ThreadPoolExecutor(max_workers=1)

def content(card, cards, resolve):
    key, group = card['key'], card['group']
    tower = group=='射击塔' or key in TOWER
    ui = group=='界面' or key in UI
    status = card.get('foot',card.get('sub',''))
    if tower:
        status = ('接入等待 #30' if key=='f8-32' else 'V0.2 规则已定，数值为试玩初值')+'  ·  塔造型仅本版暂用'
    elif group=='探索':
        status = '视觉候选  ·  未定版'
    elif group=='界面':
        status = '设计稿通过  ·  实机另验'
    elif group=='主线' and card['style']=='picture':
        status = '隔离实机  ·  待签字'
    sections, files, pictures = [], [], []
    def add(c):
        lines = [s for s in c['detail'] if s and not s.startswith('依据 · ') and s!=c.get('foot')]
        if c['style']=='scale':lines[0]='相对高度  '+lines[0]
        sections.append((c['title']+'  ·  '+c['foot'] if c!=card else '设计说明',lines))
    if card['style'] not in ('picture','heading'):add(card)
    if tower or ui or key in ('accepted','rule-approval'):
        files.append(home.ROOT/SOURCES['拍板'])
    if group=='探索':files.append(home.ROOT/SOURCES['地图'])
    if card.get('source') in SOURCES.values():files.append(home.ROOT/card['source'])
    doc = resolve(card.get('link'))
    if doc:files.append(doc)
    if tower:files.extend(home.ROOT/SOURCES[n] for n in ('战斗','建造','塔稿'))
    if ui:files.append(home.ROOT/SOURCES['界面稿'])
    if card['style']=='heading':
        items = [c for c in cards if c['group']==group and c['style']!='heading']
        if group=='美术':
            items=[c for c in items if (c['style']=='scale')==(not card['code'])]
        sections.append(('分区内容', [c['title']+'  ·  '+(c.get('summary') or c['lines'][0]) for c in items]))
    if card.get('img'):pictures.append(card)
    if tower or ui or key=='rule-approval':
        groups = ['射击塔'] if tower else ['界面'] if ui else ['界面','射击塔']
        pictures.extend(c for c in cards if c['group'] in groups and c.get('img') and c!=card)
    elif card['style']=='heading' or key in ('rule-look','rule-actors','rule-aim','rule-worldmap'):
        target='探索' if key=='rule-worldmap' else group
        pictures.extend(c for c in cards if c['group']==target and c.get('img'))
    names = RELATED['射击塔'] if tower else RELATED['界面'] if ui else RELATED.get(group,'')
    if tower or ui or card['style'] in ('picture','heading') or group=='主线':
        index={c['key']:c for c in cards}
        for name in names.split():
            other=index.get('rule-'+name)
            if other and other!=card:add(other)
    return status,sections,pictures,list(dict.fromkeys(files))

def original(path):
    text=path.read_text(encoding='utf-8-sig')
    if path.suffix=='.json':
        data=json.loads(text)
        if path.name=='决定.json':data=data['v02-review-01']
        return '\n\n'.join(data[k] for k in ('title','design','technical','inherit','next','source') if data.get(k))
    rows=[]
    for line in text.splitlines():
        if re.fullmatch(r'[\s|:-]+',line):continue
        line=re.sub(r'\[([^\]]+)\]\([^)]+\)',r'\1',line)
        line=line.strip(' |').lstrip('#> ').replace('**','')
        if line:rows.append(line.replace(' | ','　·　'))
    return '\n\n'.join(rows)

def load_image(path,w,h):
    with Image.open(path) as im:
        im.thumbnail((w,h),Image.Resampling.LANCZOS)
        return im.convert('RGBA')

class Reader:
    def __init__(self,board,resolve):
        self.board=board
        self.resolve=resolve
        self.frame=tk.Frame(board.root,bg='white',highlightthickness=1,highlightbackground='#cdd9e4')
        self.zoom=None
        self.job=None
        self.task=None
        self.key=None
        self.frame.bind('<Configure>',self.resize)

    def resize(self,e):
        if self.key and e.width!=self.width and e.width>100:
            self.width=e.width
            if self.pictures:self.picture(self.i)

    def cancel(self):
        if self.job:self.frame.after_cancel(self.job)
        if self.task:self.task.cancel()
        self.job=self.task=None

    def close(self):
        self.cancel()
        if self.zoom:self.zoom.destroy()
        self.zoom=None
        self.key=None
        self.frame.place_forget()
        for w in self.frame.winfo_children():w.destroy()
        self.photo=None

    def escape(self):
        if self.zoom:
            self.zoom.destroy()
            self.zoom=None
        else:self.close()

    def button(self,parent,label,fn,side='left'):
        b=tk.Button(parent,text=label,command=fn,bg='#edf3fa',fg='#235786',font=('Microsoft YaHei UI',10),
                    relief='flat',bd=0,padx=9,pady=4,cursor='hand2',takefocus=False)
        b.pack(side=side,padx=3,pady=3)
        return b

    def show(self,c):
        self.close()
        self.key=c['key']
        status,sections,self.pictures,files=content(c,self.board.project,self.resolve)
        self.width=min(530,round(self.board.width*.46))
        f=self.frame
        f.place(relx=1,x=-8,y=74,anchor='ne',width=self.width,relheight=1,height=-84)
        f.lift()
        bar=tk.Frame(f,bg='white')
        bar.pack(fill='x',padx=12,pady=7)
        self.button(bar,'关闭  ×',self.close,'right')
        tk.Label(bar,text=c['group']+'   /   详情',bg='white',fg='#496888',font=('Microsoft YaHei UI',10)).pack(side='left')
        scroll=tk.Scrollbar(f)
        scroll.pack(side='right',fill='y')
        t=self.text=tk.Text(f,bg='white',wrap='char',bd=0,highlightthickness=0,padx=18,pady=8,
            font=('Microsoft YaHei UI',11),fg='#253850',spacing2=4,spacing3=7,yscrollcommand=scroll.set)
        scroll.config(command=t.yview)
        t.pack(fill='both',expand=True)
        for tag,size,color in [('title',16,'#172d47'),('state',11,'#a75816' if any(s in status for s in ('暂','待','候选','预留')) else '#126e67'),('head',12,'#25588a')]:
            t.tag_configure(tag,font=('Microsoft YaHei UI',size,'bold'),foreground=color,spacing1=5)
        t.insert('end',c['title']+'\n','title')
        t.insert('end',status+'\n','state')
        if self.pictures:
            row=tk.Frame(t,bg='white')
            if len(self.pictures)>1:
                self.button(row,'‹',lambda:self.picture(self.i-1))
                self.button(row,'›',lambda:self.picture(self.i+1))
            self.button(row,'放大',self.enlarge)
            self.counter=tk.Label(row,bg='white',fg='#526681')
            self.counter.pack(side='left')
            t.window_create('end',window=row)
            t.insert('end','\n')
            self.pic=tk.Label(t,bg='#eff3f7',cursor='hand2')
            self.pic.bind('<Button-1>',lambda e:self.enlarge())
            t.window_create('end',window=self.pic)
            t.insert('end','\n')
            for widget in [row,*row.winfo_children(),self.pic]:
                widget.bind('<MouseWheel>',lambda e:t.yview_scroll(-3 if e.delta>0 else 3,'units'))
            self.picture(0)
        for heading,lines in sections:
            t.insert('end',heading+'\n','head')
            for line in lines:t.insert('end',line+'\n')
        for path in files:
            t.insert('end','依据  ·  '+path.name+'\n','head')
            if path.suffix in ('.md','.txt','.json'):
                try:t.insert('end',original(path)+'\n')
                except (OSError,ValueError,KeyError,TypeError):t.insert('end','原文暂不可用，请刷新资料。\n')
            if path.is_file():
                row=tk.Frame(t,bg='white')
                self.button(row,'播放短片' if path.suffix=='.mp4' else '打开原资料',lambda p=path:self.open(p))
                t.window_create('end',window=row)
                t.insert('end','\n')
        t.config(state='disabled')
        t.yview_moveto(0)

    def open(self,path):
        try:os.startfile(str(path))
        except OSError:messagebox.showwarning('资料不可用','请刷新资料。',parent=self.frame)

    def picture(self,i):
        self.cancel()
        self.i=i%len(self.pictures)
        c=self.pictures[self.i]
        self.counter.config(text=f'{self.i+1} / {len(self.pictures)}  '+c['title'][:12])
        self.pic.config(image='',text='正在载入…')
        self.path=self.resolve(c['img'])
        if not self.path:
            self.pic.config(text='图片暂不可用')
            return
        self.task=POOL.submit(load_image,self.path,max(160,self.width-64),300)
        self.job=self.frame.after(15,self.ready)

    def ready(self):
        self.job=None
        if not self.task.done():
            self.job=self.frame.after(15,self.ready)
            return
        try:
            self.photo=ImageTk.PhotoImage(self.task.result(),master=self.frame)
            self.pic.config(image=self.photo,text='')
        except (OSError,ValueError,tk.TclError):self.pic.config(text='图片暂不可用')

    def enlarge(self):
        if not self.path or self.zoom:return
        z=self.zoom=tk.Frame(self.board.root,bg='#142234')
        z.place(x=0,y=0,relwidth=1,relheight=1)
        z.lift()
        self.button(z,'返回详情  ×     ·     双击切换原大与适屏，拖动查看',self.escape,'top')
        canvas=tk.Canvas(z,bg='#142234',highlightthickness=0)
        canvas.pack(fill='both',expand=True)
        def display(full=False):
            try:
                w,h=(6000,6000) if full else (self.board.width-24,self.board.height-66)
                canvas.photo=ImageTk.PhotoImage(load_image(self.path,w,h),master=z)
                canvas.delete('all')
                x=max(w if not full else self.board.width,canvas.photo.width())//2
                y=max(self.board.height-50,canvas.photo.height())//2
                canvas.create_image(x,y,image=canvas.photo)
                canvas.config(scrollregion=(0,0,2*x,2*y))
                canvas.full=full
            except (OSError,ValueError):self.escape()
        display()
        canvas.bind('<Double-Button-1>',lambda e:display(not canvas.full))
        canvas.bind('<Button-1>',lambda e:canvas.scan_mark(e.x,e.y))
        canvas.bind('<B1-Motion>',lambda e:canvas.scan_dragto(e.x,e.y,gain=1))
