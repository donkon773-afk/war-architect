'use strict';
/* Статические проверки модулей WarKit в миссии «Фронт» (templates/southern-cross-front/…/nf/wk_*.sqf).
   Парсера SQF здесь нет, поэтому проверяется то, что ломает загрузку файла целиком: парность скобок и кавычек,
   подключение в init.sqf в нужном порядке и параметры лобби в description.ext. Работа в игре этим не проверяется. */
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');

const MISSION = path.join(__dirname, '..', 'templates', 'southern-cross-front', 'SouthernCross_Front.australia');
const read = f => fs.readFileSync(path.join(MISSION, f), 'utf8');
const NEW = ['wk_civradio', 'wk_services', 'wk_ew', 'wk_events', 'wk_antistasi'];
const ALL = ['wk_radio', 'wk_comms', ...NEW];

/* Парность ([{ и строк "…" / '…' (удвоенная кавычка внутри строки — экранирование), без комментариев. */
function balance(src) {
  const stack = [], pairs = {')': '(', ']': '[', '}': '{'};
  let line = 1;
  for (let i = 0; i < src.length; i++) {
    const c = src[i], n = src[i + 1];
    if (c === '\n') { line++; continue; }
    if (c === '/' && n === '/') { while (i < src.length && src[i] !== '\n') i++; line++; continue; }
    if (c === '/' && n === '*') { const e = src.indexOf('*/', i + 2); if (e < 0) return `незакрытый комментарий, строка ${line}`; line += (src.slice(i, e).match(/\n/g) || []).length; i = e + 1; continue; }
    if (c === '"' || c === "'") {
      const start = line;
      for (i++; ; i++) {
        if (i >= src.length) return `незакрытая строка с ${start}`;
        if (src[i] === '\n') line++;
        if (src[i] === c) { if (src[i + 1] === c) { i++; continue; } break; }
      }
      continue;
    }
    if ('([{'.includes(c)) stack.push([c, line]);
    else if (')]}'.includes(c)) {
      const top = stack.pop();
      if (!top || top[0] !== pairs[c]) return `лишняя или чужая «${c}», строка ${line}${top ? ` (открыта «${top[0]}» в ${top[1]})` : ''}`;
    }
  }
  return stack.length ? `не закрыта «${stack[stack.length - 1][0]}» со строки ${stack[stack.length - 1][1]}` : '';
}

test('balance(): ловит незакрытые скобки и строки', () => {
  assert.strictEqual(balance('a = [1, {"x(" + \'y]\'}];'), '');
  assert.strictEqual(balance('s = "он сказал ""да"""; // ( не считается'), '');
  assert.match(balance('a = [1, {2];'), /чужая/);
  assert.match(balance('a = "строка;'), /незакрытая строка/);
});

for (const f of ALL) {
  test(`nf/${f}.sqf: скобки и кавычки парные`, () => {
    assert.strictEqual(balance(read(`nf/${f}.sqf`)), '');
  });
}

test('init.sqf: модули WarKit подключены в нужном порядке', () => {
  const init = read('init.sqf');
  const at = f => { const i = init.indexOf(`"nf\\${f}.sqf"`); assert.ok(i >= 0, `${f}.sqf не подключён в init.sqf`); return i; };
  assert.ok(at('net') < at('wk_civradio') && at('wk_civradio') < at('wk_comms'), 'wk_civradio — после net.sqf и до wk_comms.sqf (копия WK_baseFreqs)');
  assert.ok(at('wk_comms') < at('wk_ew'), 'wk_ew — после wk_comms.sqf');
  assert.ok(at('live') < at('wk_services'), 'wk_services — после live.sqf');
  assert.ok(at('talk') < at('wk_events'), 'wk_events — после talk.sqf');
});

test('description.ext: у новых модулей есть параметры лобби, и модули их читают', () => {
  const ext = read('description.ext');
  const params = {wk_civradio: 'WK_civ', wk_services: 'WK_services', wk_ew: 'WK_ew', wk_events: 'WK_events'};
  for (const [file, p] of Object.entries(params)) {
    const block = (ext.match(new RegExp(`class ${p}\\s*\\{([\\s\\S]*?)\\n\\s*\\};`)) || [])[1] || '';
    assert.match(block, /values\[\]\s*=\s*\{1, 0\};/, `нет параметра ${p}`);
    assert.match(block, /default\s*=\s*1;/, `у ${p} не включено по умолчанию`);
    assert.ok(read(`nf/${file}.sqf`).includes(`["${p}", 1] call SX_fnc_param`), `${file}.sqf не читает ${p}`);
  }
});

