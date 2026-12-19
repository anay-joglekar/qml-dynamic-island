#!/bin/sh
# Wallpaper thumbnail cache for the island wallpaper picker.
#   wp-thumbs.sh list    -> "<path>\t<thumb-or-path>" per wallpaper (thumb only if it exists yet)
#   wp-thumbs.sh ensure  -> generate any missing thumbnails (8 in parallel); safe to re-run
# Thumbnails: 560x350 JPEG, EXIF-rotated, centre-cropped to the card ratio, named by md5(path).
D="$HOME/.config/wallpapers"
C="${XDG_CACHE_HOME:-$HOME/.cache}/hyprshell/wp-thumbs"
mkdir -p "$C"

case "$1" in
list)
    find "$D" -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) | sort | while IFS= read -r f; do
        t="$C/$(printf %s "$f" | md5sum | cut -d' ' -f1).jpg"
        if [ -s "$t" ]; then printf '%s\t%s\n' "$f" "$t"; else printf '%s\t%s\n' "$f" "$f"; fi
    done
    ;;
ensure)
    find "$D" -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) -print0 \
      | xargs -0 -P 8 -n 1 sh -c '
            f="$2"; t="$1/$(printf %s "$f" | md5sum | cut -d" " -f1).jpg"
            [ -s "$t" ] || magick "$f[0]" -auto-orient -thumbnail 560x350^ -gravity center -extent 560x350 -quality 85 "$t" 2>/dev/null
        ' _ "$C"
    ;;
esac
