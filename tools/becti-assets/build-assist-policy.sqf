/* Pure decision: is a builder stuck and in need of help? Returns "ASSIST" or "".
   A worker is stuck when construction sites exist, it is not at the site it should be
   working on (the native worker FSM takes the first unfinished site), it has not moved,
   and it has stood still for a while. Live match 27.10 on Takistan: four WEST builders stood
   still for 11+ minutes (a move order was accepted and dropped without any movement) while
   the sites stayed at 10 %, so the whole WEST army waited for factories that were never built.
   params: now, time the worker last moved (or was first seen), metres moved since then,
   current speed (km/h), distance to the target site (-1 when there is no site), build range,
   time of the last assist for this worker. Time is an input so the function stays pure. */
params ["_now","_stillSince","_moved","_speed","_siteDistance","_buildRange","_lastAssist"];
if (_siteDistance<0) exitWith {""};
if (_siteDistance<=_buildRange) exitWith {""};
if (_moved>5 || {_speed>.5}) exitWith {""};
if (_now-_stillSince<45) exitWith {""};
if (_now-_lastAssist<60) exitWith {""};
"ASSIST"
