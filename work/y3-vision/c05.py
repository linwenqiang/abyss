"""C05 reference adapter. Props use Lua's 1-based order."""
import re
from v02 import install

SOURCE = 'outputs/美术/实机还原77/C05/AbyssV02_40'
SHA256 = '6189936CCFF304363BDF5C5CF1717DB546AA3E97556BE6DD790A9755CCCC05F2'
DEFAULT_PROP = 18
TARGET = "require('ecology').probe"

def bind(sc, index, offset, inject):
    if offset is None:
        offset = -180 if index == DEFAULT_PROP else 0
    layout=(sc/'layout.lua').read_text('utf8').split('lamps=')[0]
    props=re.findall(r'\{(\d+), ([-\d]+), ([-\d]+),',layout)
    if not 1 <= index <= len(props): raise ValueError('unknown prop')
    eco=sc/'ecology.lua'
    eco.write_bytes(inject(eco.read_text('utf8'),'for _,d in ipairs(layout.props) do keep[#keep+1]=place(d) end',
        f'for i,d in ipairs(layout.props) do local u=place(d);keep[#keep+1]=u;if i=={index} then M.probe=u end end').encode())
    return props[index-1], offset
