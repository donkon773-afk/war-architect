/* One-player hosted campaign only. Does not read or replace native SP saves. */
if (!hasInterface || {!isServer} || {!isMultiplayer} || {missionNamespace getVariable ["ACW_persistenceInitialized",false]}) exitWith {};
waitUntil {sleep 0.2;missionNamespace getVariable ["ACW_ready",false]};
ACW_persistenceInitialized=true;
ACW_persistenceKey=format ["ACW_FRONTLINE_SAVE_V2_%1_%2",worldName,missionName];
ACW_persistenceBusy=false;ACW_persistenceLastError="";ACW_persistenceSaveEpoch=0;ACW_persistenceLoadEpoch=0;
ACW_persistenceAutosave=false;ACW_persistenceTouched=[];
ACW_persistenceInitial=[count ACW_groups,count (missionNamespace getVariable ["CAMP_OBJS",[]])];
ACW_loadAvailable=true;
private _saved=profileNamespace getVariable [ACW_persistenceKey,[]];
ACW_saveInfo=[false,"",0,0,false];
if (count _saved>0) then {
 private _check=[_saved] call ACW_fnc_persistValidate;
 if (count _saved==17) then {private _e=_saved select 4;ACW_saveInfo=[true,_saved select 3,_e select 0,{_x select 1} count (_saved select 16 select 6),_e select 2,_saved select 14,_saved select 15 select 2];};
 diag_log format ["[ACW][PERSIST] INIT key=%1 found=true valid=%2 reason=%3 stamp=%4",ACW_persistenceKey,_check select 0,_check select 1,_saved param [3,""]];
  if (_check select 0) then {hint "Найдено сохранение Host. В штабе выберите «Загрузить кампанию» до покупок и операций. Автосохранение включится только после вашего сохранения или загрузки.";} else {ACW_persistenceLastError=_check select 1;};
};
if (count _saved==0) then {diag_log format ["[ACW][PERSIST] INIT key=%1 found=false",ACW_persistenceKey];};
ACW_persistenceReady=true;
private _nextSave=diag_tickTime+300;
while {true} do {
 private _curator=missionNamespace getVariable ["ACW_curator",objNull];
 if (!isNull _curator && {!(_curator getVariable ["ACW_persistenceEH",false])}) then {
  _curator setVariable ["ACW_persistenceEH",true];
  { _curator addEventHandler [_x,{
   private _object=_this param [1,objNull];
   if (_object isEqualType objNull && {!isNull _object} && {!(_object isKindOf "Logic")}) then {
    _object setVariable ["ACW_persistZeus",true];_object setVariable["DCW_disable_cache",true];
    ACW_persistenceTouched pushBackUnique _object;
    if (!ACW_persistenceBusy) then {ACW_loadAvailable=false;};
   };
  }];} forEach ["CuratorObjectPlaced","CuratorObjectEdited"];
  _curator addEventHandler ["CuratorGroupPlaced",{
   { _x setVariable ["ACW_persistZeus",true];_x setVariable["DCW_disable_cache",true];ACW_persistenceTouched pushBackUnique _x; } forEach units (_this select 1);
   if (!ACW_persistenceBusy) then {ACW_loadAvailable=false;};
  }];
 };
 if (ACW_loadAvailable && {!ACW_persistenceBusy}) then {
  private _now=[count ACW_groups,count (missionNamespace getVariable ["CAMP_OBJS",[]])];
  if !(_now isEqualTo ACW_persistenceInitial) then {ACW_loadAvailable=false;diag_log format ["[ACW][PERSIST] LOAD_LOCKED player changed the run: %1 -> %2",ACW_persistenceInitial,_now];};
 };
 if (ACW_persistenceBusy && {diag_tickTime-(missionNamespace getVariable ["ACW_persistenceBusySince",diag_tickTime])>120}) then {
  // A script error must not permanently disable manual save UI. Keep autosave off.
  ACW_persistenceBusy=false;ACW_persistenceAutosave=false;ACW_loadAvailable=false;
  ACW_persistenceLastError="Операция сохранения прервана. Предыдущее сохранение сохранено; перезапустите сценарий перед загрузкой.";
 };
 if (ACW_persistenceAutosave && {!ACW_persistenceBusy} && {diag_tickTime>=_nextSave}) then {
  [true] call ACW_fnc_hostSave;_nextSave=diag_tickTime+300;
 };
 sleep 2;
};
