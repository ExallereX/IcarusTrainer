# IcarusTrainer

UE4SS 4.0.0 Lua mod for ICARUS (Steam, UE 4.27). Framework from AstroTrainer 0.7.0; its engine rules apply here too.

## Rules
- `main` on GitHub is the only source. Never push to `main`: branch from the latest `origin/main`, pull request, the user merges.
- Ask before running the game, decompiling anything or deleting data. User-facing replies start with "!".
- State only what a test, a log or the header dump shows. The mock can't prove in-game behaviour.

## Engine rules of this game
- FSlateBrush has no OutlineSettings and no RoundedBox: `DrawAs` is at most 3. 4 makes every rectangle invisible.
- A property the class does not have comes back as an empty object; any call on it except `IsValid` crashes. Check with `UI.isA` first, follow objects with `UI.sub`.
- No game call in `UI.onMapChange`. Every new cached object must be dropped there.
- The world is huge: never add a FindAllOf outside `ESP.SRC` / `INS.tick`.
- Survival, movement, teleport and time only with authority.
- The game's `Cheat_*` functions, account currency and talents are not used.
- main.lua is close to Lua's 200-local limit: put new functions in the tables.

## Check and ship
All three tests must end in PASSED, look at every changed tab in tests/out, then `sh installer/build.sh`.
A release = VERSION, trainer README.txt, changelog, FEATURES.md, zip with the trainer folder + installer.
