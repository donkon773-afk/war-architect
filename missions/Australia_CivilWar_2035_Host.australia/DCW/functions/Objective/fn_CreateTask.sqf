/*
  Author: 
    Bidass

  Version:
    0.9.3

  Description:
    TODO

  Parameters:
    0: OBJECT - Item containing the intel. It must have a DCW_type variable set up to work properly 
    1: BOOL - True to show the task with a visible notification 

  Returns:
    ARRAY - return an array of datas structured as following : 
    [
       0:NUMBER - taskId,
       1:STRING - message,
       2:STRING - message if success,
       3:NUMBER - _bonus
   ];
*/

private _intel = _this select 0;
private _withNotif = if (count _this >1)then{_this select 1}else{true};

 _type = _intel getVariable["DCW_Type",""];
 _taskId = "neutral";
 _title = "neutral";
 _desc = "neutral";
 _message = "neutral";
 _messageSuccess = "neutral";
 _bonus = 0;
 _reputation = 0;

switch (_type) do {
    case "ied": { 
        _taskId = "IEDdisabling";
        _desc = "Обезвредить СВУ на дороге. Вы должны быть оснащены инструментом, миноискателем и навыки инженера.";
        _title = "Обезвредить СВУ";
        _message = "Я знаю кое-что о СВУ, заложенном на этой дороге. Я могу пометить его на вашей карте.";
        _messageSuccess = "Это СВУ больше не опасно..";
        _bonus = 20;
        _reputation = 6;
     };
     case "wreck": { 
        _taskId = "WreckInvestigation";
        _desc = "Исследуйте место крушения и обезвредьте обломки с помощью заряда взрывчатки. Это даст вам дополнительные баллы";
        _title = "Место крушения вертолета (необязательно)";
        _message = "В этом секторе находится место падения вертолета.";
        _messageSuccess = "Штаб, мы очистили место крушения.";
        _bonus = 400;
        _reputation = 0;
     };
    case "hostage": {   
         _taskId = "hostage";
        _desc = "Найдите заложника и спасите его.";
        _title = "Освободить заложника";
        _message = "Я знаю кое-что о заложнике, задержанном в этом поселке.";
        _messageSuccess = "Мы освободили заложника, находящегося в этом поселке.";
        _bonus = 200;
        _reputation = 15;
     };
     case "outpost": {   
        _taskId = "outpost";
        _desc = "Зачистить все подразделения на заставе.";
        _title = "Зачистить блокпост";
        _message = "Я обнаружил здесь аванпост с несколькими повстанцами.";
        _messageSuccess = "Блокпост чист ! Молодец !";
        _bonus = 50;
        _reputation = 2;
     };
     case "cache": {   
        _taskId = "cachedestroy";
        _desc = "Найти и уничтожить тайник повстанцев, спрятанный в здании";
        _title = "Уничтожить схрон";
        _message = "Я обнаружил тайник с оружием в этом здании.";
        _messageSuccess = "Мы успешно уничтожили схрон";
        _bonus = 100;
        _reputation = 7;
     };
     case "sniper": {   
        _taskId = "snipers";
        _desc = "Здесь находится снайперская группа";
        _title = "Уничтожить снайперов";
        _message = "Я обнаружил снайперскую группу в этом секторе.";
        _messageSuccess = "Снайперская команда была ликвидирована.";
        _bonus = 120;
        _reputation = 5;
     };
     case "tank": {   
        _taskId = "tank";
        _desc = "Уничтожить танк";
        _title = "Уничтожить танк";
        _message = "В этом секторе есть тяжелая бронетехника.";
        _messageSuccess = "Молодец !  Танк был уничтожен.";
        _bonus = 200;
        _reputation = 0;
     };
      case "mortar": { 
        _taskId = "Mortar";
        _desc = "Уничтожить миномет.";
        _title = "Уничтожить миномет";
        _message = "Здесь есть минометная позиция !";
        _messageSuccess = "Этот миномет больше не проблема.";
        _bonus = 100;
        _reputation = 5;
     };
    case "convoy": {
        _taskId = "convoy";
        _desc = "Остановите военный конвой противника и уничтожьте его технику. Потеря снабжения снижает ресурсы вражеской армии.";
        _title = "Перехватить конвой";
        _message = "Разведка обнаружила вражеский конвой снабжения.";
        _messageSuccess = "Конвой уничтожен, снабжение противника нарушено.";
        _bonus = 250;
        _reputation = 5;
    };
    default { };
};

//Unique ID added to the task id;
_taskId = format["%1_%2",_taskId,random 200];
[GROUP_PLAYERS,  _taskId, [_desc,_title,_title],(getPos _intel),"CREATED",1,_withNotif,""] remoteExec ["BIS_fnc_taskCreate",GROUP_PLAYERS];
_intel setVariable["DCW_Bonus",_bonus, true];
_intel setVariable["DCW_Reputation",_reputation, true];
_intel setVariable["DCW_Task",_taskId, true];

[_taskId,_message,_messageSuccess,_bonus,_title];
