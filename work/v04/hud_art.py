"""Procedural V4 sprites for the candidate copy, using retired 03 tile IDs."""
import hashlib
import json
import math
import random
from xml.etree import ElementTree
from PIL import Image, ImageDraw

IDS = dict(deck=17, skill=82, inventory=41, passive=52, pouch=58, side0=80, side1=81)


def draw(name):
    w, h = dict(deck=(800,142), skill=(87,64), inventory=(103,36),
                passive=(104,104), pouch=(140,124), side0=(64,46), side1=(64,46))[name]
    im = Image.new("RGBA", (2*w, 2*h))
    d = ImageDraw.Draw(im)
    rng = random.Random(8601)
    def polygon(points, color):
        d.polygon([(round(2*x),round(2*y)) for x,y in points], fill=color)

    def rock(m,color):
        a,b=w-m,h-m
        c=min(12,(b-m)*.24)
        polygon([(m+c,m),(a-c,m),(a,m+c),(a-1,b-c),(a-c,b),(m+c,b),(m,b-c),(m,m+c)],color)

    rock(0,"#060e1a")
    rock(1,"#426071" if name!="side1" else "#54ffdf")
    rock(2,"#121c2b")
    rock(4,"#08121f")
    for i in range(w*h//16):
        x,y=rng.uniform(7,w-7),rng.uniform(7,h-7)
        polygon([(x-3,y+2),(x,y-2),(x+5,y-1)],rng.choice(["#101d2c","#132233","#0a1723","#091521"]))
    if name=="deck":
        for side in (0,h):
            sign=1 if not side else -1
            for x in range(0,w-20,16):
                a=rng.randrange(5,15)
                polygon([(x,side+sign*5),(x+8,side),(x+28,side+sign*4),(x+18,side+sign*a)],"#233950")
                polygon([(x,side+sign*5),(x+8,side),(x+23,side+sign*3)],rng.choice(["#476686","#378896","#516487"]))
                polygon([(x+8,side),(x+22,side+sign*3),(x+13,side+sign*3)],"#75d9d9")
    elif name=="passive":
        im=Image.new("RGBA",im.size)
        d=ImageDraw.Draw(im)
        for r in range(103,0,-1):
            glow=math.exp(-((r-77)/9)**2)
            d.ellipse((104-r,104-r,104+r,104+r),fill=(9,round(33+140*glow),round(49+140*glow),255))
        for i in range(3):
            for t in range(130):
                a=i*2*math.pi/3+t*.037
                r=72-t*.52
                x,y=104+r*math.cos(a),104+r*math.sin(a)
                d.ellipse((x-3,y-3,x+3,y+3),fill=(25,120+t,160+t//2))
    elif name=="side0":
        d.arc((54,24,74,51),180,360,fill="#667889",width=5)
        d.rounded_rectangle((49,38,79,64),4,fill="#667889")
        d.ellipse((61,45,67,55),fill="#0c1823")
    elif name=="pouch":
        for x in range(12,130,20):
            y=rng.randrange(23,46)
            polygon([(x,y+19),(x+9,y),(x+18,y+19),(x+17,103),(x,103)],"#75432e")
            polygon([(x,y+19),(x+9,y),(x+7,99),(x+2,101)],"#c88950")
            polygon([(x,y+19),(x+9,y),(x+18,y+19),(x+8,y+14)],"#ffcf86")
        for y in (61,87):
            d.rectangle((18,y*2,262,y*2+14),fill="#503628",outline="#d39759",width=2)
    return im


def install(root,texture):
    repo=root/"custom/CustomImportRepo.local"
    index=repo/"resource.repository"
    xml=index.read_text("utf8")
    entries={e.findtext("Name"):e for e in ElementTree.fromstring(xml).findall(".//Item")}
    result={}
    for name,offset in IDS.items():
        key=str(134290000+offset)
        e=entries[key]
        guid=e.findtext("GUID")
        folder=repo/"Texture"/guid[:2]/("{"+guid+"}")
        meta=folder/"resource.meta"
        old=meta.read_text("utf8")
        path=root/f"editor_table/editoricon/{key}.json"
        info=json.loads(path.read_bytes())
        assert info["name"]=="aby30_"+name and old in xml and info["md5"] in old
        src=root/"custom/OriginalRes/icon"/(info["name"]+".package")/info["res_name"]
        im=draw(name)
        im.save(src)
        digest=hashlib.md5(src.read_bytes()).hexdigest()
        revised=old.replace(info["md5"],digest)
        xml=xml.replace(old,revised)
        meta.write_bytes(revised.encode())
        info.update(md5=digest,size=f"{im.width}X{im.height}")
        path.write_text(json.dumps(info,indent=4),"utf8")
        out=folder/"texture"
        out.write_bytes(texture(im))
        assert out.read_bytes()==texture(Image.open(src).convert("RGBA"))
        result[str(out.relative_to(root))]=hashlib.sha256(out.read_bytes()).hexdigest()
    index.write_bytes(xml.encode())
    assert len(result)==len(IDS)
    return result
