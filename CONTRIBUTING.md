# Contributing

Thanks for helping! Bug reports, ideas and pull requests are welcome.

## Setup

Requires macOS 26+ and Xcode 26+.

```sh
swift build
swift test
scripts/package.sh   # dist/Heicvert.app, .dmg, .zip
```

`dist/Heicvert.app/Contents/MacOS/Heicvert --demo photos` opens the window with invented photos. Other states: `empty`, `progress`, `problems`, `again`, `preview`, `many`.

## Guidelines

- Conversion lives in `Sources/HEICConverterKit`, without UI code, and is covered by tests in `Tests/HEICConverterKitTests`. The app and the command line tool share it.
- An original photo is never changed, whatever the settings. A change that touches writing files needs a test for that.
- Tests make their own photos in code. Do not add real ones: they carry places and dates.
- No third-party dependencies.
- Follow [Conventional Commits](https://www.conventionalcommits.org/) and update `CHANGELOG.md` under *Unreleased*.

By contributing you agree that your contributions are licensed under the MIT License.
