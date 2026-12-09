/* Runs service jobs in native order through _execute and stops before any
   further (paid) job once one ends with INEFFECTIVE or INVALID. _execute takes
   a job row and returns DONE, ABORT, NO_SOURCE, NO_FUNDS, SKIPPED, INEFFECTIVE
   or INVALID. Returns the [job, outcome] log; pure apart from _execute. */
params ["_jobs","_execute"];
private _log=[];
{
 if (count _log>0 && {((_log#(count _log-1))#1) in ["INEFFECTIVE","INVALID","NO_SOURCE"]}) exitWith {};
 _log pushBack [_x#0,_x call _execute];
} forEach _jobs;
_log
