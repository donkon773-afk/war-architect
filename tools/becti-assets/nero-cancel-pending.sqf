/* Cancel an outstanding side request when a human commander takes control.
   Removing the pending id makes any late bridge reply fail the runtime's
   request-id check, even if the human leaves before that reply arrives. */
params ["_key","_pending","_out"];
if (count _pending==0) exitWith {false};
private _id=_pending#0;
["deleteKey",["NeroBECTI_out",_id]] call _out;
WA_NERO_pending deleteAt _key;
diag_log format ["[WA NERO BECTI] CANCELLED side=%1 id=%2 reason=HUMAN_COMMANDER",_key,_id];
true
