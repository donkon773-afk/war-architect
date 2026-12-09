/*
    AWX_fnc_adGate  (pure)
    Engagement authorization of one air target for one launcher.
    Port of tools/campaign-assets/fn_campaignADGate.sqf, adapted to AWX: the launcher's
    own envelope is min(visualRange, weaponRange) and needs the launcher's own sight of
    the target; a fresh own-side radar track within link range extends it to the real
    weapon range without visual acquisition.

    Arguments:
    0  _visualRange      <NUMBER> own (no radar) limit, m (Strategic.<Side>.visualRange)
    1  _weaponRange      <NUMBER> real missile range or gun range, m
    2  _targetRange      <NUMBER> launcher -> target, m
    3  _visible          <BOOL>   launcher sees the target itself
    4  _radarOn          <BOOL>   radar emitting
    5  _friendly         <BOOL>   radar is on the launcher's side
    6  _age              <NUMBER> radar frame age, s (fresh: 0..4)
    7  _radarDistance    <NUMBER> launcher -> radar, m
    8  _linkRange        <NUMBER> Strategic.<Side>.radarLink, m
    9  _radarRange       <NUMBER> radar tracking range, m
    10 _targetRadarRange <NUMBER> radar -> target, m
    11 _tracked          <BOOL>   target is in the radar frame
    Return: [linked <BOOL>, fire <BOOL>, limit <NUMBER>]
*/
params ["_visualRange", "_weaponRange", "_targetRange", "_visible", "_radarOn", "_friendly", "_age", "_radarDistance", "_linkRange", "_radarRange", "_targetRadarRange", "_tracked"];
private _linked = _radarOn && {_friendly} && {_tracked} && {_age >= 0 && {_age <= 4}} && {_radarDistance >= 0 && {_radarDistance <= _linkRange}} && {_radarRange > 0} && {_targetRadarRange >= 0 && {_targetRadarRange <= _radarRange}};
private _own = _visualRange min _weaponRange;
private _limit = if (_linked) then { _weaponRange } else { _own };
private _fire = _targetRange >= 0 && {(_visible && {_targetRange <= _own}) || {_linked && {_targetRange <= _weaponRange}}};
[_linked, _fire, _limit]
