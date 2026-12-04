'use strict';
// The mail client against a fake mail server on this computer: nothing leaves it.
const { describe, it } = require('node:test');
const assert = require('node:assert/strict');
const tls = require('node:tls');
const { SmtpError, isAddress, encodeHeaderText, buildMessage, dotStuff, sendMail } = require('../lib/smtp');
const { GMAIL, gmailSettings, codeMessage, createMailer } = require('../lib/mailer');
const { cert, key } = require('./fixtures-localhost-tls');

const USER = 'sender@example.test';
const PASSWORD = 'abcdefghijklmnop';
const TO = 'student@uni.example.test';

const HAPPY = {
  greeting: '220 fake ready',
  EHLO: '250-fake\r\n250-SIZE 100\r\n250 AUTH PLAIN',
  AUTH: '235 2.7.0 accepted',
  MAIL: '250 ok',
  RCPT: '250 ok',
  DATA: '354 go on',
  message: '250 queued',
  QUIT: '221 bye',
};

/**
 * A fake server that answers each command from `script`: a string, null to stay silent, or
 * { close: true } to hang up. It records the commands and the message it was given.
 */
async function server(script = {}, { split = false } = {}) {
  const replies = { ...HAPPY, ...script };
  const seen = { commands: [], message: null, connections: 0 };
  const sockets = new Set();
  const srv = tls.createServer({ cert, key }, (socket) => {
    seen.connections += 1;
    sockets.add(socket);
    socket.on('error', () => {});
    const say = (step) => {
      const reply = replies[step];
      if (reply === null) return;
      if (typeof reply === 'object') {
        socket.destroy();
        return;
      }
      const wire = `${reply}\r\n`;
      if (!split) {
        socket.write(wire);
        return;
      }
      // One byte at a time, as a slow network may deliver it.
      [...wire].forEach((c, i) => setTimeout(() => socket.writable && socket.write(c), i));
    };
    let buffer = '';
    let inData = false;
    socket.on('data', (chunk) => {
      buffer += chunk.toString('utf8');
      for (;;) {
        if (inData) {
          const end = buffer.indexOf('\r\n.\r\n');
          if (end < 0) return;
          seen.message = buffer.slice(0, end);
          buffer = buffer.slice(end + 5);
          inData = false;
          say('message');
          continue;
        }
        const end = buffer.indexOf('\r\n');
        if (end < 0) return;
        const line = buffer.slice(0, end);
        buffer = buffer.slice(end + 2);
        seen.commands.push(line);
        const verb = line.split(' ')[0];
        if (verb === 'DATA' && String(replies.DATA).startsWith('354')) inData = true;
        say(verb);
      }
    });
    say('greeting');
  });
  await new Promise((resolve) => srv.listen(0, '127.0.0.1', resolve));
  return {
    seen,
    port: srv.address().port,
    close: () => new Promise((resolve) => {
      sockets.forEach((s) => s.destroy());
      srv.close(resolve);
    }),
  };
}

const mail = (port, over = {}) => ({
  host: 'localhost',
  port,
  user: USER,
  password: PASSWORD,
  fromName: 'UniStay',
  to: TO,
  subject: '123456 is your code',
  text: 'Your code is 123456',
  html: '<p>123456</p>',
  ca: cert,
  stepTimeoutMs: 1500,
  totalTimeoutMs: 8000,
  ...over,
});

/** Runs a send against a server with `script`; resolves to { error, seen }. */
async function attempt(script, over, options) {
  const fake = await server(script, options);
  try {
    await sendMail(mail(fake.port, over));
    return { error: null, seen: fake.seen };
  } catch (error) {
    return { error, seen: fake.seen };
  } finally {
    await fake.close();
  }
}

/** The decoded bodies of a message, by content type. */
function bodies(message) {
  const boundary = /boundary="([^"]+)"/.exec(message)[1];
  const parts = message.split(`--${boundary}`).slice(1, -1);
  return Object.fromEntries(parts.map((p) => {
    const [head, body] = p.split('\r\n\r\n');
    return [/Content-Type: ([^;]+)/.exec(head)[1], Buffer.from(body.replace(/\r\n/g, ''), 'base64').toString('utf8')];
  }));
}

/** A header's value, unfolded, its encoded words decoded. */
function header(message, name) {
  const head = message.split('\r\n\r\n')[0].replace(/\r\n /g, ' ');
  const line = head.split('\r\n').find((l) => l.startsWith(`${name}: `)).slice(name.length + 2);
  return line.replace(/=\?UTF-8\?B\?([^?]*)\?=\s?/g, (_, b) => Buffer.from(b, 'base64').toString('utf8'));
}

