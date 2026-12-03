"""Install the matching Godot Gradle template and register the volume-key plugin."""
import argparse
from pathlib import Path
import shutil
import zipfile

PROJECT = Path(__file__).resolve().parents[1]

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("template", type=Path, help="Path to Godot's android_source.zip")
args = parser.parse_args()
build = PROJECT / "android" / "build"
build.mkdir(parents=True, exist_ok=True)
with zipfile.ZipFile(args.template) as archive:
    archive.extractall(build)
wrapper = build / "gradlew"
wrapper.chmod(wrapper.stat().st_mode | 0o111)
(build.parent / ".gdignore").touch()

with zipfile.ZipFile(args.template) as archive:
    version = archive.read(".build_version").decode().strip() if ".build_version" in archive.namelist() else "4.6.3.stable"
(build.parent / ".build_version").write_text(version + "\n", encoding="utf-8")

java = build / "src/main/java/com/godot/game"
app = java / "GodotApp.java"
anchor = "public class GodotApp extends GodotActivity {"
activity = app.read_text(encoding="utf-8")
if activity.count(anchor) != 1:
    raise SystemExit("The Godot Android template activity has changed.")
activity = activity.replace(anchor, anchor + """
	private VolumeKeysPlugin volumeKeys;

	@Override
	public java.util.Set<org.godotengine.godot.plugin.GodotPlugin> getHostPlugins(Godot engine) {
		volumeKeys = new VolumeKeysPlugin(engine);
		return java.util.Collections.singleton(volumeKeys);
	}

	@Override
	public boolean dispatchKeyEvent(android.view.KeyEvent event) {
		return (volumeKeys != null && volumeKeys.handle(event)) || super.dispatchKeyEvent(event);
	}
""", 1)
app.write_text(activity, encoding="utf-8")
shutil.copy2(PROJECT / "platform/android/VolumeKeysPlugin.java", java)
