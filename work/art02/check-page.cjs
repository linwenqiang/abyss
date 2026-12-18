const fs=require('node:fs'),assert=require('node:assert'),path=require('node:path');
const root=path.resolve(__dirname,'../../outputs/美术/V0.1/Demo-Art-02');
for(const name of fs.readdirSync(root).filter(n=>n.endsWith('.html'))){
  const s=fs.readFileSync(path.join(root,name),'utf8')
  const buttons=[...s.matchAll(/<button /g)].map(()=>({setAttribute(k,v){this[k]=v}}));
  const elem={}
  const document={querySelectorAll:()=>buttons,querySelector:n=>elem[n]??={}}
  new Function('document',s.split('<script>')[1].split('</script>')[0])(document)
  for(const b of buttons){
    b.onclick()
    assert.equal(b["aria-pressed"],"true")
    assert.equal(elem.img.src,elem['figure a'].href)
    assert(fs.existsSync(path.join(root,elem.img.src)))
    assert(elem.figcaption.textContent.length>3)
  }
  document.onkeydown({key:'ArrowRight'})
  assert.equal(buttons[0]["aria-pressed"],"true")
  for(const m of s.matchAll(/(?:src|href)="([^"]+)"/g))assert(fs.existsSync(path.resolve(root,m[1])))
  console.log('Local event and file checks OK',name,buttons.length)
}
