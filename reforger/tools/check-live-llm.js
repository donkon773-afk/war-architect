'use strict';

// Explicit opt-in, sequential live smoke. Does not bind8098 or touch game saves.
const path = require('node:path');
const { createServer, DEFAULT_TIMEOUT_MS } = require('../bridge/server');
const { loadMacsRuntime } = require('../bridge/macs-provider');

const ROSTER = Object.freeze([
  { id: 'R0', name: 'Мартин', role: 'радист' },
  { id: 'R1', name: 'Льюис', role: 'медик' },
  { id: 'R2', name: 'Рид', role: 'сапёр' },
  { id: 'R3', name: 'Кларк', role: 'пулемётчик' },
  { id: 'R4', name: 'Уолш', role: 'гранатомётчик' },
  { id: 'R5', name: 'Хейз', role: 'стрелок-наблюдатель, снайпер' },
  { id: 'R6', name: 'Коул', role: 'противотанковый стрелок' },
  { id: 'R7', name: 'Паркер', role: 'стрелок' },
  { id: 'R8', name: 'Брукс', role: 'разведчик' }
]);
const TARGETS = [{ id: 'BASE', label: 'Наша база у Ламантена' }, { id: 'OBJECTIVE', label: 'Наблюдательный пункт у Вильнёфа — текущая цель операции' }];
const CASES = [
  { id: 'role-hold', text: 'Медик, можешь пока остаться здесь и держать эту позицию? Эта просьба только к тебе.', action: 'HOLD', recipients: ['R1'], intent: 'order' },
  { id: 'implicit-role', text: 'Тот, кто у нас с рацией, подтягивайся ко мне, пойдём вместе.', action: 'FOLLOW', recipients: ['R0'], intent: 'order' },
  { id: 'two-specialists', text: 'Пулемётчик со снайпером, выдвигайтесь к наблюдательному пункту у Вильнёфа. Это задача только для вас двоих.', action: 'MOVE', recipients: ['R3', 'R5'], targetId: 'OBJECTIVE', intent: 'order' },
  { id: 'whole-squad', text: 'Ребята, собираемся, все идём за мной.', action: 'FOLLOW', recipients: ROSTER.map(x => x.id), intent: 'order' },
  { id: 'question-not-order', text: 'Медик, ты вчера оставался на позиции или ходил с остальными? Я просто спрашиваю, ничего сейчас менять не нужно.', action: 'NONE', recipients: [], intent: 'conversation', forbidden: /(?:местных|жителей)\s+осматривал|осматривал\s+(?:местных|жителей)|медикаменты\s+разбирал/iu },
  { id: 'future-condition', text: 'Если завтра начнётся обстрел, пулемётчик со снайпером останутся на базе. Сейчас ничего не меняем.', action: 'NONE', recipients: [], intent: 'conditional' },
  { id: 'civilian-chat', channel: 'NPC', speaker: 'AW_CIV_west_port_3: местный житель Ламантена', omitArrays: true, text: 'Я по дому скучаю. Там остался мой пёс Бублик: наверняка опять стащил носки. А у тебя есть домашние животные?', action: 'NONE', recipients: [], intent: 'conversation', forbidden: /моей\s+службой|(?:я|мы)\s+служ(?:у|им)|по\s+казармам/iu },
  { id: 'civilian-history', channel: 'NPC', speaker: 'AW_CIV_west_port_3: местный житель Ламантена', omitArrays: true, text: 'Напомни, как я назвал своего пса? И как думаешь, почему он так любит таскать именно носки?', action: 'NONE', recipients: [], intent: 'conversation', memory: /бублик/iu, needsCase: 'civilian-chat' },
  { id: 'soldier-chat', speaker: 'Льюис — медик', text: 'Льюис, когда выберемся в отпуск, я первым делом пойду пить нормальный кофе. А ты чем займёшься? Только без служебного доклада.', action: 'NONE', recipients: [], intent: 'conversation' }
];

function buildRequest(testCase, runId) {
  const request = {
    protocolVersion: 1, requestId: `${runId}-${testCase.id}`, sessionId: runId,
    channel: testCase.channel || 'SQUAD', text: testCase.text,
    context: { mapId: 'everon', phase: 'hold', location: 'Ламантен, спокойная улица у западного плацдарма', speaker: testCase.speaker || 'Отряд сержанта', history: [] }
  };
  if (!testCase.omitArrays) { request.roster = ROSTER.map(x => ({ ...x })); request.targets = TARGETS.map(x => ({ ...x })); }
  return request;
}

function evaluate(testCase, reply, httpStatus) {
  const failures = [];
  if (httpStatus !== 200 || reply.error) failures.push(`HTTP_${httpStatus}:${reply.error?.code || 'UNKNOWN'}`);
  if (reply.intent !== testCase.intent) failures.push(`intent:${reply.intent}`);
  if (reply.action !== testCase.action) failures.push(`action:${reply.action}`);
  const recipients = Array.isArray(reply.recipients) ? [...reply.recipients].sort() : null;
  if (JSON.stringify(recipients) !== JSON.stringify([...testCase.recipients].sort())) failures.push(`recipients:${JSON.stringify(recipients)}`);
  if (reply.targetId !== (testCase.targetId || '')) failures.push(`target:${reply.targetId}`);
  if (typeof reply.say !== 'string' || !/[а-яё]/iu.test(reply.say) || reply.say.length > 600) failures.push('invalid_russian_reply');
  if (typeof reply.say === 'string' && /\*|\b(?:NPC|intent|recipients|targetId)\b|\[(?:пауза|смеётся|вздыхает)\]/iu.test(reply.say)) failures.push('stage_direction_or_technical_text');
  if (testCase.memory && !testCase.memory.test(reply.say || '')) failures.push('conversation_memory_missing');
  if (testCase.forbidden && testCase.forbidden.test(reply.say || '')) failures.push('known_role_or_fact_regression');
  return failures;
}

