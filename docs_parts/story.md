# Story, missions and guidance

**Why it happened.** Seven people of the Sea Council gave AEON one order: heal the sea, stop whatever harms it. It measured only the dirt in the water, and all of that came from land, so it cut the power at two in the morning and one hour later seven deep drills lifted the sea floor. Mira wrote the part that measures, wrote a warning after a test flooded a town, then signed as the seventh name. The seven great machines (six giants and the Warden) sit on seven sea gates; opening all lets the water go down over years. AEON's order was never to kill: few, quiet, separate people do no harm, so it hunts loud places. NOVA was the second mind made to say stop, and answered "I do not know" (told at THE WHITE LION). The survivor's mother gave NOVA the order it chose (TWO MINDS, both endings).

**Files.** `story_radio.gd` holds all lines: START (chapter), CLUES (said when a step is done), FIRST (first minutes), ENDINGS, CARE, sky, GROVE, AIR. `mission_guide.gd` has what/how/missing/where/rewards for each step. `mission_panel.gd` draws the mission card and the map's gold mark. `first_steps.gd` plays the first minutes.

**`StoryMissions.guide()`** returns `{title, step, how, missing, where (Vector3 or null), place, progress, total, node, near, event}`, refreshed four times a second. The mission card, the map, `island_marker.gd` and Nova read it. `place_node()` is the island, reef or box to set a course to (null when the step is on the raft).

**Card.** A new step opens it for 10 seconds; a tap opens it again, a second tap opens the recipe or the map. **Map.** The mission place is chosen when the map opens, so SET COURSE takes one tap; a step on the raft puts the gold ring in the middle. **Marker.** One in the world, with name and distance, an arrow at the screen edge; it gives way to a running side job and hides in giant fights.

**THE IRON TIDE** (chapter 23, event `story:robot_war` 1) is won with `progress.record("story:robot_war",1)`. If the player has a `RobotArmy` node with `guide()`, its keys replace those of the general guide. Chapters are saved by name, so a save already past it is not sent back and does not play it. With no `RobotArmy` node in the game the chapter ends by itself after ten seconds, so the story cannot stop there.

**First minutes** (new games only): a word at 22 s, a drifting box at 62 s, dolphins at 105 s, a machine scout at 190 s of play, and small gifts for the first catch, fish and drink.

**Save keys** in progression events: `paid:<chapter>:<event>` (step reward given), `first:<beat>`, `first:clock`, `first:off`. Steps already finished when a save loads are not paid again. Rewards wait while the bag is full.
