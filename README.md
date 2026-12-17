# BenitoPlay Support

BenitoPlay is a media player for iPhone and iPad. It plays files that you copy to it and files on SMB shares on your local network.

## Get help

[Open an issue](../../issues) in this repository. Include your device, your iOS or iPadOS version, the app version, and what happened. Issues are public: do not include passwords, server addresses or other private details.

## Privacy

Read the [privacy policy](PRIVACY.md).

## Source code of the LGPL libraries

BenitoPlay uses these libraries under the GNU Lesser General Public License 2.1, as separate dynamic frameworks. They are not modified.

| Library | Version | Source |
|---|---|---|
| FFmpeg | 9.0.3 | [Vendor/sources/ffmpeg-9.0.3.tar.xz](Vendor/sources/ffmpeg-9.0.3.tar.xz) |
| FriBidi | 1.0.18 | [Vendor/sources/fribidi-1.0.18.tar.xz](Vendor/sources/fribidi-1.0.18.tar.xz) |
| libsmb2 | 6.0.0 | [Vendor/sources/libsmb2-6.0.0.tar.gz](Vendor/sources/libsmb2-6.0.0.tar.gz) |

These sources apply to BenitoPlay 0.1.1.

## Build the libraries

You need a Mac with Xcode and these Homebrew tools:

```bash
brew install cmake meson ninja pkg-config
```

Run the build script:

```bash
Vendor/build.sh
```

The script uses the archives in `Vendor/sources/`, downloads the other pinned dependencies (dav1d, FreeType, HarfBuzz and libass), and checks each archive with SHA-256. It writes the frameworks to `Packages/BenitoPlayKit/Frameworks/`.
