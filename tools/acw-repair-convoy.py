from pathlib import Path
r=Path('missions/Australia_CivilWar_2035_Host.australia/acw')
p=r/'functions.hpp';s=p.read_text('utf-8').replace('class warAirTick {};','class warAirTick {}; class warConvoyTick {};');p.write_text(s,'utf-8')
p=r/'war/fn_warTick.sqf';s=p.read_text('utf-8').replace('[]call ACW_fnc_warAirTick;','[]call ACW_fnc_warAirTick;\n[]call ACW_fnc_warConvoyTick;');p.write_text(s,'utf-8')
p=r/'war/fn_warRestore.sqf';s=p.read_text('utf-8');s='''private _oldConvoy=ACW_war getOrDefault["convoyEvent",createHashMap];
if(count _oldConvoy>0)then{[_oldConvoy get "objects",_oldConvoy get "groups"]call ACW_fnc_warCleanup;deleteMarker "ACW_convoyEvent";};
ACW_war set["convoyEvent",createHashMap];ACW_war set["nextConvoy",time+240];
'''+s;p.write_text(s,'utf-8')
