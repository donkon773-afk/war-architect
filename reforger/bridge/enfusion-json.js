'use strict';

// JsonApiStruct in the installed engine ignores an integer JSON token when
// assigning a float field. This schema affects only world HTTP reply formatting;
// ordinary JS values, durable snapshots and request hashes remain unchanged.
const vector = { each: 'float' };
const equipment = { tanks: { each: { litres: 'float' } } };
const worldReply = {
  snapshot: {
    playerPosition: vector, playerAngles: vector, playerHealth: 'float', worldTime: 'float',
    operationPosition: vector, basePosition: vector, playerEquipment: equipment,
    entities: { each: { position: vector, angles: vector, orderPosition: vector, health: 'float', equipment } }
  }
};

function stringifyEnfusionWorld(value) {
  const ancestors = new Set();
  function write(item, schema) {
    if (item === null || typeof item !== 'object') {
      const token = JSON.stringify(item);
      // Apply only to a numeric token, never to quoted text or another field.
      if (schema === 'float' && typeof item === 'number' && Number.isFinite(item) && Number.isInteger(item)) {
        return token.replace(/^(-?\d+)([eE][+-]?\d+)?$/, '$1.0$2');
      }
      return token;
    }
    if (ancestors.has(item)) throw new TypeError('Circular world reply');
    ancestors.add(item);
    let result;
    if (Array.isArray(item)) {
      result = `[${Array.from(item, entry => write(entry, schema?.each) ?? 'null').join(',')}]`;
    } else {
      const fields = [];
      for (const key of Object.keys(item)) {
        const childSchema = schema && Object.hasOwn(schema, key) ? schema[key] : undefined;
        const token = write(item[key], childSchema);
        if (token !== undefined) fields.push(`${JSON.stringify(key)}:${token}`);
      }
      result = `{${fields.join(',')}}`;
    }
    ancestors.delete(item);
    return result;
  }
  return write(value, worldReply);
}

module.exports = { stringifyEnfusionWorld };
