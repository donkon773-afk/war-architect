/* Pure campaign rules: no engine objects or world mutations. Values in percent/resource units. */
params ["_rule",["_args",[]]];
switch _rule do {
 case "exposure": {
  _args params["_risk","_activity","_minutes"];
  ((_risk+(_activity max 0)-3*(_minutes max 0))max 0)min 100
 };
 case "cruiseChance": {
  _args params["_risk","_detected","_stock","_strength","_cooldown","_suppressed"];
  if(!_detected || {_risk<35} || {_stock<180} || {_strength<10} || {_cooldown})exitWith{0};
  (_risk/300)*(_strength/100)*(if(_suppressed)then{0.3}else{1})
 };
 case "cruiseQuota": { (1+floor(((_args select 0)max 0 min 100)/25))min 5 };
 case "cruiseSpread": {25+900*(1-(((_args select 0)max 0 min 100)/100))^2};
 case "interceptChance": {
  _args params["_tier","_radar",["_speed",250]];
  (((0.25+0.2*((_tier max 1)min 3))*(if(_radar)then{1}else{0.45})-(if(_speed>600)then{0.12}else{0}))max 0.08)min 0.9
 };
 case "clamp": {((_args select 0) max 0) min 100};
 case "pressure": {
  _args params ["_strength","_suppressed",["_stock",1000]];
  ((_strength/100) max 0.08) * (if (_suppressed) then {0.3} else {1}) * (if (_stock<50) then {0.5} else {1})
 };
 case "service": {
  _args params ["_damage","_fuel","_ammo",["_heavy",false]];
  ceil (((_damage max 0)*100 + ((1-_fuel) max 0)*60 + ((1-_ammo) max 0)*60) * (if(_heavy)then{2}else{1}))
 };
 case "capture": {
  _args params ["_meter","_friendly","_enemy","_seconds"];
  private _direction=if(_friendly>0 && {_enemy==0})then{1}else{if(_enemy>0 && {_friendly==0})then{-1}else{0}};
  ((_meter + _direction * ((_seconds max 0) min 10)) max -60) min 60
 };
 case "battle": {
  _args params ["_attackStrength","_defenceStrength","_roll"];
  private _chance=(_attackStrength max 1)/((_attackStrength max 1)+(_defenceStrength max 1));
  private _won=(_roll max 0 min 0.999)<_chance;
  [_won,if(_won)then{0.8}else{2.4},if(_won)then{2.4}else{0.8}]
 };
 case "victory": {
  _args params ["_control","_enemyStrength","_hvtDone","_keyDone",["_controlRequired",70],["_exhaustRequired",70]];
  _control>=_controlRequired && {(100-_enemyStrength)>=_exhaustRequired} && {count _hvtDone>0} && {count _keyDone>0} && {(_hvtDone findIf {!_x})<0} && {(_keyDone findIf {!_x})<0}
 };
 case "support": {
  _args params ["_cost","_hq","_range","_limit","_front","_air","_radar","_sam","_friendlyClose","_cooldown"];
  if(_hq<_cost)exitWith{[false,"Недостаточно ресурса штаба."]};
  if(_range>_limit)exitWith{[false,"Цель вне дальности от контролируемой союзной позиции."]};
  if(!_front)exitWith{[false,"Цель слишком далеко за фронтом. Продвиньте союзников или создайте оперативную базу."]};
  if(_friendlyClose)exitWith{[false,"В опасной близости свои войска или гражданские."]};
  if(_cooldown)exitWith{[false,"Поддержка перезаряжается или ещё выполняет предыдущий запрос."]};
  if(_air && {_sam} && {_radar})exitWith{[false,"Район прикрыт связкой РЛС и ЗРК. Уничтожьте радар или батарею наземной группой / в операции SEAD."]};
  [true,if(_air && {_sam})then{"Пуск разрешён: остаётся локальная угроза ПВО."}else{"Поддержка доступна."}]
 };
 case "supply": {
  _args params ["_stock","_cargo","_capacity"];
  private _used=(_cargo max 0) min ((_capacity-_stock) max 0);
  [_stock+_used,_cargo-_used,_used]
 };
 default {false};
}
