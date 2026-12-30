![Heicvert: photos waiting to be converted, settings on the left](docs/screenshots/photos.png)

<img src="docs/icon.png" width="128" alt="">

# Heicvert

[![CI](https://github.com/4yvi/heicvert/actions/workflows/ci.yml/badge.svg)](https://github.com/4yvi/heicvert/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

A free native HEIC converter for macOS: turns iPhone photos into PNG, JPEG or smaller HEIC. Written in SwiftUI with Liquid Glass, with a command line tool inside. English | [Русский](README.ru.md)

## Features

- **Drop photos or folders** anywhere in the window, or open them from Finder. They wait in the list until you press Convert.
- **PNG, JPEG or HEIC**, with a quality setting for the last two.
- **Before and after**: click a photo to compare it with the result and see the size it will have.
- **Originals are never changed**, whatever the settings.
- **The date and the camera stay** in the converted photo. The place where it was taken stays too, unless you switch *Keep photo location* off.
- **Files that already exist**: be asked about each, replace them or keep both.
- **Convert again** in another format without adding the photos anew.
- **Cards or a list**, for a few photos or a folder of hundreds.
- Works on your Mac only: no accounts, no analytics, no network.

| Before and after | Something needs an answer |
| --- | --- |
| ![Comparison](docs/screenshots/preview.png) | ![Problems on the cards](docs/screenshots/problems.png) |

| Many photos | A new list |
| --- | --- |
| ![List](docs/screenshots/many.png) | ![Empty window](docs/screenshots/empty.png) |

Screenshots use invented photos (`--demo`).

## Formats

| Format | Quality setting | HDR |
| --- | --- | --- |
| PNG | none, nothing is lost | not kept |
| JPEG | yes; transparency becomes white | kept |
| HEIC | yes | kept |

PNG and high-quality JPEG files are often larger than the HEIC photo they come from. The window shows the size before you convert.

Depth maps and the moving part of Live Photos are not carried over.

## Install

Requires macOS 26 or later on Apple silicon. Download the `.dmg` from [Releases](https://github.com/4yvi/heicvert/releases/latest) and drag the app to Applications, or build from source (below).

The app is ad-hoc signed (no paid Apple Developer ID). If macOS blocks a downloaded build, run:

```sh
xattr -dr com.apple.quarantine /Applications/Heicvert.app
```

## Command line

The tool `heic2png` is inside the app. To call it by name:

```sh
sudo mkdir -p /usr/local/bin
sudo ln -s /Applications/Heicvert.app/Contents/Helpers/heic2png /usr/local/bin/heic2png
```

```sh
heic2png IMG_4021.HEIC                    # PNG next to the photo
heic2png ~/Photos -r -f jpeg -q 80 -o out # a folder with its subfolders
heic2png IMG_4021.HEIC -f jpeg --no-location
```

`heic2png --help` lists every option.

## Build

Requires Xcode 26 or later. There are no third-party dependencies.

```sh
swift build
swift test
scripts/package.sh      # dist/Heicvert.app, .dmg, .zip
```

See [CONTRIBUTING.md](CONTRIBUTING.md).

## Author

<img src="docs/author.gif" width="113" align="left" alt="">

Heicvert is made by **Alexey Trofimov**.

[4yvi.ru](https://4yvi.ru) · [Other projects](https://github.com/4yvi?tab=repositories) · [Report a bug](https://github.com/4yvi/heicvert/issues)

<br clear="left">

## License

[MIT](LICENSE).
