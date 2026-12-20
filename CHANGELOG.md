# Northline Rally Changelog

## [0.2] - 2026-12-20

Development period: 18–20 December 2026.

### Game modes and timing

- Added Arcade, a survival-style rally mode with a 60-second starting timer. Driving through each of the four checkpoints awards extra time, and recovering to the road costs three seconds.
- Calibrated the Arcade checkpoint bonuses for each stage. High Pass awards 10 seconds per checkpoint, Pine Ridge 30, and Summit Run 35. Slate Gorge awards 40 seconds at the first three checkpoints and 35 at the last. Clearwater Basin awards 40 seconds at the first three and 25 at the last.
- Added local top-10 leaderboards for both Time Attack and Arcade, with player names, vehicles and dates. Arcade ranks by distance, then checkpoints reached, then time remaining.
- Added distinct finished and time-expired results, sector times, cumulative splits, prior-result comparisons, record celebrations, instant retries and the option to proceed to the next stage.
- Added a translucent blue replay ghost of the fastest recorded Time Attack run on each stage. The ghost reproduces the vehicle used in that run, including its steering, wheel rotation and suspension movement.
- Added checkpoint and finish timing comparisons against prior recorded runs, ghost positions on the minimap, and per-stage personal bests.
- Hardened checkpoint validation and recovery to prevent skipped checkpoints, repeated gate bonuses, teleporting to gain distance and shortcuts between nearby mountain terraces.

### Stages and scenery

- Expanded the single-stage game to five alpine gravel stages: High Pass, Pine Ridge, Slate Gorge, Clearwater Basin and Summit Run.
- Added forest-road switchbacks, a narrow mountain gorge, a lakeside route with five water crossings, and climbing mountain terraces with uphill hairpins. Each stage has its own route geometry, road width, elevation profile and records.
- Added full-width ramps, dry and flooded dips, puddles, steep climbs and descents, and lane-blocking rocks with navigable passages, roadside direction arrows and safe recovery positions.
- Added closed access-road junctions, improved road and surrounding terrain seams, collision geometry for obstacles, and safeguards against unintended cross-route projection.
- Added stage preloading and caching, background geometry preparation and budgeted mesh uploads so the menu can respond while a stage is being prepared.

### Vehicles and garage

- Expanded the garage to four cars: Northline R04, Northline Coupé, Northline S03 and Northline H05. Added the two Group A-inspired all-wheel-drive cars, each with a separate vehicle specification.
- Added an interactive 3D showroom with four vehicle thumbnails, a larger lit model preview, mouse and right-stick rotation, preview and confirmation states, and handling descriptions.
- Added vehicle information for power, torque, weight, drivetrain and number of gears, as well as physics-derived estimates of acceleration, stability and turning radius.
- Improved the R04 model with beveled body panels, smoother normals, weathered paint and detailed lens and tire materials. Added the S03 and H05 exterior models, rally cabins, transparent glazing, original liveries, separately animated wheels, headlights and brake lights.
- Adopted original fictional vehicle names and neutral resource identifiers, removed the H05 grille emblem, and replaced promotional images and old branded liveries. Preserved the stable vehicle identifiers used by saved replays.

### Vehicle physics

- Replaced the previous vehicle handling with a 60 Hz rigid-body simulation using four independent raycast suspension units, per-wheel contact forces, spring and damper loads, and anti-roll forces.
- Added longitudinal and lateral tire slip, a combined grip limit, surface-specific grip and rolling resistance for gravel, grass, water and asphalt, and aerodynamic drag.
- Added individual vehicle mass, center of mass, inertia, dimensions, suspension settings, tire geometry, steering response, torque curves and drivetrain configuration.
- Added torque-based engine and automatic transmission behavior, with gearing, shift timing, turbo response, torque distribution, engine braking, slip-limited service brakes and rear-wheel handbrake locking.
- Added physically driven wheel movement, steering geometry, body movement and suspension compression, and improved jumping, landing, water handling and impact feedback.
- Retuned each car independently. The R04, S03 and H05 use permanent all-wheel drive, while the lighter Coupé uses rear-wheel drive.

### Interface, controls and accessibility

- Redesigned the title screen with direct stage cards, changing scenic backgrounds, route maps, elevation profiles, surface information, distances and mode-specific personal records.
- Added an explicit Time Attack/Arcade selector with mode explanations, a single start button, keyboard and gamepad shortcuts, and quick-start access after changing the setup.
- Added a settings menu with independently selectable English and Russian interface and co-driver languages, fullscreen and windowed modes, resolution selection, input device selection, vibration settings, HUD preferences and a persistent player name.
- Added illustrated keyboard and controller layouts, bilingual on-screen name entry, pointer navigation, visible keyboard and controller focus, and consistent confirmation and back actions.
- Added full gamepad driving and menu support, including analog steering, throttle and braking, garage rotation, and shortcuts for the handbrake, recovery, headlights, camera, restart, pause and sound.
- Reworked the race HUD with severity-specific pace-note arrows, a true RPM tachometer, checkpoint markers, next-checkpoint distance, animated Arcade time bonuses and low-time warnings. Added full and minimal HUD modes.
- Redesigned the records and finish screens with highlighted ranked results, readable long names, separate mode tabs, sector times and a next-stage action. Added short screen transitions and consistent bundled Latin and Cyrillic fonts.
- Improved interface scaling for different resolutions and aspect ratios. The game starts in fullscreen at the current display resolution by default.

### Audio, co-driver and controller feedback

- Added offline English and Russian radio-style co-driver calls for all six corner severities in both directions and for jumps, dry and flooded dips, climbs, descents, puddles and rock obstructions.
- Added speed-sensitive voice lookahead and pacing to make calls arrive before hazards and avoid overlapping announcements.
- Added instrumental menu music, engine sound driven by actual engine RPM, and separate audio cues for menu navigation, confirmation, countdowns, Arcade checkpoints, low time, time expiry and new records.
- Added gamepad vibration for surface texture, tire slip, braking, engine load, gear changes, impacts and landings. Added distinct start, checkpoint, finish and personal-best pulses.
- Improved audio and vibration cleanup on pause, restart, recovery, focus loss, muting and exit.

### Graphics and rendering

- Added depth-colored water, animated ripples, shore foam and vehicle wakes, with individual wheel water-spray effects.
- Added vehicle-following contact shadows, improved terrain materials, gravel dust and surface-specific visual feedback.
- Added improved paint, tire, glazing and light shaders, functioning vehicle-specific headlight and brake-light materials, and suspension-aware model animation.
- Added new in-game title artwork, stage previews, vehicle portraits and updated gameplay screenshots and clips.

### Save data and compatibility

- Added persistent language, display, control, vibration, player-name and HUD settings. The game also remembers the selected stage, vehicle and game mode.
- Preserved historical time records when replays are unavailable or slower, and added support for migrating older replay formats and vehicle names.
- Added independent records for redesigned stage layouts while keeping earlier records in the save file.
- Fixed record-cache and replay-data ownership issues when changing stages, improved invalid-record handling, and preserved historical scores when displaying the renamed cars.

### Release packaging and verification

- Added a macOS universal export preset alongside the Windows and Web presets.
- Set the project version to 0.2 and included this changelog in release exports.
- Included game and engine licenses, source-asset attribution and original source notices, and bundled font license texts in the exported packages.
- Rebuilt release packages with the final four-car catalog and updated assets, and added SHA-256 verification for distributed archives.
- Expanded automated coverage for stage geometry, full-stage driving, vehicle physics and visuals, ghosts and historical saves, settings, menu navigation, Arcade timing and rankings, and gamepad vibration.
