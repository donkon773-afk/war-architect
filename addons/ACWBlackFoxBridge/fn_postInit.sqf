call compile preprocessFileLineNumbers "blackfox_bridge\runtime.sqf";

// Client side: radio quick menu (rebindable through CBA) and "." chat prefix for free text.
if(hasInterface)then{
 []spawn{
  waitUntil{sleep 1;!isNull player && {!isNull findDisplay 46}};
  if(isClass(configFile>>"CfgPatches">>"cba_keybinding"))then{
   ["BlackFox","bf_radio_menu",["Рация: связь со штабом","Быстрое меню радиосообщений (цифра — отправить)"],{[]call BF_fnc_radioOpen;true},{},[199,[false,false,false]]]call CBA_fnc_addKeybind;
   ["BlackFox","bf_radio_text",["Рация: свой текст штабу","Поле ввода: команда или вопрос штабу своими словами"],{[]spawn BF_fnc_radioText;true},{},[199,[true,false,false]]]call CBA_fnc_addKeybind;
  };
  addMissionEventHandler["HandleChatMessage",{
   params["_channel","_owner","_from","_text","_person"];
   if(_person isEqualTo player && {_text select[0,1]=="."} && {count _text>2})exitWith{[player,_text select[1]]call BF_fnc_radioTransmit;true};
   false
  }];
 };
};

if(!isServer)exitWith{};
[]spawn{
 waitUntil{sleep 2;missionNamespace getVariable["ACW_ready",false]};
 if(missionNamespace getVariable["BF_running",false])exitWith{};
 BF_running=true;
 BF_channel=if(toLower missionName find "qa">=0)then{"qa"}else{"live"};
 if(("BFBridge" callExtension("version|"+BF_channel))!="2")exitWith{BF_running=false;diag_log "[BF] Transport extension missing";};
 BF_session=format["%1_%2",floor(diag_tickTime*1000),floor(random 999999)];
 BF_seen=createHashMap;BF_acks=[];BF_groups=createHashMap;BF_targets=createHashMap;BF_serial=0;BF_radio=[];
 diag_log format["[BF] Bridge online channel=%1 session=%2",BF_channel,BF_session];
 private _nextState=0;
 while{true}do{
  if(!(missionNamespace getVariable["ACW_persistenceBusy",false]))then{
   // State is heavier than a poll: export every 3 s, read orders every second.
   if(time>=_nextState)then{_nextState=time+3;[]call BF_fnc_state;};
   private _raw="BFBridge"callExtension("poll|"+BF_channel);
   if(_raw!="[]" && {_raw!="ERROR"} && {_raw!=""})then{
    private _packet=parseSimpleArray _raw;
    if(count _packet==2 && {(_packet select 0)==BF_session} && {(_packet select 1)isEqualType []})then{
     private _new=false;
     {if(_forEachIndex>=16)exitWith{};
      private _id=_x param[0,""];
      if(_id!="" && {isNil{BF_seen get _id}})then{
       BF_seen set[_id,true];private _ok=[_x]call BF_fnc_command;
       BF_acks pushBack[_id,_ok];if(count BF_acks>128)then{BF_acks deleteAt 0;};
       _new=true;
      };
     }forEach(_packet select 1);
     // Acknowledge at once so the relay can send the next frame without waiting for the state timer.
     if(_new)then{_nextState=0;};
    };
   };
  };
  sleep 1;
 };
};
