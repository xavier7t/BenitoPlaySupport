# Pinned native dependencies. Sourced by build.sh.
# Each entry: NAME_VERSION, NAME_URL, NAME_SHA256.
# Checksums were recorded on the first download (2026-12-04) from the official URLs below.
# To upgrade: change the version and URL, delete the old archive in Vendor/sources/,
# run ./Vendor/build.sh once with SKIP_VERIFY=1, and paste the printed checksum here.

# FFmpeg — LGPL-2.1+ (built without --enable-gpl / --enable-nonfree)
FFMPEG_VERSION=9.0.3
FFMPEG_URL="https://ffmpeg.org/releases/ffmpeg-${FFMPEG_VERSION}.tar.xz"
FFMPEG_SHA256=ca9648b3add91f598ae8fecdddc18d8e58adc210efff22fd14a3ed39664aa7da

# dav1d — BSD-2-Clause, software AV1 decoding for devices without an AV1 hardware decoder
# (checksum also published by VideoLAN next to the archive, 2026-12-07)
DAV1D_VERSION=1.5.5
DAV1D_URL="https://downloads.videolan.org/pub/videolan/dav1d/${DAV1D_VERSION}/dav1d-${DAV1D_VERSION}.tar.xz"
DAV1D_SHA256=ca96b1d0ba3f01f55de7231d775892b64994ba061aaeeaaa4f662a390b3abf9e

# FreeType — FreeType License (BSD-style), used by libass
FREETYPE_VERSION=2.15.0
FREETYPE_URL="https://download.savannah.gnu.org/releases/freetype/freetype-${FREETYPE_VERSION}.tar.xz"
FREETYPE_SHA256=93cd47eb719c325107f2d3cf087d06299e944c3b48a40b55537302304dea1dd5

# FriBidi — LGPL-2.1+, used by libass
FRIBIDI_VERSION=1.0.18
FRIBIDI_URL="https://github.com/fribidi/fribidi/releases/download/v${FRIBIDI_VERSION}/fribidi-${FRIBIDI_VERSION}.tar.xz"
FRIBIDI_SHA256=1de5e8073d035388b71d0b2d452b1da1f8caeea8a7702997b401fe1b6250727f

# HarfBuzz — MIT ("Old MIT"), used by libass
HARFBUZZ_VERSION=15.2.0
HARFBUZZ_URL="https://github.com/harfbuzz/harfbuzz/releases/download/${HARFBUZZ_VERSION}/harfbuzz-${HARFBUZZ_VERSION}.tar.xz"
HARFBUZZ_SHA256=e2ec49090744383cdbe7df808c1cedaafba06a97be8dc4211fe546ba585f12cb

# libass — ISC
LIBASS_VERSION=0.17.5
LIBASS_URL="https://github.com/libass/libass/releases/download/${LIBASS_VERSION}/libass-${LIBASS_VERSION}.tar.xz"
LIBASS_SHA256=2dca25c0e0c837ddf00b52011b3f82cac1e4ddd3ad018227806b0c2288864acc

# libsmb2 — LGPL-2.1 (lib/ and include/)
LIBSMB2_VERSION=6.0.0
LIBSMB2_URL="https://github.com/sahlberg/libsmb2/archive/refs/tags/v${LIBSMB2_VERSION}.tar.gz"
LIBSMB2_SHA256=c65a7a2b7a6e967a4fd5b6168fca4f1f7d0362a3510767700609c770e3ead1e8

IOS_MIN=26.0
