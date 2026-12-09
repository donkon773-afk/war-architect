/* MACS tab: native panel of the neighbouring Multi-Agent Combat Simulator (MACS, formerly
 * Jev-Luna Commander, folder JevLuna_Commander). War Architect reads the simulator's state through
 * /api/macs and edits what a scenario needs: who commands each side on each echelon, Overlord,
 * the bridges, mods, logs. Agents and keys stay in MACS itself (its full centre opens below on demand).
 * Ids keep the jevluna prefix: the launch modes, the operation toggles and the tests refer to them.
 * Loaded before workspace.js, which switches the panel like the other tabs. */
(() => {
  const tab=document.createElement('button');tab.type='button';tab.id='jevlunaTab';tab.textContent='MACS';
  tab.setAttribute('role','tab');tab.setAttribute('aria-controls','jevlunaPanel');tab.setAttribute('aria-selected','false');
  document.getElementById('operationsTab').after(tab);
  const style=document.createElement('style');style.id='macsPanelStyle';
  style.textContent=`
.workspace-shell[data-workspace-tab=jevluna]>main{overflow:auto!important;display:block!important}
#jevlunaPanel{display:flex;flex-direction:column;gap:14px}
.macs-hero{position:relative;overflow:hidden;display:flex;justify-content:space-between;align-items:center;gap:12px 20px;flex-wrap:wrap;padding:18px 20px;border:1px solid var(--border);border-radius:var(--wa-r-lg,14px);background:radial-gradient(120% 140% at 0% 0%,var(--wa-accent-soft),transparent 60%),var(--card);box-shadow:var(--wa-shadow)}
.macs-hero::after{content:"";position:absolute;inset:0;background:linear-gradient(115deg,transparent 30%,color-mix(in srgb,var(--accent) 14%,transparent) 50%,transparent 70%);transform:translateX(-100%);animation:macsSweep 6s ease-in-out infinite;pointer-events:none}
@keyframes macsSweep{0%,60%{transform:translateX(-100%)}100%{transform:translateX(100%)}}
.macs-hero h2{margin:2px 0 6px;font-family:var(--wa-display);font-size:22px;letter-spacing:.02em}
.macs-hero .eyebrow{font-size:11px;letter-spacing:.14em;text-transform:uppercase;color:var(--muted)}
.macs-hero .actions{display:flex;gap:8px;flex-wrap:wrap;margin:0;position:relative;z-index:1}
.jevluna-state{display:inline-flex;align-items:center;gap:8px;font-size:13px;padding:4px 10px;border-radius:999px;border:1px solid var(--border);background:var(--input)}
.jevluna-state::before{content:"";width:9px;height:9px;border-radius:50%;background:var(--muted)}
.jevluna-state[data-state=online]::before{background:var(--wa-ok,#45c27c);color:var(--wa-ok,#45c27c);animation:macsPulse 2s infinite}
.jevluna-state[data-state=pending]::before{background:var(--wa-warn,#e0b040);color:var(--wa-warn,#e0b040);animation:macsPulse 1s infinite}
.jevluna-state[data-state=offline]::before,.jevluna-state[data-state=other]::before{background:var(--wa-danger,#f26a62)}
@keyframes macsPulse{0%{box-shadow:0 0 0 0 color-mix(in srgb,currentColor 50%,transparent)}70%{box-shadow:0 0 0 8px transparent}100%{box-shadow:0 0 0 0 transparent}}
.macs-note{margin:0;color:var(--wa-text-2,var(--muted));font-size:13px}
.macs-issues{display:flex;flex-direction:column;gap:6px}
.macs-issues div{padding:8px 12px;border-radius:10px;border:1px solid color-mix(in srgb,var(--wa-warn,#e0b040) 50%,transparent);background:color-mix(in srgb,var(--wa-warn,#e0b040) 10%,transparent);font-size:13px}
.macs-grid{display:grid;grid-template-columns:minmax(0,2fr) minmax(260px,1fr);gap:14px}
@media (max-width:1100px){.macs-grid{grid-template-columns:1fr}}
.macs-card{border:1px solid var(--border);border-radius:var(--wa-r-lg,14px);background:var(--card);padding:14px 16px;animation:macsIn .35s ease both}
.macs-card h3{margin:0 0 10px;font-size:14px;letter-spacing:.06em;text-transform:uppercase;color:var(--muted)}
@keyframes macsIn{from{opacity:0;transform:translateY(6px)}to{opacity:1;transform:none}}
.macs-sides{width:100%;border-collapse:separate;border-spacing:6px}
.macs-sides th{font-size:12px;font-weight:600;text-align:left;color:var(--muted)}
.macs-sides th.side{text-align:center;font-size:13px;padding:6px;border-radius:8px}
.macs-sides th.side[data-side=WEST]{color:var(--wa-west,#6f9dff);background:color-mix(in srgb,var(--wa-west,#6f9dff) 12%,transparent)}
.macs-sides th.side[data-side=EAST]{color:var(--wa-east,#f26a62);background:color-mix(in srgb,var(--wa-east,#f26a62) 12%,transparent)}
.macs-sides th.side[data-side=GUER]{color:var(--wa-indep,#45c27c);background:color-mix(in srgb,var(--wa-indep,#45c27c) 12%,transparent)}
.macs-sides td select{width:100%;transition:border-color .2s,box-shadow .2s}
.macs-sides td select.changed{box-shadow:0 0 0 2px var(--accent)}
.macs-sides .echelon{display:inline-block;min-width:26px;margin-right:6px;padding:1px 6px;border-radius:6px;background:var(--wa-accent-soft);color:var(--accent);font-family:var(--wa-mono);font-size:11px;text-align:center}
.macs-procs{display:flex;flex-direction:column;gap:8px}
.macs-proc{display:grid;grid-template-columns:auto 1fr auto;align-items:center;gap:8px;padding:8px 10px;border-radius:10px;background:var(--input);border:1px solid var(--border)}
.macs-proc .dot{width:10px;height:10px;border-radius:50%;background:var(--wa-danger,#f26a62)}
.macs-proc[data-running=true] .dot{background:var(--wa-ok,#45c27c);color:var(--wa-ok,#45c27c);animation:macsPulse 2s infinite}
.macs-proc small{display:block;color:var(--muted);font-family:var(--wa-mono);font-size:11px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;max-width:420px}
.macs-proc .btns{display:flex;gap:4px}.macs-proc .btns button{padding:3px 8px;font-size:12px}
.macs-switch{display:flex;align-items:center;gap:8px;margin-top:10px;font-size:13px;cursor:pointer}
.macs-agents{display:flex;flex-wrap:wrap;gap:6px}
.macs-agent{display:inline-flex;flex-direction:column;padding:6px 10px;border-radius:10px;border:1px solid var(--border);background:var(--input);font-size:12px;transition:transform .15s}
.macs-agent:hover{transform:translateY(-2px)}
.macs-agent b{font-size:13px}.macs-agent span{color:var(--muted)}
.macs-agent[data-ready=false]{opacity:.6;border-style:dashed}
.macs-log-tabs{display:flex;gap:6px;margin-bottom:8px}
.macs-log-tabs button[aria-pressed=true]{background:var(--accent);color:var(--on-accent,#fff)}
.macs-log{height:240px;overflow:auto;margin:0;padding:10px;border-radius:10px;background:var(--wa-ink,#0b0f14);color:#cfe3d6;font:12px/1.45 var(--wa-mono,monospace);white-space:pre-wrap}
#jevlunaFull summary{cursor:pointer;font-weight:600}
#jevlunaFrame{width:100%;height:78vh;border:1px solid var(--border);border-radius:12px;margin-top:10px;background:var(--card)}
`;
  document.head.append(style);
  const panel=document.createElement('section');panel.id='jevlunaPanel';panel.hidden=true;panel.setAttribute('role','tabpanel');panel.setAttribute('aria-labelledby','jevlunaTab');
  panel.innerHTML=`<div class="macs-hero"><div><div class="eyebrow">Боевой симулятор · ИИ-агенты командуют сторонами</div><h2>MACS — Multi-Agent Combat Simulator</h2><span id="jevlunaState" class="jevluna-state" data-state="unknown" role="status">Проверяем…</span></div>
<div class="actions"><button id="jevlunaRefresh" type="button">Обновить</button><button id="jevlunaStart" type="button" class="primary" hidden>Запустить MACS</button><button id="macsInstall" type="button" hidden>Установить моды</button><button id="macsStop" type="button" hidden>Остановить</button><a id="jevlunaOpen" class="template-link" href="http://127.0.0.1:5812/" target="_blank" rel="noopener" hidden>Открыть отдельно ↗</a></div></div>
<p id="jevlunaNote" class="macs-note">MACS ведёт ботов в любом режиме War Architect: выберите «Кто командует ботами → MACS» в сценарии или включите «Командование: MACS» в редакторе операции. Здесь — кто командует каждой стороной, мосты и журнал.</p>
<div id="macsIssues" class="macs-issues"></div>
<div id="macsBody" class="macs-grid" hidden>
 <div class="macs-card"><h3>Командиры сторон</h3><table class="macs-sides"><thead><tr><th>Эшелон</th><th class="side" data-side="WEST">Синие</th><th class="side" data-side="EAST">Красные</th><th class="side" data-side="GUER">Зелёные</th></tr></thead><tbody id="macsSides"></tbody></table><p class="macs-note" id="macsRulesNote"></p></div>
 <div class="macs-card"><h3>Мосты</h3><div id="macsProcs" class="macs-procs"></div><label class="macs-switch"><input id="macsOverlord" type="checkbox"> III эшелон: верховное командование (Overlord)</label></div>
 <div class="macs-card"><h3>Агенты</h3><div id="macsAgents" class="macs-agents"></div><p class="macs-note">Ключи, модели и новые агенты — в полном центре MACS ниже.</p></div>
 <div class="macs-card"><h3>Журнал</h3><div class="macs-log-tabs"><button type="button" data-log="bridge" aria-pressed="true">Мост</button><button type="button" data-log="overlord" aria-pressed="false">Overlord</button><button type="button" data-log="rpt" aria-pressed="false">RPT Arma</button></div><pre id="macsLog" class="macs-log"></pre></div>
</div>
<details id="jevlunaFull" class="macs-card" hidden><summary>Полный центр MACS: агенты, ключи, правила по миссиям, инструкции</summary><iframe id="jevlunaFrame" title="Multi-Agent Combat Simulator" src="about:blank" hidden></iframe></details>`;
  document.querySelector('main').append(panel);
  const el=id=>document.getElementById(id),frame=el('jevlunaFrame'),esc=s=>String(s??'').replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
  const SIDES=['WEST','EAST','GUER'],ECHELON={campaign:'III',side_hq:'II',squad:'I',rp:'РП'},PROC={bridge:'Мост штабов и отделений',overlord:'Overlord — верховное командование'};
  let busy=false,last=null,logName='bridge',logAfter=0,logTimer=0;
  const visible=()=>!panel.hidden&&document.visibilityState==='visible';
  function setState(state,text){el('jevlunaState').dataset.state=state;el('jevlunaState').textContent=text;}
  function show(s){
    last=s;
    const state=s.online?'online':s.state==='other'?'other':'offline';
    setState(state,s.online?'Работает · '+(s.version?'v'+s.version+' · ':'')+'порт '+s.port:state==='other'?'Порт '+s.port+' занят другим приложением':'Не запущен');
    el('jevlunaStart').hidden=s.online||state==='other'||!s.installed;
    el('macsStop').hidden=!s.online;el('macsInstall').hidden=!s.online;
    el('jevlunaOpen').hidden=!s.online;el('jevlunaOpen').href=s.url;
    el('macsBody').hidden=!s.online;el('jevlunaFull').hidden=!s.online;
    if(!s.online){frame.hidden=true;if(frame.getAttribute('src')!=='about:blank')frame.src='about:blank';}
    el('jevlunaNote').textContent=!s.online?(!s.installed?'Папка боевого симулятора (JevLuna_Commander) не найдена. Укажите её в переменной NEROAI_JEVLUNA_DIR и перезапустите центр.':state==='other'?'На порту '+s.port+' отвечает не MACS. Освободите порт или задайте JLC_CONTROL_PORT.':'MACS закрыт. «Запустить MACS» поднимет его без окна браузера; при запуске сценария с командованием MACS он стартует сам.'):'MACS ведёт ботов в любом режиме: «Кто командует ботами → MACS» в сценарии или «Командование: MACS» в редакторе операции.';
    const issues=[...(s.readiness||[]),...(s.install||[]).filter(i=>i.state!=='same').map(i=>'Мод '+i.name+(i.state==='missing'?' не установлен':' устарел')+' — нажмите «Установить моды».')];
    el('macsIssues').innerHTML=issues.map(t=>'<div>'+esc(t)+'</div>').join('');
    if(!s.online)return;
    const agents=s.agents||[],name=id=>(agents.find(a=>a.id===id)||{}).name||id;
    el('macsSides').innerHTML=(s.table||[]).map(t=>'<tr><th><span class="echelon">'+esc(ECHELON[t.role]||'')+'</span>'+esc(t.label)+'</th>'+SIDES.map(side=>{
      const options=['<option value="">общее правило'+(t.general?' ('+esc(name(t.general))+')':' (доктрина)')+'</option>',...agents.filter(a=>!a.roles.length||a.roles.includes(t.role)).map(a=>'<option value="'+esc(a.id)+'"'+(t.sides[side]===a.id?' selected':'')+'>'+esc(a.name)+(a.ready?'':' ⚠')+'</option>')];
      return '<td><select data-role="'+esc(t.role)+'" data-side="'+side+'" aria-label="'+esc(t.label+' · '+side)+'">'+options.join('')+'</select></td>';}).join('')+'</tr>').join('');
    el('macsRulesNote').textContent=(s.specialRules?'Ещё '+s.specialRules+' правил по режимам, миссиям и профилям настраиваются в полном центре. ':'')+(s.reserves?'Запасные агенты включены.':'Запасные выключены: роль ведёт только первый агент, иначе доктрина.');
    el('macsProcs').innerHTML=['bridge','overlord'].map(n=>{const p=s.processes?.[n]||{};return '<div class="macs-proc" data-running="'+!!p.running+'"><span class="dot"></span><div><b>'+esc(PROC[n])+'</b><small>'+esc(p.running?'pid '+p.pid+(p.lastLine?' · '+p.lastLine:''):(p.exitCode!=null?'остановлен, код '+p.exitCode:'остановлен'))+'</small></div><div class="btns">'+(p.running?'<button type="button" data-proc="'+n+'" data-action="restart">Перезапуск</button><button type="button" data-proc="'+n+'" data-action="stop">Стоп</button>':'<button type="button" data-proc="'+n+'" data-action="start">Старт</button>')+'</div></div>';}).join('');
    el('macsOverlord').checked=!!s.overlord;
    el('macsAgents').innerHTML=agents.map(a=>'<span class="macs-agent" data-ready="'+a.ready+'" title="'+esc(a.kindLabel)+'"><b>'+esc(a.name)+'</b><span>'+esc(a.model||a.kindLabel)+' · '+(a.enabled?(a.keySaved?'готов':'нет ключа'):'выключен')+'</span></span>').join('');
  }
  async function call(route,data){
    if(busy)return false;busy=true;setState('pending','Выполняем…');
    try{show(await api(route,data));return true;}
    catch(e){setState('offline','Ошибка');el('jevlunaNote').textContent=e.message;return false;}
    finally{busy=false;}
  }
  async function refresh(){
    tab.scrollIntoView({block:'nearest',inline:'nearest'});
    if(busy)return;busy=true;
    try{show(await api('/api/macs'));}
    catch(e){setState('offline','Нет ответа');el('jevlunaNote').textContent=e.message;}
    finally{busy=false;}
    tail(true);
  }
  async function tail(reset){
    clearTimeout(logTimer);
    if(!last?.online||!visible())return;
    if(reset){logAfter=0;el('macsLog').textContent='';}
    try{
      const r=await api('/api/macs/logs?name='+logName+'&after='+(logName==='rpt'?0:logAfter)),lines=r.lines||[],log=el('macsLog');
      const stick=log.scrollTop+log.clientHeight>=log.scrollHeight-20;
      if(logName==='rpt')log.textContent=lines.map(l=>l.text).join('\n')||'Строк MACS в RPT пока нет.';
      else if(lines.length){log.textContent+=(log.textContent?'\n':'')+lines.map(l=>(l.t?new Date(l.t).toLocaleTimeString()+'  ':'')+l.text).join('\n');logAfter=lines[lines.length-1].n;}
      else if(!log.textContent)log.textContent='Журнал пуст.';
      if(stick)log.scrollTop=log.scrollHeight;
    }catch{/* the next tick retries */}
    logTimer=setTimeout(tail,logName==='rpt'?10000:3000);
  }
  el('jevlunaRefresh').onclick=refresh;
  el('jevlunaStart').onclick=async()=>{el('jevlunaStart').disabled=true;el('jevlunaNote').textContent='Запускаем MACS: до 20 секунд.';await call('/api/macs/start',{});el('jevlunaStart').disabled=false;tail(true);};
  el('macsStop').onclick=()=>{if(confirm('Остановить MACS вместе с его мостами? Идущая миссия потеряет командование агентов.'))call('/api/macs/stop',{});};
  el('macsInstall').onclick=()=>call('/api/macs/install',{});
  el('macsOverlord').onchange=e=>call('/api/macs/overlord',{enabled:e.target.checked});
  panel.addEventListener('change',async e=>{
    const t=e.target;if(!t.matches('select[data-role]'))return;t.classList.add('changed');
    const ok=await call('/api/macs/commander',{role:t.dataset.role,side:t.dataset.side,agent:t.value});
    if(ok&&last?.restarted?.length)el('jevlunaNote').textContent='Готово. Перезапущены: '+last.restarted.map(n=>n==='bridge'?'мост':'Overlord').join(', ')+' — они прочитали новые правила.';
  });
  panel.addEventListener('click',e=>{
    const b=e.target.closest('button[data-proc]');if(b)return call('/api/macs/proc',{name:b.dataset.proc,action:b.dataset.action});
    const l=e.target.closest('button[data-log]');if(l){logName=l.dataset.log;panel.querySelectorAll('button[data-log]').forEach(x=>x.setAttribute('aria-pressed',String(x===l)));tail(true);}
  });
  // The full centre polls every few seconds: it is loaded only while opened.
  el('jevlunaFull').addEventListener('toggle',()=>{const open=el('jevlunaFull').open&&last?.online;frame.hidden=!open;const want=open?last.url:'about:blank';if(frame.getAttribute('src')!==want)frame.src=want;});
  document.addEventListener('visibilitychange',()=>{if(visible())tail();});
  window.NeroJevLuna={refresh};
})();
