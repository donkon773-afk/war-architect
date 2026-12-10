(() => {
  const tab=document.createElement('button');tab.type='button';tab.id='missionsTab';tab.textContent='Миссии';tab.setAttribute('aria-selected','false');document.querySelector('.app-tabs').prepend(tab);
  const panel=document.createElement('section');panel.id='missionsPanel';panel.hidden=true;
  panel.innerHTML='<section class="mission-brief"><div><div class="eyebrow">NERO / ЦЕНТР ОПЕРАЦИЙ</div><h2>Выбор боевой задачи</h2><p>Сохранённые сценарии, карты и пресеты запуска — в одной библиотеке.</p></div><span class="brief-code">OPORD / 01</span></section><div id="missionModes" class="mission-modes"></div><section class="card mission-library"><div class="mission-library-head"><div><div class="eyebrow">Архив операций</div><h2>Все сохранённые сценарии</h2></div><button id="refreshMissions" type="button">Обновить список</button></div><div class="mission-search"><label>Поиск по названию или карте<input id="missionSearch" type="search" placeholder="Аргентина, Farabad, Australia…"></label><label>Режим<select id="missionFilter"></select></label></div><p id="missionCount" role="status">Загружаем библиотеку…</p><div id="missionList" class="mission-list"></div><p id="missionLibraryStatus" role="status"></p></section>';
  document.querySelector('main').append(panel);
  const modes=[['all','Все миссии','Общая библиотека'],['warlords','Warlords','Захват связанных секторов'],['airBattle','Воздушное сражение','Авиация и воздушные цели'],['assaultDefense','Штурм и оборона','Наземные боевые операции'],['becti','BECTI','Фабрики, экономика и управление армией'],['frontlineCampaign','Фронт и снабжение','Кампания, склады и резервы'],['antistasi','Antistasi','Пресеты запуска кампании'],['template','Шаблоны','Готовые сценарии как основа новой миссии']];
  for(const [id,title,description] of modes){const option=document.createElement('option');option.value=id;option.textContent=title;by('missionFilter').append(option);if(id==='all')continue;const button=document.createElement('button');button.type='button';button.dataset.missionMode=id;const small=document.createElement('small'),strong=document.createElement('strong'),note=document.createElement('span');small.textContent=String(modes.findIndex(m=>m[0]===id)).padStart(2,'0')+' / РЕЖИМ';strong.textContent=title;note.textContent=description;button.append(small,strong,note);button.onclick=()=>{by('missionFilter').value=id;draw();};by('missionModes').append(button);}
  let items=[],loading=false;
  function draw(){
    const q=by('missionSearch').value.trim().toLocaleLowerCase('ru'),mode=by('missionFilter').value;
    const visible=items.filter(p=>(mode==='all'||p.mode===mode)&&[p.title,p.world,p.worldLabel,p.detail].join(' ').toLocaleLowerCase('ru').includes(q));
    by('missionList').replaceChildren();by('missionCount').textContent='Показано '+visible.length+' из '+items.length+' · Карты Warlords, операции и пресеты запуска';
    for(const p of visible){const card=document.createElement('article');card.className='mission-card';card.dataset.missionKey=p.key;const tag=document.createElement('small'),title=document.createElement('h3'),world=document.createElement('p'),detail=document.createElement('p'),button=document.createElement('button');
      tag.textContent={map:'СЦЕНАРИЙ КАРТЫ',operation:'ОПЕРАЦИЯ',profile:'ПРЕСЕТ ЗАПУСКА',template:'ШАБЛОН'}[p.kind];title.textContent=p.title;world.className='mission-world';world.textContent=p.worldLabel;detail.textContent=p.detail;button.type='button';button.textContent=p.kind==='template'?'Создать миссию из шаблона':'Открыть сценарий';button.disabled=p.kind==='template'&&!p.available;button.onclick=p.kind==='template'?()=>createFromTemplate(p,button):async()=>{button.disabled=true;try{await NeroWorkspace.openMission(p);}catch(e){by('missionLibraryStatus').textContent=e.message;}finally{button.disabled=false;}};card.append(tag,title,world,detail,button);by('missionList').append(card);}
    if(!visible.length){const empty=document.createElement('p');empty.textContent='Сценарии не найдены. Измените поиск или выберите другой режим.';by('missionList').append(empty);}
    for(const button of by('missionModes').children)button.setAttribute('aria-pressed',String(button.dataset.missionMode===mode));
  }
  // Template: copy into missions/ under a new folder name, optionally with the constructor's SQF modules.
  async function createFromTemplate(p,button){
    const folder=prompt('Имя папки новой миссии (латиница, цифры, _):',p.id.replace(/[^A-Za-z0-9]+/g,'_')+'_'+new Date().toISOString().slice(0,10).replace(/-/g,''));if(!folder)return;
    const title=prompt('Название миссии в игре:',p.title)||p.title;
    // Module list with titles comes from the server (scenario-templates.js MODULE_INFO); the short list below is only for a server started before that field existed.
    const basic=['hcfix','hold','ew','view','naval'];
    let info=basic.map(id=>({id,title:{hcfix:'High Command слушается приказов',hold:'пауза на время Арсенала',ew:'РЭБ против дронов',view:'дальность прорисовки (авиация, Зевс)',naval:'корабли из загруженных модов'}[id],description:'',requires:[]}));
    try{const r=await api('/api/scenario-templates');if(Array.isArray(r.moduleInfo)&&r.moduleInfo.length)info=r.moduleInfo;}catch(e){}
    const offer=info.filter(m=>!(p.builtIn||[]).includes(m.id));
    const line=m=>m.id+' — '+m.title+(m.description?': '+m.description:'')+((m.requires||[]).length?' Нужно: '+m.requires.join(', ')+'.':'');
    const modules=offer.length?(prompt('Добавить модули конструктора (через запятую, пусто — без модулей):\n'+offer.map(line).join('\n'),offer.filter(m=>basic.includes(m.id)).map(m=>m.id).join(','))||'').split(',').map(s=>s.trim()).filter(Boolean):[];
    button.disabled=true;
    try{const r=await api('/api/scenario-template/create',{id:p.id,folder,title,modules});by('missionLibraryStatus').textContent='Миссия создана: '+r.path+(r.modules.length?' · модули: '+r.modules.join(', '):'');}
    catch(e){by('missionLibraryStatus').textContent='Не удалось создать миссию: '+e.message;}
    finally{button.disabled=false;}
  }
  async function refresh(){if(loading)return;loading=true;by('refreshMissions').disabled=true;try{const result=await api('/api/scenario-library');items=result.items;draw();by('missionLibraryStatus').textContent='Выбор открывает сценарий для редактирования. Сохранение и запуск выполняются отдельной кнопкой в редакторе.';}catch(e){by('missionLibraryStatus').textContent='Не удалось загрузить библиотеку: '+e.message;}finally{loading=false;by('refreshMissions').disabled=false;}}
  by('missionSearch').addEventListener('input',draw);by('missionFilter').addEventListener('change',draw);by('refreshMissions').onclick=refresh;
  window.NeroMissionLibrary={refresh};
})();
