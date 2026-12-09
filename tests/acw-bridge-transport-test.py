import importlib.util, tempfile, os, json, time, ctypes
from pathlib import Path
s=importlib.util.spec_from_file_location('relay','bridge/acw-blackfox/relay.py');m=importlib.util.module_from_spec(s);s.loader.exec_module(m)
with tempfile.TemporaryDirectory() as d:
 m.ARMA_DIR=Path(d);m.COMMANDS_PATH=Path(d)/'commands.jsonl';m.STATE_PATH=Path(d)/'state.json';m.CURSOR_PATH=Path(d)/'cursor.json'
 lib=ctypes.WinDLL(str(Path('bridge/acw-blackfox/BFBridge_x64.dll').resolve()));fn=lib.RVExtension
 def call(text):
  out=ctypes.create_string_buffer(16384);fn(out,len(out),text.encode());return out.value.decode()
 assert call('version|qa')=='2'
 m.TRANSPORT=Path(os.environ['USERPROFILE'])/'.blackfox/arma-bridge/qa'
 data=[2,'123_456','australia',10,'EAST',[['G_1',[1,2,3],'AWARE','RED',2,'O_Soldier_F']],[],[],[]]
 assert call('state|qa|'+m.sqf(data))=='OK'
 for bad in ['[];call evil','[NaN]','[1e999]','[nil]']:
  try:m.parse_sqf(bad);raise AssertionError(bad)
  except ValueError:pass
 assert m.parse_sqf(m.sqf(['кавычки "да"',[],[True,1.5]]))==['кавычки "да"',[],[True,1.5]]
 m.COMMANDS_PATH.write_text(json.dumps({'action':'move','group':'G_1','pos':[123,456,0],'ts':time.time()})+'\n',encoding='utf-8')
 relay=m.Relay();assert relay.step();packet=m.parse_sqf(call('poll|qa'));assert packet[1][0][1:] == ['move','G_1',[123,456,0]]
 cid=packet[1][0][0];data[-1]=[[cid,True]];assert call('state|qa|'+m.sqf(data))=='OK';assert relay.step();assert m.parse_sqf(call('poll|qa'))[1]==[]
 assert json.loads(m.STATE_PATH.read_text('utf-8'))['acks'][0]['ok']
 assert m.command({'action':'move','group':'G_1','pos':[float('nan'),0,0]}, {'G_1'},set()) is None
 print('PASS: native DLL -> relay -> command frame -> ACK, Unicode, malformed input, duplicate suppression')
