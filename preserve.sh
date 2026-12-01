#!/bin/bash
#
# Restore timestamps and rename iCloud photos/videos.
#

set -euo pipefail

show_help() {
cat << 'EOF'
Restore timestamps and rename iCloud/iPhone exported photos and videos.

Usage:
  preserve.sh [OPTIONS] DIRECTORY

Arguments:
  DIRECTORY     Folder to process recursively.

Options:
  -h, --help    Show this help message and exit.

Requirements:
  - exiftool (install with: brew install exiftool)

What the script does:
  - Restores filesystem Created At and Modified At timestamps from metadata.
  - Renames IMG_* files, prefixing timestamp_model_ onto the name.
  - Renames UUID-named files (hex-only or dashed, e.g. from iCloud.com
    downloads), prefixing timestamp_ onto the original filename as-is.
  - Uses DateTimeOriginal, CreationDate, or CreateDate as timestamp sources.
  - Prevents filename collisions by appending _1, _2, etc.

Notes:
  - CreationDate is preferred over CreateDate for videos because exporting
    a video via AirDrop/Photos rewrites the QuickTime CreateDate/ModifyDate
    atoms to the export time, while CreationDate (and GPS) stay correct.
    Files downloaded directly from iCloud.com are not affected by this,
    since they don't go through that export rewrite.
EOF
}

# Handle help before validating arguments
case "${1:-}" in
  -h|--help)
    show_help
    exit 0
    ;;
esac

if ! command -v exiftool >/dev/null 2>&1; then
    echo "Error: exiftool is not installed."
    echo "Install with:"
    echo "    brew install exiftool"
    exit 1
fi

if [ $# -ne 1 ]; then
    echo "Error: DIRECTORY is required."
    echo
    show_help
    exit 1
fi

DIR="$1"

if [ ! -d "$DIR" ]; then
    echo "Directory not found: $DIR"
    exit 1
fi

echo "=================================================="
echo "Processing:"
echo "$DIR"
echo "=================================================="

############################################################
# Restore filesystem timestamps
############################################################

echo
echo "Restoring Created At / Modified At..."

# Exiftool reads left-to-right. The last valid tag it finds will overwrite the previous one.
# Order of preference: CreateDate (last resort, can be wrong on exported videos)
#                    -> CreationDate (reliable capture time, survives AirDrop/Photos export)
#                    -> DateTimeOriginal (most reliable, for photos)
exiftool \
    -P \
    -overwrite_original \
    -r \
    "-FileModifyDate<CreateDate" \
    "-FileCreateDate<CreateDate" \
    "-FileModifyDate<CreationDate" \
    "-FileCreateDate<CreationDate" \
    "-FileModifyDate<DateTimeOriginal" \
    "-FileCreateDate<DateTimeOriginal" \
    "$DIR"

############################################################
# Rename IMG_* and UUID-named files
############################################################

echo
echo "Renaming IMG_*, UUID-named, and app-exported files..."

# Matches 32 hex chars, with or without standard UUID dashes
# (8-4-4-4-12), case-insensitive, e.g.:
#   0f3f3f9cd56e40ebab7d8b0999c9fa6c
#   0feb3ab5-0536-4cde-bd3c-ff3e1ca8f19a
UUID_RE='^[[:xdigit:]]{8}-?[[:xdigit:]]{4}-?[[:xdigit:]]{4}-?[[:xdigit:]]{4}-?[[:xdigit:]]{12}$'

# Matches social-app export names like:
#   171-20230829-135530.709056-slomo
#   253-20230829-112000.278265-boomeranggif
# The digits embedded in the name aren't trusted as the real capture time
# (they can be off from the actual exif date), so these are handled just
# like UUID files: exiftool supplies the timestamp, the original name is
# kept as-is and just gets the timestamp prefixed onto it.
APP_EXPORT_RE='^[0-9]+-[0-9]{8}-[0-9]{6}\.[0-9]+-[a-zA-Z]+$'

# A timestamp is only usable if it matches the exact %Y-%m-%d_%H-%M-%S shape
# AND isn't an all-zero placeholder date (e.g. "0000:00:00 00:00:00", which
# some apps/cameras write instead of leaving the tag empty). When the date is
# invalid, exiftool skips -d formatting and returns the raw, colon-separated
# value instead, which would otherwise slip through as a bogus "timestamp".
TS_RE='^[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{2}-[0-9]{2}-[0-9]{2}$'
is_valid_timestamp() {
    [[ "$1" =~ $TS_RE ]] || return 1
    [[ "$1" != 0000-00-00_* ]]
}

find "$DIR" -type f | while IFS= read -r file
do
    filename=$(basename "$file")
    stem="${filename%.*}"

    is_img=0
    is_other=0
    [[ "$filename" =~ ^IMG_ ]] && is_img=1
    [[ "$stem" =~ $UUID_RE ]] && is_other=1
    [[ "$stem" =~ $APP_EXPORT_RE ]] && is_other=1

    # Ignore files that are neither IMG_*, UUID-named, nor app-exported
    if [ "$is_img" -eq 0 ] && [ "$is_other" -eq 0 ]; then
        continue
    fi

    # Prefer DateTimeOriginal (photos)
    timestamp=$(exiftool -s3 -d "%Y-%m-%d_%H-%M-%S" -DateTimeOriginal "$file")
    is_valid_timestamp "$timestamp" || timestamp=""

    # Fall back to CreationDate (videos — survives AirDrop/Photos export resets)
    if [ -z "$timestamp" ]; then
        timestamp=$(exiftool -s3 -d "%Y-%m-%d_%H-%M-%S" -CreationDate "$file")
        is_valid_timestamp "$timestamp" || timestamp=""
    fi

    # Fall back to CreateDate (may be wrong on exported videos, last resort)
    if [ -z "$timestamp" ]; then
        timestamp=$(exiftool -s3 -d "%Y-%m-%d_%H-%M-%S" -CreateDate "$file")
        is_valid_timestamp "$timestamp" || timestamp=""
    fi

    # Skip if no usable timestamp (missing, or an all-zero placeholder date)
    [ -z "$timestamp" ] && {
        echo "Skipping (no valid timestamp): $filename"
        continue
    }

    ext="${filename##*.}"
    dir=$(dirname "$file")

    if [ "$is_img" -eq 1 ]; then
        # IMG_* files: keep the model in the name, as before
        model=$(exiftool -s3 -Model "$file")

        # Fallback if model missing
        [ -z "$model" ] && model="UnknownDevice"

        # Clean model name
        model=${model#Apple }
        model=${model// /}

        newname="${timestamp}_${model}_${stem}.${ext}"
    else
        # UUID-named / app-exported files: prefix the timestamp onto the
        # original name as-is
        newname="${timestamp}_${filename}"
    fi

    target="$dir/$newname"

    # Avoid duplicate filenames
    i=1
    base_target="$target"
    while [ -e "$target" ] && [ "$target" != "$file" ]; do
        target="${base_target%.*}_$i.${ext}"
        ((i++))
    done

    if [ "$file" != "$target" ]; then
        echo "$filename"
        echo "  -> $(basename "$target")"
        mv "$file" "$target"
    fi
done

echo
echo "=================================================="
echo "Done!"
echo "=================================================="