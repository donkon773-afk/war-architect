/*
    Read-only, defensive extraction of A3U vehicleRadar / vehicleSam template
    class allowlists. The caller supplies the faction value; no game objects or
    mission state are read or changed here.

    Input:  [templateValue]
            templateValue is a STRING or ARRAY of class-name strings. Empty
            string/array means that the faction has no configured class.
    Output: [BOOL valid, ARRAY classNames, STRING reason]
*/
if !(_this isEqualType [] && {count _this == 1}) exitWith {[false, [], "INVALID_INPUT"]};

private _value = _this select 0;
if (_value isEqualType "") exitWith {
	if (_value isEqualTo "") exitWith {[true, [], "OK"]};
	if (count _value > 128) exitWith {[false, [], "CLASS_NAME_TOO_LONG"]};
	[true, [_value], "OK"]
};
if !(_value isEqualType []) exitWith {[false, [], "INVALID_TEMPLATE_TYPE"]};
if (count _value > 32) exitWith {[false, [], "TOO_MANY_CLASSES"]};

private _classes = [];
private _valid = true;
private _reason = "OK";
{
	if !(_x isEqualType "") exitWith {_valid = false; _reason = "CLASS_NOT_STRING"};
	if (_x isEqualTo "") then {continue};
	if (count _x > 128) exitWith {_valid = false; _reason = "CLASS_NAME_TOO_LONG"};
	_classes pushBackUnique _x;
} forEach _value;
if (!_valid) exitWith {[false, [], _reason]};
[true, _classes, "OK"]
