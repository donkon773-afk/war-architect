/*
    AWX_fnc_missionDesc
    Task description of a mission kind, for the offer tooltip and the BIS task.

    Arguments: 0 <STRING> kind, 1 <STRING> target label, 2 <NUMBER> need (seconds or kills), 3 <NUMBER> radius
    Return: <STRING>
*/
params [["_type", "", [""]], ["_label", "", [""]], ["_need", 0, [0]], ["_radius", 0, [0]]];
switch (_type) do {
    case "capture": { format ["Захватите «%1» для своей стороны. Подойдите к флагу зоны и удерживайте действие «Захватить флаг для своей стороны». Противников в зоне должно быть не больше чем вдвое против ваших бойцов.", _label] };
    case "recon": { format ["Разведайте «%1»: пробудьте в радиусе %2 м от центра зоны %3 с подряд.", _label, round _radius, round _need] };
    case "hunt": { format ["Уничтожьте %1 бойцов противника в районе «%2» (радиус %3 м). Засчитываются убийства вашей стороны.", round _need, _label, round _radius] };
    case "delivery": { format ["Доставьте грузовик со снабжением в «%1»: он отмечен на карте. Задание провалено, если грузовик уничтожен.", _label] };
    default { _label };
}
