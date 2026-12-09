// Настройки модов на время этой миссии (аудит 24.11.2026). Личные настройки игрока не меняются.
// Значки модов и групп в списках Зевса: при каждом открытии Зевса грузились тысячи мелких файлов, игра вставала на 13–47 секунд.
force force zen_editor_addModIcons = false;
force force zen_editor_addGroupIcons = false;
// новые объекты кураторам отдаёт миссия (client.sqf); второй и третий раз это делали ZEN и ACE
force force zen_common_autoAddObjects = false;
force force ace_zeus_autoAddObjects = false;
// дальность ведёт миссия (perf.sqf); ACE ставил 10 км даже пешком
force force ace_viewdistance_enabled = false;
// полёт пули: 20 раз в секунду вместо каждого кадра
force force ace_advanced_ballistics_simulationInterval = 0.05;
