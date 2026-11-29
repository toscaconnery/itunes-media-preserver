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
  - Renames only IMG_* files.
  - Uses DateTimeOriginal, CreationDate, or CreateDate as timestamp sources.
  - Includes the device model in the filename.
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
# Rename IMG_* files
############################################################

echo
echo "Renaming IMG_* files..."

find "$DIR" -type f | while IFS= read -r file
do
    filename=$(basename "$file")

    # Ignore files that are not IMG_*
    [[ "$filename" =~ ^IMG_ ]] || continue

    # Prefer DateTimeOriginal (photos)
    timestamp=$(exiftool -s3 -d "%Y-%m-%d_%H-%M-%S" -DateTimeOriginal "$file")

    # Fall back to CreationDate (videos — survives AirDrop/Photos export resets)
    if [ -z "$timestamp" ]; then
        timestamp=$(exiftool -s3 -d "%Y-%m-%d_%H-%M-%S" -CreationDate "$file")
    fi

    # Fall back to CreateDate (may be wrong on exported videos, last resort)
    if [ -z "$timestamp" ]; then
        timestamp=$(exiftool -s3 -d "%Y-%m-%d_%H-%M-%S" -CreateDate "$file")
    fi

    # Skip if no timestamp
    [ -z "$timestamp" ] && {
        echo "Skipping (no timestamp): $filename"
        continue
    }

    model=$(exiftool -s3 -Model "$file")

    # Fallback if model missing
    [ -z "$model" ] && model="UnknownDevice"

    # Clean model name
    model=${model#Apple }
    model=${model// /}

    ext="${filename##*.}"
    dir=$(dirname "$file")

    newname="${timestamp}_${model}_${filename%.*}.${ext}"
    target="$dir/$newname"

    # Avoid duplicate filenames
    i=1
    while [ -e "$target" ] && [ "$target" != "$file" ]; do
        target="$dir/${timestamp}_${model}_$i.${ext}"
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