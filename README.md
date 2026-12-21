# Northline Rally

Race the Northline R04, Northline Coupé, Northline S03 or Northline H05 on five alpine gravel stages — High Pass, Pine Ridge, Slate Gorge, Clearwater Basin and Summit Run. Follow the pace notes, negotiate ramps, pits, standing water and elevation changes, clear four checkpoints and beat your personal best on each stage.

See the [changelog](CHANGELOG.md) for the changes in version 0.2.

Pine Ridge zigzags between three forest-road legs with braking zones and crests. Slate Gorge sweeps around a ridge before turning back down the valley. Clearwater Basin follows a horseshoe around a lake with wet chicanes and five water crossings, while Summit Run climbs through opposing mountain terraces and uphill hairpins. Closed access-road junctions mark changes of bearing. Rock obstructions cut into alternate lanes, with roadside arrows and bilingual co-driver calls guiding drivers through the remaining passage. Jumps and flooded dips span the full drivable width. The redesigned stages have their own best times and ghosts, with the previous layouts' records preserved in the save file.

![Northline Rally gameplay showing a gravel corner, pace notes and the stage results](docs/screenshots/gameplay.gif)

## How to play

Choose a stage, car and mode on the title screen, then press **Start Stage**. **Time Attack** is a race for the best stage time. In **Arcade · 60 s**, you drive as far as possible before time runs out. The menu remembers your last selection. Open the 3D garage with **V** or the vehicle button. Browse the cars with the arrow keys, gamepad D-pad or mouse, inspect the model and its specifications, and confirm with Enter/A or return with Esc/B.

In Arcade, you begin with 60 seconds, earn more time at each of the four checkpoints, and lose three seconds when you recover to the road. The checkpoint bonus is 10 seconds on High Pass, 30 on Pine Ridge and 35 on Summit Run. Slate Gorge and Clearwater Basin award 40 seconds at each of the first three checkpoints, followed by 35 and 25 seconds respectively at the last checkpoint. Your result is the furthest valid distance from the start, followed by the number of checkpoints and time remaining. The result screen highlights your entry when it qualifies for the stage's local top 10. Browse records for both modes and every stage from the title screen. Time Attack keeps its existing personal bests and ghosts.

Open **Settings** to configure the game.

- **Language** lets you select English or Russian independently for the interface and the co-driver.
- **Screen** lets you switch between fullscreen and windowed mode and choose the resolution. The game starts in fullscreen at the current display resolution by default.
- **Controls** lets you select keyboard or gamepad and refer to the illustrated control scheme. Gamepad vibration can be switched off here. It responds to the road surface, tire slip, braking, gear shifts, engine load, and impacts. Distinct pulses mark the start, checkpoints and finish, with a separate sequence for personal bests.
- **Player** lets you edit the name attached to your Arcade results in English or Russian. Existing entries keep the name used during their run.
- The HUD can be shown in full or minimal form.

The game remembers your settings locally. Both languages default to English.

After your first completed recorded run, the next run on that stage includes a blue ghost of your fastest recorded drive, using the car you drove at the time. The timing panel compares your cumulative time to that replay at each checkpoint and at the finish. A negative split means you are ahead. The minimap also marks the ghost, including when the cars overlap. Earlier records keep their best time and acquire a ghost at the next valid finish, even if that run is slower. The co-driver calls the direction and severity of upcoming corners, jumps, dry and flooded pits, uphill and downhill sections, and puddles over a simulated radio. Instrumental menu music plays until the countdown starts. **M** mutes the sound, including the voice and menu music.

### Run from source

