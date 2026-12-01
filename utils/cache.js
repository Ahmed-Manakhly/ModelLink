const NodeCache = require("node-cache");

const cache = new NodeCache({ stdTTL: 120, checkperiod: 60 });

/**
 * Retrieve a cached value by key.
 * @param {string} key
 * @returns {*}
 */
const get = (key) => cache.get(key);

/**
 * Store a value in the cache with an optional TTL override (seconds).
 * @param {string} key
 * @param {*} value
 * @param {number} [ttl]
 * @returns {boolean}
 */
const set = (key, value, ttl) =>
  ttl !== undefined ? cache.set(key, value, ttl) : cache.set(key, value);

/**
 * Delete one or more keys from the cache.
 * @param {string|string[]} keys
 * @returns {number}
 */
const del = (keys) => cache.del(keys);

/**
 * Delete all keys matching the given prefix.
 * @param {string} prefix
 * @returns {number}
 */
const delByPrefix = (prefix) => {
  const keys = cache.keys().filter((k) => k.startsWith(prefix));
  return keys.length ? cache.del(keys) : 0;
};

/**
 * Flush all keys from the cache.
 * @returns {void}
 */
const flushAll = () => cache.flushAll();

module.exports = {
  get,
  set,
  del,
  delByPrefix,
  flushAll,
};
