from pathlib import Path
r=Path('missions/Australia_CivilWar_2035_Host.australia/acw/war')
p=r/'fn_warAssetClass.sqf';s=p.read_text('utf-8').replace('_role=="mobileAA"','_role in["sam","mobileAA"]');s=s.replace('{(_compact find "strela")>=0}', '{(["strela","sa8","sa9","sa13","9k35","pooktor","osa"]findIf{_compact find _x>=0})>=0}');s=s.replace('ACW_warClassCache set[_key,_result];\nif(_role', '''if(_role in["sam","mobileAA","radar"])then{
 private _modded=_sameSide select{toLower _x find "pook"==0 || {toLower _x find "e22_"==0}};
 if(count _modded>0)then{_result=selectRandom _modded;};
};
ACW_warClassCache set[_key,_result];
if(_role''');# remove final override which overwrites mod selection
s=s.replace('if(_role in["sam","mobileAA"] && {count _preferred==0} && {count _sameSide>0})then{_result=selectRandom _sameSide;ACW_warClassCache set[_key,_result];};','');p.write_text(s,'utf-8')
p=r/'fn_defenceProfile.sqf';s=p.read_text('utf-8').replace('["radar",0,12000]','["radar",0,24000]').replace('["sam",3,8000]','["sam",3,16000]').replace('["sam",2,4500]','["sam",2,6000]');p.write_text(s,'utf-8')
p=r/'fn_airNetwork.sqf';s=p.read_text('utf-8');s+='''
// Immediate native engagement for AI AA; observations still come from engine sensors.
{
 private _v=_x;private _profile=[typeOf _v]call ACW_fnc_defenceProfile;
 if(_profile select 0=="sam" && {{isPlayer _x}count crew _v==0} && {time>(_v getVariable["ACW_aaOrderAt",0])})then{
  _v setVariable["ACW_aaOrderAt",time+3];
  private _side=side group effectiveCommander _v;
  private _contacts=(getSensorTargets _v)select{private _t=_x select 0;alive _t && {_t isKindOf "Air"} && {_v distance _t<(_profile select 2)} && {(_side getFriend(side group effectiveCommander _t))<0.6}};
  if(count _contacts>0)then{
   private _target=(_contacts select 0)select 0;
   { _x setSkill["spotDistance",0.95];_x setSkill["spotTime",0.95];_x reveal[_target,4];_x doTarget _target;_x doFire _target;}forEach crew _v;
  };
 };
}forEach _platforms;
''';p.write_text(s,'utf-8')
