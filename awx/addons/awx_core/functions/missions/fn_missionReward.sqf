/*
    AWX_fnc_missionReward  (pure; executed by SQF-VM in tests/awx-missions-logic.sqf)
    Reward of one mission in resources of the side: base x Missions.rewardMul, x (1 + distance
    from the base / 8 km, at most +150 %), x (1 + 5 % per war tier).

    Arguments: 0 <NUMBER> base reward, 1 <NUMBER> distance from the base (m), 2 <NUMBER> tierWar, 3 <NUMBER> multiplier
    Return: <NUMBER> whole resources
*/
params ["_base", "_distance", "_tier", "_mul"];
round (_base * (_mul max 0) * (1 + (((_distance max 0) / 8000) min 1.5)) * (1 + 0.05 * (_tier max 1)))
