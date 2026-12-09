// Public RPC: all prices, classes, side and delivery location are server-owned.
params ["_buyer","_rows","_id"];
if (!isServer || {isNull _buyer} || {!isPlayer _buyer} || {!alive _buyer} || {isRemoteExecuted && {remoteExecutedOwner!=owner _buyer}}) exitWith {};
if (!(_id isEqualType 0) || {!finite _id} || {_id<0} || {!(_rows isEqualType [])} || {count _rows==0} || {_rows findIf {!(_x isEqualType []) || {count _x<2 || {count _x>3}} || {!((_x#0) isEqualType 0)} || {!((_x#1) isEqualType true)} || {count _x==3 && {!((_x#2) isEqualType []) || {count (_x#2)<2} || {(_x#2) findIf {!(_x isEqualType 0) || {!finite _x}}>=0}}} }>=0}) exitWith {};
private _seen=_buyer getVariable ["WA_BECTI_orderSeen",[]];
if (_id in _seen) exitWith {};
private _group=group _buyer;
private _oldWorker=_group getVariable ["WA_BECTI_orderWorker",scriptNull];
private _liveOrder=false;
if (_group getVariable ["WA_BECTI_orderBusy",false]) then {
    _liveOrder=!isNull _oldWorker && {!scriptDone _oldWorker};
    if (!_liveOrder) then {
        // A worker may terminate on an SQF runtime error before its normal unlock.
        // Recover only a dead/missing owner, never by age alone.
        _group setVariable ["WA_BECTI_orderBusy",false,true];
        _group setVariable ["WA_BECTI_orderWorker",nil];
        _group setVariable ["WA_BECTI_orderToken",nil];
        diag_log format ["[WA BECTI SHOP] recovered orphan order lock group=%1",_group];
    };
};
if (_liveOrder) exitWith {_buyer setVariable ["WA_BECTI_orderResult",[_id,[[false,"Предыдущий заказ ещё выполняется"]],true],true];};
_seen pushBack _id;if (count _seen>128) then {_seen deleteAt 0;};_buyer setVariable ["WA_BECTI_orderSeen",_seen];
private _token=format ["%1:%2:%3:%4",getPlayerUID _buyer,_id,serverTime,diag_frameNo];
_group setVariable ["WA_BECTI_orderBusy",true,true];
_group setVariable ["WA_BECTI_orderToken",_token];
private _worker=[_buyer,+_rows,_id,_group,_token] spawn {
    params ["_buyer","_rows","_id","_group","_token"];
    private _results=[];private _purchase=compile preprocessFileLineNumbers "warArchitect\shopPurchase.sqf";
    {
        private _result=if (isNull _buyer || {!alive _buyer} || {group _buyer!=_group}) then {[false,"Покупатель недоступен или сменил отряд"]} else {[_buyer,_x#0,_x#1,_x param [2,[]]] call _purchase};
        _results pushBack _result;
        _buyer setVariable ["WA_BECTI_orderResult",[_id,+_results,false],true];
        sleep 0.05;
    } forEach _rows;
    if (!isNull _group && {(_group getVariable ["WA_BECTI_orderToken",""]) isEqualTo _token}) then {
        _group setVariable ["WA_BECTI_orderBusy",false,true];
        _group setVariable ["WA_BECTI_orderWorker",nil];
        _group setVariable ["WA_BECTI_orderToken",nil];
    };
    if (!isNull _buyer) then {_buyer setVariable ["WA_BECTI_orderResult",[_id,_results,true],true];};
};
_group setVariable ["WA_BECTI_orderWorker",_worker];
// Independent watchdog releases the public UI lock if the worker aborts.
[_buyer,_group,_id,_token,_worker] spawn {
    params ["_buyer","_group","_id","_token","_worker"];
    waitUntil {sleep 0.5; isNull _group || {scriptDone _worker}};
    if (!isNull _group && {(_group getVariable ["WA_BECTI_orderToken",""]) isEqualTo _token} && {_group getVariable ["WA_BECTI_orderBusy",false]}) then {
        _group setVariable ["WA_BECTI_orderBusy",false,true];
        _group setVariable ["WA_BECTI_orderWorker",nil];
        _group setVariable ["WA_BECTI_orderToken",nil];
        if (!isNull _buyer) then {
            private _result=_buyer getVariable ["WA_BECTI_orderResult",[]];
            private _rowsDone=if (count _result>1 && {(_result#0)==_id}) then {+(_result#1)} else {[]};
            _rowsDone pushBack [false,"Обработка заказа прервана; блокировка снята, отправьте новый заказ"];
            _buyer setVariable ["WA_BECTI_orderResult",[_id,_rowsDone,true],true];
        };
        diag_log format ["[WA BECTI SHOP] released aborted order lock group=%1 order=%2",_group,_id];
    };
};
