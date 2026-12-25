# IcarusTrainer

UE4SS 4.0.0 Lua mod for ICARUS (Steam app 1149460, UE 4.27) with the ModernGUI menu. Solo, host, co-op client and private dedicated servers.

- Trainer: `trainer/IcarusTrainer`
- Installer: `installer/` (Go, `sh installer/build.sh`)
- Features: [docs/FEATURES.md](docs/FEATURES.md)

## Tests
```sh
lua5.4 tests/mock_test.lua && lua5.4 tests/teardown_test.lua && lua5.4 tests/null_test.lua
lua5.4 tests/preview.lua
```

## Changelog
- **unreleased** teleport request: second value (ProjectToNav) is true, as in the pak menu that is reported to work on servers.
- **0.2.0** health bars, bones, weak spots, attack timer, shot path, creature movement line, teleport to crosshair, teleport as a client, whole game speed. Freecam: the character no longer walks, YOU marker and start point. Not run in the game yet.
- **0.1.0** first version. Framework from AstroTrainer 0.7.0. Not run in the game yet.
