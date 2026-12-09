'use strict';

const ACTIONS = Object.freeze(['NONE', 'MOVE', 'FOLLOW', 'HOLD']);
const INTENTS = Object.freeze(['order', 'conversation', 'report', 'conditional', 'unclear']);
const ID = /^[A-Za-z0-9][A-Za-z0-9_.:-]{0,79}$/;

class ProtocolError extends Error {
  constructor(message, status = 400, code = 'INVALID_REQUEST') {
    super(message);
    this.status = status;
    this.code = code;
  }
}

function object(value, label, keys) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw new ProtocolError(`${label} must be an object`);
  if (Object.keys(value).some(key => !keys.includes(key))) throw new ProtocolError(`${label} has unsupported fields`);
  return value;
}

function text(value, label, max, optional = false) {
  if (optional && value === undefined) return '';
  if (typeof value !== 'string' || value.length > max || (!optional && !value.trim())) throw new ProtocolError(`${label} is invalid`);
  if (/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/u.test(value)) throw new ProtocolError(`${label} contains control characters`);
  return value.trim();
}

function identifier(value, label) {
  if (typeof value !== 'string' || !ID.test(value)) throw new ProtocolError(`${label} is invalid`);
  return value;
}

function uniqueEntries(value, label, keys, convert, max) {
  if (!Array.isArray(value) || value.length > max) throw new ProtocolError(`${label} must contain at most ${max} entries`);
  const seen = new Set();
  return value.map((entry, i) => {
    object(entry, `${label}[${i}]`, keys);
    const id = identifier(entry.id, `${label}[${i}].id`);
    if (seen.has(id)) throw new ProtocolError(`${label} contains duplicate ids`);
    seen.add(id);
    return { id, ...convert(entry, i) };
  });
}

function validateRequest(input) {
  object(input, 'request', ['protocolVersion', 'requestId', 'sessionId', 'channel', 'text', 'roster', 'targets', 'context']);
  if (input.protocolVersion !== undefined && input.protocolVersion !== 1) throw new ProtocolError('Unsupported protocol version');
  if (!['SQUAD', 'NPC'].includes(input.channel)) throw new ProtocolError('Unknown channel');
  // Enforce Script reserves `map` as a type name. Its DTO sends mapId;
  // existing JavaScript callers may still use map. Normalize before caching.
  const context = object(input.context || {}, 'context', ['map', 'mapId', 'phase', 'location', 'speaker', 'history']);
  if (context.map !== undefined && context.mapId !== undefined && context.map !== context.mapId) throw new ProtocolError('Conflicting map and mapId');
  const history = context.history === undefined ? [] : context.history;
  if (!Array.isArray(history) || history.length > 12) throw new ProtocolError('history must contain at most 12 exchanges');
  return {
    requestId: identifier(input.requestId, 'requestId'),
    sessionId: identifier(input.sessionId, 'sessionId'),
    channel: input.channel,
    text: text(input.text, 'text', 1200),
    // Enfusion JsonApiStruct can omit empty collections. Missing means empty;
    // explicitly malformed values (including null) still fail validation.
    roster: uniqueEntries(input.roster === undefined ? [] : input.roster, 'roster', ['id', 'name', 'role'], entry => ({ name: text(entry.name, 'name', 80), role: text(entry.role, 'role', 120, true) }), 32),
    targets: uniqueEntries(input.targets === undefined ? [] : input.targets, 'targets', ['id', 'label'], entry => ({ label: text(entry.label, 'label', 160) }), 32),
    context: {
      map: text(context.mapId ?? context.map, 'mapId', 80, true),
      phase: text(context.phase, 'phase', 160, true),
      location: text(context.location, 'location', 240, true),
      speaker: text(context.speaker, 'speaker', 120, true),
      history: history.map(entry => {
        object(entry, 'history entry', ['player', 'npc']);
        return { player: text(entry.player, 'history.player', 1200), npc: text(entry.npc, 'history.npc', 600) };
      })
    }
  };
}

function validateReply(proposal, request) {
  try {
    object(proposal, 'reply', ['requestId', 'intent', 'action', 'recipients', 'targetId', 'say']);
    if (proposal.requestId !== undefined && proposal.requestId !== request.requestId) throw new ProtocolError('Mismatched reply id');
    if (!INTENTS.includes(proposal.intent) || !ACTIONS.includes(proposal.action)) throw new ProtocolError('Unknown reply intent or action');
    if (!Array.isArray(proposal.recipients) || proposal.recipients.length > 32) throw new ProtocolError('Invalid recipients');
    const allowedIds = new Set(request.roster.map(member => member.id));
    if (proposal.recipients.some(id => typeof id !== 'string' || !allowedIds.has(id))) throw new ProtocolError('Unknown recipient');
    const targetId = text(proposal.targetId, 'targetId', 80, true);
    if (targetId && !request.targets.some(target => target.id === targetId)) throw new ProtocolError('Unknown target');
    const say = text(proposal.say, 'say', 600);
    let action = proposal.action;
    // Conversation, reports and hypothetical orders never cause world actions.
    if (proposal.intent !== 'order' || request.channel !== 'SQUAD') action = 'NONE';
    const recipients = action === 'NONE' ? [] : [...new Set(proposal.recipients)];
    if (action !== 'NONE' && !recipients.length) throw new ProtocolError('Order has no recipients');
    if (action === 'MOVE' && !targetId) throw new ProtocolError('MOVE requires a known target');
    return { requestId: request.requestId, intent: proposal.intent, action, recipients, targetId: action === 'MOVE' ? targetId : '', say };
  } catch (error) {
    if (error instanceof ProtocolError) throw new ProtocolError(error.message, 502, 'INVALID_MODEL_REPLY');
    throw error;
  }
}

function replySchema(request) {
  const squad = request.channel === 'SQUAD' && request.roster.length > 0;
  return {
    type: 'object', additionalProperties: false,
    required: ['intent', 'action', 'recipients', 'targetId', 'say'],
    properties: {
      intent: { type: 'string', enum: INTENTS },
      action: { type: 'string', enum: squad ? ACTIONS.filter(action => action !== 'MOVE' || request.targets.length) : ['NONE'] },
      recipients: { type: 'array', maxItems: 32, items: { type: 'string', enum: request.roster.length ? request.roster.map(x => x.id) : [''] } },
      targetId: { type: 'string', enum: ['', ...request.targets.map(x => x.id)] },
      say: { type: 'string', maxLength: 600 }
    }
  };
}

function idleReply(requestId = '', say = 'Мост работает в тестовом режиме. Команды ИИ отключены.') {
  return { requestId, intent: 'unclear', action: 'NONE', recipients: [], targetId: '', say };
}

module.exports = { ACTIONS, INTENTS, ProtocolError, validateRequest, validateReply, replySchema, idleReply };
