/* Interactive vehicle art for every picker of the centre (02.11.2026).
 * NeroVehicleArt.icon(asset) returns an inline SVG silhouette of the vehicle class (tank, IFV, APC, MRAP,
 * truck, AA, artillery, attack / transport helicopter, fighter, CAS, transport plane, UAV, boat, static,
 * infantry). Rows animate on hover (tracks roll, rotors spin, jets lift); hovering a row shows a card
 * with the large drawing, class, faction, mod and seats. Works on any page: decorate(row, asset) or
 * the data-veh-cat / data-veh-class attributes picked up by observe(). */
(() => {
  if (window.NeroVehicleArt) return;
  const LABEL = {MBT:'Танк',LIGHT_TANK:'Лёгкий танк',TD:'Колёсный танк / ИТ',IFV:'БМП',APC:'БТР',MRAP:'MRAP',CAR:'Автомобиль',TRUCK:'Грузовик',ARTY:'Артиллерия',AA:'ПВО',HELI_ATTACK:'Ударный вертолёт',HELI_TRANSPORT:'Транспортный вертолёт',PLANE_FIGHTER:'Истребитель',PLANE_CAS:'Штурмовик',PLANE_BOMBER:'Бомбардировщик',PLANE_TRANSPORT:'Транспортный самолёт',PLANE:'Самолёт',UAV:'Беспилотник',BOAT:'Катер',STATIC:'Стационарное оружие',INFANTRY:'Пехота',TANK:'Танк',HELICOPTER:'Вертолёт',SHIP:'Катер'};
  const tracks = '<g class="va-tracks"><rect x="8" y="30" width="52" height="8" rx="4"/><circle cx="13" cy="34" r="2.6"/><circle cx="22" cy="34" r="2.6"/><circle cx="31" cy="34" r="2.6"/><circle cx="40" cy="34" r="2.6"/><circle cx="49" cy="34" r="2.6"/><circle cx="56" cy="34" r="2.6"/></g>';
  const wheels = n => '<g class="va-wheels">' + Array.from({length:n}, (_, i) => `<circle cx="${12 + i * (44 / Math.max(1, n - 1))}" cy="35" r="4.2"/>`).join('') + '</g>';
  const ART = {
    MBT: tracks + '<path d="M10 30 L14 22 H54 L58 30 Z"/><g class="va-turret"><path d="M24 22 L27 15 H43 L46 22 Z"/><rect x="43" y="16.5" width="22" height="2.6" rx="1.2"/></g>',
    LIGHT_TANK: tracks + '<path d="M12 30 L16 23 H52 L56 30 Z"/><g class="va-turret"><rect x="28" y="17" width="12" height="6" rx="2"/><rect x="39" y="18.5" width="14" height="2" rx="1"/></g>',
    TD: wheels(4) + '<path d="M6 31 L10 22 H56 L60 31 Z"/><g class="va-turret"><path d="M22 22 L25 15 H40 L43 22 Z"/><rect x="40" y="16.5" width="24" height="2.4" rx="1.2"/></g>',
    IFV: tracks + '<path d="M8 30 L12 18 H50 L58 30 Z"/><g class="va-turret"><rect x="22" y="12" width="14" height="6" rx="2"/><rect x="35" y="13.8" width="15" height="1.8" rx=".9"/></g><rect x="44" y="21" width="5" height="4" rx="1" class="va-hatch"/>',
    APC: wheels(4) + '<path d="M6 31 L9 17 H50 L60 24 V31 Z"/><g class="va-turret"><rect x="20" y="12" width="9" height="5" rx="1.5"/><rect x="28" y="13.5" width="9" height="1.6"/></g>',
    MRAP: wheels(2) + '<path d="M6 31 V19 L12 13 H38 L44 19 H58 V31 Z"/><rect x="15" y="16" width="9" height="6" rx="1" class="va-glass"/><rect x="26" y="16" width="9" height="6" rx="1" class="va-glass"/><g class="va-turret"><rect x="22" y="8" width="7" height="5" rx="1"/></g>',
    CAR: wheels(2) + '<path d="M6 31 V22 L14 21 L20 14 H40 L46 21 H58 V31 Z"/><path d="M22 16 H38 L42 21 H18 Z" class="va-glass"/>',
    TRUCK: wheels(3) + '<path d="M6 31 V12 H18 L22 18 H24 V31 Z"/><rect x="25" y="10" width="34" height="21" rx="1.5"/><rect x="8" y="14" width="8" height="6" rx="1" class="va-glass"/>',
    ARTY: tracks + '<path d="M10 30 L13 20 H52 L56 30 Z"/><g class="va-gun"><rect x="18" y="12" width="20" height="9" rx="2"/><rect x="34" y="7" width="28" height="2.6" rx="1.2" transform="rotate(-18 34 8)"/></g>',
    AA: tracks + '<path d="M10 30 L13 21 H54 L57 30 Z"/><g class="va-radar"><rect x="22" y="13" width="16" height="8" rx="2"/><rect x="26" y="4" width="2" height="9"/><ellipse cx="27" cy="4" rx="7" ry="2"/></g><g class="va-gun"><rect x="37" y="11" width="18" height="1.6" transform="rotate(-30 37 12)"/><rect x="37" y="14" width="18" height="1.6" transform="rotate(-30 37 15)"/></g>',
    HELI_ATTACK: '<g class="va-rotor"><rect x="4" y="8" width="56" height="1.6" rx=".8"/></g><rect x="30" y="9" width="2" height="5"/><path d="M12 22 Q14 14 30 14 H40 Q50 15 50 21 L64 19 L64 22 L48 26 H20 Q12 26 12 22 Z"/><path d="M14 19 L20 15 H26 L24 20 Z" class="va-glass"/><rect x="26" y="26" width="16" height="2"/><rect x="20" y="30" width="26" height="1.6"/>',
    HELI_TRANSPORT: '<g class="va-rotor"><rect x="2" y="7" width="60" height="1.6" rx=".8"/></g><rect x="30" y="8" width="2" height="5"/><path d="M8 24 Q8 13 24 13 H44 Q52 14 54 19 L64 17 V21 L52 27 H14 Q8 27 8 24 Z"/><path d="M10 20 Q11 15 18 15 V20 Z" class="va-glass"/><rect x="18" y="29" width="30" height="1.6"/>',
    PLANE_FIGHTER: '<g class="va-jet"><path d="M4 22 L18 19 L30 8 H35 L30 19 H48 L56 12 H60 L58 21 L62 24 L58 26 L4 26 Z"/><path d="M14 20 L22 18 L24 21 Z" class="va-glass"/><path d="M26 26 L40 34 H44 L38 26 Z"/></g>',
    PLANE_CAS: '<g class="va-jet"><path d="M4 23 L16 20 H40 L50 14 H56 L54 21 L62 23 L54 27 H4 Z"/><path d="M20 26 L34 36 H40 L32 26 Z"/><circle cx="46" cy="18" r="3"/><path d="M8 21 L16 19 L16 22 Z" class="va-glass"/></g>',
    PLANE_BOMBER: '<g class="va-jet"><path d="M2 23 Q6 19 18 19 H52 L60 13 H63 L61 23 L64 25 L60 27 H8 Q2 27 2 23 Z"/><path d="M22 27 L40 38 H46 L36 27 Z"/><path d="M22 19 L38 9 H44 L36 19 Z"/></g>',
    PLANE_TRANSPORT: '<g class="va-jet"><path d="M3 24 Q4 17 16 17 H54 L60 9 H63 L62 22 L60 27 H10 Q3 27 3 24 Z"/><path d="M22 17 L36 8 H42 L34 17 Z"/><circle cx="34" cy="21" r="2" class="va-glass"/><rect x="18" y="28" width="5" height="3"/><rect x="40" y="28" width="5" height="3"/></g>',
    PLANE: '<g class="va-jet"><path d="M4 23 L16 20 H48 L56 13 H60 L58 22 L62 24 L58 27 H4 Z"/><path d="M22 27 L36 35 H41 L34 27 Z"/></g>',
    UAV: '<g class="va-jet"><path d="M6 22 L20 20 H44 L52 14 H56 L54 21 L58 23 L54 25 H6 Z"/><path d="M20 21 L34 8 H38 L32 21 Z"/><path d="M20 25 L34 36 H38 L32 25 Z"/><circle cx="12" cy="25" r="2" class="va-glass"/></g>',
    BOAT: '<g class="va-boat"><path d="M2 26 H62 L54 34 H10 Z"/><rect x="20" y="18" width="20" height="8" rx="1"/><rect x="24" y="12" width="6" height="6"/><rect x="40" y="22" width="12" height="1.6"/></g><path class="va-wave" d="M0 37 Q8 34 16 37 T32 37 T48 37 T64 37" fill="none" stroke-width="1.4"/>',
    STATIC: '<path d="M18 36 L28 24 L38 36 M28 24 V30"/><g class="va-gun"><rect x="20" y="17" width="16" height="7" rx="2"/><rect x="34" y="18.6" width="24" height="2.6" rx="1.2"/></g>',
    INFANTRY: '<g class="va-walk"><circle cx="32" cy="7" r="4"/><path d="M28 12 H36 L38 24 H26 Z"/><path d="M27 24 L24 36 M37 24 L40 36" stroke-width="3" fill="none" stroke-linecap="round"/><rect x="34" y="14" width="18" height="2.2" rx="1"/></g>'
  };
  ART.TANK = ART.MBT; ART.HELICOPTER = ART.HELI_TRANSPORT; ART.SHIP = ART.BOAT;
  const css = `
.va-icon{width:34px;height:20px;flex:0 0 auto;fill:currentColor;stroke:currentColor;stroke-width:0;color:var(--accent);opacity:.9;vertical-align:middle;margin-right:6px;overflow:visible}
.va-icon .va-glass{fill:var(--card);opacity:.7}.va-icon .va-wave{stroke:currentColor;opacity:.5}
.va-icon .va-tracks circle,.va-icon .va-wheels circle{fill:var(--card);stroke:currentColor;stroke-width:1.2}
:is(label,.row,li,tr,div):hover>.va-icon,:is(label,.row,li,tr,div):hover .va-icon{opacity:1}
:hover>.va-icon .va-turret,:hover .va-icon .va-turret{animation:vaTurret 1.6s ease-in-out infinite;transform-origin:34px 20px}
:hover>.va-icon .va-tracks,:hover .va-icon .va-wheels,:hover .va-icon .va-walk{animation:vaRoll .5s linear infinite}
:hover>.va-icon .va-rotor,:hover .va-icon .va-rotor{animation:vaRotor .25s linear infinite;transform-origin:32px 8px}
:hover>.va-icon .va-jet,:hover .va-icon .va-jet{animation:vaJet 1.2s ease-in-out infinite}
:hover>.va-icon .va-radar,:hover .va-icon .va-radar{animation:vaTurret 1s linear infinite;transform-origin:27px 12px}
:hover>.va-icon .va-boat,:hover .va-icon .va-boat{animation:vaBoat 1.4s ease-in-out infinite}
:hover>.va-icon .va-gun,:hover .va-icon .va-gun{animation:vaRecoil .9s ease-in-out infinite}
@keyframes vaTurret{0%,100%{transform:rotate(0)}50%{transform:rotate(-6deg)}}
@keyframes vaRoll{0%,100%{transform:translateY(0)}50%{transform:translateY(-.8px)}}
@keyframes vaRotor{0%{transform:scaleX(1)}50%{transform:scaleX(.15)}100%{transform:scaleX(1)}}
@keyframes vaJet{0%,100%{transform:translate(0,0)}50%{transform:translate(2px,-2px)}}
@keyframes vaBoat{0%,100%{transform:rotate(0)}50%{transform:rotate(2deg) translateY(1px)}}
@keyframes vaRecoil{0%,100%{transform:translateX(0)}15%{transform:translateX(-2px)}}
#vaCard{position:fixed;z-index:9999;pointer-events:none;width:260px;padding:12px 14px;border-radius:14px;border:1px solid var(--border);background:color-mix(in srgb,var(--card) 92%,transparent);backdrop-filter:blur(6px);box-shadow:0 18px 50px rgba(0,0,0,.4);color:var(--text);font-size:12px;opacity:0;transform:translateY(6px);transition:opacity .15s,transform .15s}
#vaCard.on{opacity:1;transform:none}
#vaCard svg{width:100%;height:110px;fill:var(--accent);color:var(--accent)}
#vaCard svg .va-glass{fill:var(--card)}#vaCard svg .va-tracks circle,#vaCard svg .va-wheels circle{fill:var(--card);stroke:var(--accent);stroke-width:1.2}
#vaCard svg .va-turret{animation:vaTurret 2.4s ease-in-out infinite;transform-origin:34px 20px}#vaCard svg .va-rotor{animation:vaRotor .3s linear infinite;transform-origin:32px 8px}#vaCard svg .va-jet{animation:vaJet 1.6s ease-in-out infinite}#vaCard svg .va-radar{animation:vaTurret 1.2s linear infinite;transform-origin:27px 12px}#vaCard svg .va-boat{animation:vaBoat 1.6s ease-in-out infinite}
#vaCard b{display:block;font-size:14px;margin:6px 0 2px}#vaCard .cat{display:inline-block;padding:1px 8px;border-radius:999px;background:var(--wa-accent-soft);color:var(--accent);font-size:11px}#vaCard dl{display:grid;grid-template-columns:auto 1fr;gap:2px 8px;margin:8px 0 0}#vaCard dt{color:var(--muted)}#vaCard dd{margin:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
@media (prefers-reduced-motion:reduce){.va-icon *,#vaCard svg *{animation:none!important}}`;
  function inject(doc) { if (doc.getElementById('vaStyle')) return; const s = doc.createElement('style'); s.id = 'vaStyle'; s.textContent = css; doc.head.append(s); }
  const esc = s => String(s ?? '').replace(/[&<>"]/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
  const cat = a => (a && (a.category || a.kind)) || 'CAR';
  function svg(category, cls = 'va-icon') { const body = ART[category] || ART.CAR; return `<svg class="${cls}" viewBox="0 0 64 40" aria-hidden="true" focusable="false">${body}</svg>`; }
  function icon(asset) { return svg(cat(asset)); }
  let card = null;
  function show(asset, x, y) {
    inject(document);
    if (!card) { card = document.createElement('div'); card.id = 'vaCard'; document.body.append(card); }
    const c = cat(asset);
    card.innerHTML = svg(c, '') + `<b>${esc(asset.display || asset.label || asset.class)}</b><span class="cat">${esc(asset.categoryLabel || LABEL[c] || c)}</span><dl>${asset.factionTag ? `<dt>Фракция</dt><dd>${esc(asset.factionTag)}</dd>` : ''}${asset.mod ? `<dt>Мод</dt><dd>${esc(String(asset.mod).replace(/^@/, ''))}</dd>` : ''}<dt>Класс</dt><dd>${esc(asset.class)}</dd>${asset.cargo ? `<dt>Десант</dt><dd>${esc(asset.cargo)}</dd>` : ''}${asset.price ? `<dt>Цена</dt><dd>${esc(asset.price)} CP</dd>` : ''}</dl>`;
    const w = 270, h = 250, left = Math.min(window.innerWidth - w - 8, x + 18), top = Math.min(window.innerHeight - h - 8, y + 12);
    card.style.left = Math.max(8, left) + 'px'; card.style.top = Math.max(8, top) + 'px'; card.classList.add('on');
  }
  function hide() { card && card.classList.remove('on'); }
  /* row: element to decorate; asset: catalog row. Adds the icon before the first text and the hover card. */
  function decorate(row, asset, target) {
    if (!row || !asset || row.dataset.vaDone) return;
    row.dataset.vaDone = '1'; inject(row.ownerDocument);
    const holder = target || row;
    holder.insertAdjacentHTML('afterbegin', icon(asset));
    row.addEventListener('mouseenter', e => show(asset, e.clientX, e.clientY));
    row.addEventListener('mousemove', e => { if (card?.classList.contains('on')) show(asset, e.clientX, e.clientY); });
    row.addEventListener('mouseleave', hide);
  }
  window.NeroVehicleArt = { svg, icon, decorate, show, hide, LABEL, inject };
})();
