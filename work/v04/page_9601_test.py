from playwright.sync_api import sync_playwright
from pathlib import Path
from urllib.parse import unquote,urlsplit
import re
dest=Path('../../outputs/V0.16/验真/9601').resolve()
with sync_playwright() as play:
    browser=play.chromium.launch(headless=True)
    page=browser.new_page(viewport={'width':1360,'height':930})
    errors=[]
    page.on('pageerror',lambda e:errors.append(str(e)))
    page.goto((dest/'index.html').as_uri())
    assert page.locator('#tabs button').count()==8
    for button in page.locator('#tabs button').all():
        button.click()
        for source in range(2):
            page.locator('#source').click()
            page.locator('#shot').evaluate('img => img.decode()')
            assert page.locator('#shot').evaluate('img=>img.naturalWidth')==2560
            page.locator('#zoom').click()
    for i in range(1,16):
        page.select_option('#route',value=str(i))
        page.locator('#shot').evaluate('img => img.decode()')
    for url in page.locator('a,audio').evaluate_all('els=>els.map(e=>e.getAttribute("href")||e.getAttribute("src"))'):
        assert (dest/unquote(url)).is_file(),url
    for url in re.findall(r'\]\(([^)]+)\)',(dest/'验收报告.md').read_text('utf8')):
        assert (dest/url).is_file(),url
    assert not errors,errors
    assert page.locator('#results tr').count()==3
    browser.close()
    print('PASS 8 tabs x 2 sources, zoom, 15 stages, results, local links and report')
