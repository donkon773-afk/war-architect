/*
    A38_fnc_playerNotify — client notification about service points and rank.
    Params: 0 text, 1 points, 2 rank
*/
params ["_text", "_points", "_rank"];
if (!hasInterface) exitWith {};
A38_MY_POINTS = _points;
A38_MY_RANK = _rank;
hint _text;
systemChat _text;
