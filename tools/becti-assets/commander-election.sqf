/* Ten-second human commander election. The native BECTI AI-commander loop
   takes over when no human candidate reaches the normal BECTI vote ratio. */
params [["_mode","INIT"],["_caller",objNull],["_candidate",grpNull],["_request",-1]];

if (_mode=="INIT") exitWith {
    if (!isServer) exitWith {};
    [] spawn {
        waitUntil {sleep 0.25;missionNamespace getVariable ["CTI_Init_Server",false]};
        private _getCandidates={
            params ["_side","_logic"];
            private _teams=(_logic getVariable ["cti_teams",[]])-[grpNull];
            _teams select {!isNull _x && {side _x==_side} && {!isNull leader _x} && {alive leader _x} && {isPlayer leader _x} && {{alive _x} count units _x>0}};
        };
        private _eligibilityKey={params ["_teams",["_status","NO_COMMANDER"]];private _uids=_teams apply {getPlayerUID leader _x};_uids sort true;[_status,_uids]};
        private _start={
            params ["_side","_logic","_teams"];
            if (count _teams==0) exitWith {};
            private _id=format ["%1_%2_%3",_side,floor serverTime,floor random 1000000];
            private _state=[_id,serverTime+10,+_teams,[],"OPEN","PENDING",[_teams] call _eligibilityKey];
            _logic setVariable ["WA_BECTI_commanderElection",_state,true];
            diag_log format ["[WarArchitect BECTI ELECTION] OPEN side=%1 id=%2 duration=10 candidates=%3",_side,_id,count _teams];
        };
        private _finish={
            params ["_side","_logic","_state"];
            if (count _state<5 || {(_state#4)!="OPEN"} || {serverTime<(_state#1)}) exitWith {};
            private _teams=[_side,_logic] call _getCandidates;
            private _candidates=(_state#2) select {_x in _teams};
            // BECTI's native ejection vote computes its threshold from all
            // human-led side groups, including temporarily dead leaders.
            private _eligible=(_side call CTI_CO_FNC_GetSidePlayerGroups)-[grpNull];
            private _ratio=missionNamespace getVariable ["CTI_VOTE_RATIO",0.51];
            private _needed=((ceil ((count _eligible)*_ratio)) max 1);
            private _votes=_state#3;
            private _winner=grpNull;private _winnerVotes=-1;
            {
                private _group=_x;
                private _tally={(_x#1) isEqualTo _group} count _votes;
                if (_tally>_winnerVotes) then {_winner=_group;_winnerVotes=_tally;};
            } forEach _candidates;
            private _current=_side call CTI_CO_FNC_GetSideCommander;
            private _currentIsPlayer=!isNull _current && {alive leader _current} && {isPlayer leader _current};
            if (_currentIsPlayer) then {_winner=_current;_winnerVotes=_needed;};
            if (_winnerVotes<_needed || {!(_winner in _teams)}) then {_winner=grpNull;};
            private _outcome="NO_CANDIDATE";
            if (_currentIsPlayer) then {_outcome=format ["PLAYER:%1",name leader _current];};
            if (!isNull _winner && {!_currentIsPlayer}) then {
                if (isPlayer leader _winner) then {
                    _logic setVariable ["cti_commander",_winner,true];
                    _logic setVariable ["cti_ai_commander",false,true];
                    _logic setVariable ["cti_ai_commander_group",grpNull,true];
                    (leader _winner) setVariable ["WA_BECTI_electionAssignment",[_state#0,serverTime],true];
                    _outcome=format ["PLAYER:%1",name leader _winner];
                };
            };
            if (isNull _winner && {!_currentIsPlayer}) then {
                private _aiGroup=_logic getVariable ["cti_ai_commander_group",grpNull];
                _outcome=if ((_logic getVariable ["cti_ai_commander",false]) && {!isNull _aiGroup} && {alive leader _aiGroup}) then {format ["AI:%1",name leader _aiGroup]} else {"AI_PENDING"};
            };
            _state set [4,"CLOSED"];
            _state set [5,_outcome];
            _logic setVariable ["WA_BECTI_commanderElection",_state,true];
            diag_log format ["[WarArchitect BECTI ELECTION] CLOSE side=%1 id=%2 votes=%3 required=%4 result=%5",_side,_state#0,_winnerVotes,_needed,_outcome];
        };
        while {!(missionNamespace getVariable ["CTI_GameOver",false])} do {
            {
                private _side=_x;
                private _logic=_side call CTI_CO_FNC_GetSideLogic;
                private _state=_logic getVariable ["WA_BECTI_commanderElection",[]];
                if (count _state>=5 && {(_state#4)=="OPEN"} && {serverTime>=(_state#1)}) then {[_side,_logic,_state] call _finish;};
                private _commander=_side call CTI_CO_FNC_GetSideCommander;
                private _humanActive=!isNull _commander && {alive leader _commander} && {isPlayer leader _commander};
                private _aiGroup=_logic getVariable ["cti_ai_commander_group",grpNull];
                private _aiActive=(_logic getVariable ["cti_ai_commander",false]) && {!isNull _aiGroup} && {alive leader _aiGroup};
                _state=_logic getVariable ["WA_BECTI_commanderElection",[]];
                if (!_humanActive && {!_aiActive}) then {
                    private _teams=[_side,_logic] call _getCandidates;
                    if (count _teams>0) then {
                        private _status=if (_humanActive) then {"PLAYER:"+(getPlayerUID leader _commander)} else {if (_aiActive) then {"AI"} else {"NO_COMMANDER"}};
                        private _decision=[_state,[_teams,_status] call _eligibilityKey,!_humanActive && {!_aiActive}] call NeroOP_fnc_bectiElectionState;
                        _state=_decision#1;
                        if !(_state isEqualTo (_logic getVariable ["WA_BECTI_commanderElection",[]])) then {_logic setVariable ["WA_BECTI_commanderElection",_state,true];};
                        if (_decision#0) then {[_side,_logic,_teams] call _start;};
                    };
                };
            } forEach [west,east];
            sleep 0.25;
        };
    };
};

if (!isServer || {_mode!="VOTE"} || {isNull _caller} || {!isPlayer _caller} || {!(_request isEqualType 0)} || {!finite _request}) exitWith {};
if (isRemoteExecuted && {remoteExecutedOwner!=owner _caller}) exitWith {};
private _side=side group _caller;
if (!alive _caller || {!(_side in [west,east])}) exitWith {};
private _logic=_side call CTI_CO_FNC_GetSideLogic;
private _current=_side call CTI_CO_FNC_GetSideCommander;
if (!isNull _current && {alive leader _current} && {isPlayer leader _current}) exitWith {_caller setVariable ["WA_BECTI_electionVoteResult",[_request,false,"У стороны уже есть командир-игрок"],true];};
private _teams=(_logic getVariable ["cti_teams",[]])-[grpNull];
_teams=_teams select {!isNull _x && {side _x==_side} && {!isNull leader _x} && {alive leader _x} && {isPlayer leader _x} && {{alive _x} count units _x>0}};
private _aiGroup=_logic getVariable ["cti_ai_commander_group",grpNull];
if ((_logic getVariable ["cti_ai_commander",false]) && {!isNull _aiGroup} && {alive leader _aiGroup}) then {_teams=_teams select {isPlayer leader _x};};
if (!(_candidate in _teams)) exitWith {_caller setVariable ["WA_BECTI_electionVoteResult",[_request,false,"Выбранный кандидат больше не доступен"],true];};
private _state=_logic getVariable ["WA_BECTI_commanderElection",[]];
if (count _state<5 || {(_state#4)!="OPEN"} || {serverTime>=(_state#1)}) then {
    private _id=format ["%1_%2_%3",_side,floor serverTime,floor random 1000000];
    private _uids=_teams apply {getPlayerUID leader _x};_uids sort true;
    _state=[_id,serverTime+10,+_teams,[],"OPEN","PENDING",["NO_COMMANDER",_uids]];
    _logic setVariable ["WA_BECTI_commanderElection",_state,true];
    diag_log format ["[WarArchitect BECTI ELECTION] OPEN side=%1 id=%2 duration=10 candidates=%3 source=player",_side,_id,count _teams];
};
if !(_candidate in (_state#2)) exitWith {_caller setVariable ["WA_BECTI_electionVoteResult",[_request,false,"Этот кандидат не участвует в текущем голосовании"],true];};
private _uid=getPlayerUID _caller;
private _votes=_state#3;
if ((_votes findIf {(_x#0)==_uid})>=0) exitWith {_caller setVariable ["WA_BECTI_electionVoteResult",[_request,false,"Ваш голос уже учтён"],true];};
_votes pushBack [_uid,_candidate];
_state set [3,_votes];
_logic setVariable ["WA_BECTI_commanderElection",_state,true];
_caller setVariable ["WA_BECTI_electionVoteResult",[_request,true,format ["Голос принят. До завершения %1 сек.",ceil ((_state#1)-serverTime)]],true];
diag_log format ["[WarArchitect BECTI ELECTION] VOTE side=%1 id=%2 uid=%3 candidate=%4 total=%5",_side,_state#0,_uid,_candidate,count _votes];
