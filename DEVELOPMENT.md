# Development notes

## Milestones

| | Milestone | State |
|---|---|---|
| 1 | Playable core | Done |
| 2 | Controller and flight system | Done, flown with a RadioMaster TX15 and TX12 |
| 3 | Educational system | Done |
| 4 | Environments and racing | Done |
| 5 | Polish, audio, analytics, builds | Done, see limits below |

## Architecture

```
RCInput --sticks--> DroneController --> Drone (RigidBody3D)
   |                                      +- QuadcopterPhysics
   +--flight_action--> main.gd                +- FlightController -- PIDController x3
                                              +- MotorModel x4
DroneLibrary (preset + tuning) --DroneConfig--^   +- BatteryModel

DroneVisual, CameraManager, HUD, AudioManager, FlightSession,
TrainingManager, RaceManager,
MissionMode                      read the drone's real state
AutoPilot                        flies a drone through its sticks
```

| Brief | Code |
|---|---|
| DronePhysics | `scripts/physics/` |
| DroneController | `scripts/drone/drone_controller.gd` |
| RCInputManager | `scripts/controller/rc_input_manager.gd` (autoload `RCInput`) |
| CameraManager | `scripts/camera/camera_manager.gd` |
| EnvironmentManager | `scripts/environment/environment_manager.gd` |
| TrainingManager | `scripts/training/training_manager.gd` |
| RaceManager | `scripts/racing/race_manager.gd` |
| Championship | `scripts/racing/championship.gd`; own best lap: `race_ghost.gd`; drawn tracks: `track_generator.gd` |
| Missions | `scripts/missions/`, listed in `missions.gd` |
| TrackEditor | `scripts/editor/track_editor.gd`, panel in `scripts/ui/editor_panel.gd` |
| Map designer | `scripts/design/`: `MapDesign` (file), `ObjectCatalog` (palette), `MapEditor`; `CustomEnvironment` builds the result |
| Drone designer | `scripts/drone/drone_design.gd`, parts in `data/drones/parts.json`, screen in `scripts/ui/drone_designer.gd` |
| Replay | `scripts/replay/`: `FlightRecorder` writes a `FlightRecording` (file), `ReplayPlayer` moves a `ReplayDrone` along it and films it; controls in `scripts/ui/replay_panel.gd` |
| AnalyticsManager | `scripts/main/flight_session.gd` and `scripts/systems/profile_manager.gd` |
| Class race | `scripts/network/`: `LanRoom` (connection, messages, stages), `LanFinder` (search by broadcast), `RemotePilot` (drone of another computer); screens `scripts/ui/lan_menu.gd` and, for the final order, `scripts/ui/standings_screen.gd` |
| Picture loss | `scripts/systems/video_link.gd` |
| Updates | `scripts/systems/updater.gd`, screen `scripts/ui/update_screen.gd`, settings page `SET_UPDATE` |
| SaveManager, SettingsManager | `scripts/systems/` (autoloads) |

`scripts/main/main.gd` owns the world and switches between menu, flight, pause,
result and editor.

### Physics

- Fixed 240 Hz tick, independent of rendering. Visuals use the interpolated
  transform.
- Each tick: sticks → target rates → PID → mixer → four motor commands → rotor
  speed (first-order lag) → thrust and torque → total force on the body.
- Also modelled: thrust loss with axial airflow, rotor drag, quadratic frame
  drag, propeller reaction torque, rotor inertia, gyroscopic coupling, battery
  sag and discharge.
- Godot handles gravity and contacts. Its own damping is off.
- Presets are in `data/drones/`, frames in `data/drones/frames.json`.
  `DroneLibrary.build()` derives mass, inertia, thrust, power and drag from the
  workshop values, so none of them is cosmetic.

- A design of the user (`DroneDesign`) is turned into a preset. Motor speed follows KV x
  voltage, thrust the square of speed and the fourth power of propeller diameter, power
  the cube and the fifth power; a motor that is too small limits the speed. PID gains are
  scaled so that every design answers the sticks like the built-in drone with that frame.

Body axes: +X right, +Y up, -Z forward. Stick signs: roll + right, pitch +
forward, yaw + right.

**Turtle mode:** with `can_flip_over` (only the drone of the pilot has it) `Drone._flip_over()` takes
over from the flight model while the drone lies on its back and a stick is pushed. Motors on one side
push it over its other edge; the effort grows while something blocks it, and past the edge the turn
finishes by itself. `tests/suite_contact.gd` does it with every drone, beside a wall and on a slope.

**Class race:** every computer simulates its own drone and reports position and gates; the owner of the
room passes that on 30 times a second and sorts the result. The others are drawn 0.1 s late, between
two reports. All messages are type-checked, objects are never decoded, and only the owner can start
a race. The countdown allows for the time a message needs. `RaceManager.start_shared()` waits
until the room calls `begin()`. Versions must be equal. `tests/suite_lan.gd` races three real copies.
When the race is over, `LanRoom.get_result()` copies the order and `StandingsScreen` shows it on every computer of the
room. It is a copy because pilots who leave the room disappear from the live list. A computer that is loading just then
shows it once it is back in the room, and an owner who only watches never loads the map.

