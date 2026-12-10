'use strict';
// Scenario templates (templates/<id>/template.json): finished scenarios kept as starting points for new missions,
// plus the portable SQF modules in templates/modules. create() copies a template mission into missions/ under a new
// name and can add the modules (aw\*.sqf plus one execVM line in init.sqf). It never overwrites an existing folder.
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.resolve(__dirname, '..');
const DEFAULT_DIR = path.join(ROOT, 'templates');
// Constructor modules: templates/modules/aw_<id>.sqf. One line per module; title and description are shown to the owner
// (plain Russian, one sentence). requires — mods the module cannot work without; uses — mods it picks up when loaded.
const MODULE_INFO = {
  view: {title: 'Дальность прорисовки', description: 'Сама переключает дальность видимости: пешком, в авиации и с камеры дрона, в Зевсе.', requires: [], uses: []},
  hcfix: {title: 'Послушные отряды High Command', description: 'Отряды под вашим командованием выполняют новый приказ, даже если их командира остановил другой скрипт.', requires: [], uses: []},
  hold: {title: 'Пауза на время Арсенала', description: 'Мир почти стоит, пока ведущий подбирает снаряжение; бой начинается по кнопке «Начать бой».', requires: [], uses: []},
  ew: {title: 'РЭБ против дронов', description: 'Чужие дроны падают в зоне глушилки; с модом War Kit — полноценные станции РЭБ с метками на карте.', requires: [], uses: ['@Arma3MCP_Dev (bfw_warkit)', 'Crocus / Sania (FPV Drones pack)']},
  fpv: {title: 'Ударные дроны (FPV и сбросы)', description: 'Стороны бьют по замеченной технике FPV-дронами и сбрасывают гранаты с коптеров; с War Kit дронами управляет он.', requires: [], uses: ['@Arma3MCP_Dev (bfw_warkit)', 'Crocus (FPV Drones pack)', 'Mavic 3']},
  radio: {title: 'Радиосвязь подразделений', description: 'Вдали от вышек, за горами, в грозу и под глушилкой отряды ИИ получают приказы с задержкой или не получают вовсе.', requires: [], uses: ['модуль ew', 'модуль weather', '@Arma3MCP_Dev (bfw_warkit)']},
  airdata: {title: 'Справочник авиации и ракет', description: 'Таблица реальных ТТХ авиации, ракет, ПВО и РЛС для единой модели воздушного боя.', requires: [], uses: []},
  airdefense: {title: 'ПВО, ПРО и защита авиации', description: 'Перехватывает ракеты по классу цели, ограничивает ПВО без РЛС оптикой и включает средства противодействия авиации.', requires: [], uses: ['модуль airdata (добавляется автоматически)', 'ACW Guidance', 'ACW Pook Air Defense', 'NeroMissileProfiles', 'CBA_A3']},
  bridge: {title: 'Мост ИИ-командующего', description: 'Подключает к сценарию внешнего ИИ-генерала: приказы, сводка и проверка покупок через один общий вход.', requires: ['@Arma3MCP_Dev (a3mcp_war) или ACW BlackFox Bridge — без обоих модуль молчит'], uses: ['модуль radio', 'модуль ew', 'модуль fpv', 'модуль weather']},
  weather: {title: 'Живая погода и время', description: 'Погода плавно меняется по цепочке состояний, прогноз всегда сбывается; можно задать час начала и ускорение времени.', requires: [], uses: []},
  cleanup: {title: 'Уборка поля боя', description: 'Убирает тела, обломки, брошенное оружие и пустую технику там, где их не видит ни один игрок.', requires: [], uses: []},
  repair: {title: 'Полевой ремонт техники', description: 'Игрок с ремкомплектом или боец-инженер чинит повреждённую машину на месте.', requires: [], uses: ['ACE3 (полоса хода ремонта)']},
  naval: {title: 'Корабли из загруженных модов', description: 'Подбирает классы кораблей сторон: сначала проверенный список, иначе вооружённые корабли из модов.', requires: [], uses: []}
};
const MODULES = Object.keys(MODULE_INFO);

function readJson(file) { return JSON.parse(fs.readFileSync(file, 'utf8').replace(/^﻿/, '')); }

function list({dir = DEFAULT_DIR} = {}) {
  if (!fs.existsSync(dir)) return [];
  const out = [];
  for (const entry of fs.readdirSync(dir, {withFileTypes: true})) {
    if (!entry.isDirectory()) continue;
    const file = path.join(dir, entry.name, 'template.json');
    if (!fs.existsSync(file)) continue;
    let t;
    try { t = readJson(file); } catch (e) { out.push({id: entry.name, title: entry.name, error: 'template.json: ' + e.message}); continue; }
    const missionDir = path.resolve(dir, entry.name, t.mission || '');
    out.push({...t, id: t.id || entry.name, missionDir, available: fs.existsSync(path.join(missionDir, 'description.ext'))});
  }
  return out.sort((a, b) => String(a.title).localeCompare(String(b.title), 'ru'));
}

