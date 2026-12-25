# IcarusTrainer - features (0.1.0)

Nothing in this version has been run in the game yet. "Check" = the log line that shows whether it works.

| Tab | Feature | Who | Check in UE4SS.log |
|---|---|---|---|
| Visuals | Creatures (name, level, health, red = after you), tames, players | all | `esp scan` |
| Visuals | Ores by type, far ore rocks, deep ore, exotics | all | `ore row:`, `far ores:` |
| Visuals | Caves, geysers, hunting clues, dropship, grave, dropped items, corpses | all | `esp scan` |
| ESP Style | Labels, text, boxes, update rates | all | |
| Info | Stats with time left, temperature, clock, biome, creature card | all | `info:` |
| Player | Keep health / stamina / oxygen / food / water full | host, solo | `SetOxygen: ...` |
| Player | Move speed, jump, gravity, time speed | host, solo | `walk: base ...` |
| Player | Interact reach, backpack sort | all (host may refuse) | `reach: base`, `sort:` |
| Navigation | Freecam, waypoints per prospect, death marker | all | `freecam look:`, `prospect:` |
| Navigation | Teleport to freecam / waypoint / back | host, solo | |
| World | FOV, fullbright, no fog, no clouds, no screen effects | all | `fullbright:` |
| World | Hour buttons, day length speed | host, solo | `time of day:` |

## How it works
- **Far ore rocks:** distant rocks are foliage instances without an ore type. They read "Ore rock" until you were close once, then keep their name until the map changes. Mined rocks disappear.
- **Object searches:** one class per frame, at least 0.15 s apart. A search that took c seconds is repeated after c x 150 seconds at the earliest.
- **Time left:** drop during the last minute; needs 15 s, starts again when the value rises.
- **Movement:** the game's current value x the slider. When the game sets a new value it becomes the new base.
- **Drawing:** this engine build has no rounded brushes, so ModernGUI is drawn with square corners.
