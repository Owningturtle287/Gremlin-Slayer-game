# Gremlin Slayer

**v0.9.2** · First-person survival horror in Relay Station 07.

[Play the published build](https://owningturtle287.github.io/Gremlin-Slayer-game/) · [Download builds from GitHub Actions](https://github.com/Owningturtle287/Gremlin-Slayer-game/actions/workflows/build.yml)

Open the latest successful run and scroll to **Artifacts**. GitHub requires a signed-in account for artifact downloads.

| Platform | How to play |
| --- | --- |
| Android | Extract **GremlinSlayer-Android** and install the APK. Choose **Mobile Mode**. |
| iPhone | Open the browser build in Safari and rotate to landscape. **Share → Add to Home Screen** adds an icon. Choose **Mobile Mode**. |
| iPhone (native development) | Extract **GremlinSlayer-iOS-Xcode** on a Mac, open the Xcode project, and select your signing team and bundle identifier. |
| Windows | Extract the entire **GremlinSlayer-Windows** ZIP. Keep **GremlinSlayer.pck** beside **GremlinSlayer.exe** and run the EXE. Both files are needed for offline play. |
| macOS | Extract **GremlinSlayer-macOS**, then open the app in the inner ZIP. The preview build is ad hoc signed. |
| Linux | Extract **GremlinSlayer-Linux**, unpack the inner tarball, and run **GremlinSlayer.x86_64**. |

## Play

Select **Play**, choose your controls, then pick **Savior** or **Basic Survival 100**. Deployment starts after ten seconds.

**Savior** starts at the entry lock. Follow the arrow through the building to the nursery. Walk up to the baby in the cot to collect them automatically. Bring the baby back to the illuminated circle at the entry lock. You can keep using the camera while carrying the baby. Gremlins try to intercept you along the way and appear more often on the way back. There is no kill quota.

Both modes use the expanded station. Thirteen rooms beyond Relay Access connect the industrial and medical wings. Use the cross-passages to get around a pack. The top-right minimap keeps north at the top and shows your heading, local walkable space and the next part of the Savior route. Use the full floor plan in Pause to plan a detour. The map leaves enemy locations hidden. In Savior the floor plan also shows your route, and the HUD shows the next turn and the remaining walking distance.

| Action | Desktop | Mobile |
| --- | --- | --- |
| Move | WASD or arrow keys | Left joystick |
| Look | Mouse | Drag right joystick |
| Sprint / crouch / jump | Shift / Ctrl or C / Space | — |
| Shoot a photograph | Left click | Shoot, beside the right joystick |
| Aim and track a subject | Hold right mouse button | Double-tap right joystick |
| Change shutter mode | B | Semi / Auto |
| Replace SD card | R | Reload, beside Shoot |
| Pause | Esc | Pause |

**Basic Survival 100.** The first gremlin drops from a ceiling vent about 14 meters down the corridor. Raise the camera to steady your hands and aim through the LCD. The hip sight spans 9.6% of the screen height, drifts with your stride and trails quick turns. The centered sight on the raised LCD spans 46% of the panel height. The corner marks contract and a ring expands on each exposure. The plus stays on the optical axis. A short upward kick and alternating sideways movement affect follow-up shots. The plus gives full power, the dotted circle gives 75–99% and the area between the circle and square gives 1–74%. The flash misses outside the brackets. Power drops with distance from the plus.

Each gremlin has 300 hidden health. The flash hits the visible body part closest to the center of the sight, once per exposure. Walls and crates block the shot. Autofocus confirms tracking without changing damage.

| Hit location | Damage at full power | Perfect hits to defeat |
| --- | ---: | ---: |
| Head | 150 | 2 |
| Torso | 100 | 3 |
| Arm or leg | 50 | 6 |

Smoke and a screech mark a hit. Keep shooting until the gremlin catches fire and falls. Embers cool into ash as the body disappears.

In both modes, listen for metal rattling above you or along a wall. Each of the 31 vents has a pair of hinged grilles. Watch for a gremlin to crawl out and spring away from the wall or drop feet first from the ceiling. You can flash it as soon as its head clears the opening. It has to land before it can attack. A vent takes a few seconds to reset.

Listen for calls from the side passages. Some gremlins stalk you upright. Others drop onto their hands and bound forward, dart sideways or hesitate before a rush. Watch the ears. They perk up during a listening pause and fold back as the shoulders bunch for an attack. Sidestep as the gremlin springs and shoot during recovery.

In Basic Survival the interval between spawns drops from 3.6 seconds toward half a second as you approach 100 kills. The HUD tracks health and kills. At zero health the run ends. **Play Again** starts a fresh run.

**The A-30 field camera** holds 30 exposures per card. Semi takes one photograph per press. Hold Shoot in Auto for up to ten per second. Each shot drives a single light pulse, shutter sound, camera kick, LCD write cue and image capture. A slow renderer reduces the rate to preserve a dark frame between pulses. **Auto produces rapid flashes.** New profiles use reduced intensity. Adjust Shutter flash in Settings.

Reload opens the side cover, drops the used card and seats a fresh one in 2.22 seconds. Open **Photographs** from Pause or the final result to review saved images.

### Model previews

Blender renders of the game models show the windup pose and card hardware. Godot adds the working LCD, markings, hands and station lighting during play.

| Gremlin preparing to leap | A-30 and 512 MB SD card |
| --- | --- |
| ![Banded ears, scaly shoulders and a low crouch](docs/creature-windup.webp) | ![A-30 with the card cover open](docs/camera.webp) |

### Graphics

The title screen and **Settings → Active Graphics** identify the adapter in use. Dedicated and integrated GPUs, CPU software rendering and virtual adapters have separate labels. A driver that withholds the device type may show **GPU type unavailable**. On a Windows laptop showing the integrated adapter, open **Settings → System → Display → Graphics**, add the extracted **GremlinSlayer.exe**, select **High performance**, then restart the game and check the adapter again.

**VSync** defaults to On for desktop builds. The panel shows the mode the display server reports. Browsers and phones manage synchronization themselves.

Turn on **FPS counter** to see frame rate, adapter type and the LCD render scale. On supported Forward+ systems, the second line breaks GPU time down into the main view and the LCD. Compare the same spot on **Native HD** and **Economy** to isolate the cost of the second view. If the main view dominates, try the Performance preset or a lower window resolution.

All presets sample a baked 3D grid of reflected light. The closest fixtures receive shadow maps as you move between rooms. Balanced on Forward+ adds screen-space ambient occlusion. High on Forward+ also enables screen-space indirect lighting, SDFGI, screen-space reflections, work light shadows and volumetric fog. On phones and in browsers, start with Performance.

The raised LCD fills about 46% of the view height. Its field of view matches the panel's size so targets keep their apparent scale. Both camera positions refresh every rendered frame. **Live LCD → Auto** starts at 1280 × 800 and lowers only the internal 3D render scale to 75% or 50% under sustained load. It restores detail as frame rate recovers. **Native HD** locks it to 100% and **Economy** locks it to 50% per axis. The panel and reticle keep their full output resolution. When the camera is lowered, the game simplifies distant geometry and filters the image to reduce shimmer on the smaller display. The live view pauses behind the card-change message. Shadow lift, noise reduction and the reticle apply only to the LCD. Saved photographs use the original sensor image.

### Sound

*Relay After Hours* plays across the title, settings and platform menus. The score fades out as the deployment countdown begins. In the browser, you may need to click the game to enable audio.

Listen for the difference between the narrow passage and the wide junction. A pair of short reflections gives way to a longer, more diffuse echo as you enter the junction. Each nonlethal flash can trigger one of six screeches. A fatal flash cuts through the cry with a longer wail, fire and a burst of sparks. Gremlins can arch back, buckle forward or spin into a fall. Their final stride, the location of the hit and the available floor space shape the movement. A gremlin's voice follows its head. Walls and crates soften the voice until the path clears.

## Development

Open `project.godot` in Godot **4.6.3**. Import the project, check both input modes and simulate a full survival run and a rescue round trip.

```sh
godot --headless --editor --import --quit
godot --headless --script res://tests/smoke.gd
godot --headless --fixed-fps 60 --script res://tests/flash_damage.gd
godot --headless --fixed-fps 60 --script res://tests/gremlin_motion.gd
godot --headless --fixed-fps 60 --script res://tests/ducts.gd
godot --headless --fixed-fps 60 --script res://tests/survival.gd
godot --headless --fixed-fps 60 --script res://tests/savior.gd
```

Run `python tools/make_wear.py` with NumPy, SciPy and Pillow to rebuild the 1024 × 1024 surface data. The station shader combines its mineral relief, staining and scratch channels with concrete, brushed metal, sealed floor joints and clinical tile. The minimap reuses the navigation grid and needs no extra 3D view.

Run `blender -b --factory-startup -P tools/make_swaddle.py` with Blender 4.3 to rebuild the nursery model. The cotton shader supplies the fine knitted texture in the game.

The camera, hands, sleeves, and gremlins are checked-in models. `tools/make_camera_model.py`, `tools/make_player_hands.py`, and `tools/make_gremlin.py` regenerate them in Blender. `tools/make_gremlin_surfaces.py` generates the three-channel map of scales, folds and mottling with NumPy, SciPy and Pillow.

Run `python tools/make_plume_noise.py` with NumPy, SciPy and Pillow to rebuild the tiled noise used for skin, smoke, fire and ash. The effects share one fixed-size instance buffer per affected gremlin.

The game loads the player, camera and gremlin resources during the first deployment countdown and reuses them across rounds. Native builds use background loading. The web build loads these resources synchronously.

The creature voice bank contains three short vent calls, three cackles, six taunts, two variations each for leaps and swipes, six flash screeches and three death cries. Each 48 kHz clip has a matching 25 Hz jaw track. The dialogue generator uses a pronunciation guide for articulation and replaces the voiced sound with irregular throat pulses. The laughs run together in quick, uneven bursts. Flash reactions layer a breathy hiss with two sliding squeals. All voices are synthesized offline. Rapid exposures let a screech play through until a lethal hit takes priority. The master bus adds 5 dB of gain with a limiter ceiling of −1 dB.

Run `python tools/make_creature_voices.py MODEL_DIRECTORY` with kokoro-onnx, praat-parselmouth, NumPy, SciPy and FFmpeg to regenerate the voices and jaw tracks. The directory should contain `kokoro-v1.0.int8.onnx` and `voices-v1.0.bin` from the Kokoro ONNX model-files-v1.0 release. Only the rendered sounds and timing data ship in the game. `tools/make_ignition.py` generates the grille rattle, spring return, talon taps, landing, fall and ignition sounds.

Run `python tools/make_station_score.py` with NumPy, SciPy and FFmpeg to rebuild the 48-second stereo loop and the three switch sounds. Keep looping enabled on `relay_after_hours.ogg` in the Godot importer. The Station bus applies the early reflections and room decay before the master limiter.

The gremlins cover 1.91–2.20, 2.39–2.83 or 3.08–3.58 meters per second at the start of a round. The chase speeds increase with kills, with short bursts capped at 4.85 m/s. Each creature chooses its own leading side, stride length and timing. The foot and hand poses follow distance traveled. The motion test replays seeded approaches and checks for planted hands, claw alignment, ear poses, lateral movement, committed attacks, dodges and falls.

The SD face uses the supplied photograph in `art/equipment/sd_front.jpg`. The Blender generator maps it by pixel coordinates, and Godot applies it to the printed surface.

After changing the station geometry or fixture layout, run `godot --headless --script res://tools/bake_station.gd` and reimport. The bake samples 96 directions per occupied probe and records one diffuse bounce from visible static surfaces. The packed light volume is in `art/station_bounce.png`. The shutter and moving work light remain dynamic.

Android preview builds use a debug signing key. In-place release updates require the same app ID and signing key and an increased `version/code` in `export_presets.cfg`. The workflow accepts the optional repository secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_ALIAS`, and `ANDROID_KEYSTORE_PASSWORD`.

Camera-design references: [Nikon D7500 controls and live view](https://onlinemanual.nikonimglib.com/d7500/en/02_introduction_01.html) and [Canon EOS 90D card compartment](https://gdlp01.c-wss.com/gds/3/0300036253/04/eos90d-ugsp4-en.pdf#page=48).

Godot uses the [MIT License](licenses/Godot-LICENSE.txt). Barlow Condensed uses the [SIL Open Font License](art/fonts/OFL.txt).

Audio sources are [Kenney’s Impact Sounds](https://kenney.nl/assets/impact-sounds) and [Tony01726’s CameraShutter](https://freesound.org/people/Tony01726/sounds/362817/), both [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The camera recording was edited into individual shutter cues.
