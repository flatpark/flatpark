import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, mkdirSync, copyFileSync, readFileSync, writeFileSync, rmSync, renameSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { spawnSync } from 'node:child_process';
import { Readable } from 'node:stream';
import { createHash } from 'node:crypto';
import { ROOT, loadCoverage, parseManifest } from '../scripts/check-dependency-coverage.mjs';
import { refresh, resolveDependency, compareVersions, createIO, defaultIO } from '../scripts/update-dependency-pins.mjs';

const DIGEST = 'a'.repeat(64), SIZE = 1234;
// Offline provider fixtures are independent of the live registry: adding an
// app or changing its policy must not require changes to this test suite.
const config = [
  { id:'numpy',app:'com.epri.OpenDSS',provider:'pypi',project:'numpy',wheelSuffix:'-cp312-cp312-win_amd64.whl',sources:[{filename:'pycontrol-numpy.whl',arch:'x86_64'}] },
  { id:'uv',app:'ai.l0ng.openidea',provider:'github',repo:'astral-sh/uv',sources:[{filename:'uv.tar.gz',arch:'x86_64',asset:'uv-x86_64-unknown-linux-gnu.tar.gz'},{filename:'uv.tar.gz',arch:'aarch64',asset:'uv-aarch64-unknown-linux-gnu.tar.gz'}] },
  { id:'node',app:'com.pocoguy.Muse',provider:'node',major:24,sources:[{filename:'node.tar.xz',arch:'x86_64'}] },
  { id:'yt-dlp',app:'com.pocoguy.Muse',provider:'github',repo:'yt-dlp/yt-dlp',sources:[{filename:'yt-dlp_linux',arch:'x86_64',asset:'yt-dlp_linux'}] },
  { id:'qpdf',app:'com.stirlingpdf.StirlingPDF',provider:'github',repo:'qpdf/qpdf',sources:[{filename:'qpdf.zip',arch:'x86_64',asset:'qpdf-{version}-bin-linux-x86_64.zip'}] },
];
const appIds = [...new Set(config.map(d=>d.app))];
const policy = id => config.find(d => d.id === id);
const release = (d, tag, digest = DIGEST) => ({ tag_name: tag, draft: false, prerelease: false, assets: d.sources.map(s => {
  const name = s.asset.replaceAll('{version}', tag.replace(/^v/, ''));
  return { name, browser_download_url: `https://github.com/${d.repo}/releases/download/${tag}/${name}`, digest: `sha256:${digest}`, size: SIZE };
}) });
const wheel = (v, suffix = '-cp312-cp312-win_amd64.whl', yanked = false) => {
  const filename = `numpy-${v}${suffix}`;
  return { filename, url: `https://files.pythonhosted.org/packages/ab/cd/${'0'.repeat(60)}/${filename}`, packagetype:'bdist_wheel', yanked, size: SIZE, digests: { sha256: DIGEST } };
};
const mock = {
  async json(url) {
    if (url === 'https://pypi.org/pypi/numpy/json') return { releases: { '2.6.0': [wheel('2.6.0','-cp313-cp313-win_amd64.whl')], '2.5.6': [wheel('2.5.6',undefined,true)], '2.5.5': [wheel('2.5.5')], '3.0.0rc1': [wheel('3.0.0rc1')] } };
    if (url === 'https://nodejs.org/dist/index.json') return [ { version:'v26.1.0',lts:'Other',files:['linux-x64'] }, { version:'v24.99.0',lts:false,files:['linux-x64'] }, { version:'v24.24.0',lts:'Krypton',files:['linux-arm64'] }, { version:'v24.23.0',lts:'Krypton',files:['linux-x64'] } ];
    for (const [id,tag] of [['uv','0.13.12'],['yt-dlp','2026.11.23'],['qpdf','v12.4.2']]) {
      const d = policy(id);
      if (url.includes(`/repos/${d.repo}/releases/`)) { assert.ok(url.endsWith('/latest')); return release(d,tag); }
    }
    throw new Error(`unexpected mock URL ${url}`);
  },
  async text(url) { assert.equal(url,'https://nodejs.org/dist/v24.23.0/SHASUMS256.txt'); return `${DIGEST}  node-v24.23.0-linux-x64.tar.xz\n`; },
  async download() { return { sha256:DIGEST,size:SIZE }; },
};
function fixture(t) {
  const root = mkdtempSync(join(tmpdir(),'dependency-pins-'));
  t.after(() => rmSync(root,{recursive:true,force:true}));
  mkdirSync(join(root,'registry'));
  const oldTags = {uv:'0.13.8','yt-dlp':'2026.10.26',qpdf:'v12.4.1'};
  const source = (filename,arch,url) => [
    '      - type: extra-data',`        filename: ${filename}`,`        only-arches: [${arch}]`,
    `        url: ${url}`,`        sha256: ${'c'.repeat(64)}`,'        size: 4321',
  ];
  for (const id of appIds) {
    const dir=join(root,'registry',id);
    mkdirSync(dir);
    const policies=config.filter(d=>d.app===id);
    writeFileSync(join(dir,'dependencies.json'),JSON.stringify(policies.map(({app,...d})=>d),null,2)+'\n');
    writeFileSync(join(dir,'flatpark.yml'),`id: ${id}\nname: Fixture\nsummary: Test app\nbuild:\n  manifest: ${id}.yml\n  mode: extra-data\n`);
    const lines=[`app-id: ${id}`,'modules:','  - name: fixture','    sources:',
      '      # BEGIN MANAGED EXTRA-DATA',...source('app.tar.gz','x86_64','https://example.com/app.tar.gz'),'      # END MANAGED EXTRA-DATA'];
    for (const d of policies) {
      lines.push(`      # BEGIN MANAGED DEPENDENCY ${d.id}`);
      for (const [i,s] of d.sources.entries()) {
        let url;
        if (d.provider==='github') url=release(d,oldTags[d.id]).assets[i].browser_download_url;
        else if(d.provider==='pypi') url=wheel('2.2.6').url;
        else if(d.provider==='node') url='https://nodejs.org/dist/v24.22.2/node-v24.22.2-linux-x64.tar.xz';
        else throw new Error(`add fixture for ${d.id}`);
        lines.push(...source(s.filename,s.arch,url));
      }
      lines.push('      # END MANAGED DEPENDENCY');
    }
    writeFileSync(manifest(root,id),lines.join('\n')+'\n');
  }
  return root;
}
const manifest = (root,id) => join(root,'registry',id,`${id}.yml`);
const snapshot = root => Object.fromEntries(appIds.map(id => [id,readFileSync(manifest(root,id),'utf8')]));
const quiet = () => {};

