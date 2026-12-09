'use strict';

const { buildSavedMissionPreset } = require('./antistasi-mission-preset');
const presetStore = require('./antistasi-mission-preset-store');

async function createSavedMissionPreset(input, options = {}) {
  const build = options.build || buildSavedMissionPreset;
  const save = options.save || presetStore.save;
  return save(await build(input, options));
}

module.exports = { createSavedMissionPreset };
