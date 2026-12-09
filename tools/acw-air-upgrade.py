from pathlib import Path
import shutil, datetime
root=Path(__file__).resolve().parents[1]
mission=root/'missions/Australia_CivilWar_2035_Host.australia'
backup=root/'backups'/('air-upgrade-'+datetime.datetime.now().strftime('%Y%m%d-%H%M%S'))
def edit(name, fn):
 p=mission/name
 target=backup/name;target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(p,target)
 p.write_text(fn(p.read_text(encoding='utf-8')),encoding='utf-8')
edit('acw/functions.hpp',lambda s:s.replace('class airNetwork {};','class airNetwork {}; class airLoadout {}; class airWeapons {}; class radarSupport {};'))
edit('acw/war/fn_defenceProfile.sqf',lambda s:s.replace('if((_name find "radar")', '''if((_compact find "mim104")>=0 || {(_compact find "patriot")>=0})exitWith{["sam",3,34000]};
if((['anmpq','64n6','76n6','pookp12']findIf{(_compact find _x)>=0})>=0)exitWith{["radar",0,40000]};
if((_name find "radar")''').replace('"radar",0,24000','"radar",0,32000').replace("'s300','s400'","'s300','s400','pooksa10','pooksa20','meads'"))
edit('acw/war/fn_warSpawn.sqf',lambda s:s.replace('_v setPosATL _at;_v flyInHeight', 'if(_v isKindOf "Plane")then{[_v]call ACW_fnc_airLoadout;};\n    _v setPosATL _at;_v flyInHeight'))
edit('acw/war/fn_warAirTick.sqf',lambda s:s.replace('_plane setVariable["ACW_cas",true];','_plane setVariable["ACW_cas",true];[_plane,"strike"]call ACW_fnc_airLoadout;'))
edit('acw/shop/fn_catalog.sqf',lambda s:s.replace('private _categories=', '''// Keep the same prices in every faction and make Patriot the most expensive AA.
private _aaMax=0;
{if(([(_x select 3)]call ACW_fnc_defenceProfile)select 0=="sam")then{_aaMax=_aaMax max(_x select 4);};}forEach _catalog;
{private _n=toLower((_x select 3)+" "+(_x select 2));if(_n find "patriot">=0 || {_n find "mim104">=0})then{_x set[4,(_aaMax+1500)max 6000];};}forEach _catalog;
private _categories='''))
edit('acw/war/fn_defenceBuild.sqf',lambda s:s.replace('private _at=[_position', '''if(toLower _class find "mim104">=0 || {toLower _class find "patriot">=0})then{_price=6000;_hqCost=1400;};
if(((ACW_war get "hq")select 0)<_hqCost || {!_automatic && {DCW_SCORE<_price}})exitWith{if(!_automatic)then{hint "Patriot: нужно 6000 очков и 1400 ресурса штаба.";};false};
private _at=[_position'''))
edit('acw/war/fn_defenceTick.sqf',lambda s:s.replace('private _radar=(_radars findIf{_x distance2D _sam<12000 && {_x distance2D _incoming<16000}})>=0;','private _radar=[_sam,_incoming]call ACW_fnc_radarSupport;').replace('if(_radar)then{1}else{0.45}', 'if(_radar)then{1}else{if((_profile select 2)>30000)then{0}else{0.45}}'))
edit('acw/war/fn_airNetwork.sqf',lambda s:s.replace('_x distance2D _sensor<20000','_x distance2D _sensor<40000').replace('private _target=(_contacts select 0)select 0;','''private _target=(_contacts select 0)select 0;
   private _patriot=(_profile select 2)==34000;
   private _supported=[_v,_target]call ACW_fnc_radarSupport;
   private _large=(sizeOf typeOf _target)>28;
   private _key=str _target;private _track=_v getVariable["ACW_track",["",time]];
   if(_track select 0!=_key)then{_track=[_key,time];_v setVariable["ACW_track",_track];};
   private _ready=!_patriot || {_supported && {_v distance _target<([18000,34000]select _large)} && {time-(_track select 1)>([8,3]select _large)}};
   if(_ready)then{''').replace('forEach crew _v;\n  };','forEach crew _v;\n   };\n  };')+ '\n{if(_x isKindOf "Plane" && {_x getVariable["ACW_directorEntity",false]})then{[_x]call ACW_fnc_airWeapons;};}forEach _platforms;\n')
print(backup)
