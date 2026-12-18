"""Read the shortcut bytes without activating any Windows shell object."""
from pathlib import Path
import struct
from check import DEMO

def shortcut(live,version='03.2.2',name='开始试玩-统一控制台.lnk'):
    path=live.parent/name
    b=path.read_bytes()
    def val(pos,length=4):
        return int.from_bytes(b[pos:pos+length],'little')
    assert val(0)==76 and val(60)==3
    flags=val(20)
    assert flags&0xe3==0xe3
    index=78+val(76,2)
    target=Path(b[index+val(index+16):].split(b'\0')[0].decode('ascii'))
    index+=val(index)
    strings={}
    for mask in [4,8,16,32,64]:
        if flags&mask:
            size=val(index,2)*2
            strings[mask]=b[index+2:index+2+size].decode('utf-16le')
            index+=2+size
    assert target.is_file() and target==Path(r'E:\y3\games\2.0\game\Engine\Binaries\Win64\Game_x64h.exe')
    assert Path(strings[16])==target.parent and version in strings[4]
    project=live/live.name.removeprefix('Y3-').replace('-Demo','')
    args=f'--dx11 --start=Python --python-args="type@editor_game,subtype@editor_game,editor_map_path@{project},level_id@128806564327450019242886388006699687737,release@true,lua_dummy@sp ce" --plugin-config=Plugins-PyQt'
    assert strings[32]==args and (project/'header.project').is_file()
    print('PASS launcher target, project, level, maximized flag',target,strings[32])
if __name__=='__main__':
    shortcut(DEMO.parents[1]/'outputs/Y3-Abyss-Demo0322')
