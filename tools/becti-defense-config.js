'use strict';
const q=s=>'"'+String(s).replaceAll('"','""')+'"';
// Preserve native construction authority, payment, placement and fortifications.
function source(army,catalog){
 const selected=army.shop.filter(r=>catalog.get(r.class)?.buildMenu==='DEFENSE');
 return `
private _waKeep=[];
{if (!(_x isKindOf "StaticWeapon") && {toLower _x find "radar"<0} && {(_categories#_forEachIndex)!="Defense"}) then {_waKeep pushBack _forEachIndex;};} forEach _classes;
_headers=_waKeep apply {_headers#_x};_classes=_waKeep apply {_classes#_x};_prices=_waKeep apply {_prices#_x};_placements=_waKeep apply {_placements#_x};_categories=_waKeep apply {_categories#_x};
${selected.map(r=>{const c=catalog.get(r.class);return `if (isClass(configFile >> "CfgVehicles" >> ${q(r.class)})) then {_headers pushBack ${q(c.categoryLabel+' · '+c.label)};_classes pushBack ${q(r.class)};_prices pushBack ${r.price};_placements pushBack [180,8];_categories pushBack "Defense";};`;}).join('\n')}
diag_log format ["[WA BECTI DEFENSE] side=%1 selected=%2",_side,${selected.length}];
`;
}
module.exports={source};
