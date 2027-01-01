<p align="center">
  <img src="docs/images/hero.jpg" alt="FPV Academy, a drone simulator for schools, clubs and flight training">
</p>

<p align="center">
  <img alt="Godot: 4.8" src="https://img.shields.io/badge/Godot-4.8-478cbf?style=flat-square&logo=godotengine&logoColor=white">
  <img alt="Platforms: Windows | macOS | Linux" src="https://img.shields.io/badge/Platforms-Windows%20%7C%20macOS%20%7C%20Linux-2b2f37?style=flat-square">
  <img alt="Interface: Turkish | English" src="https://img.shields.io/badge/Interface-Turkish%20%7C%20English-e52b24?style=flat-square">
  <a href="LICENSE.md"><img alt="Licence: PolyForm Strict 1.0.0" src="https://img.shields.io/badge/Licence-PolyForm%20Strict%201.0.0-6b7280?style=flat-square"></a>
</p>

<p align="center">
  <a href="#what-is-in-it">Features</a> ·
  <a href="#maps">Maps</a> ·
  <a href="#getting-started">Getting started</a> ·
  <a href="#controls">Controls</a> ·
  <a href="#class-race">Class race</a> ·
  <a href="DEVELOPMENT.md">Development notes</a>
</p>

FPV Academy is an original, native desktop simulator for learning to fly FPV drones: from the first
hover to tricks, emergencies and races against the whole class. It works with a keyboard, a gamepad or a
real RC transmitter. The interface is Turkish, with English available in the settings.

<table>
<tr>
<td align="center" width="25%"><img src="docs/images/flight-power-loop.webp" alt="Power loop around a crane"><br><sub>Power loop around a crane</sub></td>
<td align="center" width="25%"><img src="docs/images/flight-chimney.webp" alt="Spiral down a chimney"><br><sub>Spiral down a chimney</sub></td>
<td align="center" width="25%"><img src="docs/images/flight-hoops.webp" alt="Hoops in the FPV view"><br><sub>Hoops in the FPV view</sub></td>
<td align="center" width="25%"><img src="docs/images/flight-warehouse.webp" alt="Barrel roll through a warehouse"><br><sub>Barrel roll through a warehouse</sub></td>
</tr>
</table>

<p align="center"><sub>Recorded in the simulator.</sub></p>

<table align="center">
<tr>
<td align="center" width="20%"><b>17</b><br>maps</td>
<td align="center" width="20%"><b>24</b><br>lessons</td>
<td align="center" width="20%"><b>14</b><br>missions</td>
<td align="center" width="20%"><b>16</b><br>race tracks</td>
<td align="center" width="20%"><b>15</b><br>drones</td>
</tr>
</table>

## What is in it

### Learn

- **Training Academy:** lessons with on-screen guidance in three courses: the basics; tricks (barrel roll,
  flip, power loop, split-S, dive), each shown first in slow motion with the pilot's sticks; and
  emergencies (weak battery, sudden wind, failing motor, losing the picture)
- **Replay:** watch any flight again with TV, FPV, chase, top and orbit cameras, slow motion down to a
  tenth of the speed and the flight path coloured by speed. Replays can be saved
- **Statistics** for each student, and a class overview for teachers

### Fly

- **Free flight** on every map with weather, night, wind and gusts
- **Missions:** tricks, balloons, endless rings, delivery, search and rescue, inspection, precision landing,
  chase, fire fighting, aerial survey, pylon turns, limbo, sky drawing and speed trap, at three
  difficulty levels, on every map that suits them
- **Race mode:** laps, penalties, best times, up to three computer rivals at three levels, the ghost of the
  student's own best lap, three championships, a track of the day and random tracks
- **Class race:** up to 16 computers in one local network race each other, without internet or a server
- **Realistic picture loss** (optional): the FPV picture gets noisy when a building, a hill or trees stand
  between the starting point and the drone

### Build

- **Map designer:** four kinds of ground, brushes that shape and paint the land, lakes, 75 objects, undo and
  instant test flights. Starts from empty land or one of seven examples. Own maps work in free flight,
  races and missions
- **Drone designer:** frame, size, motor, KV, propeller, battery, equipment and colours. Weight, thrust,
  flight time and handling follow from the parts
- **Drone Workshop:** fifteen drones, from a 27 g whoop to a 4.7 kg farm drone, whose settings change the
  simulated physics
- **Track editor** with validation, undo and instant testing

## Maps

<table>
<tr>
<td align="center" width="33%"><img src="assets/textures/maps/bando.jpg" alt="Abandoned Works"><br><sub>Abandoned Works</sub></td>
<td align="center" width="33%"><img src="assets/textures/maps/harbour.jpg" alt="Container Port"><br><sub>Container Port</sub></td>
<td align="center" width="33%"><img src="assets/textures/maps/mountain.jpg" alt="Snowy Mountain"><br><sub>Snowy Mountain</sub></td>
</tr>
<tr>
<td align="center" width="33%"><img src="assets/textures/maps/canyon.jpg" alt="Desert Canyon"><br><sub>Desert Canyon</sub></td>
<td align="center" width="33%"><img src="assets/textures/maps/stadium.jpg" alt="Night Stadium"><br><sub>Night Stadium</sub></td>
<td align="center" width="33%"><img src="assets/textures/maps/airfield.jpg" alt="Airfield"><br><sub>Airfield</sub></td>
</tr>
</table>

