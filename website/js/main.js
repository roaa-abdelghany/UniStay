(function () {
  'use strict';
  var $ = function (s, r) { return (r || document).querySelector(s); };
  var $$ = function (s, r) { return Array.prototype.slice.call((r || document).querySelectorAll(s)); };
  var rmQuery = matchMedia('(prefers-reduced-motion: reduce)');
  var rm = rmQuery.matches || /[?&]rm=1/.test(location.search);
  if (rm) document.documentElement.classList.add('rm');
  var t = function (k) { return I18N.t(k); };
  var cfg = { wishlist: { endpoint: '' }, apk: { available: false, path: 'downloads/unistay.apk' }, stores: {}, links: {} };
  var loadedAt = Date.now();
  function clamp(v, a, b) { return Math.max(a, Math.min(b, v)); }
  function ease(x) { return x * x * (3 - 2 * x); }
  function isRtl() { return document.documentElement.dir === 'rtl'; }

  /* a tiny speech-bubble helper: shows text, hides it again after ms (0 = stay) */
  function say(el, text, ms) {
    if (!el) return;
    el.textContent = text; el.classList.add('show');
    clearTimeout(el._t);
    if (ms) el._t = setTimeout(function () { el.classList.remove('show'); }, ms);
  }

  /* ---------- decorative scenery (the app's pale campus style) ---------- */
  function rnd(seed) { return function () { seed = (seed * 16807) % 2147483647; return (seed - 1) / 2147483646; }; }
  function skyline(kind) {
    var r = rnd(kind === 'far' ? 7 : 31), id = 'w' + kind, out = '', x = kind === 'far' ? -20 : 10;
    out += '<defs><linearGradient id="' + id + '" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#E4F0FC"/><stop offset=".6" stop-color="#ECF4FD" stop-opacity=".9"/><stop offset="1" stop-color="#F5F9FF" stop-opacity="0"/></linearGradient></defs>';
    var base = 300, uniAt = kind === 'near' ? 820 : -1;
    while (x < 1230) {
      if (kind === 'near' && x > uniAt - 20 && x < uniAt + 270) { x = uniAt + 280; out += uni(uniAt, base, id); continue; }
      var w = 70 + r() * 70, h = (kind === 'far' ? 70 : 90) + r() * 90, y = base - h, type = r();
      var roofH = 26 + r() * 26;
      out += '<rect x="' + x + '" y="' + y + '" width="' + w + '" height="' + h + '" fill="url(#' + id + ')"/>';
      var roof = type < .5
        ? x - 8 + ',' + y + ' ' + (x + w / 2) + ',' + (y - roofH) + ' ' + (x + w + 8) + ',' + y
        : (x - 6) + ',' + y + ' ' + (x + 14) + ',' + (y - roofH * .7) + ' ' + (x + w - 14) + ',' + (y - roofH * .7) + ' ' + (x + w + 6) + ',' + y;
      out += '<polygon points="' + roof + '" fill="#CCE1FA"/>';
      for (var wy = y + 16; wy < base - 40; wy += 30)
        for (var wx = x + 12; wx < x + w - 18; wx += 24)
          out += '<rect x="' + wx + '" y="' + wy + '" width="11" height="14" rx="2" fill="#fff" opacity=".9"/>';
      x += w + 10 + r() * 22;
    }
    return '<svg viewBox="0 0 1200 300" preserveAspectRatio="xMidYMax slice" focusable="false">' + out + '</svg>';
  }
  function uni(x, base, id) {
    var o = '<rect x="' + x + '" y="' + (base - 150) + '" width="250" height="150" fill="url(#' + id + ')"/>';
    o += '<polygon points="' + (x - 10) + ',' + (base - 150) + ' ' + (x + 125) + ',' + (base - 205) + ' ' + (x + 260) + ',' + (base - 150) + '" fill="#CCE1FA"/>';
    o += '<path d="M' + (x + 95) + ' ' + (base - 197) + 'a30 30 0 0 1 60 0z" fill="#B7D3F5"/><rect x="' + (x + 123) + '" y="' + (base - 250) + '" width="3" height="32" fill="#2B82F6"/><path d="M' + (x + 126) + ' ' + (base - 250) + 'l22 7-22 7z" fill="#2B82F6"/>';
    for (var i = 0; i < 6; i++) o += '<rect x="' + (x + 24 + i * 38) + '" y="' + (base - 120) + '" width="12" height="120" rx="3" fill="#fff" opacity=".9"/>';
    return o;
  }
  function scenery() {
    var g = $('#mapScenery'); if (!g) return;
    var o = '<rect width="800" height="520" fill="#F5F9FF"/>';
    // roads
    o += '<g stroke="#fff" stroke-width="22" fill="none" stroke-linecap="round"><path d="M0 330H800"/><path d="M200 0V520"/><path d="M520 0V520"/><path d="M0 120H800"/></g>';
    // blocks of houses
    var r = rnd(11);
    [[30, 150, 150], [230, 150, 270], [550, 150, 230], [30, 20, 150], [230, 20, 270], [30, 360, 150], [230, 440, 270], [550, 340, 230]].forEach(function (b) {
      for (var x = b[0]; x < b[0] + b[2] - 50; x += 60) {
        var h = 36 + r() * 28, y = b[1] + 14 + (r() * 30 | 0);
        o += '<rect x="' + x + '" y="' + y + '" width="46" height="' + h + '" rx="3" fill="#E4F0FC"/><polygon points="' + (x - 5) + ',' + y + ' ' + (x + 23) + ',' + (y - 20) + ' ' + (x + 51) + ',' + y + '" fill="#CCE1FA"/><rect x="' + (x + 9) + '" y="' + (y + 10) + '" width="9" height="11" rx="2" fill="#fff"/><rect x="' + (x + 28) + '" y="' + (y + 10) + '" width="9" height="11" rx="2" fill="#fff"/>';
      }
    });
    // trees
    [[190, 300], [510, 100], [510, 420], [210, 100], [780, 300]].forEach(function (p) { o += '<circle cx="' + p[0] + '" cy="' + p[1] + '" r="14" fill="#A7F3D0" opacity=".85"/>'; });
    // university, top right, near the pin
    o += '<rect x="560" y="26" width="200" height="104" rx="4" fill="#E4F0FC"/><polygon points="550,26 660,-14 770,26" fill="#CCE1FA"/><path d="M630 -8a30 30 0 0 1 60 0z" fill="#B7D3F5"/>';
    for (var i = 0; i < 5; i++) o += '<rect x="' + (580 + i * 36) + '" y="46" width="11" height="84" rx="3" fill="#fff"/>';
    g.innerHTML = o;
  }

  /* ---------- language ---------- */
  function initLang() {
    document.addEventListener('langchange', function () { $$('img[data-alt]').forEach(function (im) { im.alt = t(im.dataset.alt); }); var h = $('[data-hello]'); if (h) h.setAttribute('aria-label', t('hello_aria')); });
    var saved = null; try { saved = localStorage.getItem('unistay-lang'); } catch (e) {}
    var l = saved || ((navigator.language || '').toLowerCase().indexOf('ar') === 0 ? 'ar' : 'en');
    I18N.apply(l);
    document.documentElement.classList.remove('pending');
    $$('[data-lang-toggle]').forEach(function (b) { b.addEventListener('click', function () { I18N.apply(I18N.lang === 'ar' ? 'en' : 'ar'); }); });
  }

  /* ---------- hero ---------- */
  function hero() {
    var w = $('#heroWalker'), bub = $('#heroBubble'), btn = $('[data-hello]', w), i = 0, taps = 0;
    var line = ['hb1', 'hb2', 'hb3', 'hb4'];
    var ch = $('.char', w);
    function arrived() {
      w.classList.remove('enter'); ch.classList.remove('walking');
      say(bub, t(line[0]), 3200); i = 1;
    }
    if (rm) { w.classList.remove('enter'); return; }
    ch.classList.add('walking');
    w.addEventListener('animationend', function (e) { if (e.target === w) arrived(); });
    btn.addEventListener('click', function () {
      taps++;
      if (taps % 6 === 0) { Characters.play(w, 'spin', 1300); Characters.mood(w, 'dizzy', 1800); say(bub, t('hb5'), 2600); return; }
      Characters.play(w, 'wave', 2200); Characters.mood(w, 'big', 2200);
      say(bub, t(line[i % line.length]), 2800); i++;
    });
    // parallax of the two skylines
    var far = $('.sky-layer.far'), near = $('.sky-layer.near');
    addEventListener('scroll', function () { var y = scrollY, d = isRtl() ? -1 : 1; far.style.transform = 'translateX(' + (-y * .03 * d) + 'px)'; near.style.transform = 'translateX(' + (-y * .07 * d) + 'px)'; }, { passive: true });
    document.addEventListener('pointermove', function (e) { var k = (e.clientX / innerWidth - .5) * (isRtl() ? -1 : 1); far.style.translate = (k * -10) + 'px'; near.style.translate = (k * -22) + 'px'; }, { passive: true });
  }

  /* ---------- scroll-driven chapters ---------- */
  function progress(el) {
    var r = el.getBoundingClientRect(), span = r.height - innerHeight;
    return span <= 0 ? 1 : clamp(-r.top / span, 0, 1);
  }
  var scrollTimer = 0;

  function chaos() {
    var sec = $('#hunt'), board = $('#board'), host = $('#chaosChar'), hint = $('#chaosHint');
    var notes = $$('.note', board), left = notes.length;
    notes.forEach(function (n) {
      n.addEventListener('click', function () {
        if (n.classList.contains('gone')) return;
        n.classList.add('gone'); left--;
        if (left > 0) { Characters.mood(host, 'o', 600); }
        else { Characters.mood(host, 'worried'); Characters.play(host, 'sigh', 1300); hint.textContent = t('chaos_done'); }
      });
    });
    return function () {
      var p = rm ? 1 : progress(sec);
      board.style.setProperty('--p', ease(clamp(p * 2.4, 0, 1)).toFixed(3));
      $('#bridge').classList.toggle('show', p > .8);
      if (left > 0) { var s = host.querySelector('.char'); if (s && s.dataset.mood !== 'o') host.querySelector('.char').dataset.mood = p > .65 ? 'worried' : p > .2 ? 'dizzy' : 'smile'; }
    };
  }

  function pathChapter() {
    var sec = $('#path'), route = $('#route'), done = $('#routeDone'), walker = $('#mapWalker'), stopsEl = $('#stops'), bub = $('#mapBubble');
    var L = route.getTotalLength(), fr = [.08, .3, .5, .72, .97], steps = $$('#steps li'), stops = [], last = -1, ch = $('.char', walker);
    function pos(len) { var pt = route.getPointAtLength(len), x = pt.x / 800; if (isRtl()) x = 1 - x; return [x * 100, pt.y / 520 * 100]; }
    function layout() {
      stopsEl.innerHTML = ''; stops = [];
      fr.forEach(function (f, i) {
        var p = pos(L * f), d = document.createElement('span');
        d.className = 'stop'; d.style.left = p[0] + '%'; d.style.top = p[1] + '%'; d.textContent = i + 1;
        stopsEl.appendChild(d); stops.push(d);
      });
      var pin = $('#mapPin'); // the pin sits at path end; mirror for RTL via svg flip, nothing to do
    }
    layout();
    document.addEventListener('langchange', function () { layout(); update(true); });
    function update(force) {
      var p = rm ? 1 : progress(sec);
      var pp = ease(clamp((p - .06) / .86, 0, 1)), len = L * pp;
      done.setAttribute('stroke-dasharray', len + ' ' + L * 2); done.style.opacity = len < 2 ? 0 : 1;
      var q = pos(len); walker.style.left = q[0] + '%'; walker.style.top = q[1] + '%';
      // face and lean the way he is going (follows the curve, flips when you scroll back up)
      var dx = q[0] - (update.px === undefined ? q[0] : update.px);
      if (Math.abs(dx) > .04) { update.dir = dx > 0 ? 1 : -1; }
      update.px = q[0];
      var dr = update.dir || (isRtl() ? -1 : 1);
      walker.dataset.lock = '1';
      ch.style.setProperty('--lx', (dr * .95).toFixed(2)); ch.style.setProperty('--ly', '.1');
      ch.style.setProperty('--lean', (dr * (Math.abs(dx) > .04 ? 7 : 0)) + 'deg');
      var idx = -1; fr.forEach(function (f, i) { if (pp >= f - .015) idx = i; });
      stops.forEach(function (s, i) { s.classList.toggle('on', i <= idx); });
      $('#payoff').classList.toggle('show', pp >= .97);
      var shots = $$('#phone img'), want = [0, 1, 2, 3, 3][Math.max(idx, 0)];
      shots.forEach(function (im, i) { im.classList.toggle('on', i === want); im.setAttribute('aria-hidden', i === want ? 'false' : 'true'); });
      steps.forEach(function (s, i) { s.classList.toggle('on', i === idx || (rm && true)); });
      if (idx !== last || force) {
        last = idx;
        var txt = idx < 0 ? t('sb0') : t('sb' + (idx + 1));
        if (!rm) { var bx = q[0]; bub.style.left = clamp(bx, 22, 78) + '%'; var mb = $('#mapbox'); bub.style.top = q[1] < 60 ? (mb.offsetTop + mb.offsetHeight * .78) + 'px' : '4%'; say(bub, txt, 2600); }
        clearTimeout(walker._mt); ch.dataset.mood = ch.dataset.base = ['worried', 'smile', 'smile', 'smile', 'big', 'happy'][idx + 1];
        if (idx === 3) { Characters.play(walker, 'jump', 1200); }
        if (idx === 4) { Characters.play(walker, 'cheer', 2000); }
      }
      if (!rm) {
        ch.classList.add('walking'); clearTimeout(scrollTimer);
        scrollTimer = setTimeout(function () { ch.classList.remove('walking'); ch.style.setProperty('--lean', '0deg'); }, 160);
        if (pp <= 0 || pp >= 1) ch.classList.remove('walking');
      }
    }
    if (rm) { var rs = ch.classList; rs.remove('walking'); }
    return update;
  }

  /* ---------- landlord dollhouse ---------- */
  function landlord() {
    var doll = $('#doll'), rooms = $$('.room', doll), host = $('#llChar'), bub = $('#llBubble'), boost = $('#boost'), label = $('#boostLabel'), peek = $('#peek');
    function sync() {
      rooms.forEach(function (r) {
        var on = r.classList.contains('on'); r.setAttribute('aria-pressed', on);
        $('.st', r).textContent = on ? t('st_open') : t('st_taken');
      });
    }
    sync(); document.addEventListener('langchange', function () { sync(); label.textContent = boost.getAttribute('aria-pressed') === 'true' ? t('boost_on') : t('boost_off'); });
    rooms.forEach(function (r) {
      r.addEventListener('click', function () {
        r.classList.toggle('on'); sync();
        var all = rooms.every(function (x) { return x.classList.contains('on'); });
        var on = r.classList.contains('on');
        say(bub, all ? t('ll_all') : on ? t('ll_open') : t('ll_closed'), 2800);
        Characters.mood(host, on ? 'big' : 'flat', 1400);
        Characters.play(host, all ? 'cheer' : 'hop', all ? 2000 : 600);
      });
    });
    boost.addEventListener('click', function () {
      var on = boost.getAttribute('aria-pressed') !== 'true';
      boost.setAttribute('aria-pressed', on); doll.classList.toggle('boosted', on);
      label.textContent = on ? t('boost_on') : t('boost_off');
      Characters.mood(host, on ? 'big' : 'smile', 2000); Characters.play(host, on ? 'jump' : 'hop', 1200);
      Characters.mood(peek, on ? 'o' : 'smile');
      say(bub, on ? t('ll_boost') : t('ll_unboost'), 2800);
    });
    if ('IntersectionObserver' in window) {
      var seen = false;
      new IntersectionObserver(function (es) {
        if (es[0].isIntersecting && !seen) { seen = true; Characters.play(host, 'wave', 2200); say(bub, t('ll1'), 3000); }
      }, { threshold: .5 }).observe(doll);
    }
  }

  /* ---------- wishlist form ---------- */
  function wishlist() {
    var f = $('#wish'), email = $('#f-email'), err = $('#e-email'), status = $('#status'), btn = $('#submitBtn'), joinHost = $('#joinChar'), bub = $('#joinBubble');
    var sent = 0, busy = false;
    function lock(on) { var s = $('.char', joinHost); if (!s) return; if (on) { joinHost.dataset.lock = '1'; s.style.setProperty('--lx', '0'); s.style.setProperty('--ly', '.9'); } else { delete joinHost.dataset.lock; } }
    function setStatus(kind, txt) { status.hidden = false; status.className = 'status ' + kind; status.textContent = txt; }
    function confetti() {
      var box = document.createElement('div'); box.className = 'confetti'; joinHost.parentNode.appendChild(box);
      var cols = ['#FBBF24', '#2B82F6', '#34D399', '#F43F5E', '#fff'];
      for (var i = 0; i < 22; i++) { var c = document.createElement('i'); c.style.background = cols[i % 5]; c.style.setProperty('--cx', (Math.random() * 240 - 120) + 'px'); c.style.setProperty('--cy', (Math.random() * 200 + 40) + 'px'); c.style.setProperty('--cr', (Math.random() * 720 - 360) + 'deg'); box.appendChild(c); }
      setTimeout(function () { box.remove(); }, 1600);
    }
    say(bub, t('j_idle'), 0);
    document.addEventListener('langchange', function () { if (!bub._busy) say(bub, t('j_idle'), 0); });
    email.addEventListener('focus', function () { lock(true); });
    email.addEventListener('blur', function () { lock(false); });
    var lastHop = 0;
    f.addEventListener('input', function (e) {
      if (e.target === email && email.getAttribute('aria-invalid')) { email.removeAttribute('aria-invalid'); err.hidden = true; Characters.mood(joinHost, 'smile'); }
      if (Date.now() - lastHop > 900 && !rm) { lastHop = Date.now(); Characters.play(joinHost, 'hop', 500); }
    });
    $$('input[name=role]', f).forEach(function (r) {
      r.addEventListener('change', function () {
        var kind = r.value === 'landlord' ? 'landlord' : 'student';
        joinHost.innerHTML = Characters.make(kind, { mood: 'big' }); delete joinHost.dataset.char; joinHost.dataset.char = kind;
        Characters.play(joinHost, 'wave', 2200); setTimeout(function () { Characters.mood(joinHost, 'smile'); }, 1500);
        bub._busy = true; say(bub, t(kind === 'landlord' ? 'j_land' : 'j_stud'), 2200); setTimeout(function () { bub._busy = false; }, 2300);
      });
    });
    f.addEventListener('submit', function (e) {
      e.preventDefault(); if (busy) return;
      var v = email.value.trim(), re = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;
      status.hidden = true;
      if (!v || !re.test(v)) {
        email.setAttribute('aria-invalid', 'true'); err.hidden = false; err.textContent = t(v ? 'e_email' : 'e_email_empty'); email.focus();
        Characters.mood(joinHost, 'shy', 2500); Characters.play(joinHost, 'sigh', 1300); say(bub, t('j_err'), 2500); return;
      }
      if (f.elements.website.value) { return fakeOk(); }           // honeypot: act as if it worked, send nothing
      if (Date.now() - loadedAt < 2500) { return fakeOk(); }        // filled faster than a human can
      var last = 0; try { last = +localStorage.getItem('unistay-wl-last') || 0; } catch (x) {}
      if (sent >= 3 || Date.now() - last < 60000) { setStatus('warn', t('slow')); return; }
      var ep = (cfg.wishlist && cfg.wishlist.endpoint || '').trim();
      if (!ep) { setStatus('warn', t('notlive')); Characters.mood(joinHost, 'o', 2500); say(bub, '…', 2000); return; }
      var data = { name: f.elements.name.value.trim(), email: v, role: f.elements.role.value, university: f.elements.university.value.trim(), lang: I18N.lang, source: 'landing' };
      busy = true; btn.disabled = true; setStatus('warn', t('sending'));
      var ctl = new AbortController(), to = setTimeout(function () { ctl.abort(); }, 10000);
      fetch(ep, { method: 'POST', headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' }, body: JSON.stringify(data), signal: ctl.signal })
        .then(function (r) { if (!r.ok) throw new Error('http ' + r.status); sent++; try { localStorage.setItem('unistay-wl-last', String(Date.now())); } catch (x) {} ok(); })
        .catch(function () { setStatus('bad', t('neterr')); Characters.mood(joinHost, 'shy', 2500); })
        .then(function () { clearTimeout(to); busy = false; btn.disabled = false; });
    });
    function ok() { setStatus('ok', t('ok_msg')); celebrate(); f.reset(); }
    function fakeOk() { setStatus('ok', t('ok_msg')); celebrate(); }
    function celebrate() { Characters.mood(joinHost, 'big', 3000); Characters.play(joinHost, 'cheer', 1800); Characters.play(joinHost, 'jump', 1200); say(bub, t('j_ok'), 3500); if (!rm) confetti(); }
  }

  /* ---------- config: APK, stores, footer links ---------- */
  function applyConfig() {
    var a = cfg.apk || {}, btn = $('#apkBtn'), label = $('#apkLabel'), meta = $('#apkMeta'), ver = $('#apkVer'), sha = $('#apkSha');
    function words(live) {
      [['#dlTitle', 'd_h2'], ['#dlText', 'd_p']].forEach(function (p) { var el = $(p[0]); if (live) { el.removeAttribute('data-i18n'); el.textContent = t(p[1] + '_live'); } });
    }
    function disable() { btn.setAttribute('aria-disabled', 'true'); btn.setAttribute('href', '#download'); btn.removeAttribute('download'); label.setAttribute('data-i18n', 'apk_soon'); label.textContent = t('apk_soon'); meta.setAttribute('data-i18n', 'apk_meta_none'); meta.textContent = t('apk_meta_none'); ver.textContent = ''; }
    btn.addEventListener('click', function (e) { if (btn.getAttribute('aria-disabled') === 'true') e.preventDefault(); });
    function enable() {
      words(true); btn.href = a.path; btn.setAttribute('download', ''); btn.setAttribute('aria-disabled', 'false');
      label.removeAttribute('data-i18n'); label.textContent = t('apk_ready');
      meta.removeAttribute('data-i18n'); meta.textContent = 'Android APK' + (a.sizeMb ? ' · ' + a.sizeMb + ' ' + t('mb') : '');
      ver.textContent = a.version ? 'v' + a.version : '';
      if (a.sha256) { sha.hidden = false; sha.textContent = t('sha') + a.sha256; sha.dir = 'ltr'; }
    }
    if (a.available && a.path) {
      // only trust the flag if the file is really served
      fetch(a.path, { method: 'HEAD' }).then(function (r) { r.ok ? enable() : disable(); }).catch(disable);
    } else disable();
    document.addEventListener('langchange', function () { if (btn.getAttribute('aria-disabled') === 'false') { words(true); label.textContent = t('apk_ready'); meta.textContent = 'Android APK' + (a.sizeMb ? ' · ' + a.sizeMb + ' ' + t('mb') : ''); } });
    [['#playBadge', cfg.stores && cfg.stores.googlePlayUrl], ['#appleBadge', cfg.stores && cfg.stores.appStoreUrl]].forEach(function (p) {
      var el = $(p[0]); if (p[1]) { el.href = p[1]; el.setAttribute('aria-disabled', 'false'); el.target = '_blank'; el.rel = 'noopener'; var n = el.closest('.badge-wrap').querySelector('.fine'); if (n) n.hidden = true; }
      else el.addEventListener('click', function (e) { e.preventDefault(); });
    });
    $$('[data-link]').forEach(function (l) {
      var u = cfg.links && cfg.links[l.dataset.link];
      if (u) l.href = u; else { l.setAttribute('aria-disabled', 'true'); l.title = t('link_soon'); l.addEventListener('click', function (e) { e.preventDefault(); }); }
    });
  }

  function crowd() {
    var c = $('#crowd'); if (!c || !('IntersectionObserver' in window)) return;
    new IntersectionObserver(function (es) { if (es[0].isIntersecting) $$('[data-char]', c).forEach(function (h, i) { setTimeout(function () { Characters.play(h, 'wave', 2200); }, i * 250); }); }, { threshold: .6 }).observe(c);
  }

  /* ---------- chapter rail: tells people where they are in the story ---------- */
  function railInit() {
    var rail = $('#rail'), n = $('#railN'), tt = $('#railT'), bar = $('#railBar');
    var ids = ['#top', '#hunt', '#path', '#safe', '#room', '#landlord', '#join'], secs = ids.map(function (i) { return $(i); }), cur = -1, idle = 0, lastY = -1;
    function upd() {
      var idx = 0; secs.forEach(function (e, i) { if (e.getBoundingClientRect().top <= innerHeight * .45) idx = i; });
      var max = document.documentElement.scrollHeight - innerHeight;
      bar.style.transform = 'scaleX(' + (max > 0 ? clamp(scrollY / max, 0, 1) : 0).toFixed(3) + ')';
      rail.classList.toggle('show', scrollY > innerHeight * .35 && scrollY !== lastY);
      lastY = scrollY; clearTimeout(idle); idle = setTimeout(function () { rail.classList.remove('show'); }, 1400);
      if (idx !== cur) { cur = idx; n.textContent = (idx + 1) + ' / ' + ids.length; tt.textContent = t('rail' + idx); }
    }
    document.addEventListener('langchange', function () { cur = -1; upd(); });
    return upd;
  }

  /* ---------- boot ---------- */
  function boot() {
    $$('[data-skyline]').forEach(function (el) { el.innerHTML = skyline(el.dataset.skyline); });
    scenery(); Characters.mount();
    initLang();
    hero();
    var updChaos = chaos(), updPath = pathChapter(), updRail = railInit(); landlord(); wishlist(); crowd();
    var tick = 0;
    function frame() { tick = 0; updChaos(); updPath(); updRail(); }
    addEventListener('scroll', function () { if (!tick) tick = requestAnimationFrame(frame); }, { passive: true });
    addEventListener('resize', function () { if (!tick) tick = requestAnimationFrame(frame); });
    frame();
    rmQuery.addEventListener && rmQuery.addEventListener('change', function () { location.reload(); });
  }

  /* Language and scenes start straight away; config.json only feeds the APK/store/form bits. */
  function start() { boot(); fetch('config.json', { cache: 'no-cache' }).then(function (r) { return r.ok ? r.json() : {}; }).catch(function () { return {}; })
    .then(function (c) { Object.keys(c || {}).forEach(function (k) { cfg[k] = c[k]; }); applyConfig(); }); }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start); else start();
})();