**Picture loss:** `VideoLink` looks from the starting point to the drone and adds up 14 dB for everything solid in
the way, 0.6 dB per metre of it, and 1.3 dB per metre of tree crown. Distance does not count, and the noise stops at
`WORST`, so that one can always fly on; both were asked for by the pilots. Trees must be in the group `trees`, with their trunk
as a cylinder of four fifths of their height. The figures are estimates.

**Updates:** every release carries `update.json` with the version, notes and the name, size and SHA-256 of each
package. `Updater` reads it from the latest release, fetches the package of its system, checks it and unpacks it into
`.fpvacademy-update` beside the application. `swap()` then exchanges the two by renaming and puts the old one back if
that fails; the game quits, starts again and deletes the old version. The question appears only in the main menu. A version
that was installed once and did not start is never installed again without a question. Only exported packages update
themselves. The check sum comes from the same place as the package: it finds damaged downloads, while the trust rests on
https and on the GitHub account. `tests/suite_update.gd` plays all of it against a server of its own.

### Making a release

1. Raise the version in `project.godot` and in the four places of `export_presets.cfg`.
2. Write what is new in `tools/release_notes.json`; the game shows this text with its question.
3. Run `tests/run_all.sh`, then `tools/make_release.sh`. It builds `build/release/` and prints the command that publishes it.

The names of the packages and of `update.json` must not change, or installed copies no longer find them. A release marked
as a draft or pre-release is not offered to anybody.

### Extending

- **Weak computers:** `PerformanceGuard` picks the first quality level and lowers it when a
  flight stutters. `sky.gdshader` must not use `TIME`; that alone cost more than a whole
  map on very low. Clouds move with the global uniform `cloud_time`.
- **Quality level:** levels run from -1 (very low) to 3 (ultra). Read values per level with
  `GraphicsQuality.pick()`; indexing an array with the level would turn -1 into its last entry.
- **Drone:** add a JSON file in `data/drones/` and its id to `DroneLibrary.PRESETS`.
- **Map:** extend `OutdoorEnvironment` (or `SimEnvironment` indoors) and build the
  objects in `_build_structures()`. Add a JSON file in `data/maps/`, a preview in
  `assets/textures/maps/` and the id to `EnvironmentManager.BUILT_IN`. The JSON file sets
  `theme` (meadow, desert, snow, autumn), `shape` (canyon, slope, coast), vegetation,
  sky and `water_level`.
- **Detailed map with baked light:** `bando` is the example. `tools/blender/textures.py` and
  `weeds.py` compute the surface pictures from noise, `tools/blender/bando.py` builds the
  geometry from the blocks in `ruin.py`, bakes sky and bounced sunlight into `light.webp` and
  exports the model (about 80 s; `look=<folder>` renders previews, `bake=0` keeps the light).
  The sun in the map file must stay at the angle used for the bake. `shaders/worn.gdshader`
  shows the result, `GlassPane` is glass that breaks.
- **Map outside the public project:** a file in `data/maps/` whose id is not in `BUILT_IN` adds itself. `after`
  names the map it follows in the lists, `texts` holds its names (`{"tr": {"MAP_...": "..."}, "en": ...}`).
  `mission_center` ([x, z]) moves the area of the missions away from the origin, `track_ground` ([x, z, radius]) names
  open ground for random tracks. Its tests go in a `tests/suite_<name>.gd` of its own, which `run_all.sh` finds.
  At most eight reflection probes may exist on a map (`reflection_count` in the project settings).
- **Second version of a map:** a file in `data/maps/` with `"base": "<id>"` names only what
  differs; ground, start, gates and tracks come from the other map, and its tracks run on the
  version that is chosen in the menu. `cosb_ultra` is the example. `CosbUltraEnvironment` loads
  its files by name when it opens, sets `SurfaceLibrary.replacements` only while it builds, and
  `CosbUltraProps` draws other meshes over the unchanged collision shapes.
  `tools/blender/cosb_ultra_textures.py` makes the surfaces, `tools/blender/cosb_ultra.py` the
  models and their light (about half a minute; `bake=0` keeps the light). `tests/cosb_views.tscn`
  takes the same pictures on both versions, `tests/bench_map.tscn` measures frame times.
- **Object:** add a function to `tools/blender/props.py` and place it with `PropBatch`.
- **Object for the map designer:** add its name to `ObjectCatalog`, a text `OBJ_...`, and
  run `tools/object_icons.tscn` for the picture in the palette.
- **Template for the map designer:** add a function to `tools/map_templates.py` and its id to
  `MapDesign.TEMPLATES`, run the script, then `tools/map_template_pictures.tscn` for the
  picture, and add a text `TEMPLATE_...`.
