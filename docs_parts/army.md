## Robot squad, remote control and THE IRON TIDE

**Robots.** Five kinds are crafted like tools (`Sparrow/Kite/Shell/Mender/Ram Robot`, open with the guard parts at UNLOCKS 20): scout that marks a target (+35% damage), twin-gun strafer, shield bearer with a dome, healer, heavy with missiles and a slam. A finished robot leaves the bag and joins. Up to 8 are owned; 3/4/5/6 fly at once on Low/Medium/High/Ultra (5 on Auto), the rest wait in reserve and replace a broken one. A broken robot returns after 40 s. With `unlock_all` one of each is given once per save (key `granted`).

**SQUAD button** (under BUILD/HELP/VIEW) opens a row: YOU, SUIT, each robot with health, and FOLLOW / ATTACK / HOLD. Keys: T next body, H power, J next order, left mouse or G fire.

**Being somewhere else** (`remote_control.gd`). The player node itself moves into the robot or the empty suit, so camera, aim, touch and suit flight are the usual ones. A stand-in keeps his place on the deck, relative to what he stood on. RETURN brings him back; so do health below 30, a destroyed robot, a suit out of power or shot down (25 s repair), and death. Refused, with the reason, in water, a boat, a tree, on a titan, while building or carrying, underground. Reach 170 m (robot), 420 m (suit). In a robot FIRE is the suit-power button and the robot's power is the DODGE button. Interact, build and the weapon wheel are off.

**Battle** (`robot_war.gd`, `war_robot.gd`). Four waves over the sea beside Driftwood Cay during the chapter THE IRON TIDE, 2 to 5 attackers at once. Shrike dives, Bastion's front blocks 86% until it opens to fire, Lancer's red line turns white before the shot, Hive repairs and launches others and opens its core. Beaten waves stay beaten after death or leaving. Victory records `story:robot_war` and gives the reward. Settings > Bosses has CALL for a battle outside the story. At most 5/7/9 enemies (Low / Auto and Medium / High and up), a little tougher when fewer.

**Files.** `robot_army.gd` (squad, orders, chunks, smoke, save), `ally_robot.gd`, `army_kinds.gd` (all numbers for both sides), `army_shots.gd` (all shots in one MultiMesh, one wall ray per shot), `army_bar.gd`, shaders `army_bubble`, `army_line`, models `models/armoury/squad*`, `legion*` made by `tools/modelling/army.py`. `RobotArmy.prepare()` runs in `first_look.gd`.

**Save key** `robot_army`: robots `[kind, health share]`, order (hold loads as follow), wave, wins, kills, granted. A save made while remote stores the suit as it was worn at home.
