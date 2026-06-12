# Docker Stats Menu

A small native macOS menu bar app for watching local Docker CPU and memory usage.

It is built for developers who want Docker resource usage visible without keeping Docker Desktop or a terminal dashboard open.

## Features

- Compact menu bar text with total Docker memory and CPU.
- Dropdown grouped by Docker Compose project.
- Project submenus for individual container stats.
- Manual refresh and configurable refresh interval.
- Warning color when memory or CPU crosses the configured threshold.
- No runtime dependencies beyond Docker.
- No Dock icon.

## Requirements

- macOS 13 or later.
- Docker Desktop running locally.
- The Docker CLI available on your PATH.

## Install From GitHub Releases

1. Download the latest zip from GitHub Releases.
2. Unzip it.
3. Move the app to Applications.
4. Open the app.

This app is distributed without Apple Developer ID notarization. macOS may block the first launch.

If that happens, Control-click the app, choose Open, then confirm. You may also need to allow it from System Settings after the first blocked launch.

## Build

```sh
swift build
```

## Run From Source

```sh
swift run
```

## Build App Bundle

```sh
./scripts/build-app.sh
open ".build/release/Docker Stats Menu.app"
```

## Package Release Zip

```sh
./scripts/package-release.sh
```

The release zip is created in the release build output.

## Release

Push a version tag to build an unsigned GitHub Release artifact:

```sh
git tag v0.1.0
git push origin v0.1.0
```

The release workflow builds, tests, ad-hoc signs, zips, and uploads the app.

## Signing

The default public release path does not use Apple Developer ID signing or notarization. The package script uses ad-hoc signing so the bundle is internally signed, but macOS will still treat it as an app from an unidentified developer.

The app runs as a menu bar utility and does not show a Dock icon.
