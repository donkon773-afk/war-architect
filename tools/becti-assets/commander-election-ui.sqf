params [["_mode","OPEN"]];
if (!hasInterface || {isRemoteExecuted}) exitWith {};
disableSerialization;
if (_mode=="OPEN") exitWith {
    private _existing=findDisplay 88210;
    if (!isNull _existing) exitWith {};
    if (dialog) then {closeDialog 0;};
    createDialog "WarArchitectBectiElection";
    private _display=findDisplay 88210;
    if (isNull _display) exitWith {systemChat "Не удалось открыть голосование командира.";};
    private _side=CTI_P_SideJoined;
    private _logic=_side call CTI_CO_FNC_GetSideLogic;
    private _groups=(_side call CTI_CO_FNC_GetSideGroups)-[grpNull];
    _groups=_groups select {!isNull _x && {side _x==_side} && {!isNull leader _x} && {alive leader _x} && {isPlayer leader _x} && {{alive _x} count units _x>0}};
    uiNamespace setVariable ["WA_BECTI_electionCandidates",_groups];
    private _list=_display displayCtrl 88211;lbClear _list;
    {
        private _leader=leader _x;
        private _name=name _leader;
        private _i=_list lbAdd _name;
        _list lbSetValue [_i,_forEachIndex];
        _list lbSetData [_i,str _x];
    } forEach _groups;
    _list lbSetCurSel 0;
    (_display displayCtrl 88213) ctrlEnable (count _groups>0);
    private _state=_logic getVariable ["WA_BECTI_commanderElection",[]];
    private _text=if (count _state>=5 && {(_state#4)=="OPEN"} && {serverTime<(_state#1)}) then {format ["Идёт голосование · осталось %1 сек.",ceil ((_state#1)-serverTime)]} else {"Выберите кандидата. Голосование будет идти 10 секунд."};
    if (count _groups==0) then {_text="Нет доступных живых кандидатов со стороны.";};
    (_display displayCtrl 88212) ctrlSetText _text;
    [_display] spawn {
        disableSerialization;params ["_display"];
        while {!isNull _display} do {
            private _side=CTI_P_SideJoined;private _logic=_side call CTI_CO_FNC_GetSideLogic;
            private _state=_logic getVariable ["WA_BECTI_commanderElection",[]];
            private _text="Выберите кандидата. Голосование будет идти 10 секунд.";
            if (count _state>=5) then {
                if ((_state#4)=="OPEN" && {serverTime<(_state#1)}) then {_text=format ["Идёт голосование · осталось %1 сек. · голосов: %2",ceil ((_state#1)-serverTime),count (_state#3)];} else {
                    if (count _state>=6) then {_text=format ["Голосование завершено · %1",_state#5];} else {_text="Голосование завершено.";};
                };
            };
            private _result=player getVariable ["WA_BECTI_electionVoteResult",[-1,false,""]];
            private _pending=uiNamespace getVariable ["WA_BECTI_electionRequest",-2];
            if ((_result#0)==_pending && {_pending>=0}) then {_text=_result#2;};
            (_display displayCtrl 88212) ctrlSetText _text;
            uiSleep 0.25;
        };
    };
};
if (_mode=="VOTE") exitWith {
    private _display=findDisplay 88210;if (isNull _display) exitWith {};
    private _list=_display displayCtrl 88211;private _index=lbCurSel _list;
    private _groups=uiNamespace getVariable ["WA_BECTI_electionCandidates",[]];
    if (_index<0 || {_index>=count _groups}) exitWith {(_display displayCtrl 88212) ctrlSetText "Выберите кандидата из списка.";};
    private _request=floor random 1000000000;uiNamespace setVariable ["WA_BECTI_electionRequest",_request];
    ["VOTE",player,_groups#_index,_request] remoteExecCall ["NeroOP_fnc_bectiElection",2];
};
