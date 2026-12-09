/* Mods window: installed mods, catalog freshness (new / removed / updated mods are picked up and the
 * catalog is rebuilt in the background) and the informational conflict marks: what a mod conflicts
 * with and why. Nothing is forbidden here. Opened by the «Моды» button in the header. */
(() => {
  const esc=s=>String(s??'').replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
  const style=document.createElement('style');
  style.textContent=`
#modsButton{position:relative;display:inline-flex;align-items:center;gap:6px}
#modsButton .count{min-width:18px;padding:0 6px;border-radius:999px;background:var(--wa-warn,#e0b040);color:#111;font-size:11px;font-weight:700;line-height:18px}
#modsButton[data-syncing=true]::after{content:"";width:8px;height:8px;border-radius:50%;background:var(--accent);animation:modsBlink 1s infinite}
@keyframes modsBlink{50%{opacity:.2}}
#modsDialog{width:min(980px,94vw);max-height:86vh;padding:0;border:1px solid var(--border);border-radius:16px;background:var(--card);color:var(--text);box-shadow:0 30px 80px rgba(0,0,0,.45)}
#modsDialog::backdrop{background:rgba(5,10,16,.55);backdrop-filter:blur(3px)}
#modsDialog[open]{animation:modsPop .22s ease}
@keyframes modsPop{from{opacity:0;transform:translateY(10px) scale(.98)}to{opacity:1;transform:none}}
.mods-head{display:flex;justify-content:space-between;align-items:center;gap:10px;padding:16px 20px;border-bottom:1px solid var(--border);background:linear-gradient(90deg,var(--wa-accent-soft),transparent 60%)}
.mods-head h2{margin:0;font-family:var(--wa-display);font-size:20px}
.mods-state{padding:10px 20px;font-size:13px;color:var(--muted);display:flex;flex-wrap:wrap;gap:6px 14px}
.mods-state b{color:var(--text)}
.mods-tools{display:flex;gap:8px;align-items:center;padding:0 20px 10px;flex-wrap:wrap}
.mods-list{overflow:auto;max-height:60vh;padding:0 20px 20px;display:flex;flex-direction:column;gap:6px}
.mods-row{border:1px solid var(--border);border-radius:10px;padding:8px 12px;background:var(--input)}
.mods-row[data-level=warning]{border-left:3px solid var(--wa-warn,#e0b040)}
.mods-row[data-level=info]{border-left:3px solid var(--accent)}
.mods-row summary{cursor:pointer;display:flex;justify-content:space-between;gap:10px;list-style:none}
.mods-row summary::-webkit-details-marker{display:none}
.mods-row .badge{font-size:11px;padding:1px 8px;border-radius:999px;background:var(--wa-accent-soft);color:var(--accent);white-space:nowrap}
.mods-row[data-level=warning] .badge{background:color-mix(in srgb,var(--wa-warn,#e0b040) 18%,transparent);color:var(--wa-warn,#e0b040)}
.mods-row ul{margin:8px 0 2px;padding-left:18px;font-size:13px;color:var(--wa-text-2,var(--muted))}
.mods-row li b{color:var(--text)}
`;
  document.head.append(style);
  const header=document.querySelector('body > header, .app-header, header');
  const button=document.createElement('button');button.type='button';button.id='modsButton';button.innerHTML='Моды <span class="count" hidden></span>';
  button.title='Установленные моды, обновление каталога и конфликты';
  (document.getElementById('themeSelect')?.parentElement||header||document.body).prepend(button);
  const dialog=document.createElement('dialog');dialog.id='modsDialog';
  dialog.innerHTML=`<div class="mods-head"><h2>Моды и конфликты</h2><div><button type="button" id="modsSync">Обновить каталог</button> <button type="button" id="modsClose">Закрыть</button></div></div>
<div class="mods-state" id="modsState">Проверяем…</div>
<div class="mods-tools"><input id="modsSearch" type="search" placeholder="Поиск мода"><label><input id="modsOnlyIssues" type="checkbox" checked> только с замечаниями</label><span class="macs-note" style="font-size:12px;color:var(--muted)">Конфликты только отмечаются: ничего не запрещено, решаете вы.</span></div>
<div class="mods-list" id="modsList"></div>`;
  document.body.append(dialog);
  const el=id=>document.getElementById(id);
  const KIND={'duplicate-addon':'одинаковые аддоны','known':'проверенный конфликт','missing-dependency':'нет зависимости','edition':'разные издания','ai-behaviour':'поведение ИИ','ai-commander':'ИИ-командиры','radio':'радио','gore':'ранения','sway':'качание оружия','terrain-dup':'копии карты','t80':'копии техники'};
  let data=null,poll=0;
  function render(){
    if(!data)return;
    const issues=data.mods.filter(m=>m.conflicts.length).length;
    const count=button.querySelector('.count');count.hidden=!issues;count.textContent=issues;
    button.dataset.syncing=String(!!data.syncing);
    const when=data.catalogScannedAt?new Date(data.catalogScannedAt).toLocaleString():'нет';
    el('modsState').innerHTML=[
      '<span>Каталог: <b>'+esc(when)+'</b></span>',
      '<span>Установлено: <b>'+esc(data.installed??'?')+'</b>, в каталоге: <b>'+esc(data.indexed??'?')+'</b></span>',
      data.added?.length?'<span>Новые: <b>'+esc(data.added.join(', '))+'</b></span>':'',
      data.removed?.length?'<span>Удалены: <b>'+esc(data.removed.join(', '))+'</b></span>':'',
      data.updated?.length?'<span>Обновлены: <b>'+esc(data.updated.join(', '))+'</b></span>':'',
      data.syncing?'<span><b>Каталог обновляется в фоне…</b> техника и пехота новых модов появятся в списках сами.</span>':data.stale?'<span><b>Каталог устарел</b> — обновится автоматически, когда игра закрыта.</span>':'<span>Каталог актуален.</span>',
      data.lastSync&&data.lastSync.code!==0?'<span style="color:var(--wa-danger,#f26a62)">Последнее обновление завершилось с ошибкой: '+esc((data.log||[]).slice(-1)[0]||'')+'</span>':''
    ].join('');
    el('modsSync').disabled=!!data.syncing;
    const q=el('modsSearch').value.trim().toLowerCase(),only=el('modsOnlyIssues').checked;
    const rows=data.mods.filter(m=>(!only||m.conflicts.length)&&(!q||m.name.toLowerCase().includes(q)));
    el('modsList').innerHTML=rows.map(m=>{
      const level=m.conflicts.some(c=>c.severity==='warning')?'warning':m.conflicts.length?'info':'';
      const kinds=[...new Set(m.conflicts.map(c=>KIND[c.kind]||c.kind))];
      return '<details class="mods-row" data-level="'+level+'"><summary><span>'+esc(m.name)+(m.workshopId?' <small style="color:var(--muted)">#'+esc(m.workshopId)+'</small>':'')+'</span><span>'+kinds.map(k=>'<span class="badge">'+esc(k)+'</span>').join(' ')+'</span></summary>'+
        (m.conflicts.length?'<ul>'+m.conflicts.map(c=>'<li>'+(c.with.length?'С <b>'+esc(c.with.join(', '))+'</b>: ':'')+esc(c.message)+'</li>').join('')+'</ul>':'<ul><li>Замечаний нет.</li></ul>')+'</details>';
    }).join('')||'<p class="macs-note">Нет модов по этому фильтру.</p>';
  }
  async function load(){
    try{data=await api('/api/mods');render();}
    catch(e){el('modsState').textContent='Не удалось прочитать моды: '+e.message;}
    clearTimeout(poll);if(data?.syncing)poll=setTimeout(load,4000);
  }
  button.onclick=()=>{dialog.showModal();load();};
  el('modsClose').onclick=()=>dialog.close();
  el('modsSync').onclick=async()=>{try{data={...data,...await api('/api/mods/sync',{})};render();}catch(e){el('modsState').textContent=e.message;}clearTimeout(poll);poll=setTimeout(load,3000);};
  el('modsSearch').oninput=render;el('modsOnlyIssues').onchange=render;
  // badge on start and after each background check
  setTimeout(load,1500);setInterval(()=>{if(!dialog.open)load();},300000);
  window.NeroMods={load};
})();
