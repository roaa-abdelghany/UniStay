(function () {
  'use strict';
  var range = document.getElementById('rentRange'), out = document.getElementById('rentOut'),
    dot = document.getElementById('rentDot'), verdict = document.getElementById('rentVerdict'),
    idc = document.getElementById('idCheck'), TYPICAL = 3800;
  function money(n) { return n.toLocaleString('en-US') + ' ' + I18N.t('egp'); }
  function price() {
    var v = +range.value, pct = Math.round((v - TYPICAL) / TYPICAL * 100);
    out.textContent = money(v);
    range.setAttribute('aria-valuetext', money(v));
    dot.style.insetInlineStart = ((v - +range.min) / (+range.max - +range.min) * 100) + '%';
    var key = Math.abs(pct) < 5 ? 'pg_typical' : pct < 0 ? 'pg_below' : 'pg_above';
    verdict.textContent = I18N.t(key).replace('{p}', Math.abs(pct)).replace('{r}', money(TYPICAL));
  }
  range.addEventListener('input', price);
  document.addEventListener('langchange', price);
  price();
  /* the three ticks, then the badge, the first time the card is on screen */
  if ('IntersectionObserver' in window && !document.documentElement.classList.contains('rm')) {
    idc.classList.add('wait');
    var io = new IntersectionObserver(function (es) {
      if (es[0].isIntersecting) { idc.classList.remove('wait'); io.disconnect(); }
    }, { threshold: .6 });
    io.observe(idc);
  }
})();
