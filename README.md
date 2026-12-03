# Gremlin Slayer

**v0.6.0** · First-person survival horror in Relay Station 07.

[Play in your browser](https://owningturtle287.github.io/Gremlin-Slayer-game/) · [Download builds from GitHub Actions](https://github.com/Owningturtle287/Gremlin-Slayer-game/actions/workflows/build.yml)

Open the latest successful run and scroll to **Artifacts**. GitHub requires a signed-in account for artifact downloads.

| Platform | How to play |
| --- | --- |
| Android | Extract **GremlinSlayer-Android** and install the APK. Choose **Mobile Mode**. |
| iPhone | Open the browser build in Safari and rotate to landscape. **Share → Add to Home Screen** adds an icon. Choose **Mobile Mode**. |
| iPhone (native development) | Extract **GremlinSlayer-iOS-Xcode** on a Mac, open the Xcode project, and select your signing team and bundle identifier. |
| Windows | Extract **GremlinSlayer-Windows** and run **GremlinSlayer.exe**. |
| macOS | Extract **GremlinSlayer-macOS**, then open the app in the inner ZIP. The preview build is ad hoc signed. |
| Linux | Extract **GremlinSlayer-Linux**, unpack the inner tarball, and run **GremlinSlayer.x86_64**. |

## Play

Choose **Play → Mobile Mode or Desktop Mode → Basic Survival 100**. Deployment starts after ten seconds.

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

Gremlins roam the corridor and relay junction. They stop to watch, make rasping calls and laughs, and back away if crowded. They can be followed and photographed.

The A-30 field camera shows live video from its lens on the rear LCD. **Semi** takes one photograph per press. In **Auto**, hold Shoot for up to ten exposures per second, with bright flashes illuminating the room at a slower cadence. Capture speed depends on how quickly the device renders and reads back the view. The LCD shows the remaining exposures, an animated write indicator, and an SD Card Full message. Reload opens the left-side slot, ejects the used card onto the floor, and seats a fresh 30-exposure card. Open **Pause → Photographs** to view saved exposures. Aim at a gremlin or the station's moving inspection carriage to see continuous autofocus acquire and track a subject.

Settings include shutter-flash intensity, sensitivity, graphics quality, volume, camera motion, and an FPS counter. On supported desktop GPUs, the Forward+ **High** preset enables signed-distance-field global illumination and screen-space reflections, and volumetric fog. All builds include the moving work light, fans, drifting dust, and wet patches. Desktop builds also offer windowed resolutions and fullscreen.

## Development

Open `project.godot` in Godot **4.6.3**. Run the smoke test after importing:

```sh
godot --headless --editor --import --quit
godot --headless --script res://tests/smoke.gd
```

The camera, hands, sleeves, and gremlins are checked-in models. `tools/make_camera_model.py`, `tools/make_player_hands.py`, and `tools/make_gremlin.py` regenerate them in Blender. `tools/make_gremlin_surfaces.py` generates the skin relief and creature audio with NumPy, SciPy, Pillow, and FFmpeg.

Android preview builds use a debug signing key. In-place release updates require the same app ID and signing key and an increased `version/code` in `export_presets.cfg`. The workflow accepts the optional repository secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_ALIAS`, and `ANDROID_KEYSTORE_PASSWORD`.

Camera-design references: [Nikon D7500 controls and live view](https://onlinemanual.nikonimglib.com/d7500/en/02_introduction_01.html) and [Canon EOS 90D card compartment](https://gdlp01.c-wss.com/gds/3/0300036253/04/eos90d-ugsp4-en.pdf#page=48).

Godot uses the [MIT License](licenses/Godot-LICENSE.txt). Barlow Condensed uses the [SIL Open Font License](art/fonts/OFL.txt).

Audio sources are [Kenney’s Impact Sounds](https://kenney.nl/assets/impact-sounds) and [Tony01726’s CameraShutter](https://freesound.org/people/Tony01726/sounds/362817/), both [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The camera recording was edited into individual shutter cues.
