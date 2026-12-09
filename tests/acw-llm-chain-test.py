"""Real LLM chain without the game: fake game state -> DLL -> relay -> hub module -> models -> commands -> DLL frame.
Uses the hub's real model configuration (one call per enabled level). Run only while Arma is closed."""
import ctypes, importlib.util, json, os, subprocess, sys, time
from pathlib import Path

HUB = Path.home() / 'Desktop' / 'BlackFoxGroup AI'
ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location('arma3_ai', HUB / 'arma3_ai.py')
hub = importlib.util.module_from_spec(spec); spec.loader.exec_module(hub)
spec = importlib.util.spec_from_file_location('relay', HUB / 'arma3_mod' / 'relay.py')
relay_mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(relay_mod)

lib = ctypes.WinDLL(str(ROOT / 'bridge' / 'acw-blackfox' / 'BFBridge_x64.dll'))
def call(text):
    out = ctypes.create_string_buffer(16384); lib.RVExtension(out, len(out), text.encode('utf-8')); return out.value.decode('utf-8')

assert call('version|live') == '2'
session = '%d_%d' % (int(time.time()), 424242)
groups = [['G_1', [14250, 16900, 0], 'AWARE', 'YELLOW', 8, 'O_Soldier_SL_F'], ['G_2', [14900, 17400, 0], 'SAFE', 'YELLOW', 6, 'O_APC_Wheeled_02_rcws_v2_F'],
          ['G_3', [13600, 16200, 0], 'COMBAT', 'RED', 5, 'O_Soldier_TL_F'], ['G_4', [16100, 18050, 0], 'SAFE', 'GREEN', 3, 'O_MBT_02_cannon_F']]
contacts = [['T_2_5', [14020, 16480, 0], 'B_Soldier_SL_F'], ['T_2_9', [13950, 16510, 0], 'B_MRAP_01_hmg_F']]
acks = []
def push():
    assert call('state|live|' + relay_mod.sqf([2, session, 'australia', round(time.time() % 10000), 'EAST', groups, contacts, [[62, 71], [0.41, 0.59]], acks])) == 'OK'

relay = subprocess.Popen([sys.executable, str(HUB / 'arma3_mod' / 'relay.py')], cwd=str(HUB), stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
try:
    push(); deadline = time.time() + 15
    while time.time() < deadline and not (hub.state_is_fresh() and hub.load_state().get('session') == session): push(); time.sleep(1)
    assert hub.state_is_fresh(), 'relay did not publish hub state'
    state = hub.load_state(); assert state['session'] == session and len(state['contacts']) == 2
    real_load = hub.load_config
    hub.load_config = lambda: dict(real_load(), enabled=True)   # in-memory only; the saved config is untouched
    stop = [False]
    import threading
    def pump():
        while not stop[0]: push(); time.sleep(2)
    threading.Thread(target=pump, daemon=True).start()
    started = time.time(); results = hub.tick_once(wait=True, force=True)
    print('tick seconds', round(time.time() - started, 1))
    total = 0
    for lv, r in results.items():
        print(lv, 'ok' if r.get('ok') else 'ERROR ' + str(r.get('error')), 'commands=%s' % r.get('commands'))
        total += r.get('commands') or 0
    assert total > 0, 'models returned no valid commands'
    frame = []; deadline = time.time() + 12
    while time.time() < deadline and not frame:
        raw = call('poll|live'); frame = relay_mod.parse_sqf(raw)[1] if raw not in ('[]', 'ERROR', '') else []; time.sleep(1)
    assert frame, 'no command frame reached the game side'
    for row in frame[:12]: print('GAME FRAME', row[1:])
    acks = [[row[0], True] for row in frame]; push(); time.sleep(4)
    assert all(a['ok'] for a in hub.load_state()['acks']) and hub.load_state()['acks'], 'ack not visible to hub'
    print('PASS real models -> hub -> relay -> game frame -> ack (%d commands, %d in first frame)' % (total, len(frame)))
finally:
    try: stop[0] = True
    except NameError: pass
    relay.terminate()
    for f in ('state.sqfdata', 'commands.sqfdata'):
        try: (relay_mod.TRANSPORT / f).unlink()
        except OSError: pass
    try: Path(hub.COMMANDS_PATH).unlink()
    except OSError: pass
