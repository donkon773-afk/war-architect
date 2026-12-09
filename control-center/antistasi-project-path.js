'use strict';

// Resolves the NeroAI 5.0 [Antistasi] checkout used by the Antistasi launch
// path. The old code assumed a sibling of the War Architect folder
// (C:\Users\Admin\NeroAI_5.0-antistasi), which does not exist; the real
// checkout lives under Desktop\ИИ. A candidate is accepted only when it has
// the bridge, the launch settings and the project's AGENTS.md marker.

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const PROJECT = path.resolve(__dirname, '..');
const LEGACY_SIBLING = path.resolve(PROJECT, '..', 'NeroAI_5.0-antistasi');
const MARKER = 'NeroAI 5.0 [Antistasi]';

function defaultCandidates(env = process.env) {
  return [
    env.WA_NEROAI_ANTISTASI_ROOT ? { root: env.WA_NEROAI_ANTISTASI_ROOT, source: 'env:WA_NEROAI_ANTISTASI_ROOT' } : null,
    { root: path.join(os.homedir(), 'Desktop', 'ИИ', 'NeroAI_5.0-antistasi'), source: 'desktop-ii' },
    { root: LEGACY_SIBLING, source: 'legacy-sibling' }
  ].filter(Boolean);
}

function checkRoot(root, fsImpl = fs) {
  const missing = [];
  for (const rel of [path.join('bridge', 'server.js'), path.join('tools', 'antistasi-launch.json'), 'AGENTS.md']) if (!fsImpl.existsSync(path.join(root, rel))) missing.push(rel);
  if (!missing.length) {
    let head = '';
    try { head = fsImpl.readFileSync(path.join(root, 'AGENTS.md'), 'utf8').slice(0, 400); } catch { /* treated as marker missing */ }
    if (!head.includes(MARKER)) missing.push('AGENTS.md marker');
  }
  return missing;
}

function resolveAntistasiRoot({ candidates = defaultCandidates(), fsImpl = fs } = {}) {
  const checked = [];
  for (const candidate of candidates) {
    const root = path.resolve(candidate.root);
    const missing = checkRoot(root, fsImpl);
    checked.push({ root, source: candidate.source, missing });
    if (!missing.length) return { ready: true, root, source: candidate.source, checked };
  }
  return { ready: false, status: 'antistasi-root-not-found', message: 'Папка NeroAI 5.0 [Antistasi] не найдена ни по одному пути; запуск Antistasi заблокирован. Укажите её в WA_NEROAI_ANTISTASI_ROOT.', checked };
}

// Path used by core.projects: the verified root, or the legacy sibling so that
// callers fail on a clear missing-file error instead of a silent wrong folder.
function projectRoot(options) {
  const resolved = resolveAntistasiRoot(options);
  return resolved.ready ? resolved.root : LEGACY_SIBLING;
}

module.exports = { LEGACY_SIBLING, MARKER, defaultCandidates, checkRoot, resolveAntistasiRoot, projectRoot };
