/* Runs before first paint: picks the language so a reload never flashes the wrong one. */
(function () {
  var l = null; try { l = localStorage.getItem('unistay-lang'); } catch (e) {}
  if (!l) l = ((navigator.language || '').toLowerCase().indexOf('ar') === 0) ? 'ar' : 'en';
  var d = document.documentElement; d.lang = l; d.dir = l === 'ar' ? 'rtl' : 'ltr';
  if (l === 'ar') { d.classList.add('pending'); setTimeout(function () { d.classList.remove('pending'); }, 2000); }
})();
