#!/usr/bin/env bash
# Run from Linux or WSL. Keep the toolchain and intermediate files off NTFS.
set -eo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/.export/templates"
cache="${XDG_CACHE_HOME:-$HOME/.cache}/cartful-web-4.7.2"
mkdir -p "$cache" "$out"
cd "$cache"

# Pin the archives used to build this template. No global Python install needed.
fetch() {
    if [[ ! -f "$1" ]]; then
        curl --fail --location --retry 3 --output "$1.part" "$2"
        printf '%s  %s\n' "$3" "$1.part" | sha256sum -c -
        mv "$1.part" "$1"
    else
        printf '%s  %s\n' "$3" "$1" | sha256sum -c -
    fi
}

fetch godot.tar.gz https://codeload.github.com/godotengine/godot/tar.gz/refs/tags/4.7.2-stable \
    e954996374cbd1cb5d72e0e3781cc537408e6ce73b010b12c6c2f308a820690a
fetch emsdk.tar.gz https://codeload.github.com/emscripten-core/emsdk/tar.gz/refs/tags/4.0.20 \
    2a8a70eb1c0a47883272a001feb4c7209db6e9bcc36774dd9770050e7ac64fa0
fetch scons.whl https://files.pythonhosted.org/packages/ce/bf/931fb9fbb87234c32b8b1b1c15fba23472a10777c12043336675633809a7/scons-4.10.1-py3-none-any.whl \
    bd9d1c52f908d874eba92a8c0c0a8dcf2ed9f3b88ab956d0fce1da479c4e7126

if [[ ! -f godot-4.7.2-stable/SConstruct ]]; then tar -xf godot.tar.gz; fi
if [[ ! -f emsdk-4.0.20/emsdk ]]; then tar -xf emsdk.tar.gz; fi
python3 -m zipfile -e scons.whl scons
export EMSDK_QUIET=1
emsdk-4.0.20/emsdk install 4.0.20
emsdk-4.0.20/emsdk activate 4.0.20
source emsdk-4.0.20/emsdk_env.sh
export PYTHONPATH="$cache/scons"
export EMCC_CORES="${JOBS:-10}" BINARYEN_CORES="${JOBS:-10}"
cd godot-4.7.2-stable

# Cartful has no real-time lights in the Web scene. Avoid prewarming an unused
# lit shader and use the same unshaded path for meshes without a material.
renderer=drivers/gles3/rasterizer_scene_gles3.cpp
patched=d1044a514b5a0ab9800e79e5752d57de3e37894b64ca4f15fe3210c46f729ef6
if ! echo "$patched  $renderer" | sha256sum -c --status; then
    echo "6d0719c9cd2caf685a9825028183bdf058081d7bc92d4b27ed2587f39b081221  $renderer" | sha256sum -c -
    patch -p1 < "$root/web/cartful-web.patch"
    echo "$patched  $renderer" | sha256sum -c -
fi

# Keep GUI and JavaScriptBridge for help, sharing and the loading screen.
# The shell streams the music separately. The game's sound effects use Ogg/WAV.
python3 -m SCons -j"${JOBS:-10}" \
    platform=web target=template_release threads=no proxy_to_pthread=no dlink_enabled=no \
    optimize=size_extra lto=thin debug_symbols=no production=yes \
    disable_physics_2d=yes disable_navigation_2d=yes disable_navigation_3d=yes disable_xr=yes \
    deprecated=no minizip=no modules_enabled_by_default=no \
    module_gdscript_enabled=yes module_jolt_physics_enabled=yes \
    module_freetype_enabled=yes module_text_server_fb_enabled=yes \
    module_ogg_enabled=yes module_vorbis_enabled=yes module_webp_enabled=yes
template=bin/godot.web.template_release.wasm32.nothreads.zip
python3 -m zipfile -t "$template"
cp "$template" "$out/cartful-4.7.2-web-release.zip"
echo "Web Lightweight template built in $out"