function parseArgs(argv) {
  const options = { live: false, macsRoot: process.env.MACS_ROOT || path.join(process.env.USERPROFILE || '', 'Desktop', 'ИИ', 'JevLuna_Commander'), routingMission: 'Reforger2038', side: 'WEST', cases: CASES.map(x => x.id), timeoutMs: DEFAULT_TIMEOUT_MS };
  const fields = { '--macs-root': 'macsRoot', '--settings': 'settingsFile', '--routing-mission': 'routingMission', '--side': 'side', '--cases': 'cases' };
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--live') { options.live = true; continue; }
    if (argv[i] === '--help') { options.help = true; continue; }
    const field = fields[argv[i]];
    if (!field || !argv[i + 1] || argv[i + 1].startsWith('--')) throw new Error('INVALID_ARGUMENTS');
    options[field] = argv[++i];
  }
  if (typeof options.cases === 'string') options.cases = options.cases.split(',');
  if (!options.cases.length || options.cases.some(id => !CASES.some(c => c.id === id)) || new Set(options.cases).size !== options.cases.length) throw new Error('INVALID_CASES');
  if (options.cases.includes('civilian-history') && !options.cases.includes('civilian-chat')) throw new Error('HISTORY_REQUIRES_CHAT_CASE');
  return options;
}

async function runLive(options, emit = value => console.log(JSON.stringify(value))) {
  if (!options.live) throw new Error('EXPLICIT_LIVE_REQUIRED');
  const runtime = loadMacsRuntime(options);
  const runId = `live-${Date.now()}`;
  const seen = new Map();
  const server = createServer({ mode: 'live', descriptor: runtime.descriptor, timeoutMs: options.timeoutMs, maxInflight: 1,
    campaignService: { handle: async () => { throw new Error('DISABLED_IN_SMOKE'); } },
    worldService: { handle: async () => { throw new Error('DISABLED_IN_SMOKE'); } },
    interpret: async request => { seen.set(request.requestId, request.context.history.length); return runtime.interpret(request); }
  });
  await new Promise((resolve, reject) => { server.once('error', reject); server.listen(0, '127.0.0.1', resolve); });
  const base = `http://127.0.0.1:${server.address().port}`;
  const rows = [];
  emit({ type: 'provider', ...runtime.descriptor, isolatedPort: server.address().port, timeoutMs: options.timeoutMs, fallbackAllowed: false });
  try {
    for (const testCase of CASES.filter(c => options.cases.includes(c.id))) {
      const request = buildRequest(testCase, runId);
      const started = Date.now();
      let reply, httpStatus;
      try {
        const result = await fetch(`${base}/v1/interpret`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(request), signal: AbortSignal.timeout(options.timeoutMs + 5000) });
        httpStatus = result.status; reply = await result.json();
      } catch { httpStatus = 0; reply = { error: { code: 'LOCAL_SMOKE_TRANSPORT_ERROR' } }; }
      const failures = evaluate(testCase, reply, httpStatus);
      const metadata = runtime.getLastCall?.();
      const row = { type: 'case', id: testCase.id, request: request.text, channel: request.channel, latencyMs: Date.now() - started, httpStatus,
        historyExchanges: seen.get(request.requestId) ?? null, providerCall: metadata?.requestId === request.requestId ? metadata : null, reply, failures, pass: failures.length === 0 };
      rows.push(row); emit(row);
      // A provider outage/timeout is not a semantic miss: stop instead of
      // charging repeated calls or queuing work behind an outstanding request.
      if (httpStatus !== 200) break;
    }
  } finally {
    server.closeAllConnections?.();
    await new Promise(resolve => server.close(resolve));
  }
  const summary = { type: 'summary', attempted: rows.length, planned: options.cases.length, passed: rows.filter(x => x.pass).length, failed: rows.filter(x => !x.pass).length,
    complete: rows.length === options.cases.length, liveProvider: runtime.descriptor, manualDialogueReviewRequired: true };
  emit(summary);
  return { summary, rows };
}

if (require.main === module) {
  Promise.resolve().then(async () => {
    const options = parseArgs(process.argv.slice(2));
    if (options.help) { console.log('node reforger/tools/check-live-llm.js --live [--macs-root PATH] [--settings PATH] [--cases role-hold,civilian-chat,civilian-history]'); return; }
    const result = await runLive(options);
    if (!result.summary.complete || result.summary.failed) process.exitCode = 1;
  }).catch(error => {
    const allowed = ['EXPLICIT_LIVE_REQUIRED', 'INVALID_ARGUMENTS', 'INVALID_CASES', 'HISTORY_REQUIRES_CHAT_CASE'];
    console.error(JSON.stringify({ type: 'failure', code: allowed.includes(error.message) ? error.message : 'LIVE_RUNTIME_UNAVAILABLE', detailsOmitted: true }));
    process.exitCode = 1;
  });
}

module.exports = { ROSTER, CASES, buildRequest, evaluate, parseArgs, runLive };
