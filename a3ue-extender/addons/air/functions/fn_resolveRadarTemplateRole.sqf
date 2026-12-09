/*
    Resolve the observer role for one class from A3U template arrays.
    Aegis NATO Tropical v12.0.3 reverses one radar/SAM pair in its template.
    These exact class overrides correct only the extender's observer labels;
    they do not change A3U spawn behavior or object configuration.

    Params: [className, vehicleRadarClasses, vehicleSamClasses]
    Returns: [valid, role, reason]
*/
if !(_this isEqualType [] && {count _this == 3}) exitWith {[false, "", "INVALID_INPUT"]};
params ["_class", "_radarClasses", "_samClasses"];
if !(_class isEqualType "" && {_class isNotEqualTo ""}) exitWith {[false, "", "CLASS_INVALID"]};
if !(_radarClasses isEqualType [] && {_samClasses isEqualType []}) exitWith {[false, "", "TEMPLATE_LIST_INVALID"]};
if ((_radarClasses findIf {!(_x isEqualType "")}) >= 0 || {(_samClasses findIf {!(_x isEqualType "")}) >= 0}) exitWith {
	[false, "", "TEMPLATE_CLASS_INVALID"]
};

private _inRadarTemplate = _class in _radarClasses;
private _inSamTemplate = _class in _samClasses;
if !(_inRadarTemplate || {_inSamTemplate}) exitWith {[false, "", "TEMPLATE_CLASS_UNKNOWN"]};
if (_inRadarTemplate && {_inSamTemplate}) exitWith {[false, "", "TEMPLATE_ROLE_AMBIGUOUS"]};

private _compatibilityRole = switch (_class) do {
	case "B_T_SAM_System_03_F": {"SAM"};
	case "B_T_Radar_System_01_F": {"RADAR"};
	default {""};
};
if (_compatibilityRole isNotEqualTo "") exitWith {[true, _compatibilityRole, "A3U_AEGIS_TROPICAL_ROLE_OVERRIDE"]};

[true, if (_inRadarTemplate) then {"RADAR"} else {"SAM"}, "TEMPLATE_ROLE"]
