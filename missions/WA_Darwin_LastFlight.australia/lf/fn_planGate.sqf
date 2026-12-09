params ["_response","_session","_request","_stage","_sentAt","_now"];
if (!(_response isEqualType []) || {count _response != 7}) exitWith {false};
if (_response # 0 != 1 || {_response # 1 != _session} || {_response # 2 != _request} || {_response # 3 != _stage}) exitWith {false};
if (_now - _sentAt > 80 || {_now < _sentAt}) exitWith {false};
if (!((_response # 4) isEqualType []) || {!((_response # 5) isEqualType "")} || {!((_response # 6) in ["LLM","OFFLINE"])}) exitWith {false};
if (count (_response # 4) > 3 || {count (_response # 5) > 240}) exitWith {false};
true
