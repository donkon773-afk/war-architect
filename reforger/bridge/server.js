'use strict';

const http = require('node:http');
const { createHash } = require('node:crypto');
const { ProtocolError, validateRequest, validateReply, idleReply } = require('./protocol');
const { loadMacsRuntime } = require('./macs-provider');
const { createCampaignService, campaignErrorReply } = require('./campaign-service');
const { createWorldService, worldErrorReply, WORLD_BODY_BYTES } = require('./world-service');
const { stringifyEnfusionWorld } = require('./enfusion-json');
const { bridgeBuildId } = require('./build-id');
const BUILD_ID = bridgeBuildId();

const DEFAULT_PORT = 8098;
const DEFAULT_TIMEOUT_MS = 20000;
const MAX_BODY_BYTES = 32768;

function readJson(req, limit) {
  return new Promise((resolve, reject) => {
    let bytes = 0;
    const chunks = [];
    let failed = false;
    req.on('data', chunk => {
      bytes += chunk.length;
      if (bytes > limit) {
        if (!failed) reject(new ProtocolError('Request body is too large', 413, 'BODY_TOO_LARGE'));
        failed = true;
      } else if (!failed) chunks.push(chunk);
    });
    req.on('end', () => {
      if (failed) return;
      try { resolve(JSON.parse(Buffer.concat(chunks).toString('utf8'))); }
      catch { reject(new ProtocolError('Malformed JSON', 400, 'MALFORMED_JSON')); }
    });
    req.on('error', () => reject(new ProtocolError('Interrupted request', 400, 'INTERRUPTED_REQUEST')));
    req.on('aborted', () => reject(new ProtocolError('Interrupted request', 400, 'INTERRUPTED_REQUEST')));
  });
}

