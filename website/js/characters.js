/* Hand-built 2D characters. Flat shapes, no outlines, the palette of the app.
   Moods are switched with data-mood on the <svg>: smile | big | o | flat | dizzy.
   Everything that moves is a plain <g> animated from CSS (see css/characters.css). */
(function () {
  var LOOKS = {
    student: { skin: '#F1C29B', hair: '#1E293B', top: '#1D6FE0', topDark: '#175EC2', pants: '#144272', acc: '#F59E0B' },
    landlord: { skin: '#C9906B', hair: '#CBD5E1', top: '#047857', topDark: '#065F46', pants: '#334155', acc: '#FBBF24' },
    friend: { skin: '#E0A982', hair: '#7C2D12', top: '#F59E0B', topDark: '#D97706', pants: '#1E293B', acc: '#1D6FE0' }
  };

  function character(kind, opts) {
    opts = opts || {};
    var c = LOOKS[kind] || LOOKS.student;
    var isL = kind === 'landlord';
    var hair = isL
      ? '<path d="M33 56c-1-20 11-31 27-31s28 11 27 31c-3-8-6-11-9-13-9 4-27 4-36 0-3 2-6 5-9 13z" fill="' + c.hair + '"/>'
      : kind === 'friend'
        ? '<path d="M31 62c-5-24 8-38 29-38s35 14 29 38c-2-9-5-16-9-19-10 4-30 4-40 0-4 3-7 10-9 19z" fill="' + c.hair + '"/><path d="M31 62c-2 12 0 22 5 28l6-8z" fill="' + c.hair + '"/>'
        : '<path d="M32 58c-4-22 9-35 28-35 20 0 33 13 28 35-2-8-5-14-9-17-6 4-12 4-20 1-8 3-14 8-18 16z" fill="' + c.hair + '"/><path d="M60 21c6-9 18-8 22-3-7 0-14 1-22 3z" fill="' + c.hair + '"/>';
    var extras = isL
      ? '<path d="M50 74c4-3 6-1 10-1s6-2 10 1c-1 5-6 5-10 4-4 1-9 1-10-4z" fill="#E5E7EB"/>' +
        '<circle cx="50" cy="60" r="8.500" fill="none" stroke="#334155" stroke-width="1.600"/><circle cx="70" cy="60" r="8.500" fill="none" stroke="#334155" stroke-width="1.600"/><path d="M58.500 60h3" stroke="#334155" stroke-width="1.600"/>'
      : '';
    var bag = kind === 'landlord'
      ? ''
      : '<g class="bag"><rect x="22" y="94" width="26" height="54" rx="10" fill="' + c.acc + '"/><rect x="26" y="112" width="16" height="14" rx="4" fill="#B45309" opacity=".35"/></g>';
    var held = isL
      ? '<g class="keys"><circle cx="100" cy="150" r="5" fill="none" stroke="' + c.acc + '" stroke-width="2.200"/><path d="M100 155v10m0 0h4m-4-4h3" stroke="' + c.acc + '" stroke-width="2.200" stroke-linecap="round"/></g>'
      : '';
    var vest = isL ? '<path d="M44 92h32l-4 62H48z" fill="#F8FAFC" opacity=".92"/><rect x="58" y="96" width="4" height="56" fill="' + c.topDark + '" opacity=".4"/>' : '';
    return '' +
      '<svg class="char char-' + kind + '" viewBox="0 0 120 220" data-mood="' + (opts.mood || 'smile') + '" focusable="false" aria-hidden="true">' +
      '<ellipse class="shadow" cx="60" cy="212" rx="34" ry="5" fill="#144272" opacity=".14"/>' +
      '<g class="bob">' +
        '<g class="leg legL"><rect x="43" y="146" width="15" height="58" rx="7" fill="' + c.pants + '"/><rect x="39" y="198" width="23" height="11" rx="5.500" fill="#0F172A"/></g>' +
        '<g class="leg legR"><rect x="62" y="146" width="15" height="58" rx="7" fill="' + c.pants + '"/><rect x="58" y="198" width="23" height="11" rx="5.500" fill="#0F172A"/></g>' +
        '<g class="torso">' + bag +
          '<rect x="32" y="86" width="56" height="72" rx="22" fill="' + c.top + '"/>' + vest +
          '<g class="arm armL"><rect x="21" y="92" width="13" height="50" rx="6.500" fill="' + c.topDark + '"/><circle cx="27.500" cy="145" r="7" fill="' + c.skin + '"/></g>' +
          '<g class="arm armR"><rect x="86" y="92" width="13" height="50" rx="6.500" fill="' + c.topDark + '"/><circle cx="92.500" cy="145" r="7" fill="' + c.skin + '"/>' + held + '</g>' +
        '</g>' +
        '<g class="head">' +
          '<rect x="52" y="80" width="16" height="12" rx="5" fill="' + c.skin + '"/>' +
          '<circle cx="60" cy="58" r="28" fill="' + c.skin + '"/>' + hair +
          '<circle cx="34" cy="62" r="5" fill="' + c.skin + '"/><circle cx="86" cy="62" r="5" fill="' + c.skin + '"/>' +
          '<circle class="blush" cx="42" cy="70" r="5" fill="#F43F5E" opacity="0"/><circle class="blush" cx="78" cy="70" r="5" fill="#F43F5E" opacity="0"/>' +
          '<g class="eye eyeL"><circle cx="50" cy="60" r="6.500" fill="#fff"/><circle class="pupil" cx="50" cy="60" r="3.400" fill="#0F172A"/></g>' +
          '<g class="eye eyeR"><circle cx="70" cy="60" r="6.500" fill="#fff"/><circle class="pupil" cx="70" cy="60" r="3.400" fill="#0F172A"/></g>' +
          extras +
          '<path class="brow b-calm" d="M43 49q7-4 13-1M64 48q6-3 13 1" fill="none" stroke="' + c.hair + '" stroke-width="2.600" stroke-linecap="round"/>' +
          '<path class="brow b-worry" d="M43 50q7-2 13-7M64 43q6 5 13 7" fill="none" stroke="' + c.hair + '" stroke-width="2.600" stroke-linecap="round"/>' +
          '<path class="joy" d="M43.500 61q6.500-8 13 0M63.500 61q6.500-8 13 0" fill="none" stroke="#0F172A" stroke-width="3" stroke-linecap="round"/>' +
          '<path class="m m-worried" d="M52 79q8-8 16 0" fill="none" stroke="#7C2D12" stroke-width="2.800" stroke-linecap="round"/>' +
          '<path class="sweat" d="M90 40q6 9 0 12q-6-3 0-12z" fill="#60A5FA"/>' +
          '<path class="m m-smile" d="M51 74q9 7 18 0" fill="none" stroke="#7C2D12" stroke-width="2.800" stroke-linecap="round"/>' +
          '<path class="m m-big" d="M49 72q11 14 22 0z" fill="#7C2D12"/><path class="m m-big" d="M53 77q7 4 14 0q-3-3-7-3t-7 3z" fill="#F43F5E"/>' +
          '<ellipse class="m m-o" cx="60" cy="76" rx="4" ry="5" fill="#7C2D12"/>' +
          '<path class="m m-flat" d="M52 76h16" stroke="#7C2D12" stroke-width="2.800" stroke-linecap="round"/>' +
          '<path class="m m-dizzy" d="M51 77q3-4 6 0t6 0t6 0" fill="none" stroke="#7C2D12" stroke-width="2.600" stroke-linecap="round"/>' +
        '</g>' +
        '<g class="fx-q"><text x="86" y="22" font-size="22" font-weight="800" fill="#D97706">?</text><text x="20" y="30" font-size="16" font-weight="800" fill="#D97706">?</text></g>' +
      '</g></svg>';
  }

  /* Pupils look toward the pointer; heads tilt a little. One rAF per move. */
  var px = null, py = null, raf = 0;
  function look() {
    raf = 0;
    document.querySelectorAll('.char').forEach(function (el) {
      var r = el.getBoundingClientRect();
      if (r.bottom < 0 || r.top > innerHeight || el.dataset.lock || (el.parentNode && el.parentNode.dataset && el.parentNode.dataset.lock)) return;
      var cx = r.left + r.width / 2, cy = r.top + r.height * 0.28;
      var dx = px - cx, dy = py - cy, d = Math.hypot(dx, dy) || 1, k = Math.min(1, d / 260);
      el.style.setProperty('--lx', (dx / d * k).toFixed(3));
      el.style.setProperty('--ly', (dy / d * k).toFixed(3));
    });
  }
  function onMove(e) { px = e.clientX; py = e.clientY; if (!raf) raf = requestAnimationFrame(look); }
  window.addEventListener('pointermove', onMove, { passive: true });
  window.addEventListener('pointerdown', onMove, { passive: true });

  window.Characters = {
    make: character,
    mount: function (root) {
      (root || document).querySelectorAll('[data-char]').forEach(function (m) {
        if (m.querySelector('.char')) return;
        m.insertAdjacentHTML('afterbegin', character(m.dataset.char, { mood: m.dataset.mood }));
      });
    },
    mood: function (host, mood, ms) {
      var s = host.querySelector('.char'); if (!s) return;
      var prev = s.dataset.base || s.dataset.mood; s.dataset.base = prev; s.dataset.mood = mood;
      clearTimeout(host._mt);
      if (ms) host._mt = setTimeout(function () { s.dataset.mood = s.dataset.base; }, ms);
    },
    play: function (host, cls, ms) {
      var s = host.querySelector('.char'); if (!s) return;
      s.classList.remove(cls); void s.getBoundingClientRect(); s.classList.add(cls);
      setTimeout(function () { s.classList.remove(cls); }, ms || 1200);
    }
  };
})();
