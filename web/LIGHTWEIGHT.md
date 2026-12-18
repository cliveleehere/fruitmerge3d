# Cartful Web release

Use the **Web Lightweight** release preset for itch.io. The original **Web**
preset remains available for comparison and editor previews. Both use the
same baked game data, HTML shell and music.

## Export and preview

Run these commands in PowerShell from the project root. On a fresh checkout,
open the project in Godot 4.7.2 stable once to import its assets, then build
the template as described below.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File web\export_lightweight.ps1
.\Play-Web.bat
```

Pass `-Godot 'C:\path\to\godot_console.exe'` after the script name if your
Godot installation is elsewhere. The script verifies that the exported
WebAssembly matches the template and packages the files with `index.html`
at the ZIP root. The launcher serves the newest `Cartful-itch-web*.zip`
on localhost. Check the filename in its console.

Upload **`.export/Cartful-itch-web-lightweight.zip`** to itch.io as an HTML
game. Leave shared memory disabled. The ZIP in `.export/templates/` is for
Godot's exporter only.

## Build the engine template

Build once per checkout, or after changing the engine patch or build options.
Game and asset changes only require the export step above. Use Linux or
Ubuntu under WSL with Bash, Python 3, curl, tar, xz, patch and sha256sum.

```powershell
wsl.exe -d Ubuntu --exec bash web/build_template.sh
```

The script downloads Godot 4.7.2 stable, Emscripten 4.0.20 and SCons 4.10.1.
It keeps the toolchain and source in the Linux user cache under
`cartful-web-4.7.2`. To reduce memory use, add `env JOBS=4` between
`--exec` and `bash`. The resulting `.export/templates/cartful-4.7.2-web-release.zip`
and game exports are ignored by Git.

## Compatibility

The patch skips a lit shader warm-up and makes the default 3D material
unshaded. This matches the current Web scene. Check materials without an
explicit shader if adding real-time lighting.

The template retains Jolt 3D physics, GDScript, GUI, JavaScriptBridge,
FreeType, fallback text rendering, Ogg Vorbis and WebP. It omits advanced
text shaping, 2D physics, navigation, XR, threads and native extensions.
Revisit the build options before adding complex-script localization or
features that need those modules. The stock Web preset is a useful control
when testing such changes.
