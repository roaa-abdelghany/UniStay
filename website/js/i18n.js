/* Copy for English and Arabic. English for elements already in the HTML lives in the HTML itself
   (read once on load); `en` below only holds strings that JavaScript writes at runtime. */
(function () {
  var en = {
    ph1: 'UniStay search results: a listing with Verified landlord and Inspected badges, 0.72 km and about 12 min walk from campus, rent in EGP.', ph2: 'UniStay listing page: distance to the university, inspection note, price guide, and Book / Visit and Message buttons.', ph3: 'UniStay chat with a landlord about a visit, with a safety reminder not to hand over cash before seeing the place.', ph4: 'UniStay profile with My Bookings and Visits, saved properties and notifications.',
    rail0: 'Arrive', rail1: 'The hunt', rail2: 'The path', rail3: 'Safety', rail4: 'My Room', rail5: 'Landlords', rail6: 'Join',
    egp: 'EGP', pg_below: '{p}% below the typical rent of {r}', pg_above: '{p}% above the typical rent of {r}', pg_typical: 'About the typical rent of {r}',
    d_h2_live: 'Try it before the stores.', d_p_live: 'Android phones can install UniStay straight from this page.',
    t1_alt: 'UniStay home: a recommended room with a 68% match and the reasons for it: recent search, budget, near Cairo University.', t2_alt: 'UniStay campus map with rents pinned around the university and a listing card offering the walking route.', t3_alt: 'UniStay saved properties, each with rent, verified badge and a compare button.',
    hello_aria: 'Say hi to Nour, the student',
    hb1: 'I’m Nour. Cairo, day one.', hb2: 'Dokki? Giza? Where even is Dokki?', hb3: 'I just need a room.', hb4: 'Ahlan! Scroll, I’ll show you.', hb5: 'Okay okay, I’m dizzy! Scroll instead.',
    chaos_done: 'All gone. You still have no room, though.', chaos_more: 'Notes left:',
    sb1: 'Near campus. Nice.', sb2: 'Thursday, 4 pm?', sb3: 'Is the wifi included?', sb4: 'I’m in!', sb5: 'Honest review, done.', sb0: 'Let’s go.',
    ll1: 'Marhaba! Come in.', ll_open: 'Listed. Students can see it.', ll_closed: 'Taken. Closed to requests.', ll_all: 'All four listed. Good morning!',
    ll_boost: 'Featured. First in the list.', ll_unboost: 'Back to the normal list.',
    boost_on: 'Featured · tap to stop', st_open: 'Open', st_taken: 'Taken',
    j_idle: 'Ahlan! Your email?', j_ok: 'You’re on the list. See you in Cairo!', j_err: 'Hmm, check that.', j_land: 'Landlord? Welcome!', j_stud: 'Student? Welcome!',
    e_email: 'That email doesn’t look right.', e_email_empty: 'Please enter your email.',
    ok_msg: 'You’re on the list. We’ll write to you the day UniStay opens.',
    notlive: 'Sign-up isn’t open just yet, so nothing was saved. Please check back very soon.',
    slow: 'One at a time, please. Try again in a minute.', neterr: 'We couldn’t reach the list. Please try again in a bit.', sending: 'Sending…',
    apk_ready: 'Download APK', apk_soon: 'APK coming soon', apk_meta_none: 'Android APK · not published yet',
    sha: 'SHA-256: ', mb: 'MB', soon_label: 'coming soon', link_soon: 'Coming soon'
  };

  var ar = {
    phone_cap: 'شاشات حقيقية من التطبيق، ببيانات تجريبية.', ph1: 'نتائج البحث في يونيستاي: إعلان عليه شارتا «مالك موثّق» و«تمت المعاينة»، على بعد 0.72 كم، حوالي 12 دقيقة مشي من الجامعة، والإيجار بالجنيه.', ph2: 'صفحة إعلان في يونيستاي: المسافة للجامعة، ملاحظة المعاينة، دليل السعر، وزرّا «احجز / عاين» و«راسل».', ph3: 'محادثة مع مالك عن معاينة، وتنبيه أمان بعدم دفع أي مبلغ قبل رؤية المكان.', ph4: 'الملف الشخصي في يونيستاي: حجوزاتي ومعايناتي، والعقارات المحفوظة، والإشعارات.',
    rail0: 'الوصول', rail1: 'رحلة البحث', rail2: 'الطريق', rail3: 'الأمان', rail4: 'غرفتي', rail5: 'الملّاك', rail6: 'انضم',
    egp: 'ج.م', pg_below: 'أقل من الإيجار المعتاد ({r}) بنسبة {p}%', pg_above: 'أعلى من الإيجار المعتاد ({r}) بنسبة {p}%', pg_typical: 'حوالي الإيجار المعتاد: {r}',
    d_h2_live: 'جرّبه قبل المتاجر.', d_p_live: 'تقدر تثبّت يونيستاي على هاتف أندرويد مباشرة من هذه الصفحة.',
    t1_alt: 'الصفحة الرئيسية في يونيستاي: غرفة مقترحة بنسبة توافق 68% وأسباب اقتراحها.', t2_alt: 'خريطة الجامعة في يونيستاي وعليها أسعار الإيجار، وبطاقة إعلان فيها مسار المشي.', t3_alt: 'العقارات المحفوظة في يونيستاي مع الإيجار وشارة التوثيق وزر المقارنة.',
    t_kicker: 'توصل أسرع', t_h2: 'تدوير أقل، واختيار أكتر.',
    t1_t: 'مختارة ليك', t1_d: 'الاقتراحات بتتعلّم من اللي بتشوفه وتحفظه وتدوّر عليه، وبتقولك ليه.',
    t2_t: 'خريطة الجامعة', t2_d: 'شوف الإيجارات حوالين جامعتك وافتح مسار المشي.',
    t3_t: 'احفظ وقارن', t3_d: 'احتفظ باللي عجبك وحطّهم جنب بعض.',
    sf_kicker: 'قبل ما تثق في حد', sf_h2: 'آمن ولا لأ؟ اتأكد، متخمّنش.',
    v_t: 'مين بيأجّر، ومن حقه يأجّر؟', v_d: 'علشان ينشر إعلان، المالك بيبعت بطاقة الرقم القومي وإثبات حقه في التأجير: عقد ملكية، أو عقد إيجار يسمح بالتأجير من الباطن. ومسؤول في يونيستاي بيراجعهم.',
    v1: 'بطاقة الرقم القومي', v2: 'إثبات حق التأجير', v3: 'مراجعة من مسؤول', v_badge: 'مالك موثّق', v_fine: 'مسؤولو يونيستاي بس اللي يقدروا يفتحوا المستندات، وبتتحذف بعد 30 يومًا من القرار.',
    p_t: 'الإيجار مناسب للمنطقة؟', p_d: 'كل إعلان بيتقارن بإعلانات شبهه في نفس المنطقة أو لنفس جامعتك. اسحب وجرّب.', p_label: 'الإيجار المطلوب',
    p_fine: 'أرقام للتوضيح. التطبيق بيعرض دليل السعر بس لما يكون فيه 5 إعلانات شبيهة على الأقل. «المعتاد» معناه الإيجار الأوسط.',
    c_t: 'اتكلّم وأنت واخد بالك', c_d: 'المحادثة بتفكّرك متدفعش أي مبلغ قبل ما تشوف المكان. وتقدر تحظر أو تبلّغ عن أي حد.',
    rv_t: 'تقييمات من زيارات حقيقية', rv_d: 'بس الطالب اللي ليه معاينة أو إقامة مقبولة يقدر يقيّم.',
    room_eyebrow: 'العب', room_h: 'سكنت؟ جرّب «غرفتي».', room_p: 'التطبيق يعطي سكنك بيتًا صغيرًا خاصًا به. تمشّى فيه، وافتح الثلاجة المشتركة، ووزّع المهام، وأطلق الإنذار لو اختفى أكلك. هذه نسخة تجريبية: لا يُحفظ ولا يُرسل أي شيء.',
    bridge: 'لازم يكون فيه طريقة أحسن.', payoff: 'قريبة من جامعتك. عاينتها. قيّمتها. وبقت بتاعتك.',
    hello_aria: 'سلّم على نور، الطالب',
    skip: 'تخطَّ إلى المحتوى', nav_join: 'انضم لقائمة الانتظار', cue: 'مرّر',
    hero_kicker: 'سكن الطلاب في مصر',
    hero_h1: 'غرفة قريبة من جامعتك. <em>من غير لفّ ودوران.</em>',
    hero_lead: 'لاقِ غرفة آمنة قريبة من جامعتك، بسرعة. اطلب معاينة، اتكلّم مع المالك، وانتقل. والمالك يقابل الطالب المناسب.',
    cta_join: 'انضم لقائمة الانتظار', cta_apk: 'تطبيق أندرويد',
    c1_kicker: 'اليوم التاني', c1_h2: 'كل التابات مفتوحة. وكل الشاتات متراكمة.',
    c1_p: 'جروبات فيسبوك. رسائل صوتية. سمسار «يعرف واحد». والسعر بيتغيّر بين أول رسالة والمعاينة.',
    c1_hint: 'اضغط على ورقة لترميها.',
    n1: 'الدقي، سريرين، 4500؟', n2: 'لسه متاحة؟؟', n3: 'السعر اتغيّر. تاني.', n4: 'كلّمني، أنا عند البوابة',
    n5: 'بنات بس، يمكن؟', n6: '10 دقايق من الجامعة* (*بالعربية، الساعة 6 الصبح)', n7: 'ابعت العربون الأول', n8: 'رسالة صوتية · 4:12', n9: 'عين شمس ولا حلوان؟',
    c2_kicker: 'وبعدين', c2_h2: 'بيبقى طريق واضح.', c2_p: 'ابحث حسب جامعتك، شوف الإيجار بالجنيه، وامشِ في خمس خطوات كلها في مكان واحد.',
    s1_t: 'ابحث قرب الجامعة', s1_d: 'اختار جامعتك. الغرف القريبة منها تظهر الأول، والملّاك الموثّقين عليهم شارة.',
    s2_t: 'اطلب معاينة', s2_d: 'حدّد موعدًا. المالك يوافق أو يقترح موعدًا تانيًا.',
    s3_t: 'اتكلّم جوّه التطبيق', s3_d: 'الأسئلة والإجابات تفضل مع الإعلان.',
    s4_t: 'اطلب الانتقال', s4_d: 'ابعته لما تتأكد.',
    s5_t: 'اكتب تقييمك', s5_d: 'بس بعد معاينة أو إقامة مقبولة، فالتقييم من طالب حقيقي.',
    c3_kicker: 'من ناحيتك يا مالك', c3_h2: 'لو عندك سكن: انشره، ودع الطلاب يجوا لك.',
    c3_p: 'وثّق هويتك وحقك في التأجير، أضف غرفة، حدّد الإيجار بالجنيه، وردّ على الطلاب اللي بيسألوا. عايز تظهر الأول؟ ميّز إعلانك. وبعد ما تكبر فيه باقات أكبر.',
    c3_hint: 'جرّب: اضغط على غرفة لتفتحها أو تقفلها، وبعدين ميّز البيت.',
    boost_off: 'ميّز هذا الإعلان', featured: 'مميّز', c3_fine: 'بيت للتوضيح، مش إعلان حقيقي.',
    r1: 'فردية · 3,500 ج.م', r2: 'مزدوجة · 2,400 ج.م / سرير', r3: 'مشتركة · 1,900 ج.م / سرير', r4: 'استوديو · 5,200 ج.م',
    j_kicker: 'الدعوة', j_h2: 'كن أول من يدخل.', j_p: 'يونيستاي لسه مش على المتاجر. سيب إيميلك وهنقولك يوم ما نفتح.',
    f_name: 'الاسم', optional: '(اختياري)', f_email: 'البريد الإلكتروني', f_role: 'أنا', role_s: 'طالب', role_l: 'مالك', f_uni: 'الجامعة',
    f_submit: 'ضمّني للقائمة',
    f_privacy: 'هنستخدم إيميلك بس علشان نبلغك لما يونيستاي يفتح. مش بنبيعه، وتقدر تطلب حذفه.',
    d_kicker: 'أندرويد، من النهارده', d_h2: 'أندرويد الأول.', d_p: 'ملف APK لسه ما اتنشرش. لما ينزل هتقدر تحمّله من هنا. انضم للقائمة علشان نبلغك.',
    how_t: 'إزاي تثبّت ملف APK بأمان',
    how1: 'نزّل الملف على هاتفك، ومن هذه الصفحة فقط.',
    how2: 'افتحه. لو أندرويد سأل، اسمح بالتثبيت من هذا المصدر (المتصفح أو تطبيق الملفات)، وأقفل الإذن ده تاني بعد التثبيت.',
    how3: 'لو ظهر رمز SHA-256 فوق، قارنه بالملف قبل التثبيت.',
    how4: 'سيب Google Play Protect شغّال. هيفحص التطبيق وقت التثبيت.',
    st_kicker: 'قريبًا على المتاجر', play_s: 'احصل عليه من', app_s: 'نزّله من', mockup: 'نموذج', soon_note: 'رسم توضيحي فقط. قريبًا.',
    foot_line: 'مبني للطلاب والملّاك في مصر.', l_privacy: 'الخصوصية', l_terms: 'الشروط', l_contact: 'تواصل معنا',
    apk_ready: 'حمّل APK', apk_soon: 'APK قريبًا', apk_meta_none: 'ملف أندرويد APK · لم يُنشر بعد',
    hb1: 'أنا نور. أول يوم في القاهرة.', hb2: 'الدقي؟ الجيزة؟ هو الدقي فين أصلًا؟', hb3: 'أنا محتاج غرفة وبس.', hb4: 'أهلًا! مرّر وأنا أوريك.', hb5: 'خلاص خلاص، دوخت! مرّر بدل كده.',
    chaos_done: 'كلها راحت. بس لسه معندكش غرفة.',
    sb0: 'يلا بينا.', sb1: 'قريبة من الجامعة. حلو.', sb2: 'الخميس، 4 العصر؟', sb3: 'الواي فاي مشمول؟', sb4: 'أنا دخلت!', sb5: 'تقييم صريح، تمّ.',
    ll1: 'مرحبًا! اتفضّل.', ll_open: 'معروضة. الطلاب يقدروا يشوفوها.', ll_closed: 'محجوزة. مقفولة للطلبات.', ll_all: 'الأربع غرف معروضة. صباح الخير!',
    ll_boost: 'مميّز. أول في القائمة.', ll_unboost: 'رجع للترتيب العادي.',
    boost_on: 'مميّز · اضغط للإيقاف', st_open: 'متاحة', st_taken: 'محجوزة',
    j_idle: 'أهلًا! إيميلك؟', j_ok: 'اتسجّلت. نشوفك في القاهرة!', j_err: 'همم، راجع ده.', j_land: 'مالك؟ أهلًا بيك!', j_stud: 'طالب؟ أهلًا بيك!',
    e_email: 'البريد الإلكتروني ده شكله مش صح.', e_email_empty: 'من فضلك اكتب إيميلك.',
    ok_msg: 'اتسجّلت في القائمة. هنكلمك يوم ما يونيستاي يفتح.',
    notlive: 'التسجيل لسه ما اتفتحش، فمفيش حاجة اتحفظت. ارجع لنا قريب جدًا.',
    slow: 'واحدة واحدة لو سمحت. جرّب بعد دقيقة.', neterr: 'مقدرناش نوصل للقائمة. جرّب تاني بعد شوية.', sending: 'جارٍ الإرسال…',
    sha: 'SHA-256: ', mb: 'ميجابايت', soon_label: 'قريبًا', link_soon: 'قريبًا'
  };

  var lang = 'en', orig = new Map();
  function t(k) { return (lang === 'ar' && ar[k]) || en[k] || (orig.get(k)) || k; }

  function apply(l) {
    lang = l;
    var rtl = l === 'ar';
    document.documentElement.lang = l; document.documentElement.dir = rtl ? 'rtl' : 'ltr';
    document.querySelectorAll('[data-i18n]').forEach(function (el) {
      var k = el.getAttribute('data-i18n');
      if (!orig.has(k)) orig.set(k, el.innerHTML);
      el.innerHTML = rtl && ar[k] ? ar[k] : orig.get(k);
    });
    document.querySelectorAll('[data-lang-toggle]').forEach(function (b) {
      b.textContent = rtl ? 'English' : 'العربية'; b.lang = rtl ? 'en' : 'ar';
      b.setAttribute('aria-label', rtl ? 'Switch to English' : 'التبديل إلى العربية');
    });
    document.title = rtl ? 'يونيستاي: غرفة قريبة من جامعتك، من غير لفّ ودوران' : 'UniStay: a room near your university, without the chase';
    try { localStorage.setItem('unistay-lang', l); } catch (e) {}
    document.dispatchEvent(new CustomEvent('langchange', { detail: l }));
  }

  window.I18N = { t: t, apply: apply, get lang() { return lang; } };
})();
