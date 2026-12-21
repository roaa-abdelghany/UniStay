# Generates website/js/room-data.js from the Flutter app's sources, so art and wording match the app.
import json, re, io
import os
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..') + '/'

def read(p):
    return io.open(root + p, encoding='utf8').read()

food = read('apps/student_mobile/lib/home_game/pixel_food.dart')
tasks = read('apps/student_mobile/lib/home_game/pixel_tasks.dart')

def rows(block):
    return re.findall(r"'([^']{16})'", block)

colors = {k: '#' + v[2:] for k, v in re.findall(r"'(\w)': 0x([0-9A-F]{8})", food.split('pixelColors')[1].split('};')[0])}

art = {}
for src, prefix in ((food, 'Food'), (tasks, 'TaskKind')):
    for name, block in re.findall(prefix + r"\.(\w+): \[(.*?)\]", src, re.S):
        r = rows(block)
        if len(r) == 16:
            art[('f_' if prefix == 'Food' else 't_') + name] = r
for src, name in ((food, 'sirenArt'), (tasks, 'pinArt'), (tasks, 'starArt'), (tasks, 'crownArt')):
    art[name[:-3]] = rows(src.split('const %s = [' % name)[1].split('];')[0])

keys = r'^(room|fridge|alarm|tasks)'
def strings(lang):
    d = json.loads(read('packages/unistay_core/lib/src/l10n/app_%s.arb' % lang))
    return {k: v for k, v in d.items() if re.match(keys, k) and not k.startswith('@') and ', plural' not in v}

out = ('// Generated from the UniStay app sources (pixel_food.dart, pixel_tasks.dart, app_en/ar.arb). Do not edit by hand.\n'
       'window.ROOM_DATA = ' + json.dumps({'colors': colors, 'art': art, 'en': strings('en'), 'ar': strings('ar')},
                                          ensure_ascii=False, separators=(',', ':')) + ';\n')
io.open(root + 'website/js/room-data.js', 'w', encoding='utf8', newline='\n').write(out)
print(len(colors), len(art), sorted(art), len(strings('en')), len(strings('ar')))
