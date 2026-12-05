import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, mkdir, writeFile, rm, readFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { randomBytes } from 'node:crypto';
import { createHandler } from '../server/handler.mjs';
import { seal, open } from '../server/crypto.mjs';
import { BlobStore } from '../server/blob-store.mjs';
import { digest } from '../server/storage.mjs';
import { BlobError, BlobPreconditionFailedError } from '@vercel/blob';

class MemoryStore {
  licenses = new Map(); ids = new Map(); sessions = new Map(); limits = new Map();
  async rateLimit(id, max) { const n = (this.limits.get(id) || 0) + 1; this.limits.set(id, n); return n <= max; }
  async createLicense(record) { this.licenses.set(record.hash, structuredClone(record));this.ids.set(record.id,record.hash); }
  async getLicense(hash) { return structuredClone(this.licenses.get(hash) || null); }
  async revokeLicense(id) { const value=this.licenses.get(this.ids.get(id));if(!value)return false;value.enabled=false;return true; }
  async putSession(token,value) { this.sessions.set(digest(token),structuredClone(value)); }
  async consumeSession(token) { const id=digest(token),value=this.sessions.get(id);this.sessions.delete(id);return value||null; }
}
async function fixture(t) {
  const root=await mkdtemp(join(tmpdir(),'luckhub-'));
  t.after(()=>rm(root,{recursive:true,force:true}));
  const key=randomBytes(32),store=new MemoryStore(),secret=randomBytes(32).toString('base64url');
  const games=[{id:'guess-and-slap',name:'Guess and Slap',version:'2.4',placeIds:['100975894126710'],source:'src/games/guess-and-slap.lua',artifact:'release/guess-and-slap.enc.json'},
    {id:'other-game',name:'Other',version:'1',placeIds:['222'],source:'src/games/other.lua',artifact:'release/other.enc.json'}];
  await mkdir(join(root,'release'));
  await writeFile(join(root,'games.json'),JSON.stringify({games}));
  const source='return { Id = "guess-and-slap" }';
  await writeFile(join(root,games[0].artifact),JSON.stringify(seal(source,key,games[0])));
  let time=1800000000000;
  const handler=()=>createHandler({root,store,sourceKey:key,adminSecret:secret,now:()=>time,log:()=>{}});
  async function request(action,payload,token,params={}) {
    const url=new URL('https://luckhub.example/api');url.searchParams.set('action',action);
    for(const [k,v] of Object.entries(params))url.searchParams.set(k,v);
    const headers={};if(payload!==undefined)headers['Content-Type']='application/json';if(token)headers.Authorization=`Bearer ${token}`;
    return handler()(new Request(url,{method:payload===undefined?'GET':'POST',headers,body:payload===undefined?undefined:JSON.stringify(payload)}));
  }
  async function create(payload={}) { const response=await request('create-key',payload,secret);assert.equal(response.status,201);return response.json(); }
  async function check(license,placeId=games[0].placeIds[0]) { return request('check',{key:license.key,placeId}); }
  async function download(token,params={}) { return request('module',undefined,token,{game:games[0].id,placeId:games[0].placeIds[0],...params}); }
  return {root,key,store,secret,games,source,request,create,check,download,advance:n=>{time+=n;}};
}

