/* Page colour ("Цвет страницы") shared by every window of the centre. Pages
 * with their own picker keep setColorTheme; the others follow localStorage, and
 * Operations frames on another port receive the choice from their parent. */
(() => {
  const key='neroai-color-theme', names=['blue','green','purple','amber','red','graphite','light'], root=document.documentElement;
  const own=typeof setColorTheme==='function';
  function broadcast(){for(const frame of document.querySelectorAll('iframe')){try{frame.contentWindow?.postMessage({type:'nero-color-theme',name:root.dataset.theme||'blue'},'*');}catch{}}}
  function apply(name,persist){
    if(!names.includes(name))name='blue';
    if(own)setColorTheme(name,persist);
    else{root.dataset.theme=name;root.style.colorScheme=name==='light'?'light':'dark';if(persist){try{localStorage.setItem(key,name);}catch{}}}
    broadcast();
  }
  if(own){document.getElementById('themeSelect')?.addEventListener('change',broadcast);addEventListener('storage',e=>{if(e.key===key)broadcast();});}
  else{let saved=null;try{saved=localStorage.getItem(key);}catch{}apply(saved||'blue',false);addEventListener('storage',e=>{if(e.key===key)apply(e.newValue||'blue',false);});}
  addEventListener('message',e=>{
    if(parent===window||e.source!==parent||e.data?.type!=='nero-color-theme'||!/^http:\/\/127\.0\.0\.1:\d+$/.test(e.origin))return;
    if(names.includes(e.data.name)&&e.data.name!==root.dataset.theme)apply(e.data.name,true);
  });
  document.addEventListener('load',e=>{if(e.target?.tagName==='IFRAME')broadcast();},true);
})();
