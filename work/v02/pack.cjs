const fs = require('fs');
const p = require('path');
const z = require('zlib');
const crypto = require('crypto');
const assert = require('assert/strict');

const lib = fs.readFileSync(process.argv[2], 'utf8');
const sha = x => crypto.createHash('sha256').update(x).digest('hex');
const key = crypto.createHash('sha1').update(lib.match(/aesEncryptBase64\(raw, '([^']+)'/)[1]).digest().subarray(0, 16);
const number = (x, n = 4) => { const b = Buffer.alloc(n); b.writeUIntBE(x, 0, n); return b; };

function make(dir) {
    const files = [];
    function walk(d) {
        for (const it of fs.readdirSync(d, { withFileTypes: true })) {
            const fn = p.join(d, it.name);
            if (it.isDirectory() && !it.name.startsWith('.')) walk(fn);
            else if (it.isFile()) files.push(p.relative(dir, fn));
        }
    }
    walk(dir);
    files.sort((a, b) => a.localeCompare(b));
    assert(files.includes('main.lua'));
    const a = [Buffer.from('SCLDVER:'), number(2, 2), number(16)];
    for (const f of files) {
        const fn = Buffer.from(f);
        let buf = fs.readFileSync(p.join(dir, f));
        if (buf.subarray(0, 3).toString('hex') === 'efbbbf') buf = buf.subarray(3);
        const cipher = crypto.createCipheriv('aes-128-cbc', key, key);
        const data = Buffer.from(Buffer.concat([cipher.update(buf), cipher.final()]).toString('base64'));
        const comp = z.zstdCompressSync(data, { params: { [z.constants.ZSTD_c_compressionLevel]: 3 } });
        a.push(number(fn.length, 2), fn, number(comp.length), comp);
    }
    return Buffer.concat(a);
}

const review = /^private[\\/]AbyssV02_([0-9]+)$/.exec(process.argv[3]);
const base = p.join(__dirname, review ? 'stage/AbyssV02_'+review[1] : '../v01_arch/stage/Y3-Abyss-V01/AbyssV01', 'maps/EntryMap');
const file = fs.readdirSync(base).find(x => x.endsWith('.gmp'));
const orig = fs.readFileSync(p.join(base, file));
assert.equal(orig.readUInt16BE(16), 73);
let cnt = orig.readUInt16BE(46), end = 48 + cnt * 6, ptr = end, slot, oldstart, oldend;
for (let i = 48; i < end; i += 6) {
    const k = orig.readUInt16BE(i), len = orig.readUInt32BE(i + 2);
    let next = ptr + (len & 0x7fffffff);
    if (k >= 200 && len >>> 31) next += 4 + orig.readUInt32BE(next);
    if (k === 88) { assert.equal(slot, undefined); slot = i + 2; oldstart = ptr; oldend = next; }
    ptr = next;
}
assert.equal(ptr, orig.length);
assert(slot);
assert.equal(orig.toString('ascii', oldstart, oldstart + 8), 'SCLDVER:');

for (const name of process.argv.slice(3)) {
    const map = p.join(__dirname, name, 'maps/EntryMap');
    const body = make(p.join(map, 'script'));
    const out = Buffer.concat([orig.subarray(0, oldstart), body, orig.subarray(oldend)]);
    out.writeUInt32BE(out.length - 46, 18);
    out.writeUInt32BE(body.length, slot);
    fs.writeFileSync(p.join(map, file), out);
    console.log(name, cnt, out.length, sha(out));
}