Install [Godot 4.8](https://godotengine.org/download/archive/4.8-stable/), clone or download this repository, and import `project.godot` in the Godot Project Manager. Wait for the asset import to finish and press **F5**. The project bundles its models and textures and runs offline after import.

From the repository root, you can also import and run it from a terminal.

```sh
godot --headless --editor --path . --import
godot --path .
```

On macOS, use `/Applications/Godot.app/Contents/MacOS/Godot` in place of `godot` if the executable is outside your shell's PATH.

### Export Windows and Web builds

In Godot 4.8, open **Editor → Manage Export Templates** and install the
templates that match the editor version. Import the project assets first,
using the editor or the `--import` command above. Then, from the repository
root, run:

```bash
out="$(pwd)/../northline-build"
mkdir -p "$out/windows" "$out/web"
godot --headless --path . --export-release "Windows Desktop" "$out/windows/NorthlineRally.exe"
godot --headless --path . --export-release "Web" "$out/web/index.html"
ls -l "$out/windows/NorthlineRally.exe" "$out/windows/NorthlineRally.pck" \
  "$out/web/index.html" "$out/web/index.js" "$out/web/index.wasm" "$out/web/index.pck"
```

For **Windows**, zip the `.exe` and `.pck` together. Extract both to the
same folder before launching the executable. For **Web**, zip all files
inside the Web export folder, including the generated support files.
`index.html` must be at the ZIP root, not inside an enclosing directory.
Upload that ZIP as an HTML project on itch.io.

## Controls

| Keyboard | Gamepad | Action |
| --- | --- | --- |
| Enter | A | Start, resume, retry, or confirm a selection |
| Enter after choosing a race setup | Start | Launch the selected stage |
| T / F2 | LB / RB | Choose Time Attack / Arcade on the title screen |
| V | D-pad, then A | Switch cars on the title screen |
| Left / Right | D-pad, then A | Select a stage on the title screen |
| F1 | D-pad, then A | Open Settings on the title screen |
| W / Up | RT | Accelerate |
| S / Down | LT | Brake, then reverse when held |
| A and D / Left and Right | Left stick | Steer |
| Space | X | Handbrake |
| Backspace | RB | Recover to the road with a three-second penalty |
| C | Y | Switch between chase and bumper cameras |
| H | LB | Toggle headlights |
| M | Right stick button | Toggle sound |
| R | View / Select | Restart the run |
| Esc | Start | Pause or resume a run |
| Esc | B | Return from results, or close Settings or the garage |
| V | Select the vehicle button | Open the 3D garage |
| Mouse drag | Right stick | Rotate the preview in the garage |
| Tab / Shift+Tab, arrows | D-pad / Left stick | Navigate menus |

## Screenshots

| Title screen | Garage |
| --- | --- |
| ![Northline Rally stage and mode selection](docs/screenshots/menu.jpg) | ![Northline Rally garage and vehicle specifications](docs/screenshots/garage.jpg) |

## Roadmap

### Version 0.2

- [x] **Personal-best ghost.** Race against a replay of your fastest run and see how far ahead or behind you are at each checkpoint.
- [x] **Voiced co-driver cues.** Hear the upcoming turn direction and severity so you can keep your eyes on the road.
- [x] **Settings and localization.** English and Russian interface and radio co-driver languages, saved independently, with instrumental music on the title screen.

### New features

- [x] **Arcade · 60 seconds.** Reach the next checkpoint before the timer runs out, with a local top 10 for each stage and a persistent player name.
- [x] **Five stages.** Longer, more winding alpine routes with jumps, dry and flooded pits, puddles, climbs and descents.
- [x] **Terrain pace notes.** English and Russian radio calls for upcoming road hazards and grades.
- [x] **Screen and controls.** Fullscreen at the display's current resolution, adjustable resolution, gamepad input and illustrated controls.

- [x] **Vehicle physics.** Four-wheel suspension, tire slip, torque-based engines and independent car specifications. The Northline R04, Northline S03 and Northline H05 use permanent AWD, and the Northline Coupé uses RWD.

### Future ideas

- **Graphics presets.** Add adjustable quality settings for different hardware.
- **Weather and night stages.** Add rain, fog, and night runs. Wet gravel changes braking distances and how the car slides.
- **Championship mode.** Link several stages with a combined time and repairs between runs.

## Under the hood

- [How High Pass generates pace notes](docs/pace-notes.md) follows one real turn from the road centerline to the HUD.
- [Vehicle physics and adding new cars](docs/vehicle-physics.md).
- [Stage generation](scripts/rally_stage.gd), [pace-note logic](scripts/rally.gd), and the [automated stage drive](tests/smoke.gd).
- The [ghost recorder](scripts/rally_ghost.gd) keeps the visual state and cumulative splits of the fastest recorded run alongside the historic best time.

## Testing

After importing the assets, run the automated full-stage drive from the repository root. It checks vehicle selection, checkpoints, recovery, pause and restart, headlights, and record persistence.

```sh
godot --headless --path . --fixed-fps 60 --script res://tests/smoke.gd
```

The vehicle physics test measures Northline R04 acceleration, braking, wheel loads, surface contact, landing and independent vehicle profiles.

```sh
godot --headless --path . --fixed-fps 60 --script res://tests/vehicle_physics.gd
```

The 0.2 regression test covers the ghost across record attempts, recovery, pause, restart, vehicle changes, legacy records, corrupt replay data and co-driver cues.

```sh
godot --headless --path . --fixed-fps 60 --script res://tests/roadmap_02.gd
godot --headless --path . --fixed-fps 60 --script res://tests/settings.gd
```

The Arcade tests check the countdown, checkpoint bonuses, recovery penalties, pause and restart, keyboard and gamepad menu navigation, player names and persistent stage rankings.

```sh
godot --headless --path . --fixed-fps 60 --script res://tests/arcade.gd
godot --headless --path . --fixed-fps 60 --script res://tests/menu_ux.gd
```

The [automated Arcade drives](tests/arcade_drives.gd) compare cautious, fast and overaggressive driving through the real physics and input mappings.

The stage design test checks the density of corners, road-edge collisions, passable rock obstructions, full-width obstacles, complete drives on stages 2–5, and separate records for the redesigned routes.

```sh
godot --headless --path . --fixed-fps 60 --script res://tests/stages.gd
```

To measure frame times during a run at 1920 × 1080, use the windowed test with VSync disabled.

```sh
godot --path . --resolution 1920x1080 --disable-vsync --script res://tests/smoke.gd -- --full-hd
```

Add `--capture=/path/to/existing/directory` at the end to save screenshots of the title screen, race, and results.

## License

The original Northline Rally game code is licensed under the [MIT License](LICENSE). Asset credits and the terms for third-party assets are listed below. The Godot engine and its third-party license notices are in [GODOT_LICENSES.txt](GODOT_LICENSES.txt).

## Asset credits

- TARANTULA created the original Lancia Delta model and body texture under CC BY 4.0. Northline Rally adapts the model as Northline R04 with a new livery, steering, wheel animation, and working lights. [Vehicle credits](assets/vehicles/northline_r04/ATTRIBUTION.md)
- whega created the original Ford Escort RS Cosworth printable model under CC BY 4.0. Northline Rally adapts the body, wing and wheels as Northline H05, with new textures, working lights and wheel pivots. [Vehicle credits](assets/vehicles/northline_h05/ATTRIBUTION.md)
- whega created the original Mitsubishi Lancer Evolution VI printable model under CC BY 4.0. Northline Rally adapts it as Northline S03. [Vehicle credits](assets/vehicles/northline_s03/ATTRIBUTION.md)
- High Pass uses assets from Poly Haven and Free Game 3D Assets, with mountain relief adapted from Copernicus DEM. [Environment credits](assets/stage/ATTRIBUTION.md)
- The offline English and Russian radio co-driver recordings were generated with Piper and encoded as Ogg Vorbis. [Voice credits](assets/codriver/ATTRIBUTION.md)
- The title-screen track is **Super Wreck Roadway** by Umplix, released under CC0. [Music credits](assets/music/ATTRIBUTION.md)
- The title-screen cover, stage previews and garage thumbnails were rendered from the game. [Menu artwork credits](assets/ui/ATTRIBUTION.md)
- The bundled UI fonts use the Roboto, Roboto Condensed and Roboto Mono families under the SIL Open Font License. [Font credits](assets/ui/fonts/ATTRIBUTION.md)
