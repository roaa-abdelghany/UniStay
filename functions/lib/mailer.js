'use strict';

// The one way an email leaves UniStay. `createMailer(env)` gives `{ sendCode({ to, code, language }) }`
// or null when no sender is set up. The sender is Gmail over SMTP (lib/smtp.js), signed in with an
// app password; another provider is another branch of createMailer.
//
// GMAIL_USER (functions/.env) is the sending account and GMAIL_APP_PASSWORD (a secret) its app
// password. No key is ever written in the code.

const { isAddress, sendMail } = require('./smtp');

const GMAIL = Object.freeze({ host: 'smtp.gmail.com', port: 465 });
const SENDER_NAME = 'UniStay';
const CODE_MINUTES = 10;

/** The Gmail account to send with, or null when it is not (fully) set up. */
function gmailSettings(env) {
  const user = String(env.GMAIL_USER ?? '').trim();
  // Google shows an app password in four groups: the spaces are no part of it.
  const password = String(env.GMAIL_APP_PASSWORD ?? '').replace(/\s+/g, '');
  if (!isAddress(user) || password === '' || password === 'unset') return null;
  return { user, password };
}

const TEXTS = {
  en: {
    dir: 'ltr',
    subject: (code) => `${code} is your UniStay code`,
    heading: 'Verify your email',
    intro: 'Enter this code in UniStay to verify your email address:',
    expiry: `The code works for ${CODE_MINUTES} minutes.`,
    ignore: 'If you did not ask for it, you can ignore this email. Never share the code with anyone.',
  },
  ar: {
    dir: 'rtl',
    subject: (code) => `${code} هو رمز التحقق في UniStay`,
    heading: 'تأكيد بريدك الإلكتروني',
    intro: 'أدخل هذا الرمز في UniStay لتأكيد عنوان بريدك الإلكتروني:',
    expiry: `الرمز صالح لمدة ${CODE_MINUTES} دقائق.`,
    ignore: 'إذا لم تطلبه فتجاهل هذه الرسالة. لا تشارك الرمز مع أي شخص.',
  },
};

/** The subject and both bodies. Nothing a person typed is in them. */
function codeMessage(language, code) {
  const t = language === 'ar' ? TEXTS.ar : TEXTS.en;
  const lang = t === TEXTS.ar ? 'ar' : 'en';
  const text = [t.intro, '', code, '', t.expiry, t.ignore, ''].join('\n');
  const html = [
    `<!doctype html><html lang="${lang}" dir="${t.dir}"><head><meta charset="utf-8"></head>`,
    '<body style="margin:0;padding:24px;background:#f8fafc;font-family:Arial,Helvetica,sans-serif;color:#0f172a">',
    '<div style="max-width:440px;margin:0 auto;background:#ffffff;border-radius:16px;padding:28px;text-align:center">',
    '<div style="font-size:20px;font-weight:bold;color:#144272">UniStay</div>',
    `<h1 style="font-size:18px;margin:20px 0 8px">${t.heading}</h1>`,
    `<p style="font-size:14px;line-height:1.6;color:#475569">${t.intro}</p>`,
    '<div dir="ltr" style="font-size:34px;font-weight:bold;letter-spacing:8px;margin:20px 0;padding:14px;'
      + `background:#eff6ff;border-radius:12px;color:#175ec2">${code}</div>`,
    `<p style="font-size:14px;line-height:1.6;color:#475569">${t.expiry}</p>`,
    `<p style="font-size:12px;line-height:1.6;color:#64748b">${t.ignore}</p>`,
    '</div></body></html>',
  ].join('\n');
  return { subject: t.subject(code), text, html };
}

/** The sender set up in `env`, or null. `send` is the transport (the tests give their own). */
function createMailer(env, { send = sendMail } = {}) {
  const gmail = gmailSettings(env);
  if (!gmail) return null;
  return {
    sendCode: ({ to, code, language }) =>
      send({ ...GMAIL, ...gmail, fromName: SENDER_NAME, to, ...codeMessage(language, code) }),
  };
}

module.exports = { GMAIL, gmailSettings, codeMessage, createMailer };
