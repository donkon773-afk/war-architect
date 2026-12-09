"""Radio dispatcher: free text -> reply + actions -> relay rows. Safe while the game runs: nothing is written to the
transport or to the hub's command file (enqueue is captured). Part 1 is offline; part 2 (--live-model) asks the real
dispatcher model to interpret indirect phrasing."""
import importlib.util, io, json, sys
from pathlib import Path

sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8', errors='replace')
HUB = Path.home() / 'Desktop' / 'BlackFoxGroup AI'
sys.path.insert(0, str(HUB))


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


ai = load('arma3_ai_radio_test', HUB / 'arma3_ai.py')
relay = load('relay_radio_test', HUB / 'arma3_mod' / 'relay.py')
sent = []
ai.enqueue_commands = lambda cmds, source: sent.append(cmds)
ai.state_is_fresh = lambda *a: True
ai.append_log = lambda row: None
cfg = ai.load_config()
state = {'session': '1_1', 'world_size': 40960, 'events': [[62, 71], [0.41, 0.59]]}


def row(text, known=None, serial=7):
    return {'id': serial, 'text': text, 'pos': [14000, 16000, 0], 'grid': '140160', 'vehicle': 'B_Soldier_SL_F',
            'sitrep': 'ближайший район: Перт (наш, 850 м), идёт бой; ресурс штаба: 400; огневая поддержка: готова',
            'known': known if known is not None else [['БМП-2', 14300, 16400], ['Стрелок', 14050, 16120]], 'time': 100, 'dir': 40, 'squad': [5, True]}


def run(reply, r):
    sent.clear()
    ai.call_model = lambda *a, **k: reply
    ai._radio_reply(cfg, state, r)
    return sent[0]


# --- part 1: offline ---------------------------------------------------------------------------
t = ai._radio_targets(row('x'))
assert t[0][0] == 'K1' and t[0][4] == 500 and t[0][5] == 37, t

c = run('{"say":"Артиллерия по БМП, ждите.","actions":[{"do":"support","kind":"artillery","target":"K1"},{"do":"squad","order":"prone"}]}', row('накройте бэху'))
assert c[0]['action'] == 'message' and c[0]['channel'] == 'hq' and 'Артиллерия' in c[0]['text']
assert c[1] == {'action': 'radio', 'call': 7, 'do': 'support', 'kind': 'artillery', 'pos': [14300, 16400]}, c[1]
assert c[2]['do'] == 'squad' and c[2]['kind'] == 'prone' and c[2]['pos'] == [14000, 16000]
rows = [relay.command(x, set(), set()) for x in c]
assert rows[1] == ['radio', '7', ['support', 'artillery', 14300, 16400]] and rows[2][2][:2] == ['squad', 'prone'], rows
wire = relay.sqf(['s', [['id1'] + rows[1]]])
assert wire == '["s",[["id1","radio","7",["support","artillery",14300,16400]]]]', wire

# bearing + distance; second fire mission in one call is dropped
c = run('{"say":"ok","actions":[{"do":"support","kind":"mortar","bearing":90,"distance":600},{"do":"support","kind":"mlrs","target":"K1"}]}', row('миномёты на восток 600'))
assert len(c) == 2 and c[1]['pos'] == [14600, 16000], c
# no place, fire on the caller, unknown kinds: all dropped
c = run('{"say":"уточните цель","actions":[{"do":"support","kind":"artillery"},{"do":"support","kind":"nuke","target":"K1"},{"do":"support","kind":"mortar","pos":[14010,16010]},{"do":"squad","order":"dance"},{"do":"squad","order":"move"}]}', row('огня!'))
assert len(c) == 1, c
c = run('{"say":"огонь на вас","actions":[{"do":"support","kind":"mortar","pos":[14010,16010]}]}', row('вызываю огонь на себя'))
assert len(c) == 2
# ally without a place goes to the caller; plain text answers still work; old game build (names only) gives no targets
c = run('{"say":"Отряд идёт к вам.","actions":[{"do":"ally","order":"move"}]}', row('пусть соседи подтянутся'))
assert c[1]['do'] == 'ally' and c[1]['pos'] == [14000, 16000]
c = run('Штаб на связи, противник в двух километрах.', row('обстановка?'))
assert len(c) == 1 and c[0]['text'].startswith('Штаб на связи')
c = run('{"say":"ok","actions":[{"do":"support","kind":"mortar","target":"K1"}]}', row('огня', known=['O_APC_F']))
assert len(c) == 1
# the relay refuses malformed rows
assert relay.command({'action': 'radio', 'call': 7, 'do': 'support', 'kind': 'mortar', 'pos': [1, -5]}, set(), set()) is None
assert relay.command({'action': 'radio', 'call': '7', 'do': 'support', 'kind': 'mortar', 'pos': [1, 5]}, set(), set()) is None
assert relay.command({'action': 'radio', 'call': 7, 'do': 'squad', 'kind': 'mortar', 'pos': [1, 5]}, set(), set()) is None
print('PASS offline: targets, action resolution, safety drops, relay rows')

# --- part 2: the real model on indirect wording --------------------------------------------------
if '--live-model' in sys.argv:
    real = load('arma3_ai_radio_live', HUB / 'arma3_ai.py')
    ai.call_model = real.call_model
    cases = [
        ('накройте их чем-нибудь тяжёлым, там бэха стоит', lambda a: any(x['do'] == 'support' for x in a)),
        ('пацаны за мной не отставать', lambda a: any(x['do'] == 'squad' and x['kind'] == 'follow' for x in a)),
        ('хватит палить, себя выдадим', lambda a: any(x['do'] == 'squad' and x['kind'] == 'holdfire' for x in a)),
        ('пусть соседи подтянутся ко мне, одному не вытянуть', lambda a: any(x['do'] == 'ally' for x in a)),
        ('что у нас по огневой поддержке сейчас?', lambda a: not a),
        ('дайте миномёты метров на четыреста прямо передо мной', lambda a: any(x['do'] == 'support' and x['kind'] == 'mortar' for x in a)),
    ]
    ok = 0
    import time
    for text, check in cases:
        sent.clear()
        t0 = time.time()
        ai._radio_reply(cfg, state, row(text))
        acts = [x for x in sent[0] if x['action'] == 'radio']
        good = check(acts)
        ok += good
        print('%s | %.0f s | %s\n    штаб: %s\n    действия: %s' % ('OK  ' if good else 'MISS', time.time() - t0, text, sent[0][0]['text'], [[x['do'], x['kind'], x['pos']] for x in acts]))
    print('live model: %d of %d phrases interpreted as expected' % (ok, len(cases)))
    assert ok >= len(cases) - 1, 'the dispatcher model misreads indirect commands'
