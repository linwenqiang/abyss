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
    return paths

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
