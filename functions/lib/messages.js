'use strict';

// Inbox and push text. Each notification stores its English title/body (for any reader that
// ignores `code`) and its code + args, which the apps render in their own language. Push
// notifications use the recipient's users/{uid}.language.

const ROLE = {
  en: { student: 'student', landlord: 'landlord' },
  ar: { student: 'طالب', landlord: 'مالك عقار' },
};
const STATUS = {
  en: {},
  ar: { Pending: 'قيد الانتظار', Accepted: 'مقبول', Rejected: 'مرفوض', Cancelled: 'ملغى' },
};
const REASON = {
  en: {
    past: 'the date has already passed',
    full: 'the listing is fully booked',
    duplicate: 'you already have an active request for this listing',
    slot: 'that visit time is already taken',
    removed: 'the listing was removed',
    unavailable: 'the listing is not available right now',
  },
  ar: {
    past: 'التاريخ قد مضى',
    full: 'العقار محجوز بالكامل',
    duplicate: 'لديك طلب نشط بالفعل لهذا العقار',
    slot: 'موعد الزيارة هذا محجوز بالفعل',
    removed: 'تمت إزالة العقار',
    unavailable: 'العقار غير متاح حالياً',
  },
};

// code -> [title, body] per language. Placeholders {name} are filled from args.
const TEXT = {
  en: {
    welcome: ['Welcome to UniStay', 'Hi {name}, your {roleText} account is ready.'],
    visit_scheduled: ['Visit requested', 'Your visit to {property} on {date} has been requested.'],
    booking_sent: ['Booking request sent', 'Your booking request for {property} from {date} was sent.'],
    new_visit_request: ['New visit request', '{student} asked to visit {property} on {date} at {time}.'],
    new_booking_request: ['New booking request', '{student} sent a booking request for {property} from {date}.'],
    booking_status: ['Booking update', '{property} on {date} at {time} is now {statusText}.'],
    booking_invalid: ['Booking request cancelled', '{property}: {reasonText}.'],
    listing_published: ['Listing published', '{property} is now live.'],
    listing_limit: ['Listing limit reached', 'You can have up to 50 listings. {property} was not published.'],
    verification_expired: [
      'Verification expired',
      'Your approval has expired. Open Profile, then Verification, to send new documents.',
    ],
    message_refused: [
      'Message not sent',
      '{property} is not available right now, so a new conversation cannot be started.',
    ],
    fridge_alarm: ['Food alarm!', '{name} says someone took their {item}. Open My Room to find the imposter.'],
    fridge_verdict: ['Case closed', 'The case of the missing {item} is closed. Open My Room to see the result.'],
    chore_check: ['Check a task', '“{task}” is marked as done. Open My Room to say whether it was.'],
    chore_done: ['Task confirmed', 'Your roommates confirmed “{task}”. Points earned: {points}.'],
    chore_refused: ['Task not accepted', 'Your roommates did not accept “{task}” yet. It is still yours.'],
    order_paid: ['Payment confirmed', '{item} is active. Receipt {receipt}.'],
    order_rejected: ['Payment not accepted', '{item}: {reason}'],
    order_refunded: ['Payment refunded', '{amount} EGP for {item} is being returned to you.'],
    plan_expiring: ['Your plan ends soon', '{plan} ends in {days} day(s). Renew to keep your extra listings showing.'],
    listings_over_limit: ['Too many listings for your plan', '{count} listing(s) will be paused in {days} days unless you renew or upgrade. Nothing is deleted.'],
    chat_message: ['New message', '{from} wrote to you about {property}.'],
    support_reply: ['Support replied', 'The support team answered “{subject}”.'],
    listings_paused: ['Listings paused', '{count} listing(s) are paused because they are over your plan. Renew to show them again. Nothing was deleted.'],
  },
  ar: {
    welcome: ['مرحباً بك في يونيستاي', 'أهلاً {name}، حسابك كـ {roleText} جاهز.'],
    visit_scheduled: ['تم طلب الزيارة', 'تم طلب زيارتك لـ {property} بتاريخ {date}.'],
    booking_sent: ['تم إرسال طلب الحجز', 'تم إرسال طلب حجزك لـ {property} ابتداءً من {date}.'],
    new_visit_request: ['طلب زيارة جديد', '{student} طلب زيارة {property} بتاريخ {date} الساعة {time}.'],
    new_booking_request: ['طلب حجز جديد', '{student} أرسل طلب حجز لـ {property} ابتداءً من {date}.'],
    booking_status: ['تحديث الحجز', '{property} بتاريخ {date} الساعة {time}: {statusText}.'],
    booking_invalid: ['تم إلغاء طلب الحجز', '{property}: {reasonText}.'],
    listing_published: ['تم نشر الإعلان', 'أصبح {property} متاحاً الآن.'],
    listing_limit: ['تم الوصول إلى الحد الأقصى', 'الحد الأقصى 50 إعلاناً. لم يتم نشر {property}.'],
    verification_expired: [
      'انتهت صلاحية التوثيق',
      'انتهت صلاحية توثيق حسابك. افتح حسابي ثم التوثيق لإرسال مستندات جديدة.',
    ],
    message_refused: ['لم تُرسل الرسالة', '{property} غير متاح حالياً، لذلك لا يمكن بدء محادثة جديدة.'],
    fridge_alarm: ['إنذار الثلاجة!', 'بلاغ من {name}: اختفى {item}. افتح «غرفتي» لكشف الدخيل.'],
    fridge_verdict: ['أُغلقت القضية', 'أُغلقت قضية اختفاء {item}. افتح «غرفتي» لمعرفة النتيجة.'],
    chore_check: ['تحقق من مهمة', 'عُلِّمت مهمة «{task}» كمنجزة. افتح «غرفتي» لتؤكد ذلك أو ترفضه.'],
    chore_done: ['تأكدت المهمة', 'أكد زملاؤك إنجاز «{task}». النقاط المكتسبة: {points}.'],
    chore_refused: ['لم تُقبل المهمة', 'لم يقبل زملاؤك «{task}» بعد. ما زالت مهمتك.'],
    order_paid: ['تم تأكيد الدفع', 'تم تفعيل {item}. رقم الإيصال {receipt}.'],
    order_rejected: ['لم يُقبل الدفع', '{item}: {reason}'],
    order_refunded: ['تم رد المبلغ', 'يتم إرجاع {amount} جنيه مقابل {item} إليك.'],
    plan_expiring: ['باقتك على وشك الانتهاء', 'تنتهي {plan} خلال {days} يوم. جدّد لتبقى إعلاناتك الإضافية ظاهرة.'],
    listings_over_limit: ['إعلاناتك أكثر من باقتك', 'سيتم إيقاف {count} إعلان خلال {days} أيام ما لم تجدد أو ترقّي باقتك. لا يتم حذف أي شيء.'],
    chat_message: ['رسالة جديدة', '{from} كتب لك بخصوص {property}.'],
    support_reply: ['ردّ من الدعم', 'ردّ فريق الدعم على «{subject}».'],
    listings_paused: ['تم إيقاف إعلانات', 'تم إيقاف {count} إعلان لأنها تتجاوز باقتك. جدّد لإظهارها من جديد. لم يُحذف شيء.'],
  },
};

