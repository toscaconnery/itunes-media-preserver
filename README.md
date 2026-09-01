# iPhone Media Preserver

A Bash script for safely organizing photos and videos exported from iCloud or an iPhone by restoring their original timestamps and renaming `IMG_*` files using metadata.

## Why was this created?

When downloading photos and videos from iCloud or transferring them from an iPhone, the exported files may use generic filenames such as:

```text
IMG_1234.JPG
IMG_1235.JPG
IMG_1234.MOV
```

The problem is that these filenames are **not necessarily unique**.

For example, an iPhone may eventually reuse `IMG_1234.JPG` after the camera's filename counter cycles or when media comes from different devices. When files from multiple exports are placed into the same directory, this can result in filename collisions.

Depending on how the files are copied or extracted, one file may overwrite another, or the operating system may automatically rename files with suffixes such as:

```text
IMG_1234.JPG
IMG_1234 2.JPG
IMG_1234 3.JPG
```

Those automatically generated names don't tell us anything about when the photo was taken or which device it came from.

This script was created to solve that problem while preserving as much of the original metadata as possible.

Instead of relying on the original filename, the script generates a more meaningful filename based on:

* The original capture/creation timestamp
* The device model
* The original filename

For example:

```text
IMG_1234.JPG
```

can become:

```text
2024-08-17_14-32-51_iPhone15_IMG_1234.JPG
```

If another file would result in the same filename, the script automatically adds a numeric suffix:

```text
2024-08-17_14-32-51_iPhone15_IMG_1234.JPG
2024-08-17_14-32-51_iPhone15_IMG_1234_1.JPG
2024-08-17_14-32-51_iPhone15_IMG_1234_2.JPG
```

This means files are **never intentionally overwritten because of a filename collision**.

## What the script does

### 1. Restores filesystem timestamps

The script attempts to restore the file's:

* Created At
* Modified At

using metadata embedded in the media file.

The timestamp priority is:

```text
CreationTime
    ↓
CreateDate
    ↓
DateTimeOriginal
```

The last available timestamp is used.

### 2. Renames `IMG_*` files

Only files beginning with `IMG_` are renamed.

The timestamp used for the filename follows this priority:

```text
DateTimeOriginal
    ↓
CreateDate
    ↓
CreationTime
```

### 3. Includes the device model

The device model is extracted from the media metadata.

For example:

```text
Apple iPhone 15 Pro
```

becomes:

```text
iPhone15Pro
```

If no model is available:

```text
UnknownDevice
```

is used.

### 4. Prevents filename collisions

Before renaming a file, the script checks whether the destination filename already exists.

If it does, a numeric suffix is added:

```text
_1
_2
_3
...
```

The script therefore does not overwrite an existing file merely because two files have the same generated name.

### 5. Preserves the original file extension

The original extension is retained:

```text
.JPG
.HEIC
.MOV
.MP4
.PNG
```

etc.

## Requirements

* macOS or another Unix-like environment with Bash
* [ExifTool](https://exiftool.org/)

### Install ExifTool on macOS

Using Homebrew:

```bash
brew install exiftool
```

## Usage

Make the script executable:

```bash
chmod +x preserve.sh
```

Then run:

```bash
./preserve.sh /path/to/folder
```

For example:

```bash
./preserve.sh ~/Downloads/iCloud
```

### Show help

```bash
./preserve.sh --help
```

or:

```bash
./preserve.sh -h
```

## Example

### Before

```text
iCloud/
├── IMG_1234.JPG
├── IMG_1235.JPG
├── IMG_1234.MOV
└── IMG_1236.PNG
```

### After

```text
iCloud/
├── 2024-08-17_14-32-51_iPhone15_IMG_1234.JPG
├── 2024-08-17_15-10-22_iPhone15_IMG_1235.JPG
├── 2024-08-17_14-32-51_iPhone15_IMG_1234_1.MOV
└── 2024-08-17_16-05-13_iPhone15_IMG_1236.PNG
```

If a file does not contain a usable timestamp, it is skipped rather than renamed incorrectly:

```text
Skipping (no timestamp): IMG_9999.JPG
```

## Important

**Back up your files before running the script.**

This script modifies:

* Filesystem timestamps
* Filenames

The script uses ExifTool's `-overwrite_original` option, so ExifTool does not keep its usual `_original` backup files.

It is recommended to test the script on a copy of your exported media before processing your original collection.

## License

MIT
