"""Local file QA, muted and headless only."""
from run import *
from playwright.sync_api import sync_playwright
rev=sys.argv[1]
errors=[]
with sync_playwright() as pw:
    browser=pw.chromium.launch(channel='chrome',headless=True,args=['--mute-audio','--disable-background-networking'])
    page=browser.new_page(viewport={'width':1440,'height':980})
    page.on('pageerror',lambda e:errors.append(str(e)))
    page.on('requestfailed',lambda req:errors.append([req.url,req.failure]))
    page.goto((report/'index.html').as_uri())
    page.evaluate('''async()=>{let v=document.querySelector("video");await v.play();}''')
    page.wait_for_function('document.querySelector("video").ended && !document.querySelector("video").error',timeout=35000)
    film=page.evaluate('''()=>{let v=document.querySelector("video");v.pause();return [v.videoWidth,v.videoHeight,v.duration]}''')
    assert film==[2560,1440,15]
    results={}
    for source in 'ew':
        page.select_option('#source',source)
        for j in range(1,30):
            page.evaluate('(i)=>show(i)',j)
            page.wait_for_function("['before','after'].every(k=>$(k).complete&&$(k).naturalWidth===2560&&$(k).naturalHeight===1440)")
            urls=page.evaluate("['before','after'].map(k=>$(k).getAttribute('src'))")
            assert urls==[f'{d}/fusion-{source}{j}.png' for d in ('control',rev)]
        for i in range(1,10):
            page.evaluate('(i)=>lens(i)',i)
            page.evaluate("async()=>{await Promise.all([$('before').decode(),$('after').decode()])}")
            assert page.evaluate("$('after').naturalWidth===2560 && $('before').naturalWidth===2560")
        page.evaluate('show(1)')
        results[source]=38
        page.evaluate('''async()=>{await Promise.all(Array.from(document.images,img=>{img.loading='eager';return img.decode()}))}''')
        assert page.locator('#feet img').count()==15
        page.locator('#feet a').nth(1).click()
        assert page.evaluate('shot')==21
        page.locator('#tabs button').nth(2).click()
        assert page.evaluate('shot')==7
        page.locator('#split').focus()
        page.keyboard.press('Home')
        assert page.locator('#line').evaluate('e=>e.style.left')=='0%'
        page.keyboard.press('End')
        assert page.locator('#line').evaluate('e=>e.style.left')=='100%'
    assert page.locator('#perf tbody tr').count()>=2 and not errors,errors
    page.evaluate('''async()=>{for(let i=0;i<frames.length;i++){step(i?1:0);await $('still').decode()}}''')
    assert not errors,errors
    for href in page.locator('a[href]').evaluate_all("(xs)=>xs.map(a=>a.getAttribute('href'))"):
        if not href.startswith('#'):assert (report/href).is_file(),href
    for width in (1440,390):
        page.set_viewport_size(dict(width=width,height=900))
        assert page.evaluate('document.documentElement.scrollWidth<=innerWidth')
    (report/'chrome.json').write_text(json.dumps(dict(browser=browser.version,headless=True,playedToEnd=True,video=film,dual=results,errors=errors),indent=2))
    print('PASS',browser.version,film,results)
    browser.close()