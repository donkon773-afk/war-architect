/* Pure decision: ask the adviser now? Returns [send, reasons].
   - never while a request is in flight or inside the minimum gap since the last one
     (the gap caps cost whatever happens on the battlefield);
   - otherwise as soon as something important happened, most severe first, at most four reasons;
   - otherwise only when the routine interval has elapsed.
   Reasons are strings such as "TOWN_LOST:Nur", "HEAVY_LOSSES", "NEW_THREAT:Tank",
   "TOWN_CAPTURED:Rasman" or "INTERVAL". Time is an input so the function stays pure. */
params ["_now","_last","_interval","_minGap","_events","_inFlight"];
if (_inFlight || {_now<_last+_minGap}) exitWith {[false,[]]};
if (count _events>0) exitWith {
 private _reasons=[];
 {
  private _kind=_x;
  {if ((_x splitString ":")#0==_kind && {count _reasons<4}) then {_reasons pushBackUnique _x;};} forEach _events;
 } forEach ["TOWN_LOST","HEAVY_LOSSES","NEW_THREAT","TOWN_CAPTURED"];
 // An unknown event kind still triggers a request; it just ranks last.
 {if (count _reasons<4) then {_reasons pushBackUnique _x;};} forEach _events;
 [true,_reasons]
};
if (_now>=_last+_interval) exitWith {[true,["INTERVAL"]]};
[false,[]]
