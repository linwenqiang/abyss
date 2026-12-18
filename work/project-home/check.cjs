const {chromium}=require(process.env.USERPROFILE+'/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/playwright')
const path=require('path'), fs=require('fs'),{pathToFileURL}=require('url'),assert=require('assert').strict;
(async()=>{
 let b=await chromium.launch({executablePath:'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',headless:true,args:['--disable-extensions','--no-first-run','--disable-background-networking','--no-default-browser-check']});
 try{
 const page=await b.newPage({viewport:{width:1440,height:940},deviceScaleFactor:1,reducedMotion:'reduce'})
 let err=[];page.on('pageerror',e=>err.push(String(e)));page.on('requestfailed',r=>err.push('request '+r.url().slice(-100)))
 page.on('console',msg=>{if(msg.type()==='error')err.push(msg.text().slice(0,160))})
 let url=pathToFileURL(path.resolve('outputs/项目协作/项目首页.html')).href
 await page.goto(url)
 if(err.length)throw Error(JSON.stringify(err))
 const data=await page.locator('#source').textContent().then(JSON.parse)
 const go=async(hash)=>{await page.goto(url+'#'+hash);await page.waitForFunction(name=>document.querySelector('#nav .on')?.hash==='#'+name,hash.split('/')[0]);await page.waitForTimeout(65)}
 for(const [width,height] of [[1440,940],[1024,768],[768,1024],[390,844],[320,800]]){
 await page.setViewportSize({width,height})
 for(const h of ['home','play','plan','road','art']){
  await go(h)
  const dims=await page.evaluate(()=>[document.documentElement.scrollWidth,innerWidth,document.querySelectorAll('#main h1').length,document.querySelector('#nav').scrollWidth-document.querySelector('#nav').clientWidth])
  console.log(h,width,dims.join(','))
  if(dims[0]>dims[1]||dims[2]!==1)err.push([h,width,dims])
  if(width===1440||width===390){await page.waitForFunction(()=>[...document.images].every(i=>i.complete));await page.screenshot({path:path.join(__dirname,h+width+'.png'),fullPage:true})}
 }
 }
 await page.setViewportSize({width:1280,height:850})
 await go('home')
 for (const [word,target] of [['采集','plan'],['宠物','plan'],['03.2.2','play'],['头像','play'],['建筑者','art'],['双人','road']]){
 await page.keyboard.press('/'); await page.fill('#query',word);
 let match=page.locator('#matches a[href^="#'+target+'"]')
 if(await match.count()===0){err.push('search '+word);await page.keyboard.press('Escape');continue}
 await match.first().click();await page.waitForTimeout(60);assert.ok(page.url().includes('#'+target))
 }
 await page.keyboard.press('/');await page.fill('#query','<script>12345');assert.ok(await page.locator('.empty').isVisible());await page.keyboard.press('Escape')
 await go('plan')
 for(const n of ['已定','备选','待定','暂缓','全部']){
 await page.locator('button[data-tab="'+n+'"]').click();await page.waitForTimeout(80)
 assert.equal(await page.locator('#main details').count(),data.plan.decisions.filter(x=>n==='全部'||n===x.status).length)
 }
 await go('play');assert.equal(await page.locator('.tasks li').count(),data.release.rows.length)
 await go('art')
 await page.waitForFunction(()=>[...document.images].every(i=>i.complete))
 assert.equal(await page.evaluate(()=>[...document.images].filter(i=>i.naturalWidth>0).length),3)
 for(let [name,link] of Object.entries(data.docs))if(!link||!fs.existsSync(path.resolve('outputs/项目协作',decodeURIComponent(link))))err.push('link '+name)
 assert.deepEqual(err,[])
 console.log('PASS layouts, navigation, search, filters, original image and source links')
 }finally{await b.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