<details>
<summary><b>Show the other eleven maps</b></summary>

<table>
<tr>
<td align="center" width="33%"><img src="assets/textures/maps/hall.jpg" alt="Training Facility"><br><sub>Training Facility</sub></td>
<td align="center" width="33%"><img src="assets/textures/maps/park.jpg" alt="Outdoor Training Park"><br><sub>Outdoor Training Park</sub></td>
<td align="center" width="33%"><img src="assets/textures/maps/campus.jpg" alt="School Campus"><br><sub>School Campus</sub></td>
</tr>
<tr>
<td align="center" width="33%"><img src="assets/textures/maps/garage.jpg" alt="Car Park"><br><sub>Car Park</sub></td>
<td align="center" width="33%"><img src="assets/textures/maps/farm.jpg" alt="Village Farm"><br><sub>Village Farm</sub></td>
<td align="center" width="33%"><img src="assets/textures/maps/industrial.jpg" alt="Industrial Training Area"><br><sub>Industrial Training Area</sub></td>
</tr>
<tr>
<td align="center" width="33%"><img src="assets/textures/maps/city.jpg" alt="City Centre"><br><sub>City Centre</sub></td>
<td align="center" width="33%"><img src="assets/textures/maps/ancient.jpg" alt="Ancient City"><br><sub>Ancient City</sub></td>
<td align="center" width="33%"><img src="assets/textures/maps/salt.jpg" alt="Salt Lake Speed Course"><br><sub>Salt Lake Speed Course</sub></td>
</tr>
<tr>
<td align="center" width="33%"><img src="assets/textures/maps/cosb.jpg" alt="Çerkezköy OSB School"><br><sub>Çerkezköy OSB School</sub></td>
<td align="center" width="33%"><img src="assets/textures/maps/cosb_ultra.jpg" alt="ÇOSB MTAL Ultra"><br><sub>ÇOSB MTAL Ultra</sub></td>
</tr>
</table>

</details>

## Getting started

