/* Antistasi Architect (AWX) editor: zones on the map, start state, doctrine,
 * conditions and the player side. Talks to /api/awx/* with the panel session. */
(() => {
  'use strict';
  const $ = id => document.getElementById(id);
  const NS = 'http://www.w3.org/2000/svg';
  const OWNER_COLOR = { occupants: '#5b8fff', invaders: '#f05a52', rebels: '#45c27c' };
  const DOCTRINE_LABELS = {
    attackCost: 'Стоимость атаки', convoyCost: 'Стоимость конвоя',
    maxWaves: 'Максимум волн атаки', cullRatio: 'Отсев слабых целей (доля)', rebelBiasMul: 'Тяга к атаке повстанцев, ×', airRange: 'Дальность воздушных атак, м',
    landRange: 'Дальность наземных атак, м', captureRatio: 'Соотношение сил для захвата',
    supportWeights_AIRSTRIKE: 'Вес поддержки: авиаудар, ×', supportWeights_ARTILLERY: 'Вес поддержки: артиллерия, ×', supportWeights_MORTAR: 'Вес поддержки: миномёт, ×', supportWeights_CAS: 'Вес поддержки: CAS, ×', supportWeights_GUNSHIP: 'Вес поддержки: ганшип, ×', supportWeights_QRFLAND: 'Вес поддержки: наземный QRF, ×', supportWeights_QRFAIR: 'Вес поддержки: воздушный QRF, ×', supportWeights_CRUISEMISSILE: 'Вес поддержки: крылатая ракета, ×',
  };
  const TYPE_LABEL = { airport: 'аэродром', milbase: 'военная база', outpost: 'аванпост', resource: 'ресурс', factory: 'завод', seaport: 'порт', control: 'блокпост' };
  let catalog = null, scenario = null, template = null, selected = null, dirty = false, worldSize = 30000, pickingHq = false;
  const view = { x: 0, y: 0, k: 1 };

  async function api(path, data) {
    const r = await fetch(path, { method: data ? 'POST' : 'GET', headers: { 'X-Nero-Session': SESSION, 'Content-Type': 'application/json' }, ...(data ? { body: JSON.stringify(data) } : {}) });
    const json = await r.json().catch(() => ({}));
    if (!r.ok) throw Error(json.error || `Ошибка ${r.status}`);
    return json;
  }
  const worldOf = id => catalog && catalog.worlds.find(w => w.worldId.toLowerCase() === String(id).toLowerCase());
  function status(text, error = false) { $('status').textContent = text; $('status').classList.toggle('error', error); }
  // Unsaved work is mirrored to this browser's storage (one draft, debounced), so a failed save,
  // a reload or a control-centre restart does not lose it; a successful save clears it.
  const DRAFT_KEY = 'wa-awx-draft-v1';
  let draftTimer = null;
  function keepDraft() {
    clearTimeout(draftTimer);
    draftTimer = setTimeout(() => { try { if (scenario && dirty) localStorage.setItem(DRAFT_KEY, JSON.stringify({ savedAt: Date.now(), scenario })); } catch { /* storage unavailable */ } }, 800);
  }
  function readDraft() { try { const d = JSON.parse(localStorage.getItem(DRAFT_KEY) || 'null'); return d && d.scenario && Array.isArray(d.scenario.zones) ? d : null; } catch { return null; } }
  function dropDraft() { clearTimeout(draftTimer); try { localStorage.removeItem(DRAFT_KEY); } catch { /* storage unavailable */ } }
  function mark() { dirty = true; status('Есть несохранённые изменения (черновик хранится в браузере).'); keepDraft(); }
  const opt = (value, text) => { const o = document.createElement('option'); o.value = value; o.textContent = text; return o; };

  // ---------- map ----------
  const toSvg = p => [p[0], worldSize - p[1]];
  function applyView() { $('view').setAttribute('transform', `translate(${view.x} ${view.y}) scale(${view.k})`); }
  function fitView() {
    const box = $('map').getBoundingClientRect();
    view.k = Math.min(box.width, box.height) / worldSize; view.x = (box.width - worldSize * view.k) / 2; view.y = (box.height - worldSize * view.k) / 2; applyView();
  }
  function drawGrid() {
    const g = $('gridLayer'); g.textContent = '';
    const step = worldSize > 20000 ? 2000 : 1000;
    for (let v = 0; v <= worldSize; v += step) for (const [x1, y1, x2, y2] of [[v, 0, v, worldSize], [0, v, worldSize, v]]) { const l = document.createElementNS(NS, 'line'); Object.entries({ x1, y1, x2, y2, stroke: '#46c8dc22', 'vector-effect': 'non-scaling-stroke' }).forEach(([k, val]) => l.setAttribute(k, val)); g.append(l); }
  }
  function drawZones() {
    const g = $('zoneLayer'); g.textContent = '';
    for (const z of scenario.zones) {
      const [cx, cy] = toSvg(z.position);
      const el = document.createElementNS(NS, z.shape === 'ELLIPSE' ? 'ellipse' : 'rect');
      const a = Math.max(z.size[0], worldSize / 600), b = Math.max(z.size[1], worldSize / 600);
      if (z.shape === 'ELLIPSE') { el.setAttribute('cx', cx); el.setAttribute('cy', cy); el.setAttribute('rx', a); el.setAttribute('ry', b); }
      else { el.setAttribute('x', cx - a); el.setAttribute('y', cy - b); el.setAttribute('width', 2 * a); el.setAttribute('height', 2 * b); }
      el.setAttribute('transform', `rotate(${z.angle || 0} ${cx} ${cy})`);
      el.setAttribute('fill', OWNER_COLOR[z.owner] + '88'); el.setAttribute('stroke', OWNER_COLOR[z.owner]);
      el.classList.add('zone'); if (!z.enabled) el.classList.add('off'); if (selected === z) el.classList.add('sel');
      el.dataset.marker = z.marker;
      const t = document.createElementNS(NS, 'title'); t.textContent = `${z.marker} · ${TYPE_LABEL[z.type] || z.type}`; el.append(t);
      g.append(el);
      if (['airport', 'milbase'].includes(z.type) || selected === z) { const label = document.createElementNS(NS, 'text'); label.setAttribute('x', cx + a + worldSize / 400); label.setAttribute('y', cy); label.setAttribute('font-size', worldSize / 90); label.classList.add('label'); label.textContent = z.marker; g.append(label); }
    }
    const h = $('hqLayer'); h.textContent = '';
    if (scenario.start.hq) { const [x, y] = toSvg(scenario.start.hq); const s = document.createElementNS(NS, 'path'); s.setAttribute('d', `M${x} ${y - worldSize / 120}L${x + worldSize / 140} ${y + worldSize / 200}L${x - worldSize / 140} ${y + worldSize / 200}Z`); s.setAttribute('fill', '#45c27c'); s.setAttribute('stroke', '#fff'); s.setAttribute('vector-effect', 'non-scaling-stroke'); const t = document.createElementNS(NS, 'title'); t.textContent = 'Штаб повстанцев'; s.append(t); h.append(s); }
    const enabled = scenario.zones.filter(z => z.enabled), by = side => enabled.filter(z => z.owner === side).length;
    $('zoneCounts').textContent = `Зон на карте: ${enabled.length} из ${scenario.zones.length}. Оккупанты ${by('occupants')}, захватчики ${by('invaders')}, повстанцы ${by('rebels')}.`;
  }
  function worldPoint(evt) {
    const box = $('map').getBoundingClientRect();
    const sx = (evt.clientX - box.left - view.x) / view.k, sy = (evt.clientY - box.top - view.y) / view.k;
    return [Math.round(sx), Math.round(worldSize - sy)];
  }
  function setupMapInput() {
    const svg = $('map');
    let drag = null;
    svg.addEventListener('pointerdown', e => {
      const marker = e.target.dataset?.marker;
      if (pickingHq) { scenario.start.hq = worldPoint(e); pickingHq = false; fillStart(); drawZones(); mark(); return; }
      if (marker) { select(scenario.zones.find(z => z.marker === marker)); drag = { kind: 'zone', start: worldPoint(e), orig: [...selected.position] }; }
      else drag = { kind: 'pan', x: e.clientX, y: e.clientY, vx: view.x, vy: view.y };
      svg.setPointerCapture(e.pointerId);
    });
    svg.addEventListener('pointermove', e => {
      if (!drag) return;
      if (drag.kind === 'pan') { view.x = drag.vx + e.clientX - drag.x; view.y = drag.vy + e.clientY - drag.y; applyView(); return; }
      const p = worldPoint(e);
      selected.position = [drag.orig[0] + p[0] - drag.start[0], drag.orig[1] + p[1] - drag.start[1]].map(v => Math.round(v * 10) / 10);
      drag.moved = true; drawZones(); fillZone();
    });
    svg.addEventListener('pointerup', () => { if (drag?.moved) mark(); drag = null; });
    svg.addEventListener('wheel', e => {
      e.preventDefault();
      const box = svg.getBoundingClientRect(), mx = e.clientX - box.left, my = e.clientY - box.top, f = e.deltaY < 0 ? 1.25 : 0.8;
      view.x = mx - (mx - view.x) * f; view.y = my - (my - view.y) * f; view.k *= f; applyView();
    }, { passive: false });
  }
  function loadBackground() {
    const img = $('mapImage');
    img.setAttribute('width', worldSize); img.setAttribute('height', worldSize);
    img.onerror = () => img.setAttribute('href', '');
    img.setAttribute('href', `/map-background/${encodeURIComponent(scenario.worldId)}.jpg`);
  }

  // ---------- zone form ----------
  function select(z) { selected = z; fillZone(); drawZones(); }
  function fillZone() {
    $('zoneForm').hidden = !selected; $('zoneHint').hidden = !!selected;
    if (!selected) return;
    const z = selected;
    $('zoneName').textContent = z.marker; $('zoneType').textContent = (TYPE_LABEL[z.type] || z.type) + (z.created ? ' · новая' : '');
    $('zEnabled').checked = z.enabled; $('zOwner').value = z.owner; $('zValue').value = String(z.value);
    $('zX').value = z.position[0]; $('zY').value = z.position[1]; $('zAngle').value = Math.round(z.angle || 0);
    $('zA').value = Math.round(z.size[0]); $('zB').value = Math.round(z.size[1]); $('zShape').value = z.shape;
    $('zGarrison').value = z.garrison; $('zScale').value = z.garrisonScale; $('zScale').disabled = z.garrison !== 'scale';
    $('removeZone').hidden = !z.created;
  }
  function bindZoneForm() {
    const set = (id, fn) => $(id).addEventListener('change', () => { if (!selected) return; fn(selected, $(id)); fillZone(); drawZones(); mark(); });
    set('zEnabled', (z, el) => { z.enabled = el.checked; });
    set('zOwner', (z, el) => { z.owner = el.value; });
    set('zValue', (z, el) => { z.value = Number(el.value); });
    set('zX', (z, el) => { z.position[0] = Number(el.value); });
    set('zY', (z, el) => { z.position[1] = Number(el.value); });
    set('zAngle', (z, el) => { z.angle = Number(el.value); });
    set('zA', (z, el) => { z.size[0] = Math.max(1, Number(el.value)); });
    set('zB', (z, el) => { z.size[1] = Math.max(1, Number(el.value)); });
    set('zShape', (z, el) => { z.shape = el.value; });
    set('zGarrison', (z, el) => { z.garrison = el.value; });
    set('zScale', (z, el) => { z.garrisonScale = Number(el.value); });
    $('removeZone').onclick = () => { if (!selected?.created) return; scenario.zones = scenario.zones.filter(z => z !== selected); selected = null; fillZone(); drawZones(); fillPlayer(); mark(); };
    $('addZone').onclick = () => {
      const type = $('addType').value, box = $('map').getBoundingClientRect();
      const center = worldPoint({ clientX: box.left + box.width / 2, clientY: box.top + box.height / 2 });
      let n = 1; while (scenario.zones.some(z => z.marker === `${type}_awx_${n}`)) n++;
      const z = { marker: `${type}_awx_${n}`, type, position: center, size: type === 'control' ? [30, 30] : [120, 120], angle: 0, shape: 'RECTANGLE', owner: $('addOwner').value, enabled: true, garrison: 'auto', garrisonScale: 1, value: 2, created: true };
      scenario.zones.push(z); select(z); fillPlayer(); mark();
    };
    $('bulkApply').onclick = () => {
      const type = $('bulkType').value, act = $('bulkOwner').value; let n = 0;
      for (const z of scenario.zones) if (z.type === type) { if (act === 'off') z.enabled = false; else if (act === 'on') z.enabled = true; else z.owner = act; n++; }
      drawZones(); fillZone(); fillPlayer(); mark(); status(`Изменено зон: ${n}.`);
    };
  }

  // ---------- start / factions / params ----------
  function fillStart() {
    const s = scenario.start;
    $('startMode').value = s.mode; $('hr').value = s.hr; $('money').value = s.money; $('aggOcc').value = s.aggressionOcc; $('aggInv').value = s.aggressionInv;
    $('tierMode').value = s.tierMode; $('tierValue').value = s.tierValue; $('hqX').value = s.hq ? s.hq[0] : ''; $('hqY').value = s.hq ? s.hq[1] : '';
    for (const [slot, id] of [['occ', 'fOcc'], ['inv', 'fInv'], ['reb', 'fReb'], ['civ', 'fCiv'], ['riv', 'fRiv']]) $(id).value = s.factions[slot];
    renderParams();
  }
  function bindStart() {
    const num = id => Number($(id).value);
    const on = (id, fn) => $(id).addEventListener('change', () => { fn(); mark(); });
    on('startMode', () => { scenario.start.mode = $('startMode').value; });
    on('hr', () => { scenario.start.hr = num('hr'); }); on('money', () => { scenario.start.money = num('money'); });
    on('aggOcc', () => { scenario.start.aggressionOcc = num('aggOcc'); }); on('aggInv', () => { scenario.start.aggressionInv = num('aggInv'); });
    on('tierMode', () => { scenario.start.tierMode = $('tierMode').value; }); on('tierValue', () => { scenario.start.tierValue = num('tierValue'); });
    for (const id of ['hqX', 'hqY']) on(id, () => { scenario.start.hq = $('hqX').value === '' ? null : [num('hqX'), num('hqY')]; drawZones(); });
    for (const [slot, id] of [['occ', 'fOcc'], ['inv', 'fInv'], ['reb', 'fReb'], ['civ', 'fCiv'], ['riv', 'fRiv']]) on(id, () => { scenario.start.factions[slot] = $(id).value; });
    $('pickHq').onclick = () => { pickingHq = true; showPane('map'); status('Щёлкните на карте место штаба повстанцев.'); };
    $('paramSearch').addEventListener('input', renderParams);
  }
  function renderParams() {
    const q = $('paramSearch').value.trim().toLowerCase(), body = $('paramRows'); body.textContent = '';
    for (const p of catalog.params) {
      if (q && !(p.key + ' ' + p.title + ' ' + p.group).toLowerCase().includes(q)) continue;
      const tr = document.createElement('tr'), name = document.createElement('td'), cell = document.createElement('td');
      name.textContent = `${p.key}`; name.title = `${p.group} · ${p.title}`;
      const sel = document.createElement('select'); sel.append(opt('', `по умолчанию (${p.default})`));
      p.values.forEach((v, i) => sel.append(opt(JSON.stringify(v), `${p.texts[i] ?? v}`)));
      sel.value = Object.hasOwn(scenario.start.params, p.key) ? JSON.stringify(scenario.start.params[p.key]) : '';
      sel.onchange = () => { if (sel.value === '') delete scenario.start.params[p.key]; else scenario.start.params[p.key] = JSON.parse(sel.value); mark(); };
      cell.append(sel); tr.append(name, cell); body.append(tr);
    }
  }

  // ---------- doctrine ----------
  function renderDoctrine() {
    for (const [side, host] of [['occupants', 'docOcc'], ['invaders', 'docInv']]) {
      const box = $(host); box.textContent = '';
      const d = scenario.doctrine[side];
      const grid = document.createElement('div'); grid.className = 'grid2';
      for (const [field, [min, max]] of Object.entries(catalog.doctrineFields)) {
        const wrap = document.createElement('div'), label = document.createElement('label'), input = document.createElement('input');
        label.textContent = DOCTRINE_LABELS[field] || field; input.type = 'number'; input.min = min; input.max = max; input.step = 'any'; input.placeholder = 'A3U';
        input.value = d[field] ?? '';
        input.onchange = () => { if (input.value === '') delete d[field]; else d[field] = Number(input.value); mark(); };
        wrap.append(label, input); grid.append(wrap);
      }
      box.append(grid);
      const t = document.createElement('p'); t.className = 'small'; t.textContent = 'Какие зоны враг может атаковать (ни одной отметки — все):'; box.append(t);
      for (const type of catalog.zoneTypes) {
        const l = document.createElement('label'); l.className = 'check'; const c = document.createElement('input'); c.type = 'checkbox';
        c.checked = (d.allowedTargets || []).includes(type);
        c.onchange = () => { const set = new Set(d.allowedTargets || []); c.checked ? set.add(type) : set.delete(type); if (set.size) d.allowedTargets = [...set]; else delete d.allowedTargets; mark(); };
        l.append(c, ' ' + (TYPE_LABEL[type] || type)); box.append(l);
      }
    }
  }

  // ---------- conditions ----------
  function fillConditions() {
    const c = scenario.conditions;
    $('nativeVictory').checked = c.nativeVictory; $('nativeDefeat').checked = c.nativeDefeat; $('timeLimit').value = c.timeLimit; $('timeResult').value = c.timeLimitResult;
    renderOutcomes();
  }
  function bindConditions() {
    $('nativeVictory').onchange = () => { scenario.conditions.nativeVictory = $('nativeVictory').checked; mark(); };
    $('nativeDefeat').onchange = () => { scenario.conditions.nativeDefeat = $('nativeDefeat').checked; mark(); };
    $('timeLimit').onchange = () => { scenario.conditions.timeLimit = Number($('timeLimit').value); mark(); };
    $('timeResult').onchange = () => { scenario.conditions.timeLimitResult = $('timeResult').value; mark(); };
    $('addOutcome').onclick = () => {
      const type = $('outcomeType').value;
      const o = { type, result: 'win', message: '' };
      if (type === 'controlZones') Object.assign(o, { side: scenario.playerSide === 'rebels' ? 'rebels' : scenario.playerSide, zoneTypes: ['airport'], markers: [], fraction: 1 });
      if (type === 'rebelsEliminated') o.maxHr = 0;
      if (type === 'townSupport') Object.assign(o, { side: 'rebels', percent: 75 });
      if (type === 'warTier') o.atLeast = 5;
      if (type === 'money') o.atLeast = 100000;
      if (type === 'timeElapsed') Object.assign(o, { minutes: 240, result: 'lose' });
      scenario.conditions.outcomes.push(o); renderOutcomes(); mark();
    };
  }
  function renderOutcomes() {
    const host = $('outcomes'); host.textContent = '';
    if (!scenario.conditions.outcomes.length) { const p = document.createElement('p'); p.className = 'small'; p.textContent = 'Своих условий нет.'; host.append(p); }
    scenario.conditions.outcomes.forEach((o, i) => {
      const row = document.createElement('div'); row.className = 'outcome';
      const field = (labelText, el) => { const w = document.createElement('div'), l = document.createElement('label'); l.textContent = labelText; w.append(l, el); return w; };
      const sel = (options, value, fn) => { const s = document.createElement('select'); options.forEach(([v, t]) => s.append(opt(v, t))); s.value = value; s.onchange = () => { fn(s.value); mark(); }; return s; };
      const input = (value, fn, type = 'number') => { const n = document.createElement('input'); n.type = type; n.value = value ?? ''; n.onchange = () => { fn(type === 'number' ? Number(n.value) : n.value); mark(); }; return n; };
      const names = { controlZones: 'Контроль зон', rebelsEliminated: 'Повстанцы уничтожены', townSupport: 'Поддержка городов', warTier: 'Уровень войны', money: 'Деньги повстанцев', timeElapsed: 'Прошло времени' };
      const title = document.createElement('div'); title.innerHTML = '<label>Условие</label>'; const b = document.createElement('b'); b.textContent = names[o.type]; title.append(b);
      row.append(title, field('Исход', sel([['win', 'Победа'], ['lose', 'Поражение']], o.result, v => { o.result = v; })));
      const params = document.createElement('div'); params.className = 'grid3';
      if (o.type === 'controlZones') {
        params.append(field('Сторона', sel([['occupants', 'Оккупанты'], ['invaders', 'Захватчики'], ['rebels', 'Повстанцы']], o.side, v => { o.side = v; })));
        params.append(field('Типы зон (через запятую)', input(o.zoneTypes.join(','), v => { o.zoneTypes = v.split(',').map(x => x.trim()).filter(Boolean); }, 'text')));
        params.append(field('Доля (0–1)', input(o.fraction, v => { o.fraction = v; })));
        params.append(field('Конкретные зоны (через запятую)', input(o.markers.join(','), v => { o.markers = v.split(',').map(x => x.trim()).filter(Boolean); }, 'text')));
      }
      if (o.type === 'rebelsEliminated') params.append(field('HR не больше', input(o.maxHr, v => { o.maxHr = v; })));
      if (o.type === 'townSupport') { params.append(field('Чья поддержка', sel([['rebels', 'Повстанцев'], ['government', 'Правительства']], o.side, v => { o.side = v; }))); params.append(field('Процент', input(o.percent, v => { o.percent = v; }))); }
      if (o.type === 'warTier' || o.type === 'money') params.append(field('Не меньше', input(o.atLeast, v => { o.atLeast = v; })));
      if (o.type === 'timeElapsed') params.append(field('Минут', input(o.minutes, v => { o.minutes = v; })));
      params.append(field('Сообщение', input(o.message, v => { o.message = v; }, 'text')));
      const del = document.createElement('button'); del.type = 'button'; del.className = 'danger'; del.textContent = 'Удалить';
      del.onclick = () => { scenario.conditions.outcomes.splice(i, 1); renderOutcomes(); mark(); };
      row.append(params, del); host.append(row);
    });
  }

  // ---------- player side ----------
  function fillPlayer() {
    for (const r of document.querySelectorAll('input[name=playerSide]')) r.checked = r.value === scenario.playerSide;
    const faction = scenario.playerSide !== 'rebels';
    $('factionBox').hidden = !faction; $('rebelBox').hidden = !faction;
    $('slots').value = scenario.playerFaction.slots;
    const base = $('baseMarker'); base.textContent = '';
    for (const z of scenario.zones.filter(z => z.enabled && z.owner === scenario.playerSide)) base.append(opt(z.marker, `${z.marker} · ${TYPE_LABEL[z.type] || z.type}`));
    if (faction && !scenario.zones.some(z => z.enabled && z.owner === scenario.playerSide && z.marker === scenario.playerFaction.baseMarker)) scenario.playerFaction.baseMarker = base.options[0]?.value || '';
    base.value = scenario.playerFaction.baseMarker;
    const ra = scenario.rebelAI;
    $('raTick').value = ra.tick; $('raSquads').value = ra.maxSquads; $('raSize').value = ra.squadSize; $('raShare').value = ra.attackShare; $('raAggr').value = ra.aggression;
  }
  function bindPlayer() {
    for (const r of document.querySelectorAll('input[name=playerSide]')) r.onchange = () => { scenario.playerSide = r.value; fillPlayer(); renderStrategic(); renderBuild(); renderCommand(); mark(); };
    $('slots').onchange = () => { scenario.playerFaction.slots = Number($('slots').value); mark(); };
    $('baseMarker').onchange = () => { scenario.playerFaction.baseMarker = $('baseMarker').value; mark(); };
    for (const [id, key] of [['raTick', 'tick'], ['raSquads', 'maxSquads'], ['raSize', 'squadSize'], ['raShare', 'attackShare'], ['raAggr', 'aggression']]) $(id).onchange = () => { scenario.rebelAI[key] = Number($(id).value); mark(); };
  }

  // ---------- strategic weapons and neural air defence ----------
  const ST_GROUPS = [
    ['Нейросетевая ПВО', 'airDefense', 'Радар сопровождает цель и ведёт пусковые до реальной дальности ракеты; без радара — только видимые цели', ['visualRange', 'radarLink', 'radarRange', 'missileRangeCap'], null],
    ['Ту-95 с Х-555 / Х-55СМ', 'tu95', 'Бомбардировщик пускает ракеты с рубежа; ракеты летят физически и сбиваются ПВО', ['tu95Cost', 'tu95Cooldown', 'tu95PerHour', 'tu95Salvo', 'tu95LaunchDistance'], 'tu95Classes'],
    ['Крылатые ракеты (наземные пусковые)', 'missiles', 'FP-5 «Фламинго», корабельная ВПУ; пусковая ставится на свою базу в пределах дальности', ['missileCost', 'missileCooldown', 'missilesPerHour', 'missileSalvo', 'missileRange'], 'missileLaunchers'],
    ['Баллистические ракеты', 'ballistic', 'Точка-У, Искандер; при артиллерийском вычислителе — штатный полёт движка', ['ballisticCost', 'ballisticCooldown', 'ballisticPerHour', 'ballisticSalvo', 'ballisticRange'], 'ballisticLaunchers'],
    ['Физическая артиллерия', 'artillery', 'Орудия на зонах бьют реальными снарядами по целям, доложенным наблюдателями и БПЛА', ['artilleryRounds', 'artilleryRoundsPerHour', 'artilleryCooldown', 'artilleryMaxAge', 'artilleryTick'], null],
  ];
  const ST_LABELS = {
    visualRange: 'Без радара — не дальше, м', radarLink: 'Связь с радаром до, м', radarRange: 'Дальность сопровождения радара, м', missileRangeCap: 'Ограничение дальности ракет ПВО, м (0 — нет)',
    tu95Cost: 'Стоимость (ресурсы атаки)', tu95Cooldown: 'Перерыв между ударами, с', tu95PerHour: 'Ударов в час, не больше', tu95Salvo: 'Ракет в залпе', tu95LaunchDistance: 'Рубеж пуска, м',
    missileCost: 'Стоимость (ресурсы атаки)', missileCooldown: 'Перерыв между ударами, с', missilesPerHour: 'Ударов в час, не больше', missileSalvo: 'Ракет в залпе', missileRange: 'Дальность, м',
    ballisticCost: 'Стоимость (ресурсы атаки)', ballisticCooldown: 'Перерыв между ударами, с', ballisticPerHour: 'Ударов в час, не больше', ballisticSalvo: 'Ракет в залпе', ballisticRange: 'Дальность, м',
    artilleryRounds: 'Снарядов в налёте', artilleryRoundsPerHour: 'Снарядов в час на сторону', artilleryCooldown: 'Перерыв орудия, с', artilleryMaxAge: 'Возраст доклада о цели, с', artilleryTick: 'Период проверки, с',
    strikeMinTier: 'Удары с уровня войны',
  };
  const ST_TARGET_LABEL = { hq: 'штаб повстанцев (если известен)', airport: 'аэродромы', milbase: 'военные базы', factory: 'заводы', outpost: 'аванпосты', seaport: 'порты', resource: 'ресурсы', artillery: 'обнаруженная артиллерия' };
  function stNumber(d, field) {
    const [min, max] = catalog.strategicFields[field];
    const wrap = document.createElement('div'), label = document.createElement('label'), input = document.createElement('input');
    label.textContent = ST_LABELS[field] || field; input.type = 'number'; input.min = min; input.max = max; input.step = 'any'; input.value = d[field];
    input.onchange = () => { d[field] = Number(input.value); mark(); };
    wrap.append(label, input); return wrap;
  }
  function stCheck(d, field, text) {
    const l = document.createElement('label'); l.className = 'check'; const c = document.createElement('input'); c.type = 'checkbox'; c.checked = !!d[field];
    c.onchange = () => { d[field] = c.checked; mark(); renderStrategic(); };
    l.append(c, ' ' + text); return l;
  }
  function renderStrategic() {
    if (!scenario.strategic) scenario.strategic = structuredClone(catalog.strategicDefaults);
    const st = scenario.strategic;
    $('stPlayerStrikes').checked = st.playerStrikes; $('stIntercept').checked = st.interceptNative;
    $('stRadius').value = st.playerStrikeRadius; $('stTick').value = st.strikeTick; $('stDelay').value = st.strikeDelay;
    $('stRadars').value = (st.extraRadarClasses || []).join(', ');
    $('stPlayerStrikes').disabled = scenario.playerSide === 'rebels';
    for (const [side, host] of [['occupants', 'stOcc'], ['invaders', 'stInv']]) {
      const box = $(host); box.textContent = '';
      const d = st[side];
      for (const [title, flag, hint, fields, list] of ST_GROUPS) {
        const h = document.createElement('h3'); h.textContent = title; box.append(h);
        box.append(stCheck(d, flag, 'Включено'));
        const p = document.createElement('p'); p.className = 'small'; p.textContent = hint; box.append(p);
        if (!d[flag]) continue;
        const grid = document.createElement('div'); grid.className = 'grid2';
        for (const f of fields) grid.append(stNumber(d, f));
        box.append(grid);
        if (flag === 'artillery') box.append(stCheck(d, 'artilleryReplaceSupport', 'Заменить штатную поддержку A3U ARTILLERY / MORTAR / HOWITZER'));
        if (flag === 'missiles') box.append(stCheck(d, 'replaceCruiseSupport', 'Заменить штатную поддержку A3U CRUISEMISSILE'));
        if (list) {
          const l = document.createElement('label'); l.textContent = 'Классы по порядку: берётся первый загруженный, нужный мод добавляется в запуск сам';
          const i = document.createElement('input'); i.type = 'text'; i.value = d[list].join(', ');
          i.onchange = () => { d[list] = i.value.split(',').map(x => x.trim()).filter(Boolean); mark(); };
          box.append(l, i);
        }
      }
      if (d.tu95 || d.missiles || d.ballistic) {
        const h = document.createElement('h3'); h.textContent = 'Цели ударов'; box.append(h);
        const grid = document.createElement('div'); grid.className = 'grid2'; grid.append(stNumber(d, 'strikeMinTier')); box.append(grid);
        for (const t of catalog.strikeTargets) {
          const l = document.createElement('label'); l.className = 'check'; const c = document.createElement('input'); c.type = 'checkbox'; c.checked = d.targets.includes(t);
          c.onchange = () => { const set = new Set(d.targets); c.checked ? set.add(t) : set.delete(t); d.targets = catalog.strikeTargets.filter(x => set.has(x)); mark(); };
          l.append(c, ' ' + (ST_TARGET_LABEL[t] || t)); box.append(l);
        }
      }
    }
  }
  function bindStrategic() {
    const st = () => scenario.strategic;
    $('stPlayerStrikes').onchange = () => { st().playerStrikes = $('stPlayerStrikes').checked; mark(); };
    $('stIntercept').onchange = () => { st().interceptNative = $('stIntercept').checked; mark(); };
    for (const [id, key] of [['stRadius', 'playerStrikeRadius'], ['stTick', 'strikeTick'], ['stDelay', 'strikeDelay']]) $(id).onchange = () => { st()[key] = Number($(id).value); mark(); };
    $('stRadars').onchange = () => { st().extraRadarClasses = $('stRadars').value.split(',').map(x => x.trim()).filter(Boolean); mark(); };
  }

  // ---------- base building (player-as-faction) ----------
  const BD_FLAGS = { enabled: 'Строительство включено', zoneBuild: 'Свои аванпосты, военные базы и аэродромы тоже зоны стройки', capture: 'Захват флагов зон игроком стороны (как в A3U)', drops: 'Временные точки сброса десанта', persist: 'Сохранять постройки при сохранении кампании' };
  const BD_LABELS = {
    costMul: 'Множитель стоимости построек', timeMul: 'Множитель времени стройки', areaRadius: 'Радиус зоны стройки базы и ПБ, м',
    fobMinEnemyDistance: 'ПБ не ближе к врагу, м', fieldMinEnemyDistance: 'Полевые постройки не ближе к врагу, м', heavyMinTier: 'Тяжёлая техника с уровня войны', airMinTier: 'Авиация с уровня войны',
    unitCost: 'Цена бойца (ресурсы атаки)', vehicleCostMul: 'Множитель цены техники A3U', produceCooldown: 'Перерыв между заказами, с', infantryCap: 'Живых заказанных бойцов, не больше', vehicleCap: 'Живой заказанной техники, не больше',
    observeRadius: 'Обзор пункта наблюдения, м', siteTimeout: 'Стройплощадка снимается через, с', captureTime: 'Захват флага, с',
    dropCost: 'Цена точки сброса', dropMax: 'Точек сброса одновременно', dropLifetime: 'Точка сброса живёт, с', dropUses: 'Прыжков на точку', dropMinEnemyDistance: 'Точка сброса не ближе к врагу, м', dropAltitude: 'Высота прыжка, м',
  };
  const BD_RULE = { area: 'база / ПБ / своя зона', airport: 'только свой аэродром', fob: 'вдали от врага', field: 'где угодно вдали от врага', road: 'у дороги вдали от врага' };
  function renderBuild() {
    if (!scenario.build) scenario.build = structuredClone(catalog.buildDefaults);
    const b = scenario.build, off = scenario.playerSide === 'rebels';
    $('bdNote').classList.toggle('error', off);
    const flags = $('bdFlags'); flags.textContent = '';
    for (const [k, text] of Object.entries(BD_FLAGS)) {
      const l = document.createElement('label'); l.className = 'check'; const c = document.createElement('input'); c.type = 'checkbox'; c.checked = !!b[k]; c.disabled = off;
      c.onchange = () => { b[k] = c.checked; mark(); };
      l.append(c, ' ' + text); flags.append(l);
    }
    $('bdPool').value = b.pool; $('bdPool').disabled = off;
    const nums = $('bdNumbers'); nums.textContent = '';
    for (const [k, [min, max]] of Object.entries(catalog.buildFields)) {
      const w = document.createElement('div'), l = document.createElement('label'), i = document.createElement('input');
      l.textContent = BD_LABELS[k] || k; i.type = 'number'; i.min = min; i.max = max; i.step = 'any'; i.value = b[k]; i.disabled = off;
      i.onchange = () => { b[k] = Number(i.value); mark(); };
      w.append(l, i); nums.append(w);
    }
    const host = $('bdTypes'); host.textContent = '';
    const table = document.createElement('table');
    table.innerHTML = '<thead><tr><th>Постройка</th><th>Где</th><th>Вкл.</th><th>Стоимость</th><th>Стройка, с</th><th>Лимит</th></tr></thead>';
    const body = document.createElement('tbody');
    for (const [k, [label, rule]] of Object.entries(catalog.buildTypes)) {
      const t = b.types[k], tr = document.createElement('tr');
      const cell = el => { const td = document.createElement('td'); if (el instanceof Node) td.append(el); else td.textContent = el; tr.append(td); };
      cell(label); cell(BD_RULE[rule] || rule);
      const c = document.createElement('input'); c.type = 'checkbox'; c.checked = t.enabled; c.disabled = off; c.onchange = () => { t.enabled = c.checked; mark(); }; cell(c);
      for (const [f, min, max] of [['cost', 0, 10000], ['time', 3, 900], ['limit', 0, 30]]) {
        const i = document.createElement('input'); i.type = 'number'; i.min = min; i.max = max; i.value = t[f]; i.disabled = off; i.style.width = '90px';
        i.onchange = () => { t[f] = Number(i.value); mark(); }; cell(i);
      }
      body.append(tr);
    }
    table.append(body); host.append(table);
  }
  // ---------- officer missions and three-tier command (player-as-faction) ----------
  const MS_FLAGS = { enabled: 'Офицер по заданиям на базе игрока' };
  const MS_LABELS = {
    offers: 'Предложений в списке', maxActive: 'Активных заданий одновременно', offerRefresh: 'Список обновляется раз в, с', timeLimit: 'Время на задание, с', rewardMul: 'Множитель наград',
    huntKills: 'Зачистка: убить бойцов', reconSeconds: 'Разведка: пробыть в зоне, с', reconRadius: 'Разведка: радиус, м', deliveryRadius: 'Доставка: радиус цели, м',
  };
  const CM_FLAGS = { enabled: 'Отдать ИИ повстанцев трёхуровневому командованию MACS', overlord: 'Третий уровень: верховный стратег Overlord (Claude CLI)', announce: 'Показывать директивы и радиофразы' };
  const CM_LABELS = { strategySeconds: 'Luna: план стороны раз в, с', tacticSeconds: 'Jev: решение по отряду раз в, с', overlordSeconds: 'Overlord: вызов раз в, с', overlordFirstDelay: 'Overlord: первый вызов через, с', maxObjectives: 'Целей в плане Luna, не больше' };
  function numberFields(host, source, fields, labels, off) {
    host.textContent = '';
    for (const [k, [min, max]] of Object.entries(fields)) {
      const w = document.createElement('div'), l = document.createElement('label'), i = document.createElement('input');
      l.textContent = labels[k] || k; i.type = 'number'; i.min = min; i.max = max; i.step = 'any'; i.value = source[k]; i.disabled = off;
      i.onchange = () => { source[k] = Number(i.value); mark(); };
      w.append(l, i); host.append(w);
    }
  }
  function flagFields(host, source, flags, off, after) {
    host.textContent = '';
    for (const [k, text] of Object.entries(flags)) {
      const l = document.createElement('label'); l.className = 'check'; const c = document.createElement('input'); c.type = 'checkbox'; c.checked = !!source[k]; c.disabled = off;
      c.onchange = () => { source[k] = c.checked; mark(); if (after) after(); };
      l.append(c, ' ' + text); host.append(l);
    }
  }
  function renderCommand() {
    if (!scenario.missions) scenario.missions = structuredClone(catalog.missionDefaults);
    if (!scenario.threeTier) scenario.threeTier = structuredClone(catalog.commandDefaults);
    const ms = scenario.missions, cm = scenario.threeTier, off = scenario.playerSide === 'rebels';
    $('cmNote').classList.toggle('error', off);
    flagFields($('msFlags'), ms, MS_FLAGS, off);
    $('msPool').value = ms.pool; $('msPool').disabled = off;
    numberFields($('msNumbers'), ms, catalog.missionFields, MS_LABELS, off);
    const host = $('msTypes'); host.textContent = '';
    const table = document.createElement('table');
    table.innerHTML = '<thead><tr><th>Вид</th><th>Вкл.</th><th>Базовая награда</th></tr></thead>';
    const body = document.createElement('tbody');
    for (const [k, [label]] of Object.entries(catalog.missionTypes)) {
      const t = ms.types[k], tr = document.createElement('tr');
      const cell = el => { const td = document.createElement('td'); if (el instanceof Node) td.append(el); else td.textContent = el; tr.append(td); };
      cell(label);
      const c = document.createElement('input'); c.type = 'checkbox'; c.checked = t.enabled; c.disabled = off; c.onchange = () => { t.enabled = c.checked; mark(); }; cell(c);
      const i = document.createElement('input'); i.type = 'number'; i.min = 0; i.max = 5000; i.value = t.reward; i.disabled = off; i.style.width = '100px'; i.onchange = () => { t.reward = Number(i.value); mark(); }; cell(i);
      body.append(tr);
    }
    table.append(body); host.append(table);
    flagFields($('cmFlags'), cm, CM_FLAGS, off, renderCommand);
    $('cmMode').value = cm.overlordMode; $('cmMode').disabled = off || !cm.overlord;
    numberFields($('cmNumbers'), cm, catalog.commandFields, CM_LABELS, off || !cm.enabled);
  }
  async function checkCommand() {
    const box = $('cmStatus');
    box.className = 'status'; box.textContent = 'Проверка боевого симулятора MACS…';
    try {
      const s = await api('/api/awx/command-status');
      const c = s.campaign, head = c ? `${c.name}${c.model ? ' · ' + c.model : ''}${c.budget ? ', до $' + c.budget + ' за вызов' : ''}` : 'агент кампании не назначен';
      const parts = [s.installed ? 'симулятор MACS найден' : 'симулятор MACS не найден', s.online ? 'центр запущен' : 'центр не запущен',
        s.commander ? 'мод Commander стоит' : 'мода Commander нет', s.overlordMod ? 'мод Overlord стоит' : 'мода Overlord нет', s.inidbi ? 'INIDBI2 есть' : 'INIDBI2 нет',
        s.overlordEnabled ? `Overlord включён (${head})` : 'Overlord выключен — сценарий включит его при запуске'];
      const ready = s.installed && s.commander && s.inidbi && (s.overlordMod || !scenario.threeTier.overlord);
      box.className = 'status' + (ready ? ' ok' : ' error');
      box.textContent = parts.join(' · ') + (s.issues.length ? '. ' + s.issues.join(' ') : '');
    } catch (e) { box.className = 'status error'; box.textContent = 'Состояние боевого симулятора MACS: ' + e.message; }
  }
  function bindCommand() {
    $('msPool').onchange = () => { scenario.missions.pool = $('msPool').value; mark(); };
    $('cmMode').onchange = () => { scenario.threeTier.overlordMode = $('cmMode').value; mark(); };
    $('cmCheck').onclick = checkCommand;
  }
  function bindBuild() { $('bdPool').onchange = () => { scenario.build.pool = $('bdPool').value; mark(); }; }

  // ---------- scenario lifecycle ----------
  function showPane(name) {
    for (const b of document.querySelectorAll('[data-pane]')) b.setAttribute('aria-selected', String(b.dataset.pane === name));
    for (const p of document.querySelectorAll('.pane')) p.hidden = p.id !== 'pane-' + name;
    if (name === 'map') requestAnimationFrame(() => { if (view.k === 1) fitView(); });
    if (name === 'command') checkCommand();
  }
  function load(s) {
    scenario = s; selected = null; dirty = false;
    const xs = s.zones.flatMap(z => z.position);
    // the map image covers the real terrain; the zone extent is only a fallback for terrains outside the inventory
    const w = worldOf(s.worldId);
    worldSize = w && w.size > 0 ? w.size : Math.max(4096, Math.ceil(Math.max(...xs, s.start.hq ? Math.max(...s.start.hq) : 0) * 1.08 / 1024) * 1024);
    $('title').value = s.title;
    $('worldInfo').textContent = `Карта ${s.worldId}${w && w.port ? ' · порт ' + w.port : ''} · шаблон ${s.missionClass} · A3U ${s.a3uVersion} · ${w && w.image8k ? 'подложка 8K' : w && w.image ? 'подложка' : 'без подложки'} · ревизия ${s.revision || 'не сохранён'}`;
    $('newWorld').value = w ? w.worldId : $('newWorld').value;
    drawGrid(); loadBackground(); drawZones(); fillZone(); fillStart(); renderDoctrine(); fillConditions(); fillPlayer(); renderStrategic(); renderBuild(); renderCommand(); fitView();
  }
  async function refreshList(selectId) {
    const { scenarios } = await api('/api/awx/scenarios');
    const sel = $('scenarioSelect'); sel.textContent = '';
    sel.append(opt('', scenarios.length ? 'Выберите сценарий…' : 'Сценариев пока нет'));
    for (const s of scenarios) sel.append(opt(s.id, `${s.title} · ${s.worldId} · ${s.playerSide === 'rebels' ? 'за повстанцев' : s.playerSide === 'occupants' ? 'за оккупантов' : 'за захватчиков'}`));
    if (selectId) sel.value = selectId;
  }
  const confirmDiscard = () => !dirty || confirm('Есть несохранённые изменения. Отбросить их?');

  // Every number field keeps its value inside its own min/max before the field's handler
  // reads it (capture phase): an empty or non-numeric entry goes back to the last value,
  // "1,5" is read as 1.5, out-of-range values are clamped and the status line says so.
  function guardNumbers() {
    document.addEventListener('focusin', e => { const i = e.target; if (i.matches?.('input[type=number]')) i.dataset.last = i.value; });
    document.addEventListener('change', e => {
      const i = e.target;
      if (!i.matches?.('input[type=number]')) return;
      const label = (i.id && document.querySelector(`label[for="${i.id}"]`)?.textContent) || i.previousElementSibling?.textContent || 'Поле';
      let n = Number(String(i.value).replace(',', '.'));
      if (i.value === '' || !Number.isFinite(n)) { i.value = i.dataset.last ?? i.defaultValue; status(`«${label}»: нужно число, возвращено ${i.value}.`, true); return; }
      const min = i.min === '' ? -Infinity : Number(i.min), max = i.max === '' ? Infinity : Number(i.max);
      const fixed = Math.min(max, Math.max(min, n));
      if (fixed !== n) status(`«${label}»: допустимо от ${i.min} до ${i.max}, установлено ${fixed}.`, true);
      i.value = fixed;
    }, true);
  }

  async function init() {
    guardNumbers();
    try {
      catalog = await api('/api/awx/catalog');
      for (const w of catalog.worlds) $('newWorld').append(opt(w.worldId, `${w.worldId}${w.port ? ' · ' + w.port : ''}${w.image8k ? ' · 8K' : w.image ? '' : ' · без подложки'}`));
      $('newWorld').value = catalog.worlds.some(w => w.worldId === 'Altis') ? 'Altis' : catalog.worlds[0]?.worldId;
      for (const [slot, id, side] of [['occ', 'fOcc', 'Occ'], ['inv', 'fInv', 'Inv'], ['reb', 'fReb', 'Reb'], ['civ', 'fCiv', 'Civ'], ['riv', 'fRiv', 'Riv']]) for (const f of catalog.factions[side]) $(id).append(opt(f.key, `${f.name} (${f.key})`));
      for (const t of catalog.zoneTypes) { $('addType').append(opt(t, TYPE_LABEL[t] || t)); $('bulkType').append(opt(t, TYPE_LABEL[t] || t)); }
      for (const b of document.querySelectorAll('[data-pane]')) b.onclick = () => showPane(b.dataset.pane);
      setupMapInput(); bindZoneForm(); bindStart(); bindConditions(); bindPlayer(); bindStrategic(); bindBuild(); bindCommand();
      $('title').onchange = () => { scenario.title = $('title').value; mark(); };
      $('scenarioSelect').onchange = async () => { const id = $('scenarioSelect').value; if (!id || !confirmDiscard()) return; load(await api('/api/awx/scenario?id=' + id)); status('Сценарий загружен.'); };
      // choosing a map opens a fresh draft on it at once (the button does the same for the current choice)
      $('newWorld').onchange = () => $('newScenario').onclick();
      $('newScenario').onclick = async () => { if (!confirmDiscard()) { if (scenario) $('newWorld').value = worldOf(scenario.worldId)?.worldId || $('newWorld').value; return; } try { load(await api('/api/awx/defaults', { world: $('newWorld').value })); } catch (e) { status(e.message, true); return; } dirty = true; status(`Новый сценарий на карте ${scenario.worldId}: ${scenario.zones.length} зон из шаблона ${worldOf(scenario.worldId)?.port || 'A3U'}. Сохраните его.`); };
      $('saveScenario').onclick = save;
      $('prepareScenario').onclick = () => buildOrLaunch('prepare');
      $('launchScenario').onclick = () => buildOrLaunch('launch');
      await refreshList();
      const first = $('scenarioSelect').options[1]?.value;
      if (first) { load(await api('/api/awx/scenario?id=' + first)); $('scenarioSelect').value = first; status('Открыт последний сценарий.'); }
      else { load(await api('/api/awx/defaults', { world: $('newWorld').value })); dirty = true; status('Создан черновик на основе шаблона A3U. Сохраните его, чтобы собрать миссию.'); }
      const draft = readDraft();
      if (draft) {
        const when = new Date(draft.savedAt).toLocaleString('ru-RU');
        if (confirm(`Найден несохранённый черновик «${draft.scenario.title}» (карта ${draft.scenario.worldId}, ${when}). Восстановить его?`)) {
          load(draft.scenario); dirty = true;
          if (draft.scenario.id) $('scenarioSelect').value = [...$('scenarioSelect').options].some(o => o.value === draft.scenario.id) ? draft.scenario.id : '';
          status(`Черновик от ${when} восстановлен. Сохраните его.`);
        } else dropDraft();
      }
      window.addEventListener('beforeunload', e => {
        if (!dirty) return;
        try { localStorage.setItem(DRAFT_KEY, JSON.stringify({ savedAt: Date.now(), scenario })); } catch { /* storage unavailable */ }
        e.preventDefault(); e.returnValue = '';
      });
    } catch (e) { status(e.message, true); }
  }
  async function save() {
    try {
      const saved = await api('/api/awx/scenario', { scenario, expectedRevision: scenario.revision || 0 });
      dropDraft(); load(saved); await refreshList(saved.id); status(`Сохранено, ревизия ${saved.revision}.`);
      return true;
    } catch (e) { status(e.message, true); return false; }
  }
  async function buildOrLaunch(kind) {
    if (dirty && !(await save())) return;
    if (kind === 'launch' && !confirm('Собрать миссию и мод AWX, установить их в Arma и запустить игру?')) return;
    for (const id of ['prepareScenario', 'launchScenario', 'saveScenario']) $(id).disabled = true;
    status(kind === 'launch' ? 'Сборка, установка и запуск…' : 'Сборка миссии и мода…');
    try {
      const r = await api('/api/awx/' + kind, { id: scenario.id });
      status(kind === 'launch' ? r.message : `Собрано: миссия ${r.mission.name}.pbo, мод ${r.mod.dir}. Модов в запуске: ${r.modline.length}.`);
    } catch (e) { status(e.message, true); }
    finally { for (const id of ['prepareScenario', 'launchScenario', 'saveScenario']) $(id).disabled = false; }
  }
  init();
})();
