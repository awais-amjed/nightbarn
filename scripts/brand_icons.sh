#!/usr/bin/env bash
# Render every platform icon from the brand masters in assets/brand/.
#
# The mark is drawn in code inside the app (nightbarn_mark_path.dart); these are
# the places that need a file: launcher icons, the tray, favicons and the
# installer. All of them are the ink tile, pinned to Indigo, so the product
# has one identity outside the app however it is themed inside.
#
# At 24px and under a render takes the small drawing of the mark, which stays
# readable there.
#
# Needs rsvg-convert, ImageMagick, and Python with Pillow.
set -euo pipefail
cd "$(dirname "$0")/.."

tile=assets/brand/nightbarn-tile.svg
tile_small=assets/brand/nightbarn-tile-small.svg
square=assets/brand/nightbarn-tile-square.svg
adaptive=assets/brand/nightbarn-adaptive.svg
adaptive_mono=assets/brand/nightbarn-adaptive-mono.svg

render() { # svg size out
  local src=$1
  if [[ $src == "$tile" && $2 -le 24 ]]; then src=$tile_small; fi
  rsvg-convert -w "$2" -h "$2" "$src" -o "$3"
}

# Android launcher. The mipmaps are the fallback for Android 7 and older;
# from 8 the adaptive icon in mipmap-anydpi-v26 wins, and its layers are
# 108dp against the mipmap's 48dp, so every density renders at 2.25x.
for pair in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  density=${pair%%:*}; size=${pair#*:}
  dir=android/app/src/main/res/mipmap-$density
  render "$tile" "$size" "$dir/ic_launcher.png"
  render "$adaptive" "$((size * 9 / 4))" "$dir/ic_launcher_foreground.png"
  render "$adaptive_mono" "$((size * 9 / 4))" "$dir/ic_launcher_monochrome.png"
done

# iOS masks its own corners, so it gets the square; macOS wants the shape.
for set in ios/Runner/Assets.xcassets/AppIcon.appiconset:$square macos/Runner/Assets.xcassets/AppIcon.appiconset:$tile; do
  dir=${set%%:*}; src=${set#*:}
  for png in "$dir"/*.png; do
    size=$(basename "$png" .png)
    render "$src" "$size" "$png"
  done
done

# Windows: one .ico carrying every size Explorer asks for.
tmp=$(mktemp -d)
for s in 16 24 32 48 64 128 256; do render "$tile" "$s" "$tmp/$s.png"; done
magick "$tmp"/{16,24,32,48,64,128,256}.png windows/runner/resources/app_icon.ico
rm -rf "$tmp"

# Tray and notifications (Linux), the Linux package, the web app.
# The tray and a browser tab show theirs at 16 to 24px, so both are the small
# drawing at a sharper size.
render "$tile_small" 72 assets/images/tray_icon.png
render "$tile" 256 linux/packaging/nightbarn.png
render "$tile_small" 72 web/favicon.png
render "$tile" 192 web/icons/icon.png
# The Mac's menu bar tints this one itself.
rsvg-convert -w 72 -h 72 assets/brand/nightbarn-menu-bar.svg -o assets/images/tray_icon_template.png

# The Windows tray's icons are built into the exe by the runner, so they sit
# beside app_icon.ico: under assets/ every platform's bundle carried them.
tmp=$(mktemp -d)
for s in 16 20 24 32 40 48 64 256; do render "$tile" "$s" "$tmp/$s.png"; done
magick "$tmp"/{16,20,24,32,40,48,64,256}.png windows/runner/resources/tray_icon.ico
rsvg-convert -w 2048 -h 2048 "$tile" -o "$tmp/tile.png"
rsvg-convert -w 2048 -h 2048 "$tile_small" -o "$tmp/small.png"
flutter_root=$(dirname "$(dirname "$(readlink -f "$(command -v flutter)")")")
python3 scripts/brand_mic_icons.py "$tmp/tile.png" "$tmp/small.png" \
  "$flutter_root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf"
rm -rf "$tmp"

echo "rendered"