describe('a message that is accepted', () => {
  it('signs in and sends in the order of the protocol', async () => {
    const { error, seen } = await attempt();
    assert.equal(error, null);
    const auth = Buffer.from(`\0${USER}\0${PASSWORD}`).toString('base64');
    assert.deepEqual(seen.commands, [
      'EHLO [127.0.0.1]', `AUTH PLAIN ${auth}`, `MAIL FROM:<${USER}>`, `RCPT TO:<${TO}>`, 'DATA', 'QUIT',
    ]);
    assert.equal(header(seen.message, 'To'), `<${TO}>`);
    // The encoded name, then the plain address.
    assert.equal(header(seen.message, 'From'), `UniStay<${USER}>`);
    assert.equal(bodies(seen.message)['text/plain'], 'Your code is 123456');
    assert.equal(bodies(seen.message)['text/html'], '<p>123456</p>');
  });

  it('takes replies that arrive a byte at a time, and a forwarding 251', async () => {
    const { error } = await attempt({ RCPT: '251 will forward' }, {}, { split: true });
    assert.equal(error, null);
  });

  it('counts the message sent however the goodbye goes', async () => {
    for (const QUIT of [{ close: true }, '421 busy', null, 'nonsense']) {
      assert.equal((await attempt({ QUIT }, { stepTimeoutMs: 100 })).error, null);
    }
  });

  it('carries Arabic in the subject and both bodies', async () => {
    const { subject, text, html } = codeMessage('ar', '042137');
    const { error, seen } = await attempt({}, { subject, text, html });
    assert.equal(error, null);
    // Everything on the wire is ASCII, in lines no longer than the limit.
    assert.match(seen.message, /^[\x20-\x7e\r\n]*$/);
    assert.ok(seen.message.split('\r\n').every((l) => l.length <= 998));
    assert.equal(header(seen.message, 'Subject'), subject);
    // Line ends travel as written; only the message's own lines are made CRLF.
    assert.equal(bodies(seen.message)['text/plain'], text);
    assert.equal(bodies(seen.message)['text/html'], html);
    assert.match(html, /dir="rtl"/);
    assert.match(html, /<div dir="ltr"[^>]*>042137<\/div>/);
  });
});

describe('every refusal fails the send, naming the step and the number only', () => {
  const stages = ['greeting', 'ehlo', 'auth', 'mail', 'rcpt', 'data', 'message'];
  const verbOf = {
    greeting: 'greeting', ehlo: 'EHLO', auth: 'AUTH', mail: 'MAIL', rcpt: 'RCPT', data: 'DATA', message: 'message',
  };
  const cases = [
    ['greeting', { greeting: '554 go away' }, 554],
    ['ehlo', { EHLO: '502 no' }, 502],
    ['auth', { AUTH: `535 5.7.8 bad password for ${USER}` }, 535],
    ['auth', { AUTH: '534 application-specific password required' }, 534],
    ['auth', { AUTH: '334 more?' }, 334],
    ['mail', { MAIL: '530 sign in first' }, 530],
    ['mail', { MAIL: '550 5.4.5 daily limit exceeded' }, 550],
    ['rcpt', { RCPT: `550 5.1.1 no such user ${TO}` }, 550],
    ['rcpt', { RCPT: '450 try later' }, 450],
    ['data', { DATA: '451 later' }, 451],
    ['data', { DATA: '250 not what was asked' }, 250],
    ['message', { message: '552 too big' }, 552],
    ['message', { message: `554 5.7.1 rejected ${TO}` }, 554],
    ['message', { message: '421 closing' }, 421],
  ];
  for (const [stage, script, reply] of cases) {
    it(`${stage} answered ${reply}`, async () => {
      const { error, seen } = await attempt(script);
      assert.ok(error instanceof SmtpError, String(error));
      assert.deepEqual([error.stage, error.reply, error.mayHaveSent], [stage, reply, false]);
      const shown = `${error.message} ${error.stack} ${JSON.stringify(error)}`;
      for (const secret of [PASSWORD, TO, USER, '123456', Buffer.from(`\0${USER}\0${PASSWORD}`).toString('base64')]) {
        assert.ok(!shown.includes(secret), secret);
      }
      // Nothing more is said after the refusal: no command of a later step, and no goodbye.
      const verbs = seen.commands.map((c) => c.split(' ')[0]);
      assert.equal(verbs.length, Math.min(stages.indexOf(stage), 5));
      assert.ok(!verbs.includes('QUIT'));
    });
  }

  for (const stage of stages) {
    // Only after the whole message is handed over might it have gone.
    const mayHaveSent = stage === 'message';

    it(`${stage}: a server that hangs up`, async () => {
      const { error } = await attempt({ [verbOf[stage]]: { close: true } });
      assert.deepEqual([error.stage, error.reply, error.mayHaveSent], [stage, null, mayHaveSent]);
    });

    it(`${stage}: a server that says nothing`, async () => {
      const { error } = await attempt({ [verbOf[stage]]: null }, { stepTimeoutMs: 400 });
      assert.deepEqual([error.stage, error.reason, error.mayHaveSent], [stage, 'timeout', mayHaveSent]);
    });
  }

  it('a reply that is no reply', async () => {
    for (const greeting of ['hello', '22 short', '220x', '600 no such class', '220-a\r\n250 mixed']) {
      const { error } = await attempt({ greeting });
      assert.deepEqual([error.stage, error.reason], ['greeting', 'protocol'], greeting);
    }
  });

  it('a reply without end', async () => {
    const endless = await attempt({ greeting: `${'220-line\r\n'.repeat(300)}220-more` });
    assert.equal(endless.error.reason, 'protocol');
    const long = await attempt({ greeting: `220 ${'x'.repeat(70000)}` });
    assert.equal(long.error.stage, 'greeting');
  });

  it('a server that answers before it is asked is not believed', async () => {
    const { error, seen } = await attempt({ greeting: '220 hi\r\n250 early' });
    assert.deepEqual([error.stage, error.reason], ['ehlo', 'protocol']);
    assert.deepEqual(seen.commands, []);
  });

  it('a send that takes too long in all', async () => {
    const { error } = await attempt({ message: null }, { stepTimeoutMs: 30000, totalTimeoutMs: 800 });
    assert.deepEqual([error.reason, error.mayHaveSent], ['timeout', true]);
  });
});

