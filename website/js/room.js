/* "Try My Room": a browser demo of the app's roommate home. The floor plan, pixel art, wording and
   task rules follow apps/student_mobile/lib/home_game and functions/lib/chore-board.js. Everything
   lives in memory: nothing is saved or sent. */
(function () {
  'use strict';
  var root = document.getElementById('room');
  if (!root || !window.ROOM_DATA || !window.ROOM_GAMES) return;
  var G = window.ROOM_GAMES;
  var D = window.ROOM_DATA;
  var $ = function (s) { return root.querySelector(s); };
  var still = document.documentElement.classList.contains('rm') || matchMedia('(prefers-reduced-motion: reduce)').matches;

  var isAr = function () { return document.documentElement.lang === 'ar'; };
  var EXTRA = {
    en: { pts: '{points} pts', you: 'Nour', omar: 'Omar', karim: 'Karim', reset: 'Start over', close: 'Back to the room',
      hint: 'Tap the floor to walk. Tap the fridge, the task board or the chess table to open it.', idle: 'Pick something to try.',
      you_are: 'You: {what}', at_fridge: 'At the fridge', at_board: 'At the task board', playing: 'At the games table', doing: 'Playing {game}', hunting: 'Finding the imposter', working: 'Doing: {task}', milk: 'Milk', eggs: 'Eggs', juice: 'Mango juice', cheese: 'Cheese', pizza: 'Pizza', count: '{n} in the fridge' },
    ar: { pts: '{points} نقطة', you: 'نور', omar: 'عمر', karim: 'كريم', reset: 'ابدأ من جديد', close: 'ارجع للغرفة',
      hint: 'اضغط على الأرضية لتمشي. اضغط على الثلاجة أو لوحة المهام أو طاولة الشطرنج لفتحها.', idle: 'اختر شيئًا لتجربه.',
      you_are: 'أنت: {what}', at_fridge: 'عند الثلاجة', at_board: 'عند لوحة المهام', playing: 'عند طاولة الألعاب', doing: 'تلعب {game}', hunting: 'تبحث عن الدخيل', working: 'تعمل على: {task}', milk: 'لبن', eggs: 'بيض', juice: 'عصير مانجو', cheese: 'جبنة', pizza: 'بيتزا', count: 'في الثلاجة: {n}' }
  };
  function L(key, args) {
    var lang = isAr() ? 'ar' : 'en';
    var s = EXTRA[lang][key] || D[lang][key] || D.en[key] || key;
    return s.replace(/\{(\w+)\}/g, function (m, k) { return args && k in args ? args[k] : m; });
  }

  /* ---------- the home, in art pixels ---------- */
  var W = 160, H = 182, K = 4;
  var SPOTS = {
    home: [[30, 116], [54, 134], [24, 138]], studying: [[105, 70], [130, 70], [146, 42]],
    sleeping: [[24, 160], [44, 160], [66, 164]], cooking: [[46, 36], [64, 38], [34, 52]],
    cleaning: [[104, 148], [128, 156], [114, 130]]
  };
  var STATUSES = ['home', 'studying', 'sleeping', 'cooking', 'cleaning', 'away'];
  var DOORS = { '0,1': [[69, 56], [91, 56]], '2,3': [[69, 117], [91, 117]], '0,2': [[36, 80], [36, 104]], '1,3': [[123, 80], [123, 104]] };
  var ENTRANCE = [69, 170], FRIDGE = [4, 4, 28, 38], FRIDGE_FRONT = [20, 50], BOARD = [92, 97, 52, 30], BOARD_FRONT = [118, 134], TABLE = [86, 14, 66, 48], TABLE_FRONT = [117, 68];
  var roomOf = function (p) { return (p[0] < 80 ? 0 : 1) + (p[1] < 92 ? 0 : 2); };
  function clampFloor(p) {
    var x = Math.min(147, Math.max(13, p[0])), y = Math.min(168, Math.max(18, p[1]));
    if (Math.abs(x - 80) < 11) x = x < 80 ? 69 : 91;
    if (Math.abs(y - 92) < 12) y = y < 92 ? 80 : 104;
    return [x, y];
  }
  function routeBetween(from, to) {
    var start = roomOf(from), goal = roomOf(to), came = {}, queue = [start];
    came[start] = start;
    while (queue.length && !(goal in came)) {
      var room = queue.shift();
      Object.keys(DOORS).forEach(function (k) {
        var ab = k.split(',').map(Number), next = ab[0] === room ? ab[1] : (ab[1] === room ? ab[0] : -1);
        if (next < 0 || next in came) return;
        came[next] = room; queue.push(next);
      });
    }
    var way = [to];
    for (var r = goal; r !== start; r = came[r]) {
      var before = came[r], door = DOORS[Math.min(before, r) + ',' + Math.max(before, r)];
      way = (before < r ? [door[0], door[1]] : [door[1], door[0]]).concat(way);
    }
    return way;
  }

  /* ---------- art ---------- */
  function brush(g) {
    var rect = function (c, x, y, w, h) { if (w > 0 && h > 0) { g.fillStyle = c; g.fillRect(x, y, w, h); } };
    return {
      rect: rect,
      box: function (c, x, y, w, h, o) { rect(o || '#2B1A16', x, y, w, h); rect(c, x + 1, y + 1, w - 2, h - 2); },
      shadow: function (x, y, w, h) { rect('rgba(0,0,0,.25)', x, y, w, h); }
    };
  }
  function paintHome(g) {
    var b = brush(g), seed = 7;
    var next = function (n) { seed = (seed * 48271) % 2147483647; return seed % n; };
    var x, y, i, row;
    b.rect('#1D1F2B', 0, 0, W, H);
    for (y = 4; y < 92; y += 8) for (x = 4; x < 80; x += 8) {
      var dark = ((x - 4) / 8 + (y - 4) / 8) % 2 === 1;
      b.rect(dark ? '#8FC2B4' : '#EFE6D0', x, y, 8, 8); b.rect(dark ? '#79AB9E' : '#D8CDB4', x, y + 7, 8, 1);
    }
    b.rect('#58478A', 80, 4, 76, 88);
    for (i = 0; i < 260; i++) b.rect(next(2) ? '#483A72' : '#6B58A2', 80 + next(75), 4 + next(86), 1, 2);
    for (y = 92; y < 178; y += 6) {
      b.rect(Math.floor(y / 6) % 2 ? '#C08850' : '#CD9760', 4, y, 76, 6); b.rect('#875A31', 4, y + 5, 76, 1);
      for (x = 4 + next(20); x < 80; x += 24) b.rect('#875A31', x, y, 1, 5);
      for (i = 0; i < 6; i++) b.rect('#A9743F', 6 + next(68), y + 1 + next(3), 3, 1);
    }
    b.rect('#8D8A83', 80, 92, 76, 86);
    for (y = 92, row = 0; y < 178; y += 11, row++) for (x = 80 - (row % 2) * 7; x < 156; x += 15) {
      var left = Math.max(x, 80), width = Math.min(x + 14, 156) - left;
      b.rect(next(2) ? '#ACA89F' : '#BAB6AC', left, y, width, Math.min(10, 178 - y)); b.rect('#D2CFC6', left, y, width, 1);
    }
    /* fridge, counter, stove, sink */
    b.shadow(10, 10, 20, 30); b.box('#C4D2DA', 8, 7, 20, 30, '#4D5C66'); b.rect('#E8F1F5', 10, 9, 3, 26);
    b.rect('#4D5C66', 9, 19, 18, 1); b.rect('#4D5C66', 23, 11, 2, 6); b.rect('#4D5C66', 23, 23, 2, 9);
    b.rect('#E2574C', 13, 24, 4, 4); b.rect('#F2B632', 18, 28, 4, 3);
    b.shadow(36, 10, 40, 16); b.box('#7B8490', 34, 7, 40, 16);
    [38, 48].forEach(function (sx) { b.box('#2C3038', sx, 10, 9, 9, '#15171C'); b.rect('#F0803C', sx + 3, 13, 3, 3); });
    b.box('#A9DBE8', 60, 10, 11, 9, '#4D5C66'); b.rect('#4D5C66', 65, 8, 1, 4);
    /* chess table */
    b.shadow(100, 20, 42, 42); b.box('#8A5A34', 97, 17, 42, 40); b.rect('#A9764A', 99, 19, 38, 2); b.box('#ECD6AA', 102, 23, 32, 28);
    for (y = 0; y < 8; y++) for (x = 0; x < 8; x++) if ((x + y) % 2) b.rect('#8C5A36', 106 + x * 3, 25 + y * 3, 3, 3);
    for (i = 0; i < 4; i++) { b.rect('#FFFFFF', 107 + i * 6, 47, 2, 2); b.rect('#111111', 107 + i * 6, 25, 2, 2); }
    b.box('#C0603A', 88, 31, 8, 12); b.box('#C0603A', 142, 31, 8, 12);
    /* rug and sofa */
    b.box('#B3463E', 14, 118, 46, 30); b.box('#F0C47A', 17, 121, 40, 24, '#B3463E'); b.box('#B3463E', 19, 123, 36, 20, '#F0C47A');
    for (x = 23; x < 52; x += 8) { b.rect('#F0C47A', x + 2, 130, 2, 6); b.rect('#F0C47A', x, 132, 6, 2); }
    b.shadow(12, 158, 48, 18); b.box('#2F6F8F', 10, 154, 48, 20); b.rect('#1F4D66', 11, 167, 46, 6);
    [15, 35].forEach(function (sx) { b.box('#5D9FBD', sx, 156, 18, 11, '#1F4D66'); b.rect('#7DBBD4', sx + 2, 158, 14, 1); });
    /* task board and plant */
    b.shadow(98, 106, 44, 20); b.box('#5E3C22', 96, 101, 44, 22); b.rect('#C99B62', 98, 103, 40, 18);
    [[101, '#FFF3A0'], [113, '#BFE6FF'], [125, '#FFC6D6']].forEach(function (n) {
      b.rect(n[1], n[0], 106, 10, 12); b.rect('#C0392B', n[0] + 4, 105, 2, 2);
      b.rect('#7A6A50', n[0] + 2, 110, 6, 1); b.rect('#7A6A50', n[0] + 2, 114, 4, 1);
    });
    b.box('#A4572F', 140, 160, 12, 12);
    [[138, 152, '#2F7A3F'], [146, 154, '#3F9450'], [141, 147, '#58AD5F']].forEach(function (l) {
      b.rect(l[2], l[0] + 1, l[1], 7, 9); b.rect(l[2], l[0], l[1] + 2, 9, 5);
    });
    /* brick walls */
    [[0, 0, 160, 6], [0, 176, 160, 6], [0, 0, 6, 182], [154, 0, 6, 182], [77, 0, 6, 48], [77, 64, 6, 44], [77, 126, 6, 56],
      [0, 89, 26, 6], [46, 89, 66, 6], [134, 89, 26, 6]].forEach(function (w) {
      b.rect('#2B1510', w[0], w[1], w[2], w[3]);
      for (var j = w[1] + 1, r = 0; j < w[1] + w[3] - 1; j += 3, r++) for (var q = w[0] + 1 - (r % 2) * 3; q < w[0] + w[2] - 1; q += 6) {
        var lf = Math.max(q, w[0] + 1), wd = Math.min(q + 5, w[0] + w[2] - 1) - lf;
        b.rect('#9A5440', lf, j, wd, Math.min(2, w[1] + w[3] - 1 - j)); b.rect('#B86D55', lf, j, wd, 1);
      }
    });
  }
  var LOOKS = [['#22A67C', '#3A2417', '#E8B48C'], ['#E2703A', '#17110E', '#C98C62'], ['#D4537E', '#8B3E1F', '#F0C4A0']];
  function paintChar(g, at, look, step, facing) {
    var b = brush(g), x = Math.round(at[0]), y = Math.round(at[1]), o = '#1B1210';
    b.rect('rgba(0,0,0,.3)', x - 6, y + 5, 13, 3); b.rect(o, x - 4, y + 2 + (1 - step), 3, 5); b.rect(o, x + 2, y + 2 + step, 3, 5);
    b.rect(o, x - 6, y - 4, 13, 9); b.rect(look[0], x - 5, y - 3, 11, 7);
    b.rect(look[2], x - 5, y + 1 + step, 2, 3); b.rect(look[2], x + 4, y + 2 - step, 2, 3);
    b.rect(o, x - 5, y - 14, 11, 11); b.rect(look[1], x - 4, y - 13, 9, 9);
    if (facing) { b.rect(look[2], x - 3, y - 10, 7, 6); b.rect(o, x - 2, y - 8, 1, 2); b.rect(o, x + 2, y - 8, 1, 2); }
  }
  function pix(name, size) {
    var c = document.createElement('canvas'); c.width = c.height = 16; c.className = 'pix';
    c.style.width = c.style.height = size + 'px'; c.setAttribute('aria-hidden', 'true');
    var g = c.getContext('2d');
    (D.art[name] || []).forEach(function (row, y) {
      for (var x = 0; x < row.length; x++) if (D.colors[row[x]]) { g.fillStyle = D.colors[row[x]]; g.fillRect(x, y, 1, 1); }
    });
    return c;
  }
  var FOOD_WORDS = [['vegetable', /veg|salad|tomato|cucumber|carrot|pepper|onion|خضار|خيار|طماطم|سلطة|جزر|بصل/i], ['juice', /juice|عصير/i],
    ['fruit', /apple|fruit|orange|grape|mango|تفاح|فاكهة|برتقال|عنب|مانجو|بطيخ/i], ['banana', /banana|موز/i], ['soda', /soda|cola|pepsi|بيبسي|كولا/i],
    ['water', /water|مياه|ماء|ميه/i], ['yogurt', /yog|زبادي|زبادى/i], ['milk', /milk|حليب|لبن/i], ['eggs', /egg|بيض/i], ['cheese', /cheese|جبن/i],
    ['chicken', /chicken|فراخ|دجاج/i], ['fish', /fish|tuna|سمك|تونة/i], ['pizza', /pizza|بيتزا/i], ['meat', /meat|beef|burger|kofta|لحم|برجر|كفتة/i],
    ['cake', /cake|sweet|كيك|حلو|بسبوسة/i], ['chocolate', /choc|candy|شوكولات|شيكولات/i], ['bread', /bread|toast|sandwich|خبز|عيش/i]];
  function foodArt(name) { var f = FOOD_WORDS.filter(function (w) { return w[1].test(name); })[0]; return 'f_' + (f ? f[0] : 'jar'); }
  var TASK_WORDS = [['trash', /trash|garbage|bin|قمامة|زبالة/i], ['dishes', /dish|plate|أطباق|مواعين/i], ['bathroom', /bath|toilet|حمام/i],
    ['floor', /floor|sweep|mop|أرضية|كنس/i], ['laundry', /laundry|wash clothes|غسيل|ملابس/i], ['shopping', /buy|shop|شراء|اشتري/i], ['cooking', /cook|طبخ|أكل/i]];
  function taskArt(name) { var f = TASK_WORDS.filter(function (w) { return w[1].test(name); })[0]; return 't_' + (f ? f[0] : 'other'); }

  /* ---------- the demo's state ---------- */
  var IDS = ['you', 'omar', 'karim'];
  var state, timers = [], walkers = {}, running = false, last = 0, visible = false;
  function later(ms, fn) { timers.push(setTimeout(fn, still ? Math.min(ms, 400) : ms)); }
  function fresh() {
    timers.forEach(clearTimeout); timers = [];
    G.reset();
    state = {
      item: '',
      status: { you: 'home', omar: 'cooking', karim: 'studying' }, view: null, alarm: null, pick: null, effort: 1,
      fridge: [
        { id: 1, key: 'milk', owner: 'omar', shared: true }, { id: 2, key: 'eggs', owner: 'you', shared: true },
        { id: 3, key: 'juice', owner: 'you', shared: false }, { id: 4, key: 'cheese', owner: 'karim', shared: false }
      ],
      tasks: [
        { id: 1, key: 'tasksDishes', effort: 2, status: 'open', who: '', by: 'you' },
        { id: 2, key: 'tasksTrash', effort: 1, status: 'checking', who: 'omar', by: 'karim', yes: 0, voted: false },
        { id: 3, key: 'tasksBathroom', effort: 3, status: 'taken', who: 'karim', by: 'omar' }
      ],
      points: { you: 10, omar: 15, karim: 5 }, today: 0, done: [], next: 10
    };
    walkers = {};
    place(true);
    render(); say('idle');
  }
  var itemName = function (i) { return i.name || L(i.key); };
  var taskName = function (t) { return t.name || L(t.key); };
  var shown = function (id) { return state.alarm && state.alarm.open && state.status[id] !== 'away' ? 'cooking' : state.status[id]; };

  /* ---------- what everyone is doing ---------- */
  var SIGNS = {
    home: ['...k...', '..krk..', '.krrrk.', 'kkkkkkk', '.kyyyk.', '.kyNyk.', '.kkkkk.'],
    studying: ['.......', 'kkk.kkk', 'kwwkwwk', 'ksskssk', 'kwwkwwk', 'kkkkkkk', '.......'],
    sleeping: ['bbbb...', '..b....', '.b.....', 'bbbbbbb', '....b..', '...b...', '...bbbb'],
    cooking: ['.s..s..', '..s..s.', '.......', 'kkkkk..', 'kooookk', 'kooook.', '.kkkk..'],
    cleaning: ['.....n.', '....n..', '...n...', '..n....', '.yyy...', 'yyyyy..', 'y.y.y..'],
    fridge: ['.kkkkk.', '.kgggk.', '.kkkkk.', '.kggsk.', '.kggsk.', '.kgggk.', '.kkkkk.'],
    board: ['...r...', 'kkkrkkk', 'kyyyyyk', 'kykkkyk', 'kyyyyyk', 'kykkyyk', 'kkkkkkk'],
    game: ['...k...', '..kkk..', '...k...', '..kkk..', '...k...', '..kkk..', '.kkkkk.'],
    hunt: ['.kkk...', 'kbbbk..', 'kbwbk..', 'kbbbk..', '.kkkk..', '....kk.', '.....kk']
  };
  function activity() {
    var v = state.view;
    if (v === 'fridge') return { sign: 'fridge', text: L('at_fridge') };
    if (v === 'tasks') return { sign: 'board', text: L('at_board') };
    if (v === 'games') return { sign: 'game', text: L('playing') };
    if (v === 'alarm' || v === 'imposter') return { sign: 'hunt', text: L('hunting') };
    if (G.has(v)) return { sign: 'game', text: L('doing', { game: G.L(v).toLowerCase() }) };
    var status = state.status.you;
    var task = state.tasks.filter(function (t) { return t.status === 'taken' && t.who === 'you'; })[0];
    if (task && status === 'cleaning') return { sign: 'cleaning', text: L('working', { task: taskName(task) }) };
    return { sign: status, text: L('roomStatus' + status.charAt(0).toUpperCase() + status.slice(1)) };
  }
  function paintSign(at, name) {
    var x = Math.round(at[0]) - 5, y = Math.round(at[1]) - 26;
    g.fillStyle = '#2B1A16'; g.fillRect(x, y, 11, 11); g.fillRect(x + 4, y + 11, 3, 1);
    g.fillStyle = '#fff'; g.fillRect(x + 1, y + 1, 9, 9);
    (SIGNS[name] || []).forEach(function (line, j) {
      for (var i = 0; i < line.length; i++) if (D.colors[line[i]]) { g.fillStyle = D.colors[line[i]]; g.fillRect(x + 2 + i, y + 2 + j, 1, 1); }
    });
  }
  /* go and stand where the activity happens; with nothing open, back to the chosen status */
  function walkTo(view) {
    var me = walkers.you;
    if (!me) return;
    var spot = view === 'fridge' ? FRIDGE_FRONT : view === 'tasks' ? BOARD_FRONT : view && view !== 'alarm' && view !== 'imposter' && G.has(view) ? TABLE_FRONT : null;
    if (spot) send(me, spot);
    else if (!view) { me.goal = null; place(); }
  }

  /* ---------- walking and drawing ---------- */
  var canvas = $('#roomCanvas'), g = canvas.getContext('2d');
  canvas.width = W * K; canvas.height = H * K;
  var back = document.createElement('canvas'); back.width = W * K; back.height = H * K;
  var bg = back.getContext('2d'); bg.scale(K, K); paintHome(bg);

  function send(w, to, then) {
    w.way = []; w.then = null;
    if (still) { w.at = to; w.facing = true; draw(); if (then) then(); return; }
    w.then = then || null; w.way = routeBetween(w.at, to);
    run();
  }
  function place(first) {
    var turns = {};
    IDS.forEach(function (id) {
      var status = shown(id), spots = SPOTS[status], turn = turns[status] || 0;
      turns[status] = turn + 1;
      if (!spots) { delete walkers[id]; return; }
      var spot = spots[turn % spots.length];
      var w = walkers[id];
      if (!w) {
        w = walkers[id] = { at: first ? spot : ENTRANCE, way: [], facing: true, walked: 0, goal: status };
        if (!first) send(w, spot);
      } else if (w.goal !== status) { w.goal = status; send(w, spot); }
    });
    draw();
  }
  function run() { if (running || !visible) return; running = true; last = 0; requestAnimationFrame(tick); }
  function tick(now) {
    var dt = last ? Math.min((now - last) / 1000, 0.05) : 0.016; last = now;
    var walking = false, arrived = [];
    Object.keys(walkers).forEach(function (id) {
      var w = walkers[id], reach = 34 * dt;
      while (w.way.length && reach > 0) {
        var dx = w.way[0][0] - w.at[0], dy = w.way[0][1] - w.at[1], dist = Math.hypot(dx, dy);
        if (dist <= reach) { w.at = w.way.shift(); reach -= dist; w.walked += dist; }
        else { w.at = [w.at[0] + dx * reach / dist, w.at[1] + dy * reach / dist]; w.walked += reach; w.facing = dy >= -Math.abs(dx) / 2; reach = 0; }
      }
      if (w.way.length) walking = true;
      else { w.facing = true; if (w.then) arrived.push(w.then); w.then = null; }
    });
    draw();
    running = walking && visible;
    if (running) requestAnimationFrame(tick);
    arrived.forEach(function (f) { f(); });
  }
  function draw() {
    g.setTransform(1, 0, 0, 1, 0, 0); g.drawImage(back, 0, 0); g.setTransform(K, 0, 0, K, 0, 0);
    var order = IDS.map(function (id, i) { return { id: id, look: LOOKS[i], w: walkers[id] }; })
      .filter(function (o) { return o.w; }).sort(function (a, b) { return a.w.at[1] - b.w.at[1]; });
    order.forEach(function (o) { paintChar(g, o.w.at, o.look, o.w.way.length ? Math.floor(o.w.walked / 5) % 2 : 0, o.w.facing); });
    var now = activity();
    order.forEach(function (o) { if (!o.w.way.length) paintSign(o.w.at, o.id === 'you' ? now.sign : shown(o.id)); });
    g.font = '700 6px system-ui, "Segoe UI", Tahoma, sans-serif'; g.textAlign = 'center'; g.textBaseline = 'middle';
    order.forEach(function (o) {
      var name = o.id === 'you' ? L(o.id) + ' · ' + now.text : L(o.id), wide = g.measureText(name).width + 5;
      var cx = Math.min(W - 3 - wide / 2, Math.max(3 + wide / 2, o.w.at[0]));
      g.fillStyle = 'rgba(0,0,0,.65)'; g.fillRect(cx - wide / 2, o.w.at[1] + 9, wide, 8);
      g.fillStyle = '#fff'; g.fillText(name, cx, o.w.at[1] + 13.3);
    });
  }
  function visit(spot, view) {
    var me = walkers.you;
    if (me) send(me, spot, function () { open(view); }); else open(view);
  }
  canvas.addEventListener('click', function (e) {
    var r = canvas.getBoundingClientRect(), at = [(e.clientX - r.left) / r.width * W, (e.clientY - r.top) / r.height * H];
    var inside = function (a) { return at[0] >= a[0] && at[0] <= a[0] + a[2] && at[1] >= a[1] && at[1] <= a[1] + a[3]; };
    if (inside(FRIDGE)) visit(FRIDGE_FRONT, 'fridge');
    else if (inside(BOARD)) visit(BOARD_FRONT, 'tasks');
    else if (inside(TABLE)) visit(TABLE_FRONT, 'games');
    else if (walkers.you) send(walkers.you, clampFloor(at));
  });

  /* ---------- the panel ---------- */
  var panel = $('#roomPanel'), live = $('#roomLive');
  function el(tag, cls, text) { var n = document.createElement(tag); if (cls) n.className = cls; if (text != null) n.textContent = text; return n; }
  function button(label, cls, fn, key) {
    var b = el('button', cls, label); b.type = 'button'; b.addEventListener('click', fn);
    if (key) b.setAttribute('data-k', key);
    return b;
  }
  function row(cls, kids) { var d = el('div', cls); kids.forEach(function (k) { if (k) d.appendChild(k); }); return d; }
  function say(key, args) { live.textContent = L(key, args); }
  function open(view) { state.view = view; state.pick = null; render(); walkTo(view); draw(); panel.focus({ preventScroll: true }); }

  function render() {
    var focused = document.activeElement && panel.contains(document.activeElement) ? document.activeElement.getAttribute('data-k') : null;
    panel.textContent = '';
    var now = activity();
    panel.appendChild(el('p', 'room-now', L('you_are', { what: now.text })));
    if (G.has(state.view)) gameView(); else ({ fridge: fridgeView, tasks: tasksView, alarm: alarmView }[state.view] || homeView)();
    if (focused) { var f = panel.querySelector('[data-k="' + focused + '"]'); (f && !f.disabled ? f : panel).focus({ preventScroll: true }); }
    canvas.setAttribute('aria-label', L('roomPicture'));
    canvas.parentNode.classList.toggle('alarm', !!(state.alarm && state.alarm.open));
    $('#roomHint').textContent = L('hint');
    $('#roomReset').textContent = L('reset');
    draw();
  }
  function gameView() {
    if (state.view === 'games') backButton();
    G.render(state.view, {
      panel: panel, el: el, button: button, pix: pix, later: later, render: render, open: open,
      status: function (text) { panel.appendChild(el('p', 'room-status', text)); if (live.textContent !== text) live.textContent = text; },
      item: function () { return state.item || L('juice'); },
      face: function (i) {
        var c = document.createElement('canvas'); c.width = 52; c.height = 84; c.className = 'pix face'; c.setAttribute('aria-hidden', 'true');
        var f = c.getContext('2d'); f.scale(4, 4); paintChar(f, [6.5, 14.5], LOOKS[[1, 2, 0][i]], 0, true);
        return c;
      },
      solved: function () { state.alarm = null; place(); },
      reopen: function () { state.alarm = { open: true }; place(); }
    });
  }
  function title(text) { panel.appendChild(el('h3', 'room-h', text)); }
  function backButton() { panel.appendChild(button((isAr() ? '→ ' : '← ') + L('close'), 'room-back', function () { open(null); }, 'back')); }

  function homeView() {
    var open_ = !!(state.alarm && state.alarm.open);
    var raise = button('', 'room-alarm', function () { open(open_ ? 'imposter' : 'alarm'); }, 'raise');
    raise.appendChild(pix('siren', 36));
    raise.appendChild(row('', [el('b', '', open_ ? G.L('imposter') : L('alarmButton')), el('span', '', open_ ? G.L('imposter_sub') : L('alarmButtonHint'))]));
    panel.appendChild(raise);
    var games = button('', 'room-card', function () { open('games'); }, 'games-card');
    games.appendChild(pix('crown', 32));
    games.appendChild(row('', [el('b', '', G.L('games')), el('span', '', G.L('games_sub'))]));
    panel.appendChild(games);
    [['fridge', 'f_milk', 'fridgeTitle', L('count', { n: state.fridge.length })],
      ['tasks', 'pin', 'tasksTitle', L('tasksSummary', { open: state.tasks.filter(function (t) { return t.status === 'open'; }).length,
        check: state.tasks.filter(function (t) { return t.status === 'checking' && t.who !== 'you' && !t.voted; }).length })]
    ].forEach(function (c) {
      var card = button('', 'room-card', function () { open(c[0]); }, c[0]);
      card.appendChild(pix(c[1], 32));
      card.appendChild(row('', [el('b', '', L(c[2])), el('span', '', c[3])]));
      panel.appendChild(card);
    });
    title(L('roomStatusHeading'));
    var chips = el('div', 'room-chips');
    STATUSES.forEach(function (s) {
      var key = 'roomStatus' + s.charAt(0).toUpperCase() + s.slice(1);
      var b = button(L(key), 'room-chip', function () { state.status.you = s; place(); render(); say(key); }, 's-' + s);
      b.setAttribute('aria-pressed', state.status.you === s ? 'true' : 'false');
      chips.appendChild(b);
    });
    panel.appendChild(chips);
  }

  function fridgeView() {
    backButton(); title(L('fridgeTitle'));
    var shelves = [['fridgeForEveryone', function (i) { return i.shared; }], ['fridgeYours', function (i) { return !i.shared && i.owner === 'you'; }],
      ['fridgeTheirs', function (i) { return !i.shared && i.owner !== 'you'; }]];
    var box = el('div', 'fridge-box');
    shelves.forEach(function (s) {
      var items = state.fridge.filter(s[1]);
      if (!items.length) return;
      box.appendChild(el('h4', '', L(s[0])));
      var shelf = el('div', 'shelf');
      items.forEach(function (it) {
        var b = button('', 'food', function () { state.pick = state.pick === it.id ? null : it.id; render(); }, 'i' + it.id);
        b.setAttribute('aria-pressed', state.pick === it.id ? 'true' : 'false');
        b.appendChild(pix(foodArt(itemName(it)), 48)); b.appendChild(el('span', '', itemName(it)));
        shelf.appendChild(b);
      });
      box.appendChild(shelf);
    });
    if (!state.fridge.length) box.appendChild(el('p', '', L('fridgeEmpty')));
    panel.appendChild(box);
    var it = state.fridge.filter(function (i) { return i.id === state.pick; })[0];
    if (it) {
      var drop = function () { state.fridge = state.fridge.filter(function (i) { return i !== it; }); state.pick = null; render(); };
      var mine = it.owner === 'you';
      var note = mine ? (it.shared ? L('fridgeFromYou') : L('fridgeYours')) : (it.shared ? L('fridgeFrom', { name: L(it.owner) }) : L('fridgeOwnedBy', { name: L(it.owner) }));
      panel.appendChild(row('room-actions', [el('b', '', itemName(it) + ' · ' + note),
        mine ? button(it.shared ? L('fridgeKeep') : L('fridgeShare'), 'room-btn', function () { it.shared = !it.shared; render(); }, 'share') : null,
        mine ? button(L('fridgeTakeOut'), 'room-btn', drop, 'out') : null,
        it.shared ? button(L('fridgeUsedUp'), 'room-btn', drop, 'used') : null]));
    }
    var form = el('form', 'room-form'), input = el('input'), check = el('input'), lab = el('label', 'room-check');
    input.type = 'text'; input.maxLength = 30; input.placeholder = L('fridgeAddHint'); input.setAttribute('aria-label', L('fridgeAddHint'));
    input.setAttribute('data-k', 'food-name');
    check.type = 'checkbox'; lab.appendChild(check); lab.appendChild(el('span', '', L('fridgeForEveryone')));
    var add = el('button', 'room-btn main', L('fridgeAdd')); add.type = 'submit'; add.setAttribute('data-k', 'add');
    form.appendChild(input); form.appendChild(lab); form.appendChild(add);
    form.addEventListener('submit', function (e) {
      e.preventDefault();
      var name = input.value.trim();
      if (!name || state.fridge.length >= 20) return;
      state.fridge.push({ id: ++state.next, name: name, owner: 'you', shared: check.checked }); render();
    });
    panel.appendChild(form);
  }

  var POINTS = { 1: 5, 2: 10, 3: 15 };
  function finish(task) {
    var won = POINTS[task.effort];
    if (task.who === 'you') { won = Math.max(0, Math.min(won, 40 - state.today)); state.today += won; }
    state.points[task.who] += won;
    state.tasks = state.tasks.filter(function (t) { return t !== task; });
    state.done = [{ task: task, who: task.who, points: won }].concat(state.done).slice(0, 5);
    render(); say('tasksDoneBy', { task: taskName(task), name: L(task.who), points: won });
  }
  function tasksView() {
    backButton(); title(L('tasksTitle'));
    var top = Math.max.apply(null, IDS.map(function (id) { return state.points[id]; }));
    var scores = el('div', 'scores');
    IDS.forEach(function (id) {
      var crown = el('span', 'crown'); if (state.points[id] === top) crown.appendChild(pix('crown', 24));
      scores.appendChild(row('score', [crown, el('b', '', L(id)), el('span', '', L('pts', { points: state.points[id] }))]));
    });
    panel.appendChild(scores);
    var cork = el('div', 'cork');
    if (!state.tasks.length) cork.appendChild(el('p', 'pin-note', L('tasksEmpty')));
    state.tasks.forEach(function (t) {
      var says = null, actions = [];
      var act = function (key, label, fn, main) { actions.push(button(label, 'room-btn' + (main ? ' main' : ''), fn, key + t.id)); };
      if (t.status === 'open') {
        act('take', L('tasksTake'), function () { t.status = 'taken'; t.who = 'you'; state.status.you = 'cleaning'; render(); }, true);
        if (t.by === 'you') act('rm', L('tasksRemove'), function () { state.tasks = state.tasks.filter(function (x) { return x !== t; }); render(); });
      } else if (t.status === 'taken') {
        says = t.who === 'you' ? L('tasksYours') : L('tasksTakenBy', { name: L(t.who) });
        if (t.who === 'you') {
          act('done', L('tasksDone'), function () {
            t.status = 'checking'; t.yes = 0; state.status.you = 'home'; render();
            later(1200, function () { if (state.tasks.indexOf(t) < 0) return; t.yes = 1; render(); });
            later(2400, function () { if (state.tasks.indexOf(t) < 0) return; finish(t); });
          }, true);
          act('drop', L('tasksDrop'), function () { t.status = 'open'; t.who = ''; state.status.you = 'home'; render(); });
        }
      } else {
        says = t.who === 'you' ? L('tasksChecking') : (t.voted ? L('tasksVoted') : L('tasksCheck', { name: L(t.who) }));
        if (t.who !== 'you' && !t.voted) {
          act('yes', L('tasksYes'), function () {
            t.voted = true; t.yes = 1; render();
            later(1400, function () { if (state.tasks.indexOf(t) >= 0) finish(t); });
          }, true);
          act('no', L('tasksNo'), function () { t.status = 'taken'; t.voted = false; render(); });
        }
      }
      var stars = el('span', 'stars');
      for (var i = 0; i < t.effort; i++) stars.appendChild(pix('star', 14));
      stars.appendChild(el('span', '', ' ' + L('pts', { points: POINTS[t.effort] })));
      var text = row('note-text', [el('b', '', taskName(t)), stars, says ? el('span', '', says) : null,
        t.status === 'checking' ? el('small', '', L('tasksCount', { yes: t.yes, need: 2 })) : null]);
      cork.appendChild(row('pin-note ' + t.status, [row('note-top', [pix(taskArt(taskName(t)), 40), text]), actions.length ? row('room-actions', actions) : null]));
    });
    panel.appendChild(cork);
    var form = el('form', 'room-form'), input = el('input'), sel = el('select');
    input.type = 'text'; input.maxLength = 40; input.placeholder = L('tasksNameHint'); input.setAttribute('aria-label', L('tasksNameHint'));
    input.setAttribute('data-k', 'task-name');
    ['tasksEasy', 'tasksMedium', 'tasksHard'].forEach(function (k, i) {
      var o = el('option', '', L(k) + ' · ' + L('pts', { points: POINTS[i + 1] })); o.value = i + 1; sel.appendChild(o);
    });
    sel.setAttribute('aria-label', L('tasksNew')); sel.value = state.effort;
    sel.addEventListener('change', function () { state.effort = +sel.value; });
    var pin = el('button', 'room-btn main', L('tasksPin')); pin.type = 'submit'; pin.setAttribute('data-k', 'pin');
    var ideas = el('div', 'room-chips');
    ['tasksFloor', 'tasksWater'].forEach(function (k) { ideas.appendChild(button(L(k), 'room-chip', function () { input.value = L(k); input.focus(); }, k)); });
    form.appendChild(ideas); form.appendChild(input); form.appendChild(sel); form.appendChild(pin);
    form.addEventListener('submit', function (e) {
      e.preventDefault();
      var name = input.value.trim();
      if (!name || state.tasks.length >= 8) return;
      state.tasks.push({ id: ++state.next, name: name, effort: state.effort, status: 'open', who: '', by: 'you' }); render();
    });
    panel.appendChild(form);
    state.done.forEach(function (d) { panel.appendChild(el('p', 'room-small', L('tasksDoneBy', { task: taskName(d.task), name: L(d.who), points: d.points }))); });
    panel.appendChild(el('p', 'room-small', L('tasksLimit')));
  }

  function alarmView() {
    backButton();
    title(L('alarmWhatMissing'));
    var form = el('form', 'room-form'), input = el('input');
    input.type = 'text'; input.maxLength = 30; input.placeholder = L('alarmItemHint'); input.setAttribute('aria-label', L('alarmItemHint'));
    input.value = L('juice'); input.setAttribute('data-k', 'missing');
    var go = el('button', 'room-btn danger', L('alarmRaise')); go.type = 'submit'; go.setAttribute('data-k', 'raise-go');
    form.appendChild(input); form.appendChild(go);
    form.addEventListener('submit', function (e) {
      e.preventDefault();
      var item = input.value.trim();
      if (!item) return;
      state.item = item; state.alarm = { open: true }; G.newCase(); place(); open('imposter'); say('alarmShout');
    });
    panel.appendChild(form);
  }

  /* ---------- life in the flat, while it is on screen ---------- */
  var WANDER = ['home', 'studying', 'cooking', 'cleaning', 'sleeping'], beat = null;
  function wander() {
    if (state.alarm && state.alarm.open) return;
    var id = Math.random() < 0.5 ? 'omar' : 'karim';
    state.status[id] = WANDER[Math.floor(Math.random() * WANDER.length)];
    place(); run();
  }
  function seen(on) {
    visible = on;
    clearInterval(beat);
    if (!on) { running = false; return; }
    if (!still) beat = setInterval(wander, 4500);
    draw(); run();
  }
  if ('IntersectionObserver' in window) new IntersectionObserver(function (es) { seen(es[0].isIntersecting); }).observe(canvas);
  else seen(true);

  $('#roomReset').addEventListener('click', fresh);
  document.addEventListener('langchange', function () { render(); draw(); live.textContent = ''; });
  fresh();
})();