function modules({dir = DEFAULT_DIR} = {}) {
  return MODULES.filter(m => fs.existsSync(path.join(dir, 'modules', 'aw_' + m + '.sqf')));
}

// Modules with what the constructor shows about them: [{id, title, description, requires, uses}]
function moduleInfo({dir = DEFAULT_DIR} = {}) {
  return modules({dir}).map(id => ({id, ...MODULE_INFO[id]}));
}

function copyDir(from, to) {
  fs.mkdirSync(to, {recursive: true});
  for (const e of fs.readdirSync(from, {withFileTypes: true})) {
    const a = path.join(from, e.name), b = path.join(to, e.name);
    if (e.isDirectory()) copyDir(a, b); else fs.copyFileSync(a, b, fs.constants.COPYFILE_EXCL);
  }
}

// SQF/description.ext string literal: quotes doubled, no line breaks
const sqfString = s => String(s).replace(/[\r\n]+/g, ' ').replace(/"/g, '""');

function create({id, title, folder, modules: wanted = []} = {}, {dir = DEFAULT_DIR, missionsDir = path.join(ROOT, 'missions')} = {}) {
  const t = list({dir}).find(x => x.id === id);
  if (!t) throw Error('Нет такого шаблона: ' + id);
  if (!t.available) throw Error('У шаблона «' + t.title + '» нет папки миссии: ' + t.missionDir);
  const name = String(folder || '').trim();
  if (!/^[A-Za-z0-9_]{3,60}$/.test(name)) throw Error('Имя папки миссии: латиница, цифры и _, от 3 до 60 знаков.');
  const target = path.join(missionsDir, name + '.' + t.world);
  if (path.dirname(target) !== path.resolve(missionsDir)) throw Error('Недопустимое имя папки.');
  if (fs.existsSync(target)) throw Error('Папка уже есть: ' + target + '. Выберите другое имя.');
  const mods = [...new Set(wanted.flatMap(m => m === 'airdefense' ? ['airdata', m] : [m]))];
  const unknown = mods.filter(m => !MODULES.includes(m));
  if (unknown.length) throw Error('Неизвестные модули: ' + unknown.join(', '));
  // a module whose job the scenario already does itself would fight it (two view-distance loops, two pauses)
  const twice = mods.filter(m => (t.builtIn || []).includes(m));
  if (twice.length) throw Error('В шаблоне «' + t.title + '» это уже есть своё: ' + twice.join(', '));
  copyDir(t.missionDir, target);
  const desc = path.join(target, 'description.ext');
  if (title) {
    const text = fs.readFileSync(desc, 'utf8');
    const v = sqfString(title);
    let next = text.replace(/^(\s*onLoadName\s*=\s*)"(?:[^"]|"")*"/m, `$1"${v}"`).replace(/^(\s*briefingName\s*=\s*)"(?:[^"]|"")*"/m, `$1"${v}"`);
    if (!/^\s*onLoadName\s*=/m.test(next)) next += `\nonLoadName = "${v}";\n`;
    fs.writeFileSync(desc, next);
  }
  if (mods.length) {
    const awDir = path.join(target, 'aw');
    fs.mkdirSync(awDir, {recursive: true});
    fs.copyFileSync(path.join(dir, 'modules', 'aw_init.sqf'), path.join(awDir, 'aw_init.sqf'), fs.constants.COPYFILE_EXCL);
    for (const m of mods) fs.copyFileSync(path.join(dir, 'modules', 'aw_' + m + '.sqf'), path.join(awDir, 'aw_' + m + '.sqf'), fs.constants.COPYFILE_EXCL);
    const init = path.join(target, 'init.sqf');
    const head = `// War Architect: модули конструктора (${mods.join(', ')})\nif (isNil "AW_cfg") then { AW_cfg = createHashMap };\nAW_cfg set ["modules", ${JSON.stringify(mods)}];\n[] execVM "aw\\aw_init.sqf";\n`;
    fs.writeFileSync(init, head + (fs.existsSync(init) ? '\n' + fs.readFileSync(init, 'utf8') : ''));
  }
  return {id: t.id, title: title || t.title, world: t.world, path: target, modules: mods};
}

module.exports = {list, modules, moduleInfo, create, MODULES, MODULE_INFO};