describe('the connection', () => {
  it('refuses a certificate it cannot trust, before anything is said', async () => {
    const { error, seen } = await attempt({}, { ca: undefined });
    assert.equal(error.stage, 'greeting');
    assert.match(error.reason, /SELF_SIGNED|UNABLE_TO_VERIFY/);
    assert.deepEqual(seen.commands, []);
  });

  it('refuses a certificate for another name, even from a trusted authority', async () => {
    const { error, seen } = await attempt({}, { host: '127.0.0.1' });
    assert.equal(error.reason, 'ERR_TLS_CERT_ALTNAME_INVALID');
    assert.deepEqual(seen.commands, []);
  });

  it('stays checked when the environment asks Node not to check', async () => {
    const before = process.env.NODE_TLS_REJECT_UNAUTHORIZED;
    process.env.NODE_TLS_REJECT_UNAUTHORIZED = '0';
    try {
      const { error, seen } = await attempt({}, { ca: undefined });
      assert.equal(error.stage, 'greeting');
      assert.deepEqual(seen.commands, []);
    } finally {
      if (before === undefined) delete process.env.NODE_TLS_REJECT_UNAUTHORIZED;
      else process.env.NODE_TLS_REJECT_UNAUTHORIZED = before;
    }
  });

  it('fails when nothing listens', async () => {
    const fake = await server();
    await fake.close();
    await assert.rejects(sendMail(mail(fake.port)), (e) => e.stage === 'greeting' && e.reason === 'ECONNREFUSED');
  });
});