test('admin creates a hashed key; another function instance validates it and delivers the matching module once',async t=>{
  const f=await fixture(t),license=await f.create();
  assert.match(license.key,/^LH-/);
  assert.ok(!JSON.stringify([...f.store.licenses.values()]).includes(license.key));
  const checked=await f.check(license);assert.equal(checked.status,200);
  const {token,game}=await checked.json();assert.equal(game.id,'guess-and-slap');
  const response=await f.download(token);assert.equal(response.status,200);assert.equal(await response.text(),f.source);
  assert.equal(response.headers.get('cache-control'),'no-store');
  assert.equal((await f.download(token)).status,401);
});
test('invalid and expired keys fail; scope restrictions and wrong place fail',async t=>{
  const f=await fixture(t),license=await f.create({games:['guess-and-slap'],days:1});
  assert.equal((await f.check({key:'invalid'})).status,401);
  assert.equal((await f.check(license,'222')).status,401);
  assert.equal((await f.check(license,'333')).status,404);
  f.advance(86400001);assert.equal((await f.check(license)).status,401);
});
test('admin actions require the admin secret and enforce request validation',async t=>{
  const f=await fixture(t);
  assert.equal((await f.request('create-key',{})).status,401);
  assert.equal((await f.request('create-key',{days:0},f.secret)).status,400);
  assert.equal((await f.request('create-key',{games:['unlisted']},f.secret)).status,400);
  assert.equal((await f.request('check',{key:'a'.repeat(5000),placeId:'222'})).status,413);
});
test('revocation between check and download blocks the module',async t=>{
  const f=await fixture(t),license=await f.create(),{token}=await (await f.check(license)).json();
  const revoked=await f.request('revoke-key',{id:license.id},f.secret);assert.equal(revoked.status,200);
  assert.equal((await f.download(token)).status,401);assert.equal((await f.check(license)).status,401);
});
test('download tokens expire, bind to place/game, and have a single concurrent winner',async t=>{
  const f=await fixture(t),license=await f.create();
  let data=await (await f.check(license)).json();f.advance(60001);
  assert.equal((await f.download(data.token)).status,401);
  data=await (await f.check(license)).json();assert.equal((await f.download(data.token,{game:'other-game'})).status,403);
  data=await (await f.check(license)).json();assert.equal((await f.download(data.token,{placeId:'222'})).status,403);
  data=await (await f.check(license)).json();
  const statuses=(await Promise.all([f.download(data.token),f.download(data.token)])).map(r=>r.status).sort();
  assert.deepEqual(statuses,[200,401]);
});
test('tampered encrypted payload fails closed and does not expose source',async t=>{
  const f=await fixture(t),license=await f.create(),path=join(f.root,f.games[0].artifact);
  const envelope=JSON.parse(await readFile(path,'utf8'));
  const bytes=Buffer.from(envelope.ciphertext,'base64');bytes[0]^=1;envelope.ciphertext=bytes.toString('base64');
  await writeFile(path,JSON.stringify(envelope));
  const {token}=await (await f.check(license)).json(),response=await f.download(token);
  assert.equal(response.status,503);assert.ok(!(await response.text()).includes(f.source));
  assert.throws(()=>open(envelope,f.key,f.games[0]));
});
test('authentication attempts are limited; storage outages never grant access',async t=>{
  const f=await fixture(t);
  for(let i=0;i<10;i++)assert.equal((await f.check({key:'bad'})).status,401);
  assert.equal((await f.check({key:'bad'})).status,429);
  f.store.rateLimit=async()=>{throw new Error('offline');};
  assert.equal((await f.request('games')).status,503);
});
function fakeBlob() {
  const docs=new Map(),calls=[];let version=0;
  return {docs,calls,
    async get(path,options) {
      calls.push({method:'get',path,options});const item=docs.get(path);if(!item)return null;
      return {statusCode:200,stream:new Response(item.body).body,blob:{etag:item.etag}};
    },
    async put(path,body,options) {
      calls.push({method:'put',path,options});const current=docs.get(path);
      if(options.ifMatch && current?.etag!==options.ifMatch)throw new BlobPreconditionFailedError();
      if(current&&!options.allowOverwrite)throw new BlobError('This blob already exists, use `allowOverwrite: true` if you want to overwrite it.');
      const etag=String(++version);docs.set(path,{body,etag});return {etag};
    },
  };
}
test('private Blob uses uncached reads and conditional writes; concurrent downloads have one winner',async()=>{
  const client=fakeBlob(),store=new BlobStore({token:'server-only-test-token',client});
  await store.putSession('test-token',{gameId:'guess-and-slap'});
  const results=await Promise.all([store.consumeSession('test-token'),store.consumeSession('test-token')]);
  assert.equal(results.filter(Boolean).length,1);
  assert.equal((await store.consumeSession('test-token')),null);
  assert.ok(client.calls.filter(c=>c.method==='get').every(c=>c.options.useCache===false&&c.options.access==='private'));
  assert.ok(client.calls.filter(c=>c.method==='put').every(c=>c.options.access==='private'));
  assert.ok(![...client.docs.keys()][0].includes('test-token'));
  assert.equal(client.calls[0].options.ttlDays,1);
});
test('private Blob revocation and rate limit persist across store instances',async()=>{
  const client=fakeBlob(),one=new BlobStore({client}),two=new BlobStore({client});
  const record={id:'test-id',hash:digest('license'),enabled:true,games:['*'],expiresAt:null};
  await one.createLicense(record);assert.equal((await two.getLicense(record.hash)).enabled,true);
  await two.revokeLicense(record.id);assert.equal((await one.getLicense(record.hash)).enabled,false);
  assert.equal(await one.rateLimit('ip',2,60),true);assert.equal(await two.rateLimit('ip',2,60),true);
  assert.equal(await one.rateLimit('ip',2,60),false);
});
test('a concurrent first rate-limit write retries the real SDK conflict',async()=>{
  const client=fakeBlob(),one=new BlobStore({client}),two=new BlobStore({client});
  const results=await Promise.all([one.rateLimit('same-ip',2,60),two.rateLimit('same-ip',2,60)]);
  assert.deepEqual(results,[true,true]);
  assert.equal(await one.rateLimit('same-ip',2,60),false);
});
