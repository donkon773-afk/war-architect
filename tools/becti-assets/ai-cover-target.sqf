/* Choose the nearest ready friendly ground force that a mobile AntiAir squad
   should cover. Input rows are [role, position, ready]; unseen enemies are not
   consulted. The caller places the launcher behind the selected force. */
params ["_groups","_origin",["_maxDistance",1800],["_fallback",[]]];
private _eligible=["Infantry","InfantryAT","InfantryAA","Mechanized","Armored","Motorized"];
private _bestDistance=1e12;private _bestPosition=[];private _bestRole="";
{
    _x params ["_role","_position",["_ready",false]];
    if (_ready && {_role in _eligible} && {_position isEqualType []} && {count _position>=2}) then {
        private _distance=_origin distance2D _position;
        if (_distance<=_maxDistance && {_distance<_bestDistance}) then {_bestDistance=_distance;_bestPosition=+_position;_bestRole=_role;};
    };
} forEach _groups;
if (_bestRole=="") exitWith {[+_fallback,""]};
[_bestPosition,_bestRole]
