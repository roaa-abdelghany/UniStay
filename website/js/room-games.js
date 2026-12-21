/* The games of the My Room demo: chess, tic-tac-toe, memory and "find the imposter".
   room.js owns the panel; it calls ROOM_GAMES.render(view, api) and this file fills it. */
(function () {
  'use strict';

  var STR = {
    en: {
      games: 'Games table', games_sub: 'Chess, tic-tac-toe, memory, imposter', all: 'All games', again: 'New game',
      chess: 'Chess', chess_sub: 'You play white against Omar', xo: 'Tic-tac-toe', xo_sub: 'You are X, Karim is O',
      memory: 'Fridge memory', memory_sub: 'Find the eight pairs of food', imposter: 'Find the imposter', imposter_sub: 'Someone is lying. Work out who.',
      your_turn: 'Your turn', thinking: '{name} is thinking…', check: 'Check!', mate_win: 'Checkmate. You win!',
      mate_lose: 'Checkmate. Omar wins.', stale: 'Stalemate. A draw.', draw: 'A draw.', won: 'You win!', lost: '{name} wins.',
      moves: 'Moves: {n}', pairs_done: 'All pairs found in {n} moves.', hidden: 'Hidden card', square: 'Square {s}',
      p: 'pawn', n: 'knight', b: 'bishop', r: 'rook', q: 'queen', k: 'king', white: 'your', black: 'Omar’s',
      rule: 'One of the three took it and is lying. The other two tell the truth.',
      said_did: '“It was {name}.”', said_not: '“It was not {name}.”', accuse: 'Accuse {name}',
      right: 'Got them! {name} took the {item}.', wrong: 'Wrong! {name} is innocent. It was {culprit}.',
      stamp: 'IMPOSTER', score: 'Solved: {w} of {n}', next: 'Another case', adam: 'Adam', omar: 'Omar', karim: 'Karim'
    },
    ar: {
      games: 'طاولة الألعاب', games_sub: 'شطرنج، إكس أو، ذاكرة، والدخيل', all: 'كل الألعاب', again: 'لعبة جديدة',
      chess: 'شطرنج', chess_sub: 'أنت بالأبيض ضد عمر', xo: 'إكس أو', xo_sub: 'أنت X وكريم O',
      memory: 'ذاكرة الثلاجة', memory_sub: 'اعثر على أزواج الطعام الثمانية', imposter: 'اكشف الدخيل', imposter_sub: 'أحدهم يكذب. اعرف من هو.',
      your_turn: 'دورك', thinking: '{name} يفكر…', check: 'كش ملك!', mate_win: 'كش مات. فزت!',
      mate_lose: 'كش مات. فاز عمر.', stale: 'لا توجد نقلة. تعادل.', draw: 'تعادل.', won: 'فزت!', lost: 'فاز {name}.',
      moves: 'المحاولات: {n}', pairs_done: 'وجدت كل الأزواج في {n} محاولة.', hidden: 'بطاقة مقلوبة', square: 'مربع {s}',
      p: 'عسكري', n: 'حصان', b: 'فيل', r: 'طابية', q: 'وزير', k: 'ملك', white: 'قطعتك', black: 'قطعة عمر',
      rule: 'واحد من الثلاثة أخذه وهو يكذب. والاثنان الآخران يقولان الحقيقة.',
      said_did: '«{name} هو من أخذه.»', said_not: '«ليس {name}.»', accuse: 'اتهم {name}',
      right: 'كشفته! {name} أخذ {item}.', wrong: 'خطأ! {name} بريء. الفاعل {culprit}.',
      stamp: 'الدخيل', score: 'حللت {w} من {n}', next: 'قضية أخرى', adam: 'آدم', omar: 'عمر', karim: 'كريم'
    }
  };
  function L(key, args) {
    var s = STR[document.documentElement.lang === 'ar' ? 'ar' : 'en'][key] || key;
    return s.replace(/\{(\w+)\}/g, function (m, k) { return args && k in args ? args[k] : m; });
  }
  var rnd = function (n) { return Math.floor(Math.random() * n); };
  function shuffle(a) { for (var i = a.length - 1; i > 0; i--) { var j = rnd(i + 1), t = a[i]; a[i] = a[j]; a[j] = t; } return a; }

  /* ---------- chess ---------- */
  /* Board: 64 squares, a8 first. Upper case is white (the visitor). */
  var VAL = { p: 100, n: 320, b: 330, r: 500, q: 900, k: 0 };
  var GLYPH = { p: '♟', n: '♞', b: '♝', r: '♜', q: '♛', k: '♚' };
  var STEPS = { n: [[1, 2], [2, 1], [-1, 2], [-2, 1], [1, -2], [2, -1], [-1, -2], [-2, -1]],
    b: [[1, 1], [1, -1], [-1, 1], [-1, -1]], r: [[1, 0], [-1, 0], [0, 1], [0, -1]] };
  STEPS.q = STEPS.k = STEPS.b.concat(STEPS.r);
  var isWhite = function (p) { return p !== '.' && p === p.toUpperCase(); };
  var mine = function (p, white) { return p !== '.' && isWhite(p) === white; };
  var on = function (x, y) { return x >= 0 && x < 8 && y >= 0 && y < 8; };

  function newPos() {
    return { b: ('rnbqkbnr' + 'pppppppp' + '................................' + 'PPPPPPPP' + 'RNBQKBNR').split(''),
      white: true, castle: { K: true, Q: true, k: true, q: true }, ep: -1, half: 0 };
  }
  function attacked(b, sq, byWhite) {
    var x = sq % 8, y = sq >> 3, i, d, nx, ny, p;
    var py = y + (byWhite ? 1 : -1);
    for (i = -1; i <= 1; i += 2) if (on(x + i, py) && b[py * 8 + x + i] === (byWhite ? 'P' : 'p')) return true;
    var leap = function (kind) {
      return STEPS[kind].some(function (s) { return on(x + s[0], y + s[1]) && b[(y + s[1]) * 8 + x + s[0]] === (byWhite ? kind.toUpperCase() : kind); });
    };
    if (leap('n') || leap('k')) return true;
    for (i = 0; i < 8; i++) {
      d = STEPS.q[i]; nx = x + d[0]; ny = y + d[1];
      while (on(nx, ny)) {
        p = b[ny * 8 + nx];
        if (p !== '.') {
          if (mine(p, byWhite)) { var k = p.toLowerCase(); if (k === 'q' || k === (d[0] && d[1] ? 'b' : 'r')) return true; }
          break;
        }
        nx += d[0]; ny += d[1];
      }
    }
    return false;
  }
  var inCheck = function (pos, white) { return attacked(pos.b, pos.b.indexOf(white ? 'K' : 'k'), !white); };
  function play(pos, m) {
    var b = pos.b.slice(), p = b[m.from], k = p.toLowerCase(), white = isWhite(p);
    var castle = { K: pos.castle.K, Q: pos.castle.Q, k: pos.castle.k, q: pos.castle.q };
    var taken = b[m.to] !== '.';
    b[m.to] = p; b[m.from] = '.';
    if (m.ep) b[m.to + (white ? 8 : -8)] = '.';
    if (k === 'p' && (m.to < 8 || m.to > 55)) b[m.to] = white ? 'Q' : 'q';
    if (m.castle) { var rf = m.to > m.from ? m.from + 3 : m.from - 4, rt = m.to > m.from ? m.from + 1 : m.from - 1; b[rt] = b[rf]; b[rf] = '.'; }
    if (k === 'k') { if (white) castle.K = castle.Q = false; else castle.k = castle.q = false; }
    [[63, 'K'], [56, 'Q'], [7, 'k'], [0, 'q']].forEach(function (c) { if (m.from === c[0] || m.to === c[0]) castle[c[1]] = false; });
    return { b: b, white: !pos.white, castle: castle, ep: k === 'p' && Math.abs(m.to - m.from) === 16 ? (m.from + m.to) / 2 : -1,
      half: k === 'p' || taken ? 0 : pos.half + 1 };
  }
  function legalMoves(pos) {
    var out = [], white = pos.white, b = pos.b;
    for (var from = 0; from < 64; from++) {
      var p = b[from];
      if (!mine(p, white)) continue;
      var k = p.toLowerCase(), x = from % 8, y = from >> 3;
      var add = function (to, extra) { var m = { from: from, to: to }; if (extra) m[extra] = true; out.push(m); };
      if (k === 'p') {
        var dy = white ? -1 : 1, start = white ? 6 : 1;
        if (on(x, y + dy) && b[from + 8 * dy] === '.') {
          add(from + 8 * dy);
          if (y === start && b[from + 16 * dy] === '.') add(from + 16 * dy);
        }
        [-1, 1].forEach(function (dx) {
          if (!on(x + dx, y + dy)) return;
          var to = (y + dy) * 8 + x + dx;
          if (mine(b[to], !white)) add(to); else if (to === pos.ep) add(to, 'ep');
        });
        continue;
      }
      var slide = k === 'b' || k === 'r' || k === 'q';
      STEPS[k].forEach(function (s) {
        var nx = x + s[0], ny = y + s[1];
        while (on(nx, ny)) {
          var to = ny * 8 + nx;
          if (mine(b[to], white)) break;
          add(to);
          if (!slide || b[to] !== '.') break;
          nx += s[0]; ny += s[1];
        }
      });
      if (k === 'k' && from === (white ? 60 : 4) && !attacked(b, from, !white)) {
        var rook = white ? 'R' : 'r';
        if (pos.castle[white ? 'K' : 'k'] && b[from + 3] === rook && b[from + 1] === '.' && b[from + 2] === '.' && !attacked(b, from + 1, !white)) add(from + 2, 'castle');
        if (pos.castle[white ? 'Q' : 'q'] && b[from - 4] === rook && b[from - 1] === '.' && b[from - 2] === '.' && b[from - 3] === '.' && !attacked(b, from - 1, !white)) add(from - 2, 'castle');
      }
    }
    return out.filter(function (m) { return !inCheck(play(pos, m), white); });
  }
  /* Positive is good for the side to move. */
  function score(pos) {
    var s = 0;
    pos.b.forEach(function (p, i) {
      if (p === '.') return;
      var k = p.toLowerCase(), x = i % 8, y = i >> 3;
      var centre = 7 - Math.abs(x - 3.5) - Math.abs(y - 3.5);
      var v = VAL[k] + (k === 'n' || k === 'b' ? centre * 6 : k === 'p' ? centre * 2 + (isWhite(p) ? 6 - y : y - 1) * 4 : 0);
      s += isWhite(p) === pos.white ? v : -v;
    });
    return s;
  }
  function search(pos, depth, alpha, beta) {
    if (depth <= 0) {
      var stand = score(pos);
      /* a last look at captures, so that Omar does not give a piece away */
      if (depth < -1 || stand >= beta) return stand;
      alpha = Math.max(alpha, stand);
    }
    var moves = legalMoves(pos);
    if (!moves.length) return inCheck(pos, pos.white) ? -100000 - depth : 0;
    if (depth <= 0) moves = moves.filter(function (m) { return pos.b[m.to] !== '.'; });
    moves.sort(function (a, c) { return (VAL[(pos.b[c.to] || '.').toLowerCase()] || 0) - (VAL[(pos.b[a.to] || '.').toLowerCase()] || 0); });
    for (var i = 0; i < moves.length; i++) {
      var v = -search(play(pos, moves[i]), depth - 1, -beta, -alpha);
      if (v >= beta) return v;
      if (v > alpha) alpha = v;
    }
    return alpha;
  }
  function bestMove(pos) {
    var best = null, top = -Infinity;
    shuffle(legalMoves(pos)).forEach(function (m) {
      var v = -search(play(pos, m), 1, -Infinity, -top + 1) + rnd(12);
      if (v > top) { top = v; best = m; }
    });
    return best;
  }

  var chess;
  function newChess() { chess = { pos: newPos(), pick: -1, last: null, busy: false }; }
  function chessEnd() {
    var p = chess.pos;
    if (!legalMoves(p).length) return inCheck(p, p.white) ? (p.white ? 'mate_lose' : 'mate_win') : 'stale';
    var rest = p.b.filter(function (c) { return c !== '.' && c.toLowerCase() !== 'k'; });
    if (p.half >= 100 || !rest.length || (rest.length === 1 && 'nb'.indexOf(rest[0].toLowerCase()) >= 0)) return 'draw';
    return '';
  }
  function chessView(api) {
    var game = chess, pos = game.pos, end = chessEnd(), moves = end || game.busy ? [] : legalMoves(pos);
    api.status(end ? L(end) : game.busy ? L('thinking', { name: L('omar') }) : (inCheck(pos, true) ? L('check') + ' ' : '') + L('your_turn'));
    var board = api.el('div', 'chessboard');
    board.dir = 'ltr';
    pos.b.forEach(function (p, i) {
      var x = i % 8, y = i >> 3, target = moves.some(function (m) { return m.from === game.pick && m.to === i; });
      var cls = 'sq' + ((x + y) % 2 ? ' dark' : '') + (i === game.pick ? ' pick' : '') + (target ? ' aim' : '') +
        (game.last && (game.last.from === i || game.last.to === i) ? ' last' : '') + (p !== '.' ? (isWhite(p) ? ' w' : ' bl') : '');
      var b = api.button(p === '.' ? '' : GLYPH[p.toLowerCase()] + '︎', cls, function () {
        if (end || game.busy) return;
        var move = moves.filter(function (m) { return m.from === game.pick && m.to === i; })[0];
        if (!move) { game.pick = mine(p, true) && game.pick !== i ? i : -1; api.render(); return; }
        game.pos = play(pos, move); game.pick = -1; game.last = move; game.busy = !chessEnd();
        api.render();
        if (game.busy) api.later(450, function () {
          if (chess !== game) return;
          var reply = bestMove(game.pos);
          game.pos = play(game.pos, reply); game.last = reply; game.busy = false; api.render();
        });
      }, 'sq' + i);
      var name = 'abcdefgh'.charAt(x) + (8 - y);
      b.setAttribute('aria-label', L('square', { s: name }) + (p === '.' ? '' : ', ' + L(isWhite(p) ? 'white' : 'black') + ' ' + L(p.toLowerCase())));
      board.appendChild(b);
    });
    api.panel.appendChild(board);
    api.panel.appendChild(api.button(L('again'), 'room-btn', function () { newChess(); api.render(); }, 'again'));
  }

  /* ---------- tic-tac-toe ---------- */
  var LINES = [[0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 3, 6], [1, 4, 7], [2, 5, 8], [0, 4, 8], [2, 4, 6]];
  var xo;
  function newXo() { xo = { b: ['', '', '', '', '', '', '', '', ''], busy: false }; }
  function winner(b) {
    for (var i = 0; i < LINES.length; i++) { var l = LINES[i]; if (b[l[0]] && b[l[0]] === b[l[1]] && b[l[0]] === b[l[2]]) return b[l[0]]; }
    return b.every(Boolean) ? 'draw' : '';
  }
  function karimMove(b) {
    var free = [0, 1, 2, 3, 4, 5, 6, 7, 8].filter(function (i) { return !b[i]; });
    var completes = function (mark) { return free.filter(function (i) { var t = b.slice(); t[i] = mark; return winner(t) === mark; })[0]; };
    var m = completes('O');
    if (m === undefined && Math.random() < 0.8) m = completes('X');   /* he sometimes misses a threat */
    if (m === undefined && !b[4] && Math.random() < 0.6) m = 4;
    return m === undefined ? free[rnd(free.length)] : m;
  }
  function xoView(api) {
    var game = xo, end = winner(game.b);
    api.status(end ? (end === 'draw' ? L('draw') : end === 'X' ? L('won') : L('lost', { name: L('karim') })) : game.busy ? L('thinking', { name: L('karim') }) : L('your_turn'));
    var grid = api.el('div', 'xo');
    grid.dir = 'ltr';
    game.b.forEach(function (v, i) {
      var b = api.button(v, v ? 'xo-' + v : '', function () {
        if (v || end || game.busy) return;
        game.b[i] = 'X'; game.busy = !winner(game.b); api.render();
        if (game.busy) api.later(500, function () { if (xo !== game) return; game.b[karimMove(game.b)] = 'O'; game.busy = false; api.render(); });
      }, 'xo' + i);
      b.setAttribute('aria-label', L('square', { s: i + 1 }) + (v ? ', ' + v : ''));
      grid.appendChild(b);
    });
    api.panel.appendChild(grid);
    api.panel.appendChild(api.button(L('again'), 'room-btn', function () { newXo(); api.render(); }, 'again'));
  }

  /* ---------- memory ---------- */
  var memory;
  function newMemory() {
    var foods = ['milk', 'eggs', 'cheese', 'juice', 'pizza', 'banana', 'fish', 'cake'];
    memory = { cards: shuffle(foods.concat(foods)), up: [], done: {}, moves: 0 };
  }
  function memoryView(api) {
    var game = memory, all = Object.keys(game.done).length === 16;
    api.status(all ? L('pairs_done', { n: game.moves }) : L('moves', { n: game.moves }));
    var grid = api.el('div', 'memory');
    game.cards.forEach(function (food, i) {
      var shown = game.done[i] || game.up.indexOf(i) >= 0;
      var b = api.button(shown ? '' : '?', shown ? 'up' : '', function () {
        if (shown || game.up.length === 2) return;
        game.up.push(i);
        if (game.up.length === 2) {
          game.moves++;
          var a = game.up[0];
          if (game.cards[a] === food) { game.done[a] = game.done[i] = true; game.up = []; }
          else api.later(900, function () { if (memory !== game) return; game.up = []; api.render(); });
        }
        api.render();
      }, 'm' + i);
      b.setAttribute('aria-label', shown ? food : L('hidden'));
      if (shown) b.appendChild(api.pix('f_' + food, 40));
      grid.appendChild(b);
    });
    api.panel.appendChild(grid);
    api.panel.appendChild(api.button(L('again'), 'room-btn', function () { newMemory(); api.render(); }, 'again'));
  }

  /* ---------- find the imposter ---------- */
  /* Three suspects each say one thing about another. Only the culprit lies, and every case is
     checked to have exactly one answer. */
  var SUSPECTS = ['omar', 'karim', 'adam'];
  var tally = { w: 0, n: 0 }, mystery;
  function newCase() {
    for (;;) {
      var culprit = rnd(3);
      var said = [0, 1, 2].map(function (who) {
        var about = (who + 1 + rnd(2)) % 3;
        var truth = about === culprit;
        return { about: about, did: who === culprit ? !truth : truth };
      });
      var fits = [0, 1, 2].filter(function (c) {
        return said.every(function (s, who) { return (s.did === (s.about === c)) === (who !== c); });
      });
      if (fits.length === 1) return { culprit: culprit, said: said, accused: -1 };
    }
  }
  function imposterView(api) {
    var game = mystery, item = api.item(), over = game.accused >= 0, right = game.accused === game.culprit;
    api.status(over ? L(right ? 'right' : 'wrong', { name: L(SUSPECTS[game.accused]), culprit: L(SUSPECTS[game.culprit]), item: item }) : L('rule'));
    var list = api.el('div', 'suspects');
    game.said.forEach(function (s, i) {
      var card = api.el('div', 'suspect' + (over && i === game.culprit ? ' guilty' : ''));
      var head = api.el('div', 'suspect-head');
      head.appendChild(api.face(i));
      var words = api.el('div');
      words.appendChild(api.el('b', '', L(SUSPECTS[i])));
      words.appendChild(api.el('span', '', L(s.did ? 'said_did' : 'said_not', { name: L(SUSPECTS[s.about]) })));
      head.appendChild(words);
      card.appendChild(head);
      if (over && i === game.culprit) card.appendChild(api.el('strong', 'stamp', L('stamp')));
      if (!over) card.appendChild(api.button(L('accuse', { name: L(SUSPECTS[i]) }), 'room-btn danger', function () {
        game.accused = i; tally.n++; if (i === game.culprit) tally.w++;
        api.solved(); api.render();
      }, 'accuse' + i));
      list.appendChild(card);
    });
    api.panel.appendChild(list);
    if (tally.n) api.panel.appendChild(api.el('p', 'room-small', L('score', { w: tally.w, n: tally.n })));
    if (over) api.panel.appendChild(api.button(L('next'), 'room-btn main', function () { mystery = newCase(); api.reopen(); api.render(); }, 'next'));
  }

  function reset() { newChess(); newXo(); newMemory(); mystery = newCase(); tally = { w: 0, n: 0 }; }
  reset();

  var VIEWS = { chess: chessView, xo: xoView, memory: memoryView, imposter: imposterView };
  var ICONS = { chess: 'crown', xo: 'star', memory: 'f_cake', imposter: 'siren' };

  window.ROOM_GAMES = {
    L: L, reset: reset,
    has: function (view) { return view === 'games' || !!VIEWS[view]; },
    newCase: function () { mystery = newCase(); },
    render: function (view, api) {
      if (view === 'games') {
        api.panel.appendChild(api.el('h3', 'room-h', L('games')));
        Object.keys(VIEWS).forEach(function (id) {
          var card = api.button('', 'room-card', function () { api.open(id); }, 'g-' + id);
          card.appendChild(api.pix(ICONS[id], 36));
          var text = api.el('div');
          text.appendChild(api.el('b', '', L(id))); text.appendChild(api.el('span', '', L(id + '_sub')));
          card.appendChild(text);
          api.panel.appendChild(card);
        });
        return;
      }
      api.panel.appendChild(api.button((document.documentElement.lang === 'ar' ? '→ ' : '← ') + L('all'), 'room-back', function () { api.open('games'); }, 'games'));
      api.panel.appendChild(api.el('h3', 'room-h', L(view)));
      VIEWS[view](api);
    }
  };
})();
