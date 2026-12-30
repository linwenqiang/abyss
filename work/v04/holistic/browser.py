"""Exercise all local controls and native H.264 decoding, without opening a visible window."""
from pathlib import Path
import sys,json
from playwright.sync_api import sync_playwright
root=Path(__file__).resolve().parents[3]/'outputs/V0.20-holistic-biomes'
errors=[]
with sync_playwright() as pw:
    browser=pw.chromium.launch(channel='chrome',headless=True,args=['--disable-background-networking','--mute-audio'])
    page=browser.new_page(viewport={'width':1440,'height':1000})
    page.on('pageerror',lambda error:errors.append(str(error)))
    page.on('requestfailed',lambda r:errors.append(r.url) if not r.url.endswith('.mp4') and 'ERR_ABORTED' not in r.failure else None)
    page.goto((root/'index.html').as_uri())
    assert not errors,errors
    page.wait_for_function('Array.from(document.images).every(i=>i.complete&&i.naturalWidth>0)')
    page.screenshot(path=str(root/'preview.jpg'),quality=90)
    for i in range(3):
        page.locator('#choices button').nth(i).click()
        for source in range(2):
            page.locator('#sources button').nth(source).click()
            for selector,count in [('#tabs',7),('#eight',8),('#footTabs',4)]:
                for idx in range(count):
                    page.locator(selector+' button').nth(idx).click()
                    page.wait_for_function('Array.from(document.images).every(i=>i.complete&&i.naturalWidth>0)')
                    assert page.locator('#after').evaluate('i=>[i.naturalWidth,i.naturalHeight]')==[2560,1440]
        video=page.locator('video').nth(i)
        info=video.evaluate("""async el=>{el.muted=true;await el.play();await new Promise(r=>el.requestVideoFrameCallback(r));el.pause();return [el.videoWidth,el.videoHeight,el.duration]}""")
        assert info==[2560,1440,14],info
    page.locator('#split').focus()
    page.keyboard.press('Home')
    assert page.locator('#split').input_value()=='0'
    page.keyboard.press('End')
    assert page.locator('#split').input_value()=='100'
    if '--draft' not in sys.argv:
        assert page.locator('#perf tr').count()==7 and page.locator('#perf').inner_text().count('READY')==6
        assert page.locator('a[href]').evaluate_all('els=>els.every(e=>e.href.startsWith("file:"))')
    for width in [390,1024,1920]:
        page.set_viewport_size(dict(width=width,height=900))
        assert page.evaluate('document.documentElement.scrollWidth<=innerWidth')
    assert not errors,errors
    report=dict(browser=browser.version,dualSourceCombinations=6,shots=90,closeupSelections=24,slider=[0,100],decodedVideos=3,errors=errors)
    (root/'chrome.json').write_text(json.dumps(report,indent=2))
    print(report)
    browser.close()