- **Speed course:** the `salt` map (`speed_only` in its JSON) has no circuits and only
  the speed mission. `SpeedCourse` times passes, keeps records per drone and, in ANGLE
  mode, opens the tilt limit as far as the thrust still holds the height.
- **Portrait bust:** `tools/blender/bust.py` sculpts the bust at the school as a distance field; `cosb_bust` in `props.py` sets it on its plinth. The likeness is modelled by eye.
  `solid()` and `pillar()` in the script define its collision.
- **Lesson:** add a JSON file in `data/lessons/`; `course` is basic, tricks or emergency. Step types are listed in
  `TrainingManager._evaluate()`. Positions are relative to the start.
  A step may carry a `fault` for `FaultSimulator`, which changes the physics (motor
  `health`, battery charge, wind). In the last two courses a reset goes back to take-off.
- **Trick:** `TrickPilot` flies it through the sticks for the demonstration (`TrickDemo`)
  and for the tests; `TrickDetector` recognises it.
- **Track:** add a JSON file in `data/tracks/`, or draw one in the editor and copy
  it from the user folder.
- **Mission:** extend `MissionMode` and add it to `Missions.LIST`. `tests/suite_missions.gd`
  must be able to play it: tell the pilot in `_play()` where to fly.
- **Model:** the scripts in `tools/blender/` build every drone, tree, gate and object. Example:
  `Blender -b --factory-startup --python tools/blender/trees.py -- . oak`. Materials in
  the GLB files are names only; `SurfaceLibrary` supplies the real ones.
- **Logo and opening:** `tools/logo/make_logo.py` draws the parts, the icons of all systems and `splash.png`.
  The engine shows the splash, `LogoMark` the same sign while loading, then `Intro` plays over the
  finished menu. It only plays when `main.tscn` is the running scene, so tests start without it.
- **Developers:** the names in the lower right of the menu are `MainMenu.DEVELOPERS`.
- **Text:** add a row to `localization/strings.csv`, then run the import.

Meshes, textures, materials and sounds are generated by code in this repository,
either when the game starts or by the Blender scripts. The map previews are screenshots.

## Known limitations

- **The Çerkezköy OSB map is an approximation.** The front, the east side and the sports
  grounds follow photographs; roofs, halls, rear walls and the yard follow two
  aerial videos. Sizes were estimated from a satellite picture, about one metre exact at
  best. Heights are guesses from the number of storeys, the two organisation flags are simplified, and the net above the football cage is left out so
  that a drone can get in.
- **Judged by pilots, not measured.** Experienced FPV pilots flew the simulator and found
  the flight realistic. The flight parameters are still plausible estimates; they have not
  been compared with measured data.
- **Physical controllers tried:** RadioMaster TX15 (EdgeTX, USB Joystick mode *Classic*)
  and RadioMaster TX12. Other models were tested with injected events and simulated devices.
- **Platform testing.** macOS: the app runs on an M5 Max with macOS 27.3. Linux:
  the exported package passes every test suite and renders in an Ubuntu 24.04
  container with a software Vulkan driver, not yet on a real Linux desktop.
  Windows: 0.8.2 was flown on two laptops, one with Intel Xe and one with NVIDIA graphics.
- **Frame rates** come from an M5 Max and from one laptop with Intel Xe graphics (about 100 FPS).
  Older integrated graphics were not tried.
- Faults in lessons are simplified: a weak motor loses a fixed share of thrust, and the picture
  depends only on distance and height, not on obstacles.
- The class race was tried with three copies on one computer, not yet between real computers or over Wi-Fi.
  Drones do not collide with each other, and each computer is believed about its own times. Tracks on own
  maps can not be raced, because the others do not have the map.
- Updating was tried from beginning to end with an exported macOS package. The real Windows and Linux
  packages were unpacked and compared on macOS, but changing places and restarting was not yet tried on those systems.
- Not modelled: propwash, ground effect, propeller damage, sensor noise.
- Only tree trunks collide; leaves do not.
- Computer rivals do not collide with the player or with each other.
- Traffic, boats, mine carts and cable cars follow fixed paths and do not avoid the drone.
- Laps on random tracks and on the track of the day are not stored.
- In the car park, missions stay on the lowest level.
- The track editor and the map designer need a mouse. The track editor has no undo.
- Own maps are outdoors, 470 m across, with at most 500 objects. Nothing moves on them
  except windmills and wind turbines. Sculpting too steep a hill stretches the ground.
- Designed drones use typical part data, not measurements of real products.
- Student profiles have no password: anyone at the computer can open or delete them.
- Speed blur is off at the two lowest graphics qualities. *Very low* also has no sun shadows
  and no grass, so judging height is harder there.
- A replay shows the own drone, the gates and the map. Rivals, mission objects and lesson markers
  are not recorded, and vehicles are elsewhere than they were. It keeps the last ten minutes.

## Rules

`tests/test_runner.tscn` can also run inside an exported package: the *Linux Test*
presets in `export_presets.cfg` start it instead of the menu.

Run `tests/run_all.sh` after every change to physics or input. Do not mark a
milestone complete while a test fails.
