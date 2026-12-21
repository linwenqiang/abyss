"""Copy a verified V0.3 build once, without shipping its private replay."""
import json
import shutil
import sys
from pathlib import Path

from build import MAP, V02, W, check, verify
from anchors import verify_anchors


def inventory(folder):
    result = {}
    for path in folder.rglob('*'):
        assert not path.is_symlink() and not path.is_junction(), path
        if path.is_file():
            result[path.relative_to(folder)] = check.sha(path.read_bytes())
    return result


def trial(outputs, tag, comparison):
    assert __debug__ and tag.isascii() and tag.isdigit()
    assert comparison.isascii() and comparison.isdigit()
    stage = W / 'stage' / ('AbyssV03_' + tag)
    proof = json.loads((stage.parent / (tag + '.json')).read_bytes())
    source = {p.name: check.sha(p.read_bytes()) for p in (W / 'src').glob('*.lua')}
    assert proof['source'] == source and 'scene' not in proof
    base = outputs / 'V0.2/Y3-Abyss-V02/Native-40/AbyssV02_40'
    original, = (base / MAP).glob('*.gmp')
    assert check.sha(original.read_bytes()) == proof['baseline']
    assert verify(stage, original) == proof['gmp']
    clean = inventory(stage)
    for name, digest in source.items():
        assert clean[MAP / 'script' / name] == digest
    assert not any('.log' in p.parts or p.suffix == '.log' for p in clean)
    for key, scene, end in [(tag, 'd6.lua', 'D6'), (comparison, 'compare.lua', 'compare')]:
        run = W / 'private' / ('AbyssV03_' + key)
        manifest = json.loads((run.parent / (key + '.json')).read_bytes())
        assert manifest['scene'] == scene and manifest['source'] == source
        session = (run.parent / (key + '.session')).read_text()
        assert all(s in session for s in ('input=internal-scene-only', 'UI=0xff',
                                          'workWindows=0 empty=True closed=True'))
        log = (run / MAP / 'script/.log/lua_player01_test_account1.log').read_text(encoding='utf8')
        assert 'AbyssV03_' + key in log and 'ISOLATED_COMPLETE ' + end in log
        assert 'FRAME_ERROR' not in log
        print(key, 'verified building hits', verify_anchors(log, end))
        if end == 'D6':
            assert 'result=win wave=3' in log and 'RUN victory' in log
        else:
            assert 'RESULT stay' in log and 'RESULT move' in log
        replay = inventory(run)
        differences = {p for p in clean if clean[p] != replay.get(p)}
        assert differences == {MAP / original.name, *(MAP / 'script' / n for n in
                               ('main.lua', 'camera02.lua', 'wall.lua'))}, differences
        assert replay[MAP / original.name] == manifest['gmp']
        for name, digest in manifest['scripts'].items():
            assert replay[MAP / 'script' / name] == digest
    folder = outputs / 'V0.3/Y3-Abyss-V03' / ('Native-' + tag)
    assert not folder.exists()
    dest = folder / stage.name
    template = (V02 / 'Play.cmd').read_text(encoding='ascii')
    assert 'RunAsInvoker' in template and template.count('AbyssV02_TEMPLATE') == 1
    shutil.copytree(stage, dest)
    assert inventory(dest) == clean
    assert verify(dest, original) == proof['gmp']
    (folder / 'Play.cmd').write_text(template.replace('AbyssV02_TEMPLATE', stage.name),
                                     encoding='ascii')
    shutil.copyfile(stage.parent / (tag + '.json'), folder / 'build.json')
    print('Verified', len(clean), stage.name, len(source), proof['gmp'])


if __name__ == '__main__':
    trial(Path(sys.argv[1]).resolve(), sys.argv[2], sys.argv[3])
