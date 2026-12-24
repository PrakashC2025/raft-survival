# Opening film (1.3.2)

`new_game_intro.ogv` is filmed inside the game itself, with its own models, ocean, sky and islands. It replaces the owner's earlier supplied video.

- Picture: 960 × 540, 24 frames a second, Theora quality 8, 42.15 seconds, about 39 MB.
- Order: the city and its machine mind AEON, the order, the earthquake, the wave, the raft, Nova, building, hunting, diving, the machines, the suit and the title.
- Filming: `tools/film/city.gd` and `tools/film/raft.gd` (both use `tools/film/stage.gd`) write numbered pictures. `tools/film/cut.py <pictures> <hero.mp3> <nova.mp3>` joins them.
- Sound: the hero and Nova speak with voices generated with ElevenLabs. Effects come from the game's own `audio/` folder. The score is synthesised by `cut.py`.
- `intro_arrival.jpg`: the title picture held after the film.
- Subtitles: `CUES` and `DURATION` in `scripts/flooded_world_intro.gd` follow the start times that `cut.py` prints. Change them together.

Phone decoding of this larger picture still needs a test on a real phone.
