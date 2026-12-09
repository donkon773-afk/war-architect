if (!hasInterface) exitWith {};
waitUntil {uiSleep 0.2;missionNamespace getVariable ["CTI_Init_Client",false] && {!isNull player} && {!isNil "CTI_COM_SET_CLIENT"}};
waitUntil {uiSleep 0.2;!isNil {group player getVariable "cti_order"}};
WA_BECTI_openZeus={
    if (isRemoteExecuted) exitWith {};
    private _unit=player;private _request=floor random 1000000000;
    [_unit,_request] remoteExecCall ["NeroOP_fnc_bectiZeus",2];
    private _deadline=diag_tickTime+15;
    waitUntil {uiSleep 0.1;((_unit getVariable ["WA_BECTI_zeusResult",[-1]])#0)==_request || {diag_tickTime>_deadline} || {player!=_unit}};
    if (player!=_unit) exitWith {};
    private _result=_unit getVariable ["WA_BECTI_zeusResult",[-1,false,"Нет ответа сервера на запрос Zeus"]];
    if ((_result#0)!=_request || {!(_result#1)}) exitWith {systemChat (_result#2);};
    waitUntil {uiSleep 0.1;!isNull getAssignedCuratorLogic _unit || {diag_tickTime>_deadline}};
    if (isNull getAssignedCuratorLogic _unit) exitWith {systemChat "Назначение Zeus ещё не получено клиентом. Повторите вход.";};
    closeDialog 0;openCuratorInterface;
};
WA_BECTI_openElection={if (isRemoteExecuted) exitWith {};["OPEN"] call NeroOP_fnc_bectiElectionUI;};
WA_BECTI_takeCommand={[] call WA_BECTI_openElection;};
WA_BECTI_designateKinzhal={
    params ["_unit"];
    if (isNull _unit || {!isPlayer _unit}) exitWith {};
    private _vehicle=vehicle _unit;
    if (_vehicle==_unit || {typeOf _vehicle!="WA_MiG31K_OPFOR"} || {driver _vehicle!=_unit}) exitWith {systemChat "Назначить точку «Кинжалу» может только пилот МиГ-31К.";};
    private _old=uiNamespace getVariable ["WA_BECTI_kh47MapEH",-1];
    if (_old>=0) then {removeMissionEventHandler ["MapSingleClick",_old];};
    uiNamespace setVariable ["WA_BECTI_kh47Pending",_vehicle];
    private _handler=addMissionEventHandler ["MapSingleClick",{
        params ["_units","_position","_alt","_shift"];
        private _vehicle=uiNamespace getVariable ["WA_BECTI_kh47Pending",objNull];
        private _id=uiNamespace getVariable ["WA_BECTI_kh47MapEH",-1];
        if (_id>=0) then {removeMissionEventHandler ["MapSingleClick",_id];};
        uiNamespace setVariable ["WA_BECTI_kh47MapEH",-1];
        uiNamespace setVariable ["WA_BECTI_kh47Pending",nil];
        if (isNull _vehicle || {!alive _vehicle} || {!local _vehicle} || {driver _vehicle!=player}) exitWith {systemChat "Назначение отменено: самолёт больше не у вас.";true};
        private _targetATL=+_position;_targetATL pushBack 0;
        private _targetASL=ATLToASL _targetATL;
        _vehicle setVariable ["NeroMS_launchTarget",[_targetASL,serverTime+300,clientOwner],true];
        _vehicle setVariable ["WA_BECTI_kh47TargetGrid",mapGridPosition _targetATL];
        diag_log format ["[WA BECTI KINZHAL] target pilot=%1 grid=%2",getPlayerUID player,mapGridPosition _targetATL];
        systemChat format ["Точка «Кинжала» задана: %1. Цель должна быть дальше 1 км.",mapGridPosition _targetATL];
        openMap false;
        true
    }];
    uiNamespace setVariable ["WA_BECTI_kh47MapEH",_handler];
    openMap true;
    [] spawn {
        waitUntil {uiSleep 0.05;!isNull findDisplay 12 || {isNil {uiNamespace getVariable "WA_BECTI_kh47Pending"}}};
        private _display=findDisplay 12;
        if (!isNull _display && {!isNil {uiNamespace getVariable "WA_BECTI_kh47Pending"}}) then {_display displayAddEventHandler ["Unload",{
            private _id=uiNamespace getVariable ["WA_BECTI_kh47MapEH",-1];
            if (!isNil {uiNamespace getVariable "WA_BECTI_kh47Pending"}) then {
                if (_id>=0) then {removeMissionEventHandler ["MapSingleClick",_id];};
                uiNamespace setVariable ["WA_BECTI_kh47MapEH",-1];
                uiNamespace setVariable ["WA_BECTI_kh47Pending",nil];
                systemChat "Выбор точки «Кинжала» отменён.";
            };
        }];};
    };
    systemChat "Кликните ЛКМ по точке на карте. После выбора наведите курсор на KH-47M2 и нажмите «Огонь».";
};
WA_BECTI_atFriendlyAirfield={
    params [["_vehicle",objNull]];
    if (isNull _vehicle || {!alive _vehicle} || {!(_vehicle isKindOf "Air")}) exitWith {false};
    private _side=CTI_P_SideJoined;private _id=_side call CTI_CO_FNC_GetSideID;
    private _world=configFile >> "CfgWorlds" >> worldName;
    private _airports=[[getArray(_world >> "ilsPosition")]];
    {_airports pushBack [getArray(_x >> "ilsPosition")];} forEach ("true" configClasses (_world >> "SecondaryAirports"));
    private _near=_airports findIf {count (_x#0)>=2 && {_vehicle distance2D (_x#0)<450} && {player distance2D (_x#0)<550}}>=0;
    if (!_near) exitWith {false};
    private _towns=_side call CTI_CO_FNC_GetSideTowns;
    private _own=_towns findIf {_x getVariable ["cti_town_sideID",-1]==_id && {_vehicle distance2D _x<1800}}>=0;
    private _hq=_side call CTI_CO_FNC_GetSideHQ;
    _own=_own || {alive _hq && {_vehicle distance2D _hq<1800}};
    private _hostile=_towns findIf {_x getVariable ["cti_town_sideID",2] in [CTI_WEST_ID,CTI_EAST_ID] && {_x getVariable ["cti_town_sideID",2]!=_id} && {_vehicle distance2D _x<700}}>=0;
    _own && {!_hostile}
};
[] spawn {
    waitUntil {uiSleep 0.5;missionNamespace getVariable ["CTI_Init_Client",false] && {!isNull player}};
    private _lastVehicle=objNull;
    while {!(missionNamespace getVariable ["CTI_GameOver",false])} do {
        private _vehicle=vehicle player;
        if (_vehicle==player || {driver _vehicle!=player} || {!alive _vehicle} || {!local _vehicle}) then {_vehicle=objNull;};
        if (!isNull _vehicle && {_vehicle!=_lastVehicle}) then {_vehicle setVariable ["WA_BECTI_autoRearmAt",0];_lastVehicle=_vehicle;};
        if (!isNull _vehicle && {abs speed _vehicle<2} && {!(_vehicle isKindOf "Air") || {isTouchingGround _vehicle}} && {time>=(_vehicle getVariable ["WA_BECTI_autoRearmAt",0])} && {!(_vehicle getVariable ["WA_BECTI_autoRearmBusy",false])}) then {
            private _magazines=magazinesAllTurrets [_vehicle,true];
            private _used=_magazines findIf {private _capacity=getNumber(configFile >> "CfgMagazines" >> (_x#0) >> "count");_capacity>0 && {(_x#2)<_capacity}};
            private _pylons=getAllPylonsInfo _vehicle;
            private _usedPylon=_pylons findIf {private _mag=_x param [3,""];_mag!="" && {(_x param [4,0])<getNumber(configFile >> "CfgMagazines" >> _mag >> "count")}};
            if (!someAmmo _vehicle || {_used>=0} || {_usedPylon>=0}) then {
                private _structures=(CTI_P_SideJoined) call CTI_CO_FNC_GetSideStructures;
                private _depots=[CTI_AMMO,_structures,player] call CTI_CO_FNC_GetSideStructuresByType;
                private _available=[_vehicle,_depots,CTI_SERVICE_AMMO_DEPOT_RANGE] call CTI_UI_Service_GetBaseDepots;
                private _trucks=[_vehicle,CTI_SPECIAL_AMMOTRUCK,CTI_SERVICE_AMMO_TRUCK_RANGE] call CTI_CO_FNC_GetNearestSpecialVehicles;
                private _content=[[],[["Base",_available],["Mobile",_trucks]],[],[]];
                private _ranges=[CTI_SERVICE_AMMO_DEPOT_RANGE,CTI_SERVICE_AMMO_TRUCK_RANGE];
                if (count ([_vehicle,_content,_ranges,1] call CTI_UI_Service_RangeStill)>0) then {
                    private _price=[_vehicle,CTI_SERVICE_PRICE_REAMMO,CTI_SERVICE_PRICE_REAMMO_COEF] call CTI_UI_Service_GetPrice;
                    if ((call CTI_CL_FNC_GetPlayerFunds)>=_price) then {
                        -(_price) call CTI_CL_FNC_ChangePlayerFunds;_vehicle setVariable ["WA_BECTI_autoRearmBusy",true];
                        private _duration=(CTI_SERVICE_AMMO_DEPOT_TIME max CTI_SERVICE_AMMO_TRUCK_TIME)*(if (_vehicle isKindOf "Air") then {CTI_AIR_REARM_RATIO} else {1});
                        _vehicle setVariable ["WA_BECTI_autoRearmAt",time+_duration+20];
                        [_vehicle,_content,_ranges,[CTI_SERVICE_AMMO_DEPOT_TIME,CTI_SERVICE_AMMO_TRUCK_TIME],1] spawn CTI_UI_Service_ProcessRearm;
                        [_vehicle,_duration] spawn {params ["_vehicle","_duration"];uiSleep (_duration+2);if (!isNull _vehicle) then {_vehicle setVariable ["WA_BECTI_autoRearmBusy",false];};};
                    } else {_vehicle setVariable ["WA_BECTI_autoRearmAt",time+30];};
                };
            };
        };
        uiSleep 2;
    };
};
private _last=objNull;private _lastElectionAssignment=[];
while {!(missionNamespace getVariable ["CTI_GameOver",false])} do {
    if (!isNull player && {player!=_last}) then {
        _last=player;
        player addAction ["<t color='#c6ce9b'>War Architect · Арсенал / заказ</t>",{["OPEN"] call NeroOP_fnc_bectiShopUI;},nil,2,false,true,"","alive _target"];
        player addAction ["<t color='#c6ce9b'>War Architect · Голосование командира</t>",{[] call WA_BECTI_openElection;},nil,1.9,false,true,"","alive _target"];
        player addAction ["<t color='#c6ce9b'>War Architect · Планшет управления</t>",{["OPEN"] spawn NeroOP_fnc_bectiHub;},nil,1.8,false,true,"","alive _target"];
        player addAction ["<t color='#ffcc66'>MiG-31K · Назначить точку «Кинжалу»</t>",{[_this#1] call WA_BECTI_designateKinzhal;},nil,1.7,false,true,"","alive _target && {typeOf (vehicle _target)=='WA_MiG31K_OPFOR'} && {driver (vehicle _target)==_target}"];
    };
    if (!isNull player) then {
        private _assignment=player getVariable ["WA_BECTI_electionAssignment",[]];
        if (count _assignment>0 && {!(_assignment isEqualTo _lastElectionAssignment)}) then {
            _lastElectionAssignment=+_assignment;
            if ((CTI_P_SideJoined call CTI_CO_FNC_GetSideCommander)==group player) then {
                0 call CTI_COM_SET_CLIENT;
                systemChat "Вы избраны командиром стороны. Откройте планшет управления.";
            };
        };
    };
    uiSleep 1;
};
