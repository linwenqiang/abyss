from pathlib import Path
import math
from PIL import Image

def make(folder):
    folder.mkdir(exist_ok=True, parents=True)
    paths={}
    for name in ('sac','foam','flesh'):
        im=Image.new('RGBA',(256,128))
        for j in range(128):
            for i in range(256):
                x,y=i/128-1,j/64-1
                r=math.hypot(x,y)
                a=math.atan2(y,x)
                sin,exp=math.sin,math.exp
                if name=='flesh':
                    vein=abs(sin(8*y+2*sin(5*x+y)+sin(11*x+4*y)))
                    v=.52+.16*sin(11*x+3*y)+.1*sin(x+21*y)+.2*exp(-vein*12)
                    alpha=min(1,(1-abs(y))*16,(1-abs(x))*24)
                elif name=='foam':
                    d=r+.065*sin(5*a)+.09*sin(7*a+r*3)+.045*sin(17*a)
                    v=.78+.21*sin(10*x+3*y)
                    alpha=max(0,1-d)**.8+.35*exp(-((d-.66)*17)**2)
                else:
                    v=.88+.12*exp(-((x+.16)**2+(y+.23)**2)*38)
                    alpha=.64*exp(-5*r*r)+.55*exp(-14*r*r)+.4*exp(-((r-.32)*22)**2)
                im.putpixel((i,j),(round(255*v),)*3+(min(255,round(255*alpha)),))
        path=folder/(name+'.png')
        im.save(path)
        paths[name]=path
    for i in range(18):
        name=f'rift{i}'
        paths[name]=folder/(name+'.png')
        tide(i).save(paths[name])
    for name in ('meme_overload','meme_siphon'):
        paths[name]=folder/(name+'.png')
        badge(name).save(paths[name])
    # One small shared fill. The native progress widget clips and interpolates it.
    fill=Image.new('RGBA',(256,16))
    for x in range(256):
        for y in range(16):
            t=x/255
            light=.78+.20*math.sin(math.pi*y/16)+.26*math.exp(-((y-4)/2)**2)
            rgb=(34+80*t,190+47*t,179+35*t)
            alpha=255 if 2<=y<14 and 2<=x<254 else 0
            fill.putpixel((x,y),tuple(min(255,round(c*light)) for c in rgb)+(alpha,))
    paths['surge_fill']=folder/'surge_fill.png'
    fill.save(paths['surge_fill'])
    return paths

def badge(name):
    # Two mirrored carapace halves or inward curling hooks framing a suspended drop.
    from PIL import ImageDraw
    im=Image.new('RGBA',(512,512))
    pen=ImageDraw.Draw(im)
    def shape(color,*points):
        pen.polygon([(8*x,8*y) for x,y in points],fill='#'+color)
    for sign in (1,-1):
        def half(color,*coords):
            shape(color,*[(32+sign*x,y) for x,y in coords])
        if name=='meme_overload':
            half('39143d',(0,62),(24,45),(31,12),(16,22),(9,6),(0,27))
            half('ac52f5',(1,57),(21,43),(27,19),(15,28),(10,13),(2,30))
            half('edaaff',(21,40),(26,20),(16,29))
            half('7025a9',(2,55),(18,42),(14,33),(8,39))
            half('ff9830',(0,58),(16,40),(10,28),(0,34))
        else:
            half('06274b',(0,62),(19,52),(30,33),(28,9),(12,20),(18,21),(19,32),(12,41),(0,44))
            half('16c2d3',(1,57),(17,49),(27,32),(26,15),(18,19),(23,22),(21,34),(13,44),(1,47))
            half('a0ffff',(2,55),(17,47),(25,31),(14,45),(3,49))
            half('1774bc',(5,59),(25,49),(31,36),(18,51))
    if name=='meme_overload':
        shape('56163f',(36,1),(18,33),(30,33),(26,54),(46,23),(34,23))
        shape('ffda52',(34,8),(22,30),(33,30),(29,47),(42,26),(31,26))
        shape('fffac0',(33,16),(26,29),(33,27))
    else:
        shape('05395d',(32,1),(18,29),(23,39),(32,43),(41,39),(46,29))
        shape('53f4ed',(32,7),(21,29),(25,36),(32,40),(39,36),(43,29))
        shape('e1ffff',(32,13),(23,29),(29,33))
        shape('0993cf',(32,39),(41,29),(32,23))
    return im.resize((64,64),Image.Resampling.LANCZOS)

import numpy as np
def tide(i):
    # Original fissure mask and baked UV advection. Independent alpha, no white quad.
    y,x=np.mgrid[-1:1:256j,0:1:256j]
    x=1-x
    sin,cos,exp=np.sin,np.cos,np.exp
    noise=sin(41*x+9*y)+.5*sin(99*x+13*y)+.25*cos(183*x+61*y)
    v=y+.076*noise+.16*sin(10*x)
    d=abs(v)
    rim=abs(y)+.04*noise+.04*cos(18*x+5*y)
    front=i/17
    wave=x-front+.052*cos(6*y)+.024*noise
    foam=exp(-abs(wave)*24)*(1+.25*noise)
    light=exp(-abs(d-.075)*38)+.47*exp(-d*5)
    for j in range(1,8):
        branch=abs(v-(-1)**j*(x-j/8)*3)
        light+=exp(-branch*57)*np.clip(1.2-d,0,1)*(x>j/8)
    edge=exp(-abs(rim-.86)*26)+exp(-abs(x-.96+.015*noise)*55)
    glint=(.5+.5*sin(25*d-21*x+12*front+noise))**7
    a=np.clip(.31+.13*glint+.53*light+foam+.65*edge,0,1)*np.clip((1-rim)*10,0,1)*np.clip((1-x)*48,0,1)
    rgb=np.array([18,5,49])+glint[...,None]*[75,26,123]+(light+foam)[...,None]*[102,245,242]+edge[...,None]*[180,75,255]
    return Image.fromarray(np.clip(np.dstack((rgb,a*255)),0,255).astype('uint8'))
