/* Pure enemy-sector clearance. forEach supplies the owner's actual index;
   findIf does not provide a new _forEachIndex and can inherit an outer one. */
params ["_owners","_positions","_side","_position",["_margin",2200]];
private _safe=true;
{if (_x==1-_side && {(_positions#_forEachIndex) distance2D _position<_margin}) exitWith {_safe=false;};} forEach _owners;
_safe
