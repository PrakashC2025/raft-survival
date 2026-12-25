# NOVA and speech

**Body** `scripts/nova_visual.gd` (procedural, original; meshes built once, static), shaders `nova_body`, `nova_face`, `nova_shell`. Two materials, six draws, plus the clear dive shell under water. One unshadowed light, only at night or under water and never on Low / low-memory phones.

**Companion** `scripts/nova_robot.gd`, made by `robot_director.gd` (`nova()`), present from the first minute, old saves too. Stays left of the view; watches the aimed thing or the nearest machine; talks, blinks, cheers; hides behind the survivor in a fight; closes a dive shell to come along under water. Its beam (5 damage / 1.5 s) still waits for THE DROWNED ISLANDS (`_armed()`); the lens, care lines, sky lines and panel do not.

**Bag** Item `Nova`. "Carry in bag" needs room and says so if there is none. USE it, or the panel's "Let NOVA out". If the item is dropped, stored or duplicated NOVA comes out by itself; there is always exactly one. While carried the lens shows the paper notes.

**Ask NOVA** `scripts/nova_panel.gd` + `nova_advice.gd`: round button on the left edge, a short tap on NOVA, or N. The world goes on, controls rest. Uses `StoryMissions.guide()` -> `{title, step, how, missing, place}` when it exists, otherwise the chapter text and `SurvivalProgression.objective()`.

**Recordings** `scripts/recordings.gd`, `recording_player.gd`: opening film, one per chapter reached (from progress, so old saves have them), one per great machine beaten. A 320x180 picture of the moment is read back asynchronously and packed on a worker into `user://recordings/`; without one the arrival still is used. Pictures are shared by all saves on the phone.

**Speech** `scripts/voice_box.gd` (child `Voices` of CombatHUD) plays `audio/voice/<key>.ogg`; `combat_hud.say(who, text)` finds, preloads (threaded) and plays the clip, and the line lasts as long as it. Other sound goes down 5 dB. Settings > Controls > Spoken voices. A line completed at run time speaks its fixed first sentences. A line without a clip shows as text, as before. `mouth(who)` drives NOVA, the portrait and `talk_pose.gd` (survivor's head and left hand in third person; the rig has no jaw).

**Making the clips** after ANY change of story text (makes missing ones, removes orphans), then import and `git add -f audio/voice`:

    W=/path/to/tree; S=scratchpad
    cd $W && $S/tts/v/bin/python tools/generate_voices.py --model $S/tts/kokoro-multi-lang-v1_0 --jobs 2

About 5-10 s of machine time per line. It finds `["WHO","text"]` pairs, `say("WHO","text")`, `_say`/`_nova`/`"line"`/`"offer"` texts, and any source line ending in `## voice: WHO`. New speakers get a stable voice by themselves; give them a fitting one in `CAST`. It prints words the voice does not know ("NOT SPOKEN"): add them to `SAY_AS` or `NAMES`.

**Save keys** `robots.nova.carried`, `recordings.deleted`; settings `voices`.

**Limits** Clips were checked by numbers only (length, peak, envelope), nobody listened. Lines wait during a boss fight, as before.
