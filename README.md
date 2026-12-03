# Gremlin Slayer

**v0.1.0** · A first-person horror prototype set in Relay Station 07.

[Play in your browser](https://owningturtle287.github.io/Gremlin-Slayer-game/) · [Download builds from GitHub Actions](https://github.com/Owningturtle287/Gremlin-Slayer-game/actions/workflows/build.yml)

Open the latest build run and scroll to **Artifacts**. GitHub requires a signed-in account to download workflow artifacts.

| Platform | How to play |
| --- | --- |
| Android | Extract **GremlinSlayer-Android** and install the APK. Choose **Mobile Mode**. |
| iPhone | Open the browser build in Safari and rotate to landscape. Use **Share → Add to Home Screen** for a home-screen icon. Choose **Mobile Mode**. |
| iPhone (native development) | Extract **GremlinSlayer-iOS-Xcode** on a Mac. Open the Xcode project, set your signing team and a bundle identifier, and run on your connected iPhone. An installable IPA requires Apple signing and provisioning. |
| Windows | Extract **GremlinSlayer-Windows**, then launch **GremlinSlayer.exe**. |
| macOS | Extract **GremlinSlayer-macOS**, then extract the inner ZIP to open the app. The preview build is ad hoc signed. |
| Linux | Extract **GremlinSlayer-Linux**, unpack the inner tarball, then launch **GremlinSlayer.x86_64**. |

## Play

Choose **Play → Mobile Mode or Desktop Mode → Basic Survival 100**. Deployment starts after ten seconds. You can cancel from the lobby.

| Action | Desktop | Mobile |
| --- | --- | --- |
| Move | WASD or arrow keys | Left joystick |
| Look | Mouse | Right joystick |
| Sprint / crouch / jump | Shift / Ctrl or C / Space | — |
| Toggle flashlight | F or left click | Light or Android volume up |
| Focus beam | Right click | — |
| Inspect flashlight | R | Check or Android volume down |
| Pause | Esc | Pause |

Android volume buttons act as gameplay controls only during a mobile session. On iPhone, use the on-screen Light and Check buttons. This build contains the station and flashlight. Enemies and weapon mechanics are planned for a later build.

Settings include graphics quality, sensitivity, master volume, camera motion, and an FPS counter. Desktop builds also offer windowed resolutions and fullscreen. Mobile and desktop modes share one station and one version.

## Development

Open `project.godot` with Godot **4.6.3**. For the automated smoke test:

```sh
godot --headless --editor --import --quit
godot --headless --script res://tests/smoke.gd
```

GitHub Actions publishes the browser build to GitHub Pages and exports downloadable artifacts. Android preview builds use a debug signing key. To publish Android updates that install over a prior release, use the same app ID and release signing key on every release, and increase `version/code` in `export_presets.cfg`. The workflow accepts the optional repository secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_ALIAS`, and `ANDROID_KEYSTORE_PASSWORD`.

Godot is distributed under its [MIT license](licenses/Godot-LICENSE.txt). Barlow Condensed is distributed under the [SIL Open Font License](art/fonts/OFL.txt).
