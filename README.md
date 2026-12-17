# AUR binary packages for Craft apps and friends

This repository maintains prebuilt AUR packages for the Linux releases of Storytold apps and a few selected third-party projects:

| App | AUR package | Upstream |
| --- | --- | --- |
| ArtCraft Studio | [artcraft-bin](https://aur.archlinux.org/packages/artcraft-bin) | [storytold/artcraft](https://github.com/storytold/artcraft) |
| PDFCraft | [pdfcraft-bin](https://aur.archlinux.org/packages/pdfcraft-bin) | [storytold/pdfcraft](https://github.com/storytold/pdfcraft) |
| DeckCraft | [deckcraft-bin](https://aur.archlinux.org/packages/deckcraft-bin) | [storytold/deckcraft](https://github.com/storytold/deckcraft) |
| GridCraft | [gridcraft-bin](https://aur.archlinux.org/packages/gridcraft-bin) | [storytold/gridcraft](https://github.com/storytold/gridcraft) |
| WordCraft | [wordcraft-bin](https://aur.archlinux.org/packages/wordcraft-bin) | [storytold/wordcraft](https://github.com/storytold/wordcraft) |
| CADCraft | [cadcraft-bin](https://aur.archlinux.org/packages/cadcraft-bin) | [storytold/cadcraft](https://github.com/storytold/cadcraft) |
| SoundCraft | [soundcraft-bin](https://aur.archlinux.org/packages/soundcraft-bin) | [storytold/soundcraft](https://github.com/storytold/soundcraft) |
| FigCraft | [figcraft-bin](https://aur.archlinux.org/packages/figcraft-bin) | [storytold/figcraft](https://github.com/storytold/figcraft) |
| Craft Launcher | [craft-launcher-bin](https://aur.archlinux.org/packages/craft-launcher-bin) | [storytold/craft-launcher](https://github.com/storytold/craft-launcher) |
| Craft Anything | [craft-anything-bin](https://aur.archlinux.org/packages/craft-anything-bin) | [storytold/craft-anything](https://github.com/storytold/craft-anything) |
| TextureCraft | [texturecraft-bin](https://aur.archlinux.org/packages/texturecraft-bin) | [storytold/texturecraft](https://github.com/storytold/texturecraft) |
| MaterialCraft | [materialcraft-bin](https://aur.archlinux.org/packages/materialcraft-bin) | [storytold/materialcraft](https://github.com/storytold/materialcraft) |
| MisterDownloadManager | [misterdownloadmanager-bin](https://aur.archlinux.org/packages/misterdownloadmanager-bin) | [anefzaoui/misterdownloadmanager](https://github.com/anefzaoui/misterdownloadmanager) |
| UScreen | [uscreen-bin](https://aur.archlinux.org/packages/uscreen-bin) | [majmichu1/UScreen](https://github.com/majmichu1/UScreen) |
| Ardia | [ardia-bin](https://aur.archlinux.org/packages/ardia-bin) | [ardia-browser/ardia](https://github.com/ardia-browser/ardia) |

The packages install upstream prebuilt Linux release tarballs; they do not compile the applications. Most `PKGBUILD`s support both `x86_64` and `aarch64`; `misterdownloadmanager-bin`, `uscreen-bin`, and `ardia-bin` are `x86_64`-only because upstream does not ship an `aarch64` Linux tarball (Ardia's manual builds document a separate ARM64 `src.tar.gz` source tarball, not a prebuilt `linux-arm64` tarball in the same pattern). `makepkg` selects the matching artifact for the build architecture.

## Automatic updates

The GitHub Actions workflow in `.github/workflows/update-aur.yml` checks upstream GitHub releases hourly at :17 UTC. When a new release is available, `update.sh` updates `pkgver`, refreshes architecture-specific SHA-256 sums from the release's checksums file (`SHA256SUMS.txt`, or `SHA256SUMS` when the `PKGBUILD` sets `_sums_file`), regenerates `.SRCINFO`, and pushes the changes to the corresponding AUR package repository. If a combined checksums file is missing, it falls back to per-asset `*.sha256` files (packages can also set `_linux_arch_x86_64` / `_linux_arch_aarch64` / `_asset_ext` for non-default asset names). Packages with a `.no-autoupdate` file are skipped and must be bumped manually. The workflow can also be run manually from the repository's **Actions** tab.

The workflow requires the repository secret `AUR_SSH_PRIVATE_KEY`, whose public key must be registered with the AUR account that maintains these packages. Never commit the private key to this repository.

To run the checker locally without pushing:

```sh
./update.sh
```

To update and push packages from a machine with AUR SSH access:

```sh
./update.sh --push
```

## Package structure

Each package directory contains the AUR `PKGBUILD` and generated `.SRCINFO`:

```text
pdfcraft-bin/
deckcraft-bin/
gridcraft-bin/
wordcraft-bin/
cadcraft-bin/
soundcraft-bin/
figcraft-bin/
craft-launcher-bin/
craft-anything-bin/
texturecraft-bin/
materialcraft-bin/
misterdownloadmanager-bin/
artcraft-bin/
uscreen-bin/
ardia-bin/
```

The package definitions track fixed upstream release versions, as required for reliable AUR updates; they do not resolve a floating `latest` version during package installation.

## Not covered here

[filmcraft-bin](https://aur.archlinux.org/packages/filmcraft-bin) already exists under a different maintainer but is stale (0.2.1 while upstream is at 0.4.0) and flagged out-of-date. Per AUR etiquette this repo does not ship a competing package; if it gets orphaned, it can be adopted and brought up to date instead.
