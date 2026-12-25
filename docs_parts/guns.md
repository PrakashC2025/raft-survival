## Weapon looks and footfalls

- Each held gun reads by silhouette and colour: pistol (steel slide, wood grip), Scrap Rifle
  (olive, wood stock, scope), Arc Cannon (pale plate, cyan cell), Harpoon Gun (teal tube with
  yellow bands, long bolt), Net Gun (wide teal bell, yellow bottle), rope launcher (orange
  winch drum, flared mouth, four-prong hook). Files: `scripts/weapon_visual.gd`,
  `scripts/sea_gear.gd`, `scripts/rope_launcher_visual.gd`.
- `rope_launcher_visual._tube` builds each tube apart and appends it. Adding loose vertices to a
  batch that already holds an indexed mesh silently drops them (the hook prongs and trigger
  guard were missing for this reason).
- Sand puffs at each footfall are lit (per vertex), so they no longer glow at night.
- No saved keys changed.
