'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const crypto = require('node:crypto');
const source = fs.readFileSync(require('node:path').join(__dirname, 'antistasi-plan.js'), 'utf8');
function deferred() { let resolve; const promise = new Promise(r => { resolve = r; }); return { promise, resolve }; }
function response(value) { return { ok: true, json: async () => value }; }
function harness() {
  const elements = new Map();
  class Element {
    constructor() { this.value = ''; this.style = {}; this.children = []; this.listeners = {}; this.classList = { add() {} }; this.checked = false; }
    addEventListener(type, fn) { (this.listeners[type] ||= []).push(fn); }
    dispatch(type) { for (const fn of this.listeners[type] || []) fn({ target: this }); }
    replaceChildren(...items) { this.children = items; }
    append(...items) { this.children.push(...items); }
    cloneNode() { return Object.assign(new Element(), { value: this.value, textContent: this.textContent }); }
    getBoundingClientRect() { return { left:0, top:0, width:100, height:100 }; }
  }
  const get = id => { if (!elements.has(id)) elements.set(id, new Element()); return elements.get(id); };
  const pending = deferred(); let posted;
  let savedList = [];
  let openData = null;
  const fetch = async (url, opts) => {
    if (url === '/api/antistasi-plans') return response(savedList);
    if (url.startsWith('/api/antistasi-plan?id=')) return response(openData);
    if (url.startsWith('/api/antistasi-air-defense')) return response({sides:{occupants:{},invaders:{}}});
    if (url === '/api/antistasi-plan' && opts.method === 'POST') { posted = JSON.parse(opts.body); return pending.promise; }
    throw Error(`unexpected ${url}`);
  };
  const context = { document: {getElementById:get, createElement:() => new Element(), body:new Element()}, window: {addEventListener(){}, NERO_SESSION_TOKEN:'x'}, fetch, crypto, structuredClone, confirm:()=>true, prompt:()=>null, setTimeout, Blob, URL, console };
  vm.runInNewContext(source, context);
  return { get, pending, posted:()=>posted, setOpen:(list, data)=>{ savedList=list; openData=data; } };
}
const flush = () => new Promise(resolve => setImmediate(resolve));
test('delayed save preserves edits and adopts saved revision', async () => {
  const h = harness(); await flush();
  h.get('title').value = 'First'; h.get('title').dispatch('input');
  h.get('mapName').value = 'Altis'; h.get('mapName').dispatch('input');
  const save = h.get('saveDraft').onclick(); await flush();
  const request = h.posted();
  h.get('title').value = 'Later'; h.get('title').dispatch('input');
  const id = crypto.randomUUID();
  h.pending.resolve(response({...request, id, revision:1, createdAt:'now', updatedAt:'now'}));
  await save;
  assert.equal(h.get('title').value, 'Later');
  assert.match(h.get('planStatus').textContent, /несохранённые/);
  const visible = JSON.parse(h.get('jsonPreview').textContent);
  assert.equal(visible.id, id); assert.equal(visible.revision, 1); assert.equal(visible.title, 'Later');
});
test('delayed save does not replace a different plan opened meanwhile', async () => {
  const h = harness(); await flush();
  h.get('mapName').value = 'Altis'; h.get('mapName').dispatch('input');
  const save = h.get('saveDraft').onclick(); await flush();
  const savedRequest = h.posted();
  const other = {...savedRequest, id:crypto.randomUUID(), revision:3, title:'Other'};
  h.setOpen([{id:other.id,title:'Other', map:'Altis',status:'draft', revision:3, markerCount:0}], other);
  await h.get('reloadPlans').onclick();
  await h.get('planList').children[0].onclick();
  h.pending.resolve(response({...savedRequest,id:crypto.randomUUID(),revision:1}));
  await save;
  assert.equal(h.get('title').value, 'Other');
  assert.equal(JSON.parse(h.get('jsonPreview').textContent).id, other.id);
});