function createServer({ interpret = async request => idleReply(request.requestId), mode = 'mock', descriptor = null, timeoutMs = DEFAULT_TIMEOUT_MS, maxBodyBytes = MAX_BODY_BYTES, maxInflight = 4, now = Date.now, campaignService, campaignStorageDir, catalogProvider, coalitionFactionIds, worldService, worldStorageDir, worldMaxBodyBytes = WORLD_BODY_BYTES } = {}) {
  if (!['mock', 'live', 'test'].includes(mode)) throw new Error('Invalid bridge mode');
  const cache = new Map();
  const conversations = new Map();
  const campaigns = campaignService || createCampaignService({ ...(campaignStorageDir ? { storageDir: campaignStorageDir } : {}), ...(catalogProvider ? { catalogProvider } : {}), ...(coalitionFactionIds ? { coalitionFactionIds } : {}) });
  const worlds = worldService || createWorldService({ ...(worldStorageDir ? { storageDir: worldStorageDir } : {}) });
  let inflight = 0;

  function resultFor(request) {
    const key = `${request.sessionId}/${request.requestId}`;
    const hash = createHash('sha256').update(JSON.stringify(request)).digest('hex');
    for (const [id, record] of cache) if (record.settled && now() - record.at > 60000) cache.delete(id);
    const prior = cache.get(key);
    if (prior) {
      if (prior.hash !== hash) throw new ProtocolError('Request id was already used for different content', 409, 'REQUEST_ID_CONFLICT');
      return prior.promise;
    }
    if (inflight >= maxInflight || cache.size >= 128) throw new ProtocolError('Bridge is busy', 429, 'BUSY');
    inflight++;
    const record = { hash, at: now(), settled: false };
    const conversationKey = JSON.stringify([request.sessionId, request.channel, request.context.speaker]);
    const history = conversations.get(conversationKey) || request.context.history;
    const modelRequest = { ...request, context: { ...request.context, history: history.slice(-12) } };
    let timer;
    let timedOut = false;
    const task = Promise.resolve().then(() => interpret(modelRequest)).then(proposal => {
      const reply = validateReply(proposal, request);
      if (!timedOut && mode !== 'mock') {
        conversations.delete(conversationKey);
        conversations.set(conversationKey, [...history, { player: request.text, npc: reply.say }].slice(-12));
        if (conversations.size > 200) conversations.delete(conversations.keys().next().value);
      }
      return reply;
    }).catch(error => {
      // Never expose upstream HTTP errors, credentials or provider response bodies.
      if (error instanceof ProtocolError) throw error;
      throw new ProtocolError('Provider unavailable', 502, 'PROVIDER_UNAVAILABLE');
    }).finally(() => { inflight--; });
    const timeout = new Promise((_, reject) => {
      timer = setTimeout(() => {
        timedOut = true;
        reject(new ProtocolError('Model response timed out', 504, 'MODEL_TIMEOUT'));
      }, timeoutMs);
      timer.unref?.();
    });
    record.promise = Promise.race([task, timeout]).finally(() => {
      clearTimeout(timer);
      record.settled = true;
      record.at = now();
    });
    cache.set(key, record);
    return record.promise;
  }

  const server = http.createServer(async (req, res) => {
    const send = (status, body) => {
      if (res.destroyed || res.writableEnded) return;
      res.writeHead(status, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store', 'x-content-type-options': 'nosniff' });
      res.end(worldRoute ? stringifyEnfusionWorld(body) : JSON.stringify(body));
    };
    let requestId = '';
    const campaignRoute = req.url === '/v1/campaign';
    const worldRoute = req.url === '/v1/world';
    try {
      if (!['127.0.0.1', '::1', '::ffff:127.0.0.1'].includes(req.socket.remoteAddress)) throw new ProtocolError('Loopback connections only', 403, 'LOOPBACK_ONLY');
      if (req.headers.origin) throw new ProtocolError('Browser origins are not accepted', 403, 'ORIGIN_REJECTED');
      if (req.method === 'GET' && req.url === '/health') return send(200, { ok: true, protocolVersion: 1, build: BUILD_ID, mode, provider: descriptor, inflight, campaign: true, world: true });
      if (req.method !== 'POST' || (!worldRoute && !campaignRoute && req.url !== '/v1/interpret')) throw new ProtocolError('Unknown endpoint', 404, 'NOT_FOUND');
      if (!/^application\/json(?:\s*;|$)/i.test(req.headers['content-type'] || '')) throw new ProtocolError('Use application/json', 415, 'CONTENT_TYPE');
      const bodyLimit = worldRoute ? worldMaxBodyBytes : maxBodyBytes;
      if (Number(req.headers['content-length']) > bodyLimit) throw new ProtocolError('Request body is too large', 413, 'BODY_TOO_LARGE');
      const body = await readJson(req, bodyLimit);
      if (worldRoute) {
        if (typeof body?.requestId === 'string' && /^[A-Za-z0-9][A-Za-z0-9_.:-]{0,79}$/.test(body.requestId)) requestId = body.requestId;
        return send(200, await worlds.handle(body));
      }
      if (campaignRoute) {
        if (typeof body?.requestId === 'string' && /^[A-Za-z0-9][A-Za-z0-9_.:-]{0,79}$/.test(body.requestId)) requestId = body.requestId;
        return send(200, await campaigns.handle(body));
      }
      const request = validateRequest(body);
      requestId = request.requestId;
      return send(200, await resultFor(request));
    } catch (error) {
      const safe = error instanceof ProtocolError ? error : new ProtocolError('Internal bridge error', 500, 'INTERNAL_ERROR');
      if (worldRoute) return send(safe.status, worldErrorReply(requestId, safe.code));
      if (campaignRoute) return send(safe.status, campaignErrorReply(requestId, safe.code));
      return send(safe.status, { ...idleReply(requestId, mode === 'mock' ? 'Тестовый мост отклонил запрос.' : 'Связь с ИИ недоступна. Приказ не выполнен.'), error: { code: safe.code } });
    }
  });
  server.requestTimeout = 10000;
  server.headersTimeout = 5000;
  server.keepAliveTimeout = 1000;
  return server;
}

function parseArgs(argv) {
  const options = { port: DEFAULT_PORT, live: false, macsRoot: process.env.MACS_ROOT || '', settingsFile: '', routingMission: 'Reforger2038', side: 'WEST', campaignStorageDir: '', coalition: '', worldStorageDir: '' };
  const fields = { '--port': 'port', '--macs-root': 'macsRoot', '--settings': 'settingsFile', '--routing-mission': 'routingMission', '--side': 'side', '--campaign-state-dir': 'campaignStorageDir', '--coalition': 'coalition', '--world-state-dir': 'worldStorageDir' };
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--live') { options.live = true; continue; }
    if (argv[i] === '--help') { options.help = true; continue; }
    const key = fields[argv[i]];
    if (!key || !argv[i + 1] || argv[i + 1].startsWith('--')) throw new Error('Unknown or incomplete argument');
    options[key] = argv[++i];
  }
  options.port = Number(options.port);
  if (!Number.isInteger(options.port) || options.port < 1 || options.port > 65535) throw new Error('Invalid port');
  if (options.coalition) {
    options.coalitionFactionIds = options.coalition.split(',');
    if (options.coalitionFactionIds.length > 32 || options.coalitionFactionIds.some(id => !/^[A-Za-z0-9][A-Za-z0-9_.:-]{0,79}$/.test(id)) || new Set(options.coalitionFactionIds).size !== options.coalitionFactionIds.length) throw new Error('Invalid coalition');
  }
  return options;
}

if (require.main === module) {
  try {
    const options = parseArgs(process.argv.slice(2));
    if (options.help) {
      console.log('node reforger/bridge/server.js [--port 8098] [--campaign-state-dir PATH] [--world-state-dir PATH] [--coalition US,UK,AU,LOCAL_ALLIED] [--live --macs-root PATH] [--settings PATH] [--routing-mission Reforger2038] [--side WEST]');
    } else {
      const runtime = options.live ? loadMacsRuntime(options) : null;
      const server = createServer({ ...(runtime ? { ...runtime, mode: 'live' } : {}), campaignStorageDir: options.campaignStorageDir, coalitionFactionIds: options.coalitionFactionIds, worldStorageDir: options.worldStorageDir });
      server.on('error', error => { console.error(`Reforger bridge failed: ${error.code || 'STARTUP_ERROR'}`); process.exitCode = 1; });
      server.listen(options.port, '127.0.0.1', () => console.log(`Reforger bridge: http://127.0.0.1:${options.port} (${options.live ? 'live' : 'mock; no LLM calls'})`));
      for (const signal of ['SIGINT', 'SIGTERM']) process.once(signal, () => { server.close(); server.closeIdleConnections?.(); });
    }
  } catch (error) {
    // Configuration errors are written without including parsed settings or keys.
    console.error('Reforger bridge could not start. Check arguments, MACS settings and selected RP agent.');
    process.exitCode = 1;
  }
}

module.exports = { createServer, parseArgs, DEFAULT_PORT, DEFAULT_TIMEOUT_MS, MAX_BODY_BYTES };
