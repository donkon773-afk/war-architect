// Mission-level CBA settings, read because description.ext sets cba_settings_hasSettingsFile = 1.
// "force force" wins over the server's and every client's own setting.

// ACE "explosion reflections" (experimental, off by default) casts up to ~2500 collision rays per explosion
// per frame for nine frames. Under anti-aircraft airburst fire one frame took 10-60 s: the freeze of 2026-11-09.
force force ace_frag_reflectionsEnabled = false;
