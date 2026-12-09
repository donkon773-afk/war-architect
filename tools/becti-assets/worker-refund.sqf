/* A worker refund is an economy mutation: run it on the server so an open
   purchase ledger can include it. Bind the request to the actual remote owner,
   require the sender to be the side commander, and refund each worker once. */
params ["_worker","_player"];
if (!isServer || {!isRemoteExecuted} || {remoteExecutedOwner<2} || {isNull _worker} || {isNull _player} || {!isPlayer _player} || {owner _player!=remoteExecutedOwner}) exitWith {};
private _group=group _player;private _side=side _group;
if !(_side in [west,east] && {(_side call CTI_CO_FNC_GetSideCommander)==_group}) exitWith {};
private _logic=_side call CTI_CO_FNC_GetSideLogic;
if !(_worker in (_logic getVariable ["cti_workers",[]])) exitWith {};
if (_worker getVariable ["WA_BECTI_workerRefundPaid",false]) exitWith {};
_worker setVariable ["WA_BECTI_workerRefundPaid",true,true];
_worker setDamage 1;
private _refund=round (CTI_BASE_WORKERS_PRICE*.666);
[_side,_refund] call CTI_CO_FNC_ChangeFundsCommander;
diag_log format ["[WA BECTI WORKERS] refunded side=%1 worker=%2 commander=%3 amount=%4",_side,_worker,_group,_refund];