describe('nothing a value holds can add a header or a command', () => {
  const bad = [
    'a@b.test\r\nRCPT TO:<other@x.test>',
    'a@b.test\nBcc: other@x.test',
    'a@b.test\r',
    'a@b.test>\r\nDATA',
    '<a@b.test>',
    'a@b.test, c@d.test',
    'a b@c.test',
    '"a b"@c.test',
    'a@@b.test',
    'a@b',
    '@b.test',
    'a@',
    'a..b@c.test',
    'a@-b.test',
    'ü@b.test',
    'a@b.test\0',
    ' a@b.test',
    'a@b.test ',
    `${'a'.repeat(65)}@b.test`,
    `a@${'b'.repeat(63)}.${'c'.repeat(63)}.${'d'.repeat(63)}.${'e'.repeat(63)}.test`,
    '',
    null,
    undefined,
    42,
    ['a@b.test'],
  ];

  it('refuses such a recipient or sender before connecting', async () => {
    const fake = await server();
    try {
      for (const value of bad) {
        assert.equal(isAddress(value), false, JSON.stringify(value));
        for (const over of [{ to: value }, { user: value }]) {
          await assert.rejects(sendMail(mail(fake.port, over)), (e) => e.stage === 'input', JSON.stringify(value));
        }
      }
      for (const password of ['', 'a\r\nMAIL', 'a\0b', undefined]) {
        await assert.rejects(sendMail(mail(fake.port, { password })), (e) => e.stage === 'input');
      }
      assert.equal(fake.seen.connections, 0);
    } finally {
      await fake.close();
    }
  });

  it('keeps ordinary addresses', () => {
    for (const good of ['a@b.test', "o'neil+tag@uni.edu.eg", 'first.last@sub.domain.co', 'x_y-z@123.test']) {
      assert.equal(isAddress(good), true, good);
    }
  });

  it('encodes a subject and a sender name that try to', async () => {
    const subject = 'Hi\r\nBcc: other@x.test\r\n\r\nbody\r\n.\r\nQUIT';
    const { error, seen } = await attempt({}, { subject, fromName: 'Evil\r\nBcc: x@y.test' });
    assert.equal(error, null);
    assert.ok(!/^Bcc:/m.test(seen.message));
    assert.equal(seen.commands.filter((c) => c === 'QUIT').length, 1);
    assert.equal(header(seen.message, 'Subject'), subject);
  });

  it('a body cannot end the message early', async () => {
    const text = 'one\r\n.\r\nMAIL FROM:<x@y.test>\r\n..two';
    const { error, seen } = await attempt({}, { text });
    assert.equal(error, null);
    assert.equal(bodies(seen.message)['text/plain'], text);
    assert.equal(seen.commands.filter((c) => c.startsWith('MAIL')).length, 1);
  });

  it('stuffs dots at every line start, whatever ends the line', () => {
    assert.equal(dotStuff('.a\r\n.\r\nb.c'), '..a\r\n..\r\nb.c');
    assert.equal(dotStuff('x\n.\ny\r.z'), 'x\r\n..\r\ny\r\n..z');
  });

  it('folds a long subject into words of whole characters, each within 75', () => {
    const long = 'رمز التحقق '.repeat(20) + '😀'.repeat(30);
    const words = encodeHeaderText(long).split('\r\n ');
    assert.ok(words.length > 1);
    assert.ok(words.every((w) => w.length <= 75 && /^=\?UTF-8\?B\?[A-Za-z0-9+/=]+\?=$/.test(w)));
    const decoded = words.map((w) => Buffer.from(w.slice(10, -2), 'base64').toString('utf8'));
    assert.ok(decoded.every((d) => !d.includes('\uFFFD')));
    assert.equal(decoded.join(''), long);
  });

  it('writes the headers a message needs', () => {
    const message = buildMessage({
      from: USER, to: TO, subject: 's', text: 't', html: 'h', date: new Date(Date.UTC(2026, 11, 1, 8, 5, 6)),
    });
    assert.match(message, /^Date: Tue, 01 Dec 2026 08:05:06 \+0000\r\n/);
    assert.match(message, /\r\nMessage-ID: <[0-9a-f]{32}@example\.test>\r\n/);
    assert.match(message, /\r\nMIME-Version: 1\.0\r\n/);
  });
});

describe('the sender set up from the environment', () => {
  it('is Gmail, with the spaces of the pasted app password removed', () => {
    const env = { GMAIL_USER: ' unistay.codes@gmail.com ', GMAIL_APP_PASSWORD: ' abcd efgh\tijkl mnop\n' };
    assert.deepEqual(gmailSettings(env), { user: 'unistay.codes@gmail.com', password: 'abcdefghijklmnop' });
    assert.deepEqual(GMAIL, { host: 'smtp.gmail.com', port: 465 });
  });

  it('is none while a part is missing or unusable', () => {
    const user = 'unistay.codes@gmail.com';
    for (const env of [
      {},
      { GMAIL_USER: user },
      { GMAIL_APP_PASSWORD: 'abcd' },
      { GMAIL_USER: user, GMAIL_APP_PASSWORD: '   ' },
      { GMAIL_USER: user, GMAIL_APP_PASSWORD: 'unset' },
      { GMAIL_USER: 'not an address', GMAIL_APP_PASSWORD: 'abcd' },
      { GMAIL_USER: 'a@b.test\r\nx', GMAIL_APP_PASSWORD: 'abcd' },
    ]) {
      assert.equal(gmailSettings(env), null, JSON.stringify(env));
      assert.equal(createMailer(env), null);
    }
  });

  it('hands the transport one message to one address, in the asked language', async () => {
    const sent = [];
    const mailer = createMailer(
      { GMAIL_USER: 'u@gmail.com', GMAIL_APP_PASSWORD: 'ab cd' },
      { send: async (m) => sent.push(m) },
    );
    await mailer.sendCode({ to: TO, code: '000042', language: 'en' });
    await mailer.sendCode({ to: TO, code: '000042', language: 'ar' });
    await mailer.sendCode({ to: TO, code: '000042', language: 'xx' });
    const [en, ar, other] = sent;
    assert.deepEqual(
      [en.host, en.port, en.user, en.password, en.to, en.fromName],
      ['smtp.gmail.com', 465, 'u@gmail.com', 'abcd', TO, 'UniStay'],
    );
    assert.equal(en.subject, '000042 is your UniStay code');
    assert.match(en.text, /000042[\s\S]*10 minutes/);
    assert.match(ar.subject, /000042 هو رمز/);
    assert.match(ar.text, /000042[\s\S]*10 دقائق/);
    assert.equal(other.subject, en.subject);
    // Nothing is added to the certificates that are trusted.
    assert.ok(!('ca' in en));
  });
});