test('live registry policies match managed blocks; fixture covers all providers and arches', t => {
  // The actual registry can grow without changing the fixed offline fixtures.
  loadCoverage();
  const frozen=loadCoverage(fixture(t));
  assert.equal(frozen.config.length,5); assert.equal(frozen.config.reduce((n,d)=>n+d.sources.length,0),6);
  assert.equal(frozen.apps.size,4); assert.equal(compareVersions('0.13.10','0.13.9'),1);
  for (const d of frozen.config) assert.ok(frozen.apps.get(d.app).blocks.get(`dependency:${d.id}`).every(p=>p.block===`dependency:${d.id}`));
});
test('all providers select exact compatible stable assets', async t => {
  const frozen=loadCoverage(fixture(t));
  for (const [id,version] of [['numpy','2.5.5'],['uv','0.13.12'],['node','24.23.0'],['yt-dlp','2026.11.23'],['qpdf','12.4.2']]) {
    const d = policy(id), resolved = await resolveDependency(d,frozen.apps.get(d.app),mock);
    assert.equal(resolved.length,d.sources.length); assert.ok(resolved.every(p=>p.version===version),id);
  }
});
test('dry-run does not write; real run changes only 6 pins; second run downloads nothing', async t => {
  const root=fixture(t), before=snapshot(root);
  assert.equal((await refresh({root,io:mock,log:quiet,dryRun:true})).changed.length,4);
  assert.deepEqual(snapshot(root),before);
  let downloads=0;
  const io={...mock,download:async (...args)=>{downloads++;return mock.download(...args);}};
  const result=await refresh({root,io,log:quiet});
  assert.equal(result.changed.length,4); assert.deepEqual(result.errors,[]);
  assert.equal(downloads,2); // GitHub assets already publish digest and size.
  const after=snapshot(root);
  for (const [id,text] of Object.entries(after)) {
    const old=parseManifest(before[id]), next=parseManifest(text);
    const allowed=new Set(old.sources.filter(p=>p.block?.startsWith('dependency:')).flatMap(p=>['url','sha256','size'].map(k=>p.fields[k])));
    assert.equal(next.lines.length,old.lines.length);
    next.lines.forEach((line,i)=>{if(!allowed.has(i))assert.equal(line,old.lines[i],`${id}:${i+1}`);});
  }
  assert.deepEqual(await refresh({root,io,log:quiet}),{changed:[],errors:[]}); assert.equal(downloads,2); assert.deepEqual(snapshot(root),after);
});
test('a failed dependency rolls back its entire app but not unrelated apps', async t => {
  const root=fixture(t), before=snapshot(root);
  const io={...mock,json:async url=>{
    if(url.includes('/astral-sh/uv/')){const r=release(policy('uv'),'0.13.12');r.assets.pop();return r;}
    if(url.includes('/yt-dlp/yt-dlp/'))throw new Error('mock metadata failure');
    return mock.json(url);
  },download:async url=>new URL(url).hostname === 'files.pythonhosted.org'?{sha256:'b'.repeat(64),size:SIZE}:mock.download(url)};
  const preview=await refresh({root,io,log:quiet,dryRun:true});
  assert.deepEqual(snapshot(root),before);
  const result=await refresh({root,io,log:quiet});
  assert.deepEqual(result,preview);
  assert.deepEqual(result.changed,[policy('qpdf').app]);
  assert.equal(result.errors.length,3);
  assert.ok(result.errors.some(e=>/checksum\/size mismatch/.test(e)));
  assert.ok(result.errors.some(e=>/expected one match, got 0/.test(e)));
  assert.ok(result.errors.some(e=>/mock metadata failure/.test(e)));
  const after=snapshot(root);
  for(const id of [policy('uv').app,policy('numpy').app,policy('node').app])assert.equal(after[id],before[id]);
  assert.notEqual(after[policy('qpdf').app],before[policy('qpdf').app]);
});
test('independent source URL change without published size/hash is still downloaded',async t=>{
  const root=fixture(t); let called=0;
  const io={...mock,json:async url=>{
    const r=await mock.json(url);
    for(const a of r.assets){delete a.digest;delete a.size;}
    return r;
  },download:async()=>{called++;return {sha256:DIGEST,size:SIZE};}};
  await refresh({root,ids:['uv'],io,log:quiet});
  assert.equal(called,2); assert.match(readFileSync(manifest(root,policy('uv').app),'utf8'),/\/releases\/download\/0\.13\.12\//);
});
test('a pypi series keeps the pin on that release line', async t => {
  const frozen=loadCoverage(fixture(t)), d={...policy('numpy'),series:'2.2'};
  const io={...mock,json:async()=>({releases:{'2.5.5':[wheel('2.5.5')],'2.2.6':[wheel('2.2.6')],'2.2.5':[wheel('2.2.5')],'2.20.0':[wheel('2.20.0')]}})};
  assert.equal((await resolveDependency(d,frozen.apps.get(d.app),io))[0].version,'2.2.6');
  await assert.rejects(resolveDependency({...d,series:'9'},frozen.apps.get(d.app),io),/no compatible stable wheel in series 9/);
  const root=fixture(t),path=join(root,'registry',d.app,'dependencies.json'),original=readFileSync(path,'utf8');
  for (const series of ['2.x','',2.2]) {
    const entries=JSON.parse(original); entries[0].series=series;
    writeFileSync(path,JSON.stringify(entries));
    assert.throws(()=>loadCoverage(root),/invalid series/);
  }
});
test('no downgrade and no prerelease',async t=>{
  const root=fixture(t),before=snapshot(root);
  const down=await refresh({root,ids:['uv'],io:{...mock,json:async()=>release(policy('uv'),'0.12.0')},log:quiet});
  assert.deepEqual(down.changed,[]); assert.match(down.errors[0],/refusing downgrade/);
  const pre=await refresh({root,ids:['uv'],io:{...mock,json:async()=>({...release(policy('uv'),'0.14.0'),prerelease:true})},log:quiet});
  assert.deepEqual(pre.changed,[]); assert.match(pre.errors[0],/unexpected release/);
  assert.deepEqual(snapshot(root),before);
});
test('coverage rejects missing policy, unknown marker and duplicate source',t=>{
  const root=fixture(t),path=manifest(root,policy('uv').app),original=readFileSync(path,'utf8');
  writeFileSync(path,original.replace('BEGIN MANAGED DEPENDENCY uv','BEGIN MANAGED DEPENDENCY unknown'));
  assert.throws(()=>loadCoverage(root),/unconfigured marker/);
  writeFileSync(path,original.replace('BEGIN MANAGED DEPENDENCY uv','BEGIN MANAGED DEPENDENCY uv\n      # BEGIN MANAGED EXTRA-DATA'));
  assert.throws(()=>loadCoverage(root),/nested managed block/);
  writeFileSync(path,original.replace('      # END MANAGED DEPENDENCY','      # END MANAGED DEPENDENCY\n      - type: extra-data\n        filename: uv.tar.gz\n        only-arches: [x86_64]\n        url: https://example.com/uv.tar.gz'));
  assert.throws(()=>loadCoverage(root),/overlapping/);
});
test('local discovery, descriptor manifest path and app-scoped IDs',async t=>{
  const root=fixture(t),id=policy('uv').app,dir=join(root,'registry',id);
  const local=join(dir,'dependencies.json'), descriptor=join(dir,'flatpark.yml');
  const policies=readFileSync(local,'utf8');
  const nested=join(dir,'packaging','custom.yaml');
  mkdirSync(join(dir,'packaging'));
  renameSync(manifest(root,id),nested);
  writeFileSync(descriptor,readFileSync(descriptor,'utf8').replace(`manifest: ${id}.yml`,'manifest: "packaging/custom.yaml"')+'\nupstream:\n  manifest: unrelated.yml\n');
  assert.equal(loadCoverage(root).apps.get(id).path,nested);
  rmSync(local);
  assert.throws(()=>loadCoverage(root),/unconfigured marker uv/);
  writeFileSync(local,policies);
  writeFileSync(nested,readFileSync(nested,'utf8').replace('BEGIN MANAGED DEPENDENCY uv','BEGIN MANAGED DEPENDENCY other'));
  assert.throws(()=>loadCoverage(root),/unconfigured marker other/);
  writeFileSync(nested,readFileSync(nested,'utf8').replace('BEGIN MANAGED DEPENDENCY other','BEGIN MANAGED DEPENDENCY uv'));
  // Duplicate within an app is invalid; the same ID in another app is fine.
  const entries=JSON.parse(policies);
  writeFileSync(local,JSON.stringify([...entries,...entries]));
  assert.throws(()=>loadCoverage(root),/duplicate dependency/);
  writeFileSync(local,policies);
  const other='org.example.Other',otherDir=join(root,'registry',other);
  mkdirSync(otherDir);
  writeFileSync(join(otherDir,'flatpark.yml'),`id: ${other}\nbuild:\n  manifest: custom.yaml\n`);
  copyFileSync(nested,join(otherDir,'custom.yaml'));
  copyFileSync(local,join(otherDir,'dependencies.json'));
  assert.equal(loadCoverage(root).config.filter(d=>d.id==='uv').length,2);
  await assert.rejects(refresh({root,ids:['uv'],io:mock,log:quiet}),/ambiguous dependency/);
  const otherBefore=readFileSync(join(otherDir,'custom.yaml'),'utf8');
  const result=await refresh({root,ids:[`${id}/uv`],io:mock,log:quiet});
  assert.deepEqual(result,{changed:[id],errors:[]});
  assert.equal(readFileSync(join(otherDir,'custom.yaml'),'utf8'),otherBefore);
  rmSync(otherDir,{recursive:true});
  assert.equal(loadCoverage(root).config.filter(d=>d.id==='uv').length,1);
});
test('app updater cannot erase or revert separately managed dependency pins',async t=>{
  const root=fixture(t),d=policy('uv'),path=manifest(root,d.app);
  await refresh({root,ids:['uv'],io:mock,log:quiet});
  const before=parseManifest(readFileSync(path,'utf8'));
  const appPins=before.blocks.get('EXTRA-DATA'),depPins=before.blocks.get('dependency:uv');
  const payload={version:'999.0',sources:appPins.map(p=>({filename:p.filename,arch:p.arch,url:p.url+'?test',sha256:DIGEST,size:SIZE}))};
  const result=spawnSync(process.execPath,[join(ROOT,'scripts/update-pins.mjs'),path],{input:JSON.stringify(payload),encoding:'utf8'});
  assert.equal(result.status,0,result.stderr);
  const after=parseManifest(readFileSync(path,'utf8')).blocks.get('dependency:uv');
  for(const [i,p] of after.entries()) for(const k of ['url','sha256','size']) assert.equal(p[k],depPins[i][k]);
});

// Exercise the real request policy and streaming hash code with an offline
// transport. Production requests must never allow a loopback test server.
function response(statusCode, chunks = [], headers = {}) {
  return Object.assign(Readable.from(chunks), { statusCode, headers });
}
const releaseURL = 'https://github.com/astral-sh/uv/releases/download/0.13.12/uv-x86_64-unknown-linux-gnu.tar.gz';
const assetURL = 'https://release-assets.githubusercontent.com/github-production-release-asset/123/abc?sig=example';
test('download follows one approved CDN redirect, streams bytes and checks HTTP status', async () => {
  const body = Buffer.from('flatpark dependency test\n'.repeat(100)), calls = [];
  const io = createIO(async (origin, options) => {
    calls.push({ origin, ...options });
    if (origin === 'https://github.com') return response(302, [], { location: assetURL });
    if (origin === 'https://release-assets.githubusercontent.com') return response(200, [body.subarray(0,100), body.subarray(100)]);
    return response(404);
  }, 'test-token');
  assert.deepEqual(await io.download(releaseURL), {sha256:createHash('sha256').update(body).digest('hex'),size:body.length});
  assert.deepEqual(calls.map(c => [c.origin,c.path]), [
    ['https://github.com',new URL(releaseURL).pathname],
    ['https://release-assets.githubusercontent.com',new URL(assetURL).pathname+new URL(assetURL).search],
  ]);
  assert.ok(calls.every(c => !c.headers.authorization));
  await assert.rejects(io.download(wheel('2.5.5').url), /HTTP 404/);
});
test('only approved HTTPS origins and resource paths can reach the transport', async () => {
  let calls = 0;
  const io = createIO(async () => { calls++; throw new Error('unexpected network request'); }, 'test-token');
  for (const url of [
    'http://127.0.0.1/payload', 'https://127.0.0.1/payload', 'https://[::1]/payload',
    'https://files.pythonhosted.org.example.com/packages/wheel.whl',
    'https://example.com/files.pythonhosted.org/packages/wheel.whl',
    'https://files.pythonhosted.org@example.com/packages/wheel.whl',
    'https://user:pass@files.pythonhosted.org/packages/wheel.whl',
    'https://files.pythonhosted.org:444/packages/wheel.whl',
    'https://files.pythonhosted.org:443/packages/wheel.whl',
    releaseURL + '?unexpected=1', releaseURL + '#fragment',
    'https://github.com/astral-sh/uv/releases/download/0.13.12/../payload',
    releaseURL.replace('/releases/', '/junk/../releases/'),
    'https://nodejs.org/dist/v24.23.0/node-v24.22.2-linux-x64.tar.xz',
    'https://files.pythonhosted.org/packages/not-a-wheel', assetURL,
    'file:///etc/passwd',
  ]) await assert.rejects(io.download(url), /invalid HTTPS URL|unexpected|unapproved/);
  await assert.rejects(io.json('https://api.github.com/user'), /unexpected GitHub API path/);
  await assert.rejects(io.json('https://api.github.com/repos/a/b/releases/latest?secret=1'), /unexpected query/);
  assert.equal(calls,0);
  // The actual production IO also rejects before opening a socket.
  await assert.rejects(defaultIO.download('http://127.0.0.1/payload'), /invalid HTTPS URL/);
});
test('redirects cannot escape approved CDN or chain; only GitHub API receives auth', async () => {
  for (const location of ['https://127.0.0.1/github-production-release-asset/123/abc',
    'https://release-assets.githubusercontent.com.example.com/github-production-release-asset/123/abc',
    'http://release-assets.githubusercontent.com/github-production-release-asset/123/abc',
    'https://release-assets.githubusercontent.com/unexpected', releaseURL]) {
    let calls=0;
    const io=createIO(async () => { calls++; return response(302, [], {location}); }, 'test-token');
    await assert.rejects(io.download(releaseURL), /invalid HTTPS URL|unexpected|unapproved/);
    assert.equal(calls,1);
  }
  let calls=0;
  const chain=createIO(async () => { calls++; return response(302, [], {location:assetURL}); });
  await assert.rejects(chain.download(releaseURL), /unexpected upstream redirect/);
  assert.equal(calls,2);
  const seen=[];
  const io=createIO(async (origin, options) => {
    seen.push({origin,...options});
    return response(200,[Buffer.from('{}')]);
  }, 'test-token');
  await io.json('https://api.github.com/repos/astral-sh/uv/releases/latest');
  await io.json('https://pypi.org/pypi/numpy/json');
  await io.json('https://nodejs.org/dist/index.json');
  assert.equal(seen[0].headers.authorization,'Bearer test-token');
  assert.ok(seen.slice(1).every(c=>!c.headers.authorization));
  const redirects=createIO(async () => response(302, [], {location:assetURL}), 'test-token');
  await assert.rejects(redirects.json('https://api.github.com/repos/astral-sh/uv/releases/latest'), /unexpected upstream redirect/);
  await assert.rejects(redirects.download(wheel('2.5.5').url), /unexpected upstream redirect/);
});
test('unsafe upstream asset metadata is rejected even when it publishes digest and size', async t => {
  const root=fixture(t), before=snapshot(root);
  const io={...mock,json:async()=>{
    const r=release(policy('uv'),'0.13.12');
    r.assets[0].browser_download_url=r.assets[0].browser_download_url.replace('https://github.com/','https://github.com.example.com/');
    return r;
  },download:async()=>{throw new Error('must not download');}};
  const result=await refresh({root,ids:['uv'],io,log:quiet});
  assert.deepEqual(result.changed,[]); assert.match(result.errors[0],/unexpected download URL/);
  assert.deepEqual(snapshot(root),before);
});
test('manifest parser rejects arbitrary property names and duplicate managed fields', () => {
  const start='# BEGIN MANAGED DEPENDENCY uv\n- type: extra-data\n  filename: uv.tar.gz\n';
  for (const field of ['__proto__','constructor','prototype']) assert.throws(()=>parseManifest(start+`  ${field}: poisoned\n# END MANAGED DEPENDENCY\n`),/unexpected field/);
  assert.throws(()=>parseManifest(start+'  filename: other.tar.gz\n# END MANAGED DEPENDENCY\n'),/duplicate field/);
  const pin=parseManifest(start+'  url: https://github.com/example\n  size: 12\n  sha256: '+DIGEST+'\n# END MANAGED DEPENDENCY\n').sources[0];
  assert.deepEqual(Object.keys(pin.fields).sort(),['filename','sha256','size','url']);
});
test('repository and project policies cannot encode traversal or another origin', t => {
  const root=fixture(t);
  for (const [id,field,values] of [
    ['uv','repo',['../uv','astral-sh/..','https://example.com/uv','astral-sh%2fother/uv']],
    ['numpy','project',['..','../numpy','numpy?secret=1','https://example.com/numpy']],
  ]) {
    const path=join(root,'registry',policy(id).app,'dependencies.json');
    const original=readFileSync(path,'utf8');
    for (const value of values) {
      const entries=JSON.parse(original); entries[0][field]=value;
      writeFileSync(path,JSON.stringify(entries));
      assert.throws(()=>loadCoverage(root),/invalid GitHub repo|invalid wheel selector/);
    }
    writeFileSync(path,original);
  }
  assert.equal(loadCoverage(root).config.length,5);
});

function addPolicy(root, d, url) {
  const dir = join(root, 'registry', d.app), path = manifest(root, d.app);
  mkdirSync(dir, {recursive:true});
  const {app, ...entry} = d;
  const local = join(dir, 'dependencies.json');
  let policies = [], text = 'modules:\n  - name: fixture\n    sources:\n';
  try { policies = JSON.parse(readFileSync(local, 'utf8')); text = readFileSync(path, 'utf8'); }
  catch (e) { if (e.code !== 'ENOENT') throw e; }
  writeFileSync(local, JSON.stringify([...policies, entry]));
  writeFileSync(join(dir,'flatpark.yml'), `id: ${app}\nbuild:\n  manifest: ${app}.yml\n`);
  const {filename, arch} = d.sources[0];
  writeFileSync(path, text + `      # BEGIN MANAGED DEPENDENCY ${d.id}\n      - type: extra-data\n        filename: ${filename}\n        only-arches: [${arch}]\n        url: ${url}\n        sha256: ${DIGEST}\n        size: ${SIZE}\n      # END MANAGED DEPENDENCY\n`);
}
const ghostPolicy = {id:'ghostscript',app:'org.example.PDF',provider:'github',repo:'ArtifexSoftware/ghostpdl-downloads',tagFormat:'ghostscript',sources:[{filename:'ghostscript-snap.tgz',arch:'x86_64',asset:'gs_{version}_amd64_snap.tgz'}]};
const ghostRelease = (v,tag='gs'+v.replaceAll('.','')) => ({...release(ghostPolicy,tag),assets:[{name:`gs_${v}_amd64_snap.tgz`,browser_download_url:`https://github.com/${ghostPolicy.repo}/releases/download/${tag}/gs_${v}_amd64_snap.tgz`,digest:`sha256:${DIGEST}`,size:SIZE}]});
test('Ghostscript compact tags match the exact dotted snap version and cannot downgrade', async t => {
  const root=fixture(t),d=ghostPolicy;
  addPolicy(root,d,ghostRelease('10.08.0').assets[0].browser_download_url);
  const path=manifest(root,d.app),before=readFileSync(path,'utf8');
  const io={...mock,json:async()=>ghostRelease('10.09.1'),download:async()=>{throw new Error('published digest should be used');}};
  assert.deepEqual(await refresh({root,ids:[d.id],io,log:quiet}),{changed:[d.app],errors:[]});
  const after=readFileSync(path,'utf8');
  assert.equal(after,before.replace('gs10080/gs_10.08.0','gs10091/gs_10.09.1'));
  for (const [rel,error] of [
    [ghostRelease('10.08.0'),/refusing downgrade/],
    [ghostRelease('10.10.0','gs10110'),/mismatched Ghostscript/],
    [{...ghostRelease('10.10.0'),prerelease:true},/unexpected release/],
    [{...ghostRelease('10.10.0'),assets:[]},/expected one match/],
  ]) {
    const result=await refresh({root,ids:[d.id],io:{...io,json:async()=>rel},log:quiet});
    assert.deepEqual(result.changed,[]); assert.match(result.errors[0],error);
    assert.equal(readFileSync(path,'utf8'),after);
  }
});

const androidBase = 'https://dl.google.com/android/repository/';
const androidPolicy = {id:'platform-tools',app:'org.example.UAD',provider:'android-platform-tools',sources:[{filename:'platform-tools.zip',arch:'x86_64'}]};
const androidName = v => `platform-tools_r${v}-linux.zip`;
const androidPackage = (v, {channel='channel-0', preview='', host='linux', name=androidName(v), size=SIZE, path='platform-tools'} = {}) => {
  const [major,minor,micro] = v.split('.');
  return `<remotePackage path="${path}"><channelRef ref="${channel}"/><revision><major>${major}</major><minor>${minor}</minor><micro>${micro}</micro>${preview}</revision><archives><archive><host-os>${host}</host-os><complete><url>${name}</url><size>${size}</size></complete></archive></archives></remotePackage>`;
};
const androidXML = (...packages) => `<?xml version="1.0"?><sdk:sdk-repository xmlns:sdk="http://schemas.android.com/sdk/android/repo/repository2/03">${packages.join('')}</sdk:sdk-repository>`;
test('Android platform-tools selects newest stable versioned Linux archive and hashes it', async t => {
  const root=fixture(t), d=androidPolicy;
  addPolicy(root,d,androidBase+androidName('37.0.1'));
  const path=manifest(root,d.app), before=readFileSync(path,'utf8'), digest='b'.repeat(64), size=SIZE+1;
  let downloads=0;
  const io={...mock,text:async url=>{
    assert.equal(url,androidBase+'repository2-3.xml');
    return androidXML(androidPackage('37.0.2'),androidPackage('37.0.10',{size}),androidPackage('38.0.0',{channel:'channel-1'}),androidPackage('39.0.0',{preview:'<preview>1</preview>'}),androidPackage('40.0.0',{host:'windows'}),androidPackage('41.0.0',{path:'other'}));
  },download:async url=>{downloads++;assert.equal(url,androidBase+androidName('37.0.10'));return {sha256:digest,size};}};
  assert.deepEqual(await refresh({root,ids:[d.id],io,log:quiet,dryRun:true}),{changed:[d.app],errors:[]});
  assert.equal(readFileSync(path,'utf8'),before);
  assert.deepEqual(await refresh({root,ids:[d.id],io,log:quiet}),{changed:[d.app],errors:[]});
  const after=readFileSync(path,'utf8');
  assert.equal(after,before.replace('37.0.1-linux','37.0.10-linux').replace(DIGEST,digest).replace(`size: ${SIZE}`,`size: ${size}`));
  assert.deepEqual(await refresh({root,ids:[d.id],io,log:quiet}),{changed:[],errors:[]});
  assert.equal(downloads,2);
  for (const [xml, error] of [
    [androidXML(androidPackage('37.0.2')),/refusing downgrade/],
    [androidXML(androidPackage('38.0.0',{name:'platform-tools-latest-linux.zip'})),/unexpected Linux platform-tools URL/],
    [androidXML(androidPackage('38.0.0',{name:'https://example.com/payload'})),/unexpected Linux platform-tools URL/],
    [androidXML(androidPackage('38.0.0',{host:'windows'})),/no stable Linux/],
    [androidXML(androidPackage('38.0.0'),androidPackage('38.0.0')), /expected one match/],
    [androidXML(androidPackage('38.0.0',{size:0})),/invalid upstream size/],
  ]) {
    const result=await refresh({root,ids:[d.id],io:{...io,text:async()=>xml},log:quiet});
    assert.deepEqual(result.changed,[]); assert.match(result.errors[0],error);
    assert.equal(readFileSync(path,'utf8'),after);
  }
  assert.equal(downloads,2);
  const mismatch=await refresh({root,ids:[d.id],io:{...io,text:async()=>androidXML(androidPackage('38.0.0')),download:async()=>({sha256:digest,size})},log:quiet});
  assert.match(mismatch.errors[0],/checksum\/size mismatch/);
  assert.equal(readFileSync(path,'utf8'),after);
});
test('Android provider IO only accepts versioned Linux archives and the SDK repository index', async () => {
  const calls=[];
  const io=createIO(async (origin,options)=>{calls.push({origin,...options});return response(200,[Buffer.from('abc')]);},'token');
  await io.text(androidBase+'repository2-3.xml');
  await io.download(androidBase+androidName('37.0.3'));
  assert.equal(calls.length,2); assert.ok(calls.every(c=>c.origin==='https://dl.google.com' && !c.headers.authorization));
  for (const url of [androidBase+'platform-tools-latest-linux.zip',androidBase+'platform-tools_r37.0.3-windows.zip',androidBase+'other/'+androidName('37.0.3'),androidBase+androidName('37.0.3')+'?x=1']) await assert.rejects(io.download(url),/unexpected/);
  await assert.rejects(io.text(androidBase+'repository2-1.xml'),/unexpected Android/);
  await assert.rejects(io.json(androidBase+'repository2-3.xml'),/unexpected Android/);
  assert.equal(calls.length,2);
});
