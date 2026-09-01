#!/bin/bash
#
# Restore timestamps and rename iCloud photos/videos.
#
# Usage:
#   ./preserve.sh /path/to/folder
#

set -euo pipefail

if ! command -v exiftool >/dev/null 2>&1; then
    echo "Error: exiftool is not installed."
    echo "Install with:"
    echo "    brew install exiftool"
    exit 1
fi

if [ $# -ne 1 ]; then
    echo "Usage: $0 <directory>"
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

# Exiftool reads left-to-right. The last valid tag it finds will overwrite the previous ones.
# Order of preference: CreationTime -> CreateDate -> DateTimeOriginal
exiftool \
    -P \
    -overwrite_original \
    -r \
    "-FileModifyDate<CreationTime" \
    "-FileCreateDate<CreationTime" \
    "-FileModifyDate<CreateDate" \
    "-FileCreateDate<CreateDate" \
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

    # Fall back to CreateDate (videos)
    if [ -z "$timestamp" ]; then
        timestamp=$(exiftool -s3 -d "%Y-%m-%d_%H-%M-%S" -CreateDate "$file")
    fi
    
    # Fall back to CreationTime (PNG screenshots)
    if [ -z "$timestamp" ]; then
        timestamp=$(exiftool -s3 -d "%Y-%m-%d_%H-%M-%S" -CreationTime "$file")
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