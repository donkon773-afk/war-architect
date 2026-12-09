import importlib.util, tempfile, json, time, os
from pathlib import Path
h=Path.home()/'Desktop/BlackFoxGroup AI/arma3_ai.py';s=importlib.util.spec_from_file_location('hub_arma_test',h);hub=importlib.util.module_from_spec(s);s.loader.exec_module(hub)
r=importlib.util.spec_from_file_location('relay','bridge/acw-blackfox/relay.py');m=importlib.util.module_from_spec(r);r.loader.exec_module(m)
with tempfile.TemporaryDirectory() as d:
 p=Path(d);hub.ARMA_DIR=str(p/'hub');hub.DATA_DIR=str(p);hub.COMMANDS_PATH=str(p/'hub/commands.jsonl');hub.LOG_PATH=str(p/'hub/log.jsonl');m.ARMA_DIR=p/'hub';m.COMMANDS_PATH=p/'hub/commands.jsonl';m.STATE_PATH=p/'hub/state.json';m.CURSOR_PATH=p/'hub/cursor.json';m.TRANSPORT=p/'transport';m.TRANSPORT.mkdir()
 state=[2,'1234_5678','australia',10,'EAST',[['G_1',[1,2,0],'AWARE','RED',3,'O_Soldier_F']],[],[],[]];(m.TRANSPORT/'state.sqfdata').write_text(m.sqf(state));relay=m.Relay();assert relay.step()
 row=hub.validate_command({'action':'move','group':'G_1','pos':[100,200,0]});assert row;hub.enqueue_commands([row],'tactical');assert relay.step();wire=m.parse_sqf((m.TRANSPORT/'commands.sqfdata').read_text());assert wire[1][0][1:] == ['move','G_1',[100,200,0]]
 state[-1]=[[wire[1][0][0],True]];(m.TRANSPORT/'state.sqfdata').write_text(m.sqf(state));assert relay.step();assert not m.parse_sqf((m.TRANSPORT/'commands.sqfdata').read_text())[1];assert json.loads(m.STATE_PATH.read_text())['acks'][0]['ok'];print('PASS BlackFox hub enqueue -> relay -> game frame -> acknowledged hub state')
