# Repository Instructions

## Role

Work like a senior engineer. Keep changes small, clear, and easy to maintain.

## Project Shape

This is a native macOS menu bar app written in Swift with Swift Package Manager. It reads local Docker stats through the Docker CLI.

Avoid adding dependencies unless they are clearly worth the tradeoff.

## Verification

Run tests before pushing:

```sh
swift test
```

For release packaging, run:

```sh
./scripts/package-release.sh
```

## Distribution

The default distribution path is unsigned and not notarized.

Do not add Apple Developer ID signing, notarization, or paid Apple-account assumptions unless explicitly requested.

Release artifacts should be zipped app bundles built on macOS.

## UX Notes

Keep the menu bar label compact and stable. Do not let changing CPU or memory values resize nearby menu bar items.

Keep the dropdown project-first. Compose projects should be top-level rows with service details in submenus. Containers without a Compose project can remain visible under Standalone.

## Git

Do not commit generated build output.

Use clear commit messages that explain user-facing impact.
