"""将共享成果清单生成为本地可浏览的独立页面；不启动服务器。"""
from html import escape as e
from pathlib import Path
from urllib.parse import quote
import json
import os
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def card(row):
    links, picture = [], ''
    for rel in row['files']:
        path = (ROOT / rel).resolve()
        if not path.is_relative_to(ROOT) or not path.is_file():
            links.append(f'<span>待核对 · {e(Path(rel).name)}</span>')
            continue
        src = quote(path.relative_to(ROOT).as_posix())
        suffix = path.suffix.lower()
        if suffix in {'.exe','.cmd','.bat','.ps1','.vbs','.lnk','.msi','.com','.scr'}:
            links.append(f'<span>{e(rel)}</span>')
            continue
        links.append(f'<a href="{src}" title="{e(rel)}" target="_blank" rel="noopener">{e(path.name)} ↗</a>')
        if not picture and suffix in {'.png','.webp','.jpg','.jpeg','.gif'}:
            picture = f'<a href="{src}" target="_blank" rel="noopener"><img loading="lazy" src="{src}" alt="{e(row["title"])}"></a>'
        if not picture and suffix in {'.mp4','.webm'}:
            picture = f'<video controls preload="metadata" playsinline src="{src}"></video>'
    category, title, design, technical, inherit, todo, source, key = (
        e(row[k] or '待核对') for k in ('category','title','design','technical','inherit','next','source','id'))
    return f'''<article data-cat="{category}" id="{key}">
    {picture}<div class="body"><div class="top">{category}<small>{key}</small></div>
    <h3>{title}</h3><div class="tags"><b>{design}</b><span>{technical}</span></div>
    <dl><dt>沿用</dt><dd>{inherit}</dd><dt>下一步</dt><dd>{todo}</dd></dl>
    <details><summary>原件与依据 · {len(links)}</summary><p>{source}</p>{''.join(links)}</details>
    </div></article>'''


def build():
    rows = json.loads((ROOT / '管理/成果.json').read_text(encoding='utf-8-sig'))
    groups = {'当前成果与候选': [], '历史存档': []}
    for row in rows:
        historical = any(w in row['category'] + row['design'] for w in ('历史','归档','淘汰','已替代','已废弃','已否决'))
        groups['历史存档' if historical else '当前成果与候选'].append(card(row))
    sections = ''.join(f'<section><h2>{name}</h2><div class="grid">{"".join(parts)}</div></section>'
                       for name, parts in groups.items() if parts)
    options = ''.join(f'<option>{e(k)}</option>' for k in dict.fromkeys(r['category'] for r in rows))
    page = (Path(__file__).with_name('看板模板.html').read_text(encoding='utf-8')
            .replace('<!--options-->', options).replace('<!--sections-->', sections))
    with tempfile.NamedTemporaryFile(mode='w', encoding='utf-8', dir=ROOT, delete=False) as tmp:
        tmp.write(page)
    os.replace(tmp.name, ROOT / '成果库.html')
    return len(rows)


if __name__ == '__main__':
    print('成果库已更新', build())
