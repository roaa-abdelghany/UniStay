'use strict';

// The payment providers an order can be paid with. Manual (a transfer and a receipt picture) needs no
// service; Paymob is available only where its settings exist (the functions' secrets) and an administrator
// switched online payment on.

const { createPaymob, missingConfig } = require('./paymob');

/** Paymob's settings from the environment (secrets in production, plain values in the emulator). */
const paymobConfig = (env) => ({
  apiKey: env.PAYMOB_API_KEY,
  hmacSecret: env.PAYMOB_HMAC_SECRET,
  integrationId: env.PAYMOB_INTEGRATION_ID,
  iframeId: env.PAYMOB_IFRAME_ID,
  baseUrl: env.PAYMOB_BASE_URL,
});

/** Whether Paymob can be used: all its settings are there. */
const paymobConfigured = (env) => missingConfig(paymobConfig(env)) === null;

/** The provider named `name`, or null when it is not available. */
function providerFor(name, { env = process.env, fetch } = {}) {
  if (name === 'paymob') return paymobConfigured(env) ? createPaymob({ config: paymobConfig(env), fetch }) : null;
  return null;
}

module.exports = { providerFor, paymobConfig, paymobConfigured };
