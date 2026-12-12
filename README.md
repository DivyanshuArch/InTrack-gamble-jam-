# InTrack

Arcade stunt racing game built in Godot 4.7 with Jolt Physics. Chain manual gear shifts with the mouse, push into Boost 11 without overheating your wheels, race against an adaptive ghost opponent, and climb the online track leaderboard.

## Controls

- `W` / `S` - Accelerate / Brake & Reverse
- `A` / `D` - Steer
- `Left Click` / `E` / `Wheel Up` - Shift Up
- `Right Click` / `Q` / `Wheel Down` - Shift Down
- `Space` / `Shift` - Boost 11 (builds heat fast)
- `T` - Toggle Auto Transmission
- `R` - Restart Track
- `Esc` - Back / Menu

## Features

- **Mouse Gear Shifting & Combo**: Each gear has its own speed band. Upshifting near the rev limit chains a `PERFECT` combo for extra kick; running too high a gear at low speed bogs down torque until you downshift.
- **Sequential Track Progression**: 6 tracks (`00 Tutorial` to `05 Apex Gauntlet`). Finishing a track unlocks the next.
- **Ghost Opponent**: Starts with a spline-following AI ghost with corner-aware pacing and rubber-band catch-up. Once you finish a track, your own 40 Hz quaternion-recorded best run replaces it.
- **Online Leaderboard**: Top 10 times per track backed by Google Sheets + Apps Script, with duplicate-name checking on first launch and a top-5 panel on the main menu.
- **Shaders & Effects**: Palette-aware vehicle body paint shader, rolling tire tread/spoke shader, customizable `CameraLook` post-process `ColorRect`, HDR glow, and speed vignette.
- **Audio & Settings**: Persistent Master/Music/SFX volume and mute toggles, fullscreen toggle, and player name setting saved to `user://settings.cfg`.

## Running Locally

1. Open the project in Godot 4.7+.
2. Press `F5` (starts at `res://scens/splash.tscn`).

To use your own leaderboard backend, replace `API_URL` in `scripts/leaderboard_client.gd` with your Google Apps Script Web App `/exec` URL.

## Credits

- **Game by**: Divyanshu Priyadarshi - [Mithila Games](https://mithilagames.com)
- **3D Assets**:
  - [Kenney - Toy Car Kit](https://kenney.nl)
- **Audio & Music**:
  - [domasx2 - Racing Car Engine Sound Loops](https://opengameart.org/content/racing-car-engine-sound-loops)
  - [GGBotNet - Car Sound Effects Pack](https://opengameart.org/content/car-sound-effects-pack)
  - [Tomasz Kucza / Magnesus - Retro Synthwave Loops](https://opengameart.org/content/retro-synthwave-loops)
  - [MintoDog - Darkness Road (Remake)](https://opengameart.org/content/darkness-roadremake)
- **Engine**: [Godot Engine](https://godotengine.org) & Jolt Physics
