(function () {
  var b = document.getElementById('langBtn');
  function paint() { var ar = document.documentElement.lang === 'ar'; b.textContent = ar ? 'English' : 'العربية'; b.lang = ar ? 'en' : 'ar'; var T = document.documentElement.dataset; document.title = ar ? T.titleAr : T.titleEn; }
  b.addEventListener('click', function () {
    var l = document.documentElement.lang === 'ar' ? 'en' : 'ar';
    document.documentElement.lang = l; document.documentElement.dir = l === 'ar' ? 'rtl' : 'ltr';
    try { localStorage.setItem('unistay-lang', l); } catch (e) {}
    paint(); if (location.hash === '#contact' && l === 'ar') location.hash = '#contact-ar';
  });
  document.documentElement.classList.remove('pending'); paint();
  if (location.hash === '#contact' && document.documentElement.lang === 'ar') { var t = document.getElementById('contact-ar'); if (t) t.scrollIntoView(); }
})();
