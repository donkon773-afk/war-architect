"""Live hub check without the game: a fake mission pushes state with a player's radio call through the real DLL;
the RUNNING hub must autostart, answer through its dispatcher model and deliver an HQ message frame.
Run only while Arma is closed (uses the live channel)."""
import ctypes, importlib.util, json, sys, time
from pathlib import Path

HUB = Path.home() / 'Desktop' / 'BlackFoxGroup AI'
ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location('relay', HUB / 'arma3_mod' / 'relay.py')
relay_mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(relay_mod)
lib = ctypes.WinDLL(str(ROOT / 'bridge' / 'acw-blackfox' / 'BFBridge_x64.dll'))
def call(text):
    out = ctypes.create_string_buffer(16384); lib.RVExtension(out, len(out), text.encode('utf-8')); return out.value.decode('utf-8')

session = '%d_%d' % (int(time.time()), 515151)
t0 = time.time()
groups = [['G_1', [14250, 16900, 0], 'AWARE', 'YELLOW', 8, 'O_Soldier_SL_F'], ['G_2', [14900, 17400, 0], 'SAFE', 'YELLOW', 6, 'O_APC_Wheeled_02_rcws_v2_F']]
contacts = [['T_2_5', [14020, 16480, 0], 'B_Soldier_SL_F']]
radio = [[1, 'Штаб, контакт с противником, веду бой. Что по противнику рядом?', [14020, 16480, 0], '140164', 'B_MRAP_01_hmg_F',
          'ближайший район: Перт (наш, 850 м), идёт бой', ['O_APC_Wheeled_02_rcws_v2_F', 'O_Soldier_SL_F'], 100]]
acks, seen, got = [], set(), {'hq': None, 'orders': 0}
def push():
    sim = 100 + round(time.time() - t0)
    assert call('state|live|' + relay_mod.sqf([2, session, 'australia', sim, 'EAST', groups, contacts, [[62, 71], [0.41, 0.59]], acks, radio, 40960])) == 'OK'

deadline = time.time() + 150
while time.time() < deadline and not (got['hq'] and got['orders']):
    push()
    raw = call('poll|live')
    if raw not in ('[]', 'ERROR', ''):
        packet = relay_mod.parse_sqf(raw)
        if packet[0] == session:
            for row in packet[1]:
                if row[0] in seen: continue
                seen.add(row[0]); acks.append([row[0], True])
                if row[1] == 'message' and row[2] == 'hq':
                    got['hq'] = row[3]; print('HQ REPLY after %.0f s: %s' % (time.time() - t0, row[3]))
                elif row[1] != 'message':
                    got['orders'] += 1; print('ORDER after %.0f s: %s' % (time.time() - t0, row[1:]))
    time.sleep(1)
for f in ('state.sqfdata', 'commands.sqfdata'):
    try: (relay_mod.TRANSPORT / f).unlink()
    except OSError: pass
assert got['hq'], 'the running hub did not answer the radio call'
assert got['orders'], 'the running hub issued no group orders'
print('PASS running hub: autostart -> dispatcher radio reply + %d HQ orders delivered' % got['orders'])
