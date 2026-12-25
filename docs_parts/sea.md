## Sea life, water entry

- `scripts/sea_life.gd`: a dolphin pod (visit 60-95 s, first after 50-140 s, then every 110-200 s of rest, only over water deeper than 4.5 m) and rare events that count down only while the camera is more than 1.2 m under water (first 25-70 s, then 90-210 s apart): bait ball, whale, plankton glow, coral spawning, gas seep, tremor, brinicle. One event at a time; nothing is saved.
- Brinicle needs winter water with the sea floor 3-14 m down and a camera less than 9 m deep.
- Dolphin colours come from `tools/modelling/animals.py` (`dolphin()`); only the albedo was rebuilt.
- Water entry: `scripts/first_look.gd` always finishes its above-water and under-water passes (cap four times `longest`); only the lamp passes are cut at `longest`. This lengthens loading on slow phones.
- Limits: the hang on jumping in was not reproduced or measured with rendering on; phone behaviour is unverified.
