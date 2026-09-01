# Preserve iTunes Media

A Bash script to safely rename iPhone/iTunes exported photos and videos based on their original capture date and device model while preventing filename collisions.

## Features

* Recursively processes folders.
* Renames only `IMG_*` files.
* Uses EXIF `DateTimeOriginal` with `CreateDate` as fallback.
* Preserves original file extensions.
* Automatically resolves duplicate filenames by appending `_1`, `_2`, etc.
* Preserves filesystem timestamps.

## Requirements

* Bash
* `exiftool`

### Install exiftool (macOS)

```bash
brew install exiftool
```

## Usage

```bash
chmod +x preserve.sh
./preserve.sh /path/to/media
```

## Example

Before:

```text
IMG_1234.JPG
IMG_5678.MOV
IMG_1234.JPG
```

After:

```text
20240518_143212_iPhone13.JPG
20240518_143212_iPhone13_1.JPG
20240518_143245_iPhone13.MOV
```

## License

MIT