// Inbox `type` values allowed by the app's notification model.
const TYPE_FOR_CODE = {
  welcome: 'match',
  visit_scheduled: 'visit',
  new_visit_request: 'visit',
  booking_sent: 'booking',
  new_booking_request: 'booking',
  booking_status: 'booking',
  booking_invalid: 'booking',
  listing_published: 'availability',
  listing_limit: 'availability',
  verification_expired: 'match',
  message_refused: 'message',
  fridge_alarm: 'match',
  fridge_verdict: 'match',
  chore_check: 'match',
  chore_done: 'match',
  chore_refused: 'match',
  order_paid: 'match',
  order_rejected: 'match',
  order_refunded: 'match',
  plan_expiring: 'match',
  listings_over_limit: 'availability',
  listings_paused: 'availability',
  chat_message: 'message',
  support_reply: 'message',
};

// What a tapped push of each notice opens. A booking notice opens its request (see pushData); the
// others without an entry open the inbox.
const OPENS = {
  listing_published: 'listings',
  listing_limit: 'listings',
  verification_expired: 'verification',
  fridge_alarm: 'room',
  fridge_verdict: 'room',
  chore_check: 'room',
  chore_done: 'room',
  chore_refused: 'room',
};

/**
 * The data of a notice's push: what the apps open when it is tapped, as ids and a kind, never an
 * address. The recipient's id is added by pushTo.
 */
function noticeTarget(code, bookingId) {
  if (bookingId) return { kind: 'booking', id: bookingId };
  return { kind: OPENS[code] || 'inbox' };
}

function language(lang) {
  return lang === 'ar' ? 'ar' : 'en';
}

// What a booking notice says when the listing or the profile no longer exists.
const UNNAMED = {
  en: { property: 'a listing', student: 'A student' },
  ar: { property: 'أحد العقارات', student: 'طالب' },
};
const BOOKING_CODES = [
  'visit_scheduled', 'booking_sent', 'new_visit_request', 'new_booking_request', 'booking_status',
  'booking_invalid',
];

// Turns args into the values a template may use, including the derived texts.
function values(code, args, lang) {
  const a = {};
  for (const [k, v] of Object.entries(args || {})) a[k] = v == null ? '' : String(v);
  const L = language(lang);
  if (BOOKING_CODES.includes(code)) {
    for (const [key, text] of Object.entries(UNNAMED[L])) if (!a[key]) a[key] = text;
  }
  if (code === 'welcome') a.roleText = ROLE[L][a.role] || a.role || '';
  if (code === 'booking_status') a.statusText = STATUS[L][a.status] || a.status || '';
  if (code === 'booking_invalid') a.reasonText = REASON[L][a.reason] || '';
  return a;
}

function fill(template, vars) {
  return template.replace(/\{(\w+)\}/g, (_, key) => (key in vars ? vars[key] : ''));
}

/** { title, body } for a notification code in the given language (unknown codes throw). */
function render(code, args, lang) {
  const L = language(lang);
  const pair = TEXT[L][code];
  if (!pair) throw new Error(`unknown notification code: ${code}`);
  const vars = values(code, args, L);
  return { title: fill(pair[0], vars), body: fill(pair[1], vars) };
}

/** Push text for a new chat message (no inbox entry). */
function messagePush(lang, senderName, text) {
  const title = language(lang) === 'ar' ? 'رسالة جديدة' : 'New message';
  // Cut by code points: a UTF-16 cut can split an emoji and leave an invalid character.
  const preview = Array.from(String(text || '')).slice(0, 100).join('');
  return { title, body: `${senderName || ''}: ${preview}` };
}

/** The args as a map<string,string>, as stored in the inbox. */
function stringArgs(args) {
  const out = {};
  for (const [k, v] of Object.entries(args || {})) out[k] = v == null ? '' : String(v);
  return out;
}

module.exports = { TEXT, TYPE_FOR_CODE, render, messagePush, noticeTarget, stringArgs, language };
