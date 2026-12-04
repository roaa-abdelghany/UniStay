'use strict';

// A small SMTP client for one job: sending one message to one address, over a connection that is
// TLS from its first byte (port 465), signed in with AUTH PLAIN. RFC 5321, 5322 and 2047, only as
// far as that needs.
//
// Nothing a caller gives can add a header or a command: addresses are checked against a strict
// pattern before any connection is made, every other text travels encoded in base64, and line ends
// are normalised and dots stuffed before the message is written.
//
// A failure says where it happened and the server's reply number, never the server's words (they
// can repeat the address), the password or the message.

const crypto = require('node:crypto');
const tls = require('node:tls');

const CRLF = '\r\n';
const REPLY_LIMIT = 64 * 1024;

class SmtpError extends Error {
  /**
   * `stage` names the step, `reply` is the server's number when it answered, and `mayHaveSent` is
   * true when the whole message was handed over and no refusal came back.
   */
  constructor(stage, { reply = null, reason = null, mayHaveSent = false } = {}) {
    super(`smtp ${stage}: ${reply ?? reason}`);
    this.name = 'SmtpError';
    this.stage = stage;
    this.reply = reply;
    this.reason = reason;
    this.mayHaveSent = mayHaveSent;
  }
}

// ASCII only, no quoting, no spaces, no angle brackets, no control characters.
const LOCAL = /^[A-Za-z0-9!#$%&'*+/=?^_`{|}~-]+(?:\.[A-Za-z0-9!#$%&'*+/=?^_`{|}~-]+)*$/;
const LABEL = /^[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$/;

/** Whether `value` is a plain address this client will put in a command and a header. */
function isAddress(value) {
  if (typeof value !== 'string' || value.length > 254) return false;
  const at = value.lastIndexOf('@');
  const local = value.slice(0, at);
  const labels = value.slice(at + 1).split('.');
  return at > 0 && local.length <= 64 && LOCAL.test(local) && labels.length > 1 && labels.every((l) => LABEL.test(l));
}

/** Header text as RFC 2047 encoded words, folded; whole characters in each word. */
function encodeHeaderText(text) {
  const words = [];
  let chunk = '';
  // 45 bytes make 60 base64 characters, so a word stays within 75.
  for (const character of String(text)) {
    if (chunk && Buffer.byteLength(chunk + character, 'utf8') > 45) {
      words.push(chunk);
      chunk = '';
    }
    chunk += character;
  }
  if (chunk) words.push(chunk);
  return words.map((w) => `=?UTF-8?B?${Buffer.from(w, 'utf8').toString('base64')}?=`).join(`${CRLF} `);
}

const base64Body = (text) =>
  (Buffer.from(String(text), 'utf8').toString('base64').match(/.{1,76}/g) || []).join(CRLF);

/** The message as it is written after DATA, headers and both bodies, with CRLF line ends. */
function buildMessage({ from, fromName, to, subject, text, html, date = new Date(), id, boundary }) {
  if (!isAddress(from) || !isAddress(to)) throw new SmtpError('input', { reason: 'address' });
  const mark = boundary || `unistay-${crypto.randomBytes(12).toString('hex')}`;
  const messageId = id || `${crypto.randomBytes(16).toString('hex')}@${from.slice(from.lastIndexOf('@') + 1)}`;
  const part = (type, body) => [
    `--${mark}`,
    `Content-Type: ${type}; charset=UTF-8`,
    'Content-Transfer-Encoding: base64',
    '',
    base64Body(body),
  ];
  return [
    `Date: ${date.toUTCString().replace('GMT', '+0000')}`,
    `From: ${fromName ? `${encodeHeaderText(fromName)} ` : ''}<${from}>`,
    `To: <${to}>`,
    `Subject: ${encodeHeaderText(subject)}`,
    `Message-ID: <${messageId}>`,
    'MIME-Version: 1.0',
    'Auto-Submitted: auto-generated',
    `Content-Type: multipart/alternative; boundary="${mark}"`,
    '',
    ...part('text/plain', text),
    ...part('text/html', html),
    `--${mark}--`,
  ].join(CRLF);
}

/** Every line end made CRLF, and a dot at the start of a line doubled (RFC 5321, 4.5.2). */
const dotStuff = (message) => message.replace(/\r\n|\r|\n/g, CRLF).replace(/(^|\r\n)\./g, '$1..');

/** Reads the server's replies from `socket`, one at a time. */
function replyReader(socket) {
  let buffer = '';
  let lines = [];
  const replies = [];
  let failure = null;
  let waiting = null;

  const settle = () => {
    if (!waiting) return;
    // A reply already read is given before the failure that followed it.
    if (replies.length > 0) {
      const { resolve } = waiting;
      waiting = null;
      resolve(replies.shift());
    } else if (failure) {
      const { reject } = waiting;
      waiting = null;
      reject(failure);
    }
  };
  const fail = (reason) => {
    failure = failure || reason;
    settle();
  };

  socket.on('data', (chunk) => {
    buffer += chunk.toString('latin1');
    // No reply is anywhere near this long.
    if (buffer.length > REPLY_LIMIT) return fail('protocol');
    for(let end = buffer.indexOf(CRLF); end >= 0; end = buffer.indexOf(CRLF)) {
      const line = buffer.slice(0, end);
      buffer = buffer.slice(end + 2);
      const match = /^([2-5]\d\d)(?:([ -])(.*))?$/.exec(line);
      if (!match || (lines.length > 0 && lines[0] !== match[1])) return fail('protocol');
      lines.push(match[1]);
      if (match[2] !== '-') {
        replies.push(Number(match[1]));
        lines = [];
      }
    }
    if (lines.length > 200) return fail('protocol');
    return settle();
  });
  socket.on('error', (err) => fail(err?.code || 'connection'));
  socket.on('end', () => fail('closed'));
  socket.on('close', () => fail('closed'));

  return {
    fail,
    /** Whether the server has said something nobody asked for yet. */
    get unasked() {
      return replies.length > 0 || lines.length > 0 || buffer.length > 0;
    },
    next(timeoutMs) {
      return new Promise((resolve, reject) => {
        const timer = setTimeout(() => fail('timeout'), timeoutMs);
        waiting = {
          resolve: (v) => {
            clearTimeout(timer);
            resolve(v);
          },
          reject: (reason) => {
            clearTimeout(timer);
            reject(reason);
          },
        };
        settle();
      });
    },
  };
}

/**
 * Sends one message from `user` to `to`. Rejects with an SmtpError; resolves once the server has
 * accepted it. The certificate and the host name are always checked; `ca` adds a certificate
 * authority to trust (the tests' own).
 */
async function sendMail({
  host,
  port = 465,
  user,
  password,
  fromName,
  to,
  subject,
  text,
  html,
  ca,
  stepTimeoutMs = 10000,
  totalTimeoutMs = 20000,
}) {
  // All of it is checked before anything is connected.
  if (typeof password !== 'string' || password === '' || /[\u0000-\u001f\u007f]/.test(password)) {
    throw new SmtpError('input', { reason: 'password' });
  }
  const message = dotStuff(buildMessage({ from: user, fromName, to, subject, text, html }));

  const socket = tls.connect({
    host,
    port,
    // The name the certificate must carry. An IP address is not a server name.
    servername: /^[\d.]+$|:/.test(host) ? undefined : host,
    rejectUnauthorized: true,
    minVersion: 'TLSv1.2',
    ...(ca ? { ca } : {}),
  });
  const reader = replyReader(socket);
  const deadline = setTimeout(() => {
    reader.fail('timeout');
    socket.destroy();
  }, totalTimeoutMs);

  let handedOver = false;
  /** Writes `line` (none for the greeting) and expects one of `codes` back. */
  const step = async (stage, line, codes) => {
    let reply;
    try {
      if (line !== null) {
        if (reader.unasked) throw 'protocol';
        socket.write(line + CRLF, 'utf8');
        if (stage === 'message') handedOver = true;
      }
      reply = await reader.next(stepTimeoutMs);
    } catch (reason) {
      throw new SmtpError(stage, { reason: String(reason), mayHaveSent: handedOver });
    }
    if (!codes.includes(reply)) throw new SmtpError(stage, { reply });
  };

  try {
    await step('greeting', null, [220]);
    await step('ehlo', 'EHLO [127.0.0.1]', [250]);
    const secret = Buffer.from(`\u0000${user}\u0000${password}`, 'utf8').toString('base64');
    await step('auth', `AUTH PLAIN ${secret}`, [235]);
    await step('mail', `MAIL FROM:<${user}>`, [250]);
    await step('rcpt', `RCPT TO:<${to}>`, [250, 251]);
    await step('data', 'DATA', [354]);
    await step('message', `${message}${CRLF}.`, [250]);
    // The message is accepted: how the goodbye goes changes nothing.
    await step('quit', 'QUIT', [221]).catch(() => {});
  } finally {
    clearTimeout(deadline);
    socket.destroy();
  }
}

module.exports = { SmtpError, isAddress, encodeHeaderText, buildMessage, dotStuff, sendMail };
