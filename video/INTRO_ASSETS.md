# Opening film

`new_game_intro.ogv` is filmed in Godot: 960 x 540, 24 frames a second, Theora at about 6.5 Mbit/s, Vorbis, 59.54 seconds.

- Order: AEON's hall, the night city, the street market and its ignored warning, the breaking ice, mother and child at the window, the man with the lamp, the running street, the wall of sea, the rush, the drowned street, the raft, Nova, building, hunting, diving, the machines, the raft at dawn through the survivor's eyes, where the game opens.
- Filming: `tools/film/night.gd` (its own small world, Compatibility renderer) and `tools/film/raft.gd` (inside the game) write numbered pictures; `tools/film/cut.py <pictures>` joins them and prints the caption times. Shots are named in `SHOTS`. The building, hunting, diving and machine shots come from the earlier film.
- People: Microsoft Rocketbox avatars and motions (MIT, Copyright (c) 2020 Microsoft, github.com/microsoft/Microsoft-Rocketbox), converted by `tools/film/people.py` and `people_rest.py`. The models are not shipped, only filmed.
- Voices: Kokoro 1.0 (Apache 2.0), `tools/film/voices.py`; speakers am_michael (survivor), af_heart (Nova), bm_george (AEON). Lines are in `tools/film/voice/`; `cut.py` gives each its room and tone.
- Sounds: the game's `audio/` and the CC0 recordings in `tools/audio_sources/`. The score is synthesised by `cut.py`.
- `intro_arrival.jpg` is the film's last picture. The title is gone before it.
- Change `CUES` and `DURATION` in `scripts/flooded_world_intro.gd` together with the cut.

Phone decoding still needs a test on a real phone.