test('модули WarKit грузятся один раз и не трогают чужие функции без сохранения оригинала', () => {
  for (const f of NEW) {
    const src = read(`nf/${f}.sqf`);
    assert.match(src, /if \(!isNil "WK_\w+Loaded"\) exitWith \{\};/, `${f}: нет защиты от повторной загрузки`);
  }
  assert.match(read('nf/wk_ew.sqf'), /WK_ewNetJamOrig = NF_fnc_netJam;/, 'wk_ew: обёртка NF_fnc_netJam должна вызывать прежнюю функцию');
  const ev = read('nf/wk_events.sqf');
  assert.match(ev, /WK_evOrigAsk = NF_fnc_talkAsk;/);
  assert.match(ev, /_this call WK_evOrigAsk/);
  assert.match(ev, /_this call WK_evOrigFacts/);
});

test('гражданский эфир: на «Южном кресте» без сценария названия не меняются, жёстких «Перта» в эфире больше нет', () => {
  const civ = read('nf/wk_civradio.sqf');
  assert.match(civ, /WK_civGeneric = !isNil "AW_scenarioTitle" \|\| \{toLower worldName != "australia"\};/);
  assert.ok(read('nf/radio.sqf').includes('missionNamespace getVariable ["WK_civBcastName", "Радио Южного креста"]'));
  assert.ok(read('nf/live.sqf').includes('missionNamespace getVariable ["WK_civTower", "Перт-вышка"]'));
});

test('A7: вкладка «Задания» скрыта в режиме «только война», сервер публикует AW_warOnlyNow', () => {
  assert.match(read('nf/menu.sqf'), /NF_menuTabs select \{ \(_x select 0\) != "job" \}/);
  assert.match(read('nf/missions.sqf'), /publicVariable "AW_warOnlyNow";/);
  assert.match(read('nf/client.sqf'), /private _gen = !isNil "AW_scenarioTitle" \|\| \{toLower worldName != "australia"\};/);
});

test('Антистасис: модуль работает только в режиме antistasi, читает параметры AS_*, повстанцы — роль WEST', () => {
  const src = read('nf/wk_antistasi.sqf');
  assert.match(src, /if \(\(missionNamespace getVariable \["AW_mode", "front"\]\) != "antistasi"\) exitWith \{\};/);
  const ext = read('description.ext');
  for (const p of ['AS_aggro', 'AS_warLevel', 'AS_hr', 'AS_undercover', 'AS_recruit', 'AS_qrf']) {
    assert.match(ext, new RegExp(`class ${p}\\s*\\{`), `нет параметра ${p}`);
    assert.ok(src.includes(`["${p}",`), `wk_antistasi.sqf не читает ${p}`);
  }
  const init = read('init.sqf');
  assert.ok(init.indexOf('"nf\\wk_events.sqf"') < init.indexOf('"nf\\wk_antistasi.sqf"'), 'wk_antistasi — после wk_events.sqf');
  assert.match(read('nf/wk_services.sqf'), /\["rebelSides", \[\["GUER"\], \["WEST"\]\] select \(\(missionNamespace getVariable \["AW_mode", "front"\]\) == "antistasi"\)\]/);
  assert.match(src, /SX_menuDo set \["as_recruit"/);
});

test('SQF WarKit: скобки (), [], {} сбалансированы во всех файлах миссии вне строк и комментариев', () => {
  const dir = path.join(__dirname, '..', 'templates', 'southern-cross-front', 'SouthernCross_Front.australia');
  const files = [path.join(dir, 'init.sqf')].concat(fs.readdirSync(path.join(dir, 'nf')).filter(f => f.endsWith('.sqf')).map(f => path.join(dir, 'nf', f)));
  const check = src => {
    const s = src.replace(/\r/g, '');
    let out = '';
    for (let i = 0; i < s.length;) {
      const c = s[i];
      if (c === '/' && s[i + 1] === '/') { while (i < s.length && s[i] !== '\n') i++; continue; }
      if (c === '/' && s[i + 1] === '*') { const e = s.indexOf('*/', i + 2); i = e < 0 ? s.length : e + 2; continue; }
      if (c === '"' || c === "'") { i++; while (i < s.length) { if (s[i] === c) { if (s[i + 1] === c) { i += 2; continue; } break; } i++; } i++; continue; }
      if (c === '#' && (i === 0 || s[i - 1] === '\n')) { while (i < s.length && s[i] !== '\n') i++; continue; }
      out += c; i++;
    }
    const pairs = {')': '(', ']': '[', '}': '{'};
    const stack = [];
    for (const c of out) {
      if ('([{'.includes(c)) stack.push(c);
      else if (pairs[c] && stack.pop() !== pairs[c]) return 'лишняя или не та ' + c;
    }
    return stack.length ? 'не закрыта ' + stack[stack.length - 1] : null;
  };
  for (const f of files) assert.strictEqual(check(fs.readFileSync(f, 'utf8')), null, path.basename(f));
});