1. Get the package for your system from the [releases](https://github.com/AtnNaz/fpv-academy/releases), or
   [build it yourself](#running-from-source).
2. Start it. The packages are not signed with a paid certificate, so Windows and macOS warn on first
   start; see *Packages and first start* below.
3. **First flight:** start with *Eğitim Akademisi* (Training Academy), or choose
   *Serbest Uçuş*, arm the motors, then raise the throttle. On a gamepad or keyboard
   a centred throttle is roughly hover. ANGLE levels itself and is the default; ACRO
   does not. In a race, F / X continues from the last gate after a crash.

### Updates

From version 0.9.5 on, the game looks for a new [release](https://github.com/AtnNaz/fpv-academy/releases) when
it starts and asks whether to install it. It downloads the package, checks it, takes the place of the old version
and starts again; records, settings and own maps stay. *Ayarlar → Güncelleme* (Settings → Updates) offers three
choices: ask, install by itself, or do not check. Without internet the game simply starts. For a class race all
computers need the same version, so update them together.

<details>
<summary><b>Packages and first start</b></summary>

`tools/export_all.sh` writes one package per system into `build/`:

| System | File | Start |
|---|---|---|
| Windows 10/11, 64-bit | `build/windows/FPVAcademy.exe` | Double-click |
| Linux, x86_64 | `build/linux/FPVAcademy.x86_64` | `chmod +x`, then run |
| macOS 11+ (Apple Silicon), 10.15+ (Intel) | `build/macos/FPVAcademy.zip` | Unpack, then open |

The packages are not signed with a paid certificate, so Windows SmartScreen and
macOS Gatekeeper warn on first start. On macOS, allow the app under *System
Settings → Privacy & Security*. For distribution to schools, sign the Windows
file and notarise the macOS app.

</details>

<details>
<summary><b>System requirements (estimate)</b></summary>

| | Minimum: very low or low quality | Recommended: high quality, 1080p, 60 FPS |
|---|---|---|
| System | Windows 10 64-bit, a current macOS, or a Linux like Ubuntu 22.04 | The same, with current drivers |
| Processor | 4 cores (Core i5 8th gen, Ryzen 3 3200) | 6 cores (Core i5-11400, Ryzen 5 3600) or Apple M1 |
| Memory | 8 GB | 16 GB |
| Graphics | Vulkan, Direct3D 12 or Metal; Iris Xe or GTX 1050 class | GTX 1660, RTX 2060 or RX 5600 class |
| Disk | 500 MB | 1 GB |

Only memory use was measured, on an M5 Max: about 400 MB of main memory in the park
and 370 to 650 MB of graphics memory across the maps, 900 MB in the detailed school.
Tried on Windows with 0.8.2: a laptop with a 13th generation Core i5 and Intel Xe graphics flies at about
100 FPS, and a laptop with an NVIDIA card runs well too. The other classes are estimates. Try the slowest school computer first.

</details>

## Controls

| Action | Keyboard | Gamepad (Mode 2) |
|---|---|---|
| Throttle | W / S | Left stick up / down |
| Yaw | A / D | Left stick left / right |
| Pitch | Up / Down | Right stick up / down |
| Roll | Left / Right | Right stick left / right |
| Arm / disarm | Space | A / Cross |
| ACRO / ANGLE | M | B / Circle |
| Camera (FPV, chase, inspection) | C | Y / Triangle |
| Turn a flipped drone upright | A / D or the arrows, or F at once | Either stick to one side, or X / Square at once |
| Back to start | R | Back / Share |
| OSD on / off | H | D-pad down |
| Pause | Esc | Start / Options |

<details>
<summary><b>Set up an RC transmitter</b></summary>

1. Set the radio to USB joystick mode and connect it. On EdgeTX, *Model Settings →
   USB Joystick* must be *Classic*. In *Advanced* mode the radio sends no sticks
   until channels are set to *Axis*, and the controller screen says so.
   An ExpressLRS module also works over Bluetooth (*BLE Joystick* in the ELRS
   script); a profile made over USB can be loaded for it.
2. Open *Ayarlar → Kumanda* (Settings → Controller) and start the setup wizard.
3. Follow the steps. It learns the range, axis and direction of every channel,
   and whether the throttle springs back.
4. Assign switches, for example an arm switch, under *Düğmeler ve anahtarlar*.

The setup is saved for that device. It can also be saved under a name and loaded
on another one.

</details>

## Class race

1. Connect all computers to the same network (the internet is not needed) and install the same
   version of FPV Academy on each.
2. One person chooses *Yarış Modu → Sınıf Yarışı → Oda Kur*. A teacher who does not want to fly
   switches off *Ben de uçuyorum* and sees the running order in the room.
3. The others open *Sınıf Yarışı* and choose the room. If it is missing from the list, they type
   the address shown in the room.
4. The owner chooses track and laps and starts. Every computer loads the map, then the countdown
   begins on all of them together.
5. When everybody has arrived, or the owner ends the race, the final order opens on every computer, also for
   those who gave up or only watched.

On the first use Windows and macOS ask whether FPV Academy may use the local network; allow it.
Some school networks keep their computers apart from each other. Then neither the list nor the address
works, and a simple router of its own or a phone hotspot helps. The game uses UDP ports 47811 and 47812.
The name of the active student profile is shown to the others in the room.

## Student data

Everything stays on the computer, in Godot's user folder. Only a class race shows the name to the others in the room,
and the search for updates reads two public files on GitHub without sending anything about the student:

- Windows: `%APPDATA%\Godot\app_userdata\FPV Academy`
- macOS: `~/Library/Application Support/Godot/app_userdata/FPV Academy`
- Linux: `~/.local/share/godot/app_userdata/FPV Academy`

Own maps are in `maps/` and own drones in `drones/` (files that start with `own_`).
Copy the files into the same folder on another computer to share them; *Tasarım →
Klasörü Aç* opens it.

## Running from source

1. Install Godot 4.8 (standard build): <https://godotengine.org/download>, or on
   macOS `brew install --cask godot`.
2. Import the project once after cloning. This builds the script index and the
   translations:

   ```bash
   godot --headless --path . --import
   ```

3. Start the simulator:

   ```bash
   godot --path .
   ```

You can also open the folder in the Godot editor and press F5.

<details>
<summary><b>Tests, screenshots and the self-running tour</b></summary>

```bash
tests/run_all.sh
```

Runs every suite headlessly, using all but four processor cores: physics, contact, input, controller
wizard, drones, tracks, student data, all 24 lessons, full races and every
mission on every map flown by an autopilot, and frame-rate independence. Name suites to run only some: `tests/run_all.sh flight contact`.

To drive the real application and save screenshots:

```bash
godot --path . res://tests/capture.tscn -- /some/output/folder
```

A two-minute self-running tour, useful for filming (Esc quits):

```bash
godot --path . res://tests/showcase.tscn
```

</details>

[DEVELOPMENT.md](DEVELOPMENT.md) explains how it is built and what its limits are.

## Licence

FPV Academy is free to use, but it is not open source. The [PolyForm Strict License 1.0.0](LICENSE.md) applies:

| | |
|---|---|
| Personal use, schools and other noncommercial organisations | Free |
| Changing it, or publishing and passing on original or changed copies | Not allowed |
| Commercial use | Only with written permission: [open an issue](https://github.com/AtnNaz/fpv-academy/issues) |

To share it, send the link to this page. The table is a summary; the text of the licence counts.
The packages contain the [Godot Engine](https://godotengine.org/license) and its components under their own free licences,
listed in `THIRD_PARTY.txt` in each package.
