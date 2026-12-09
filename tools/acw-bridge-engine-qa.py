import importlib.util,os,time,json
from pathlib import Path
root=Path(__file__).resolve().parent.parent
os.environ['BF_ARMA_ROOT']=str(root/'dist/acw-bridge/qa-hub');os.environ['BF_ARMA_CHANNEL']='qa'
s=importlib.util.spec_from_file_location('relay',root/'bridge/acw-blackfox/relay.py');m=importlib.util.module_from_spec(s);s.loader.exec_module(m)
m.ARMA_DIR.mkdir(parents=True,exist_ok=True);r=m.Relay();sent=set();start=time.time()
while time.time()-start<420:
 try:
  active=r.step()
  if active and (m.TRANSPORT/'state.sqfdata').stat().st_mtime>=start and m.STATE_PATH.exists():
   state=json.loads(m.STATE_PATH.read_text('utf-8'))
   if time.time()-state.get('updated',0)<10 and state.get('session')!='123_456':
    for g in state.get('units',[]):
     if g['group']=='G_QATEST' and state['session'] not in sent:
      pos=g['pos'];pos[0]+=100
      with m.COMMANDS_PATH.open('a',encoding='utf-8') as f:f.write(json.dumps({'action':'move','group':'G_QATEST','pos':pos,'source':'tactical','ts':time.time()})+'\n')
      sent.add(state['session']);print('Sent engine QA movement command',flush=True)
    if state.get('session') in sent and state.get('acks') and any(a['ok'] for a in state['acks']):
     print('PASS real engine command ACK',flush=True);break
 except (OSError,ValueError,KeyError):pass
 time.sleep(1)
else:raise SystemExit('Engine bridge ACK timeout')
