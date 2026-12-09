# Sources

No original game file is copied into this build. Files read at run time (read-only):
- `H:\SteamLibrary\steamapps\common\Arma 3\arma3_x64.exe` — studied with Craft Anything (switch table, allocator, threading strings)
- `%USERPROFILE%\Documents\Arma 3\Arma3.cfg` — graphics settings
- `%LOCALAPPDATA%\Arma 3\Arma3_x64_*.rpt` — newest game log (launch line, allocator, FPS monitor lines)
- `H:\SteamLibrary\steamapps\common\Arma 3\HC01`, `server.cfg` — checked for existence only

Font: Segoe UI from Windows, loaded at run time, not bundled.
- `%LOCALAPPDATA%\Arma 3 Launcher\Presets\*.preset2`, `Steam.json` — mod presets (read-only)
- `<game>\MPMissions\*.pbo` — scanned for HeadlessClient_F slots (read-only)
- `<game>\server.cfg` — admins and mission templates copied into the launcher's own server.cfg
- out/@A3Opt_HC is our own code, not a game file.
