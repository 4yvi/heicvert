# Changelog

All notable changes are documented here. Format: [Keep a Changelog](https://keepachangelog.com/), versioning: [SemVer](https://semver.org/).

## [Unreleased]

## [1.0.1] - 2026-12-30

### Fixed
- Building from source with the first versions of Xcode 26.

## [1.0.0] - 2026-12-30

The first release. The app was called HEIC2PNG in the source code before it.

### Added
- New window: settings on the left, photos as cards or a list, smoked Liquid Glass behind them.
- Photos wait in the list until you press Convert, and can be converted again in another format.
- A comparison of the photo before and after, with the size it will have.
- A choice for files that already exist: ask, replace or keep both.
- *Keep photo location*, and `--no-location` in the command line tool, to leave out the place where a photo was taken.
- `--keep-both` in the command line tool.
- An app icon.

### Changed
- Requires macOS 26. The app and the command line tool are in English.

### Fixed
- Converting `IMG_1.HEIC` to HEIC with overwriting on replaced the original photo.
- The date, the camera and the place were lost in converted photos.
- Photos with the same name in one batch could replace each other.
