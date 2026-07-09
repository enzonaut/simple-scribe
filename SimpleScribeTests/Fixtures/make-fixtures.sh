#!/usr/bin/env bash
# Regenerates the Phase 2 importer test fixtures. Network-free except for the one-time
# `brew install lame` (mp3 encoding; Core Audio's afconvert cannot encode mp3 — Apple
# removed MP3 encode support from afconvert). Run from anywhere; writes into this directory.
#
# Fixtures:
#   sample.pdf / sample-no-title.pdf / corrupt.pdf   -- hand-built by fixtures.py (no deps)
#   book.epub / corrupt.epub                          -- this script (zip + fixtures.py content)
#   book.m4b                                          -- afconvert (wav->aac) + stamp-metadata.swift
#   folder-book/ (tagged, track-ordered)               -- lame --tt/--ta/--tn
#   folder-book-no-tags/ (untagged, filename-ordered)  -- lame, no tags
#   empty.bin                                          -- zero bytes
#   unsupported.txt                                    -- plain text, unsupported type
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"

command -v lame >/dev/null || { echo "lame is required (brew install lame)"; exit 1; }

python3 fixtures.py

# --- EPUB with cover -------------------------------------------------------
BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT
mkdir -p "$BUILD/META-INF" "$BUILD/OEBPS"
printf 'application/epub+zip' > "$BUILD/mimetype"
cp cover.png "$BUILD/OEBPS/cover.png"

cat > "$BUILD/META-INF/container.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>
EOF

cat > "$BUILD/OEBPS/content.opf" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="bookid">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:opf="http://www.idpf.org/2007/opf">
    <dc:identifier id="bookid">urn:uuid:simplescribe-import-fixture-0001</dc:identifier>
    <dc:title>SimpleScribe Import Fixture</dc:title>
    <dc:creator>Fixture Author</dc:creator>
    <dc:language>en</dc:language>
    <meta property="dcterms:modified">2026-07-03T00:00:00Z</meta>
    <meta name="cover" content="cover-img"/>
  </metadata>
  <manifest>
    <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
    <item id="ch1" href="chapter1.xhtml" media-type="application/xhtml+xml"/>
    <item id="cover-img" href="cover.png" media-type="image/png" properties="cover-image"/>
  </manifest>
  <spine>
    <itemref idref="ch1"/>
  </spine>
</package>
EOF

cat > "$BUILD/OEBPS/nav.xhtml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
  <head><title>Contents</title></head>
  <body>
    <nav epub:type="toc" id="toc"><h1>Contents</h1>
      <ol><li><a href="chapter1.xhtml">Chapter One</a></li></ol>
    </nav>
  </body>
</html>
EOF

cat > "$BUILD/OEBPS/chapter1.xhtml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<html xmlns="http://www.w3.org/1999/xhtml">
  <head><title>Chapter One</title></head>
  <body><h1>Chapter One</h1><p>Phase 2 importer fixture.</p></body>
</html>
EOF

(cd "$BUILD" && rm -f "$DIR/book.epub" && zip -X -0 "$DIR/book.epub" mimetype >/dev/null && zip -X -9 -r "$DIR/book.epub" META-INF OEBPS >/dev/null)
echo "Wrote book.epub"

# Corrupt EPUB: sniffable zip magic, unparsable/incomplete archive.
{ printf 'PK\x03\x04'; head -c 400 /dev/urandom; } > corrupt.epub
echo "Wrote corrupt.epub"

# --- Audio: m4b (single-file audiobook) ------------------------------------
WAV="$BUILD/silence.wav"
python3 - "$WAV" <<'PYEOF'
import sys, wave
path = sys.argv[1]
w = wave.open(path, "w")
w.setnchannels(1); w.setsampwidth(2); w.setframerate(22050)
w.writeframes(b"\x00\x00" * 22050 * 2)  # 2s of silence
w.close()
PYEOF
afconvert -f m4af -d aac "$WAV" "$BUILD/plain.m4a" >/dev/null
swift stamp-metadata.swift "$BUILD/plain.m4a" "$DIR/book.m4b" "SimpleScribe Test Audiobook" "Fixture Narrator"
echo "Wrote book.m4b"

# --- Audio: book-long.m4b (~30s of tone, not silence) -----------------------
# Long enough (and audibly non-silent, unlike book.m4b's 2s of silence) for
# resume-flow tests that need a locator offset several seconds in -- a 2s fixture
# can't tell "resumed at 6s" apart from "clamped to the end".
LONG_WAV="$BUILD/tone.wav"
python3 - "$LONG_WAV" <<'PYEOF'
import sys, wave, struct, math
path = sys.argv[1]
framerate = 22050
duration_s = 30
freq = 440.0  # A4, a plain audible tone rather than silence
w = wave.open(path, "w")
w.setnchannels(1); w.setsampwidth(2); w.setframerate(framerate)
frames = bytearray()
for n in range(framerate * duration_s):
    sample = int(3000 * math.sin(2 * math.pi * freq * (n / framerate)))
    frames += struct.pack("<h", sample)
w.writeframes(bytes(frames))
w.close()
PYEOF
afconvert -f m4af -d aac "$LONG_WAV" "$BUILD/long.m4a" >/dev/null
swift stamp-metadata.swift "$BUILD/long.m4a" "$DIR/book-long.m4b" "SimpleScribe Long Audiobook" "Fixture Narrator"
echo "Wrote book-long.m4b"

# --- Audio: folder of mp3 parts (tagged, track-numbered) -------------------
rm -rf folder-book folder-book-no-tags
mkdir -p folder-book folder-book-no-tags
WAV_MP3="$BUILD/silence-mp3-src.wav"
python3 - "$WAV_MP3" <<'PYEOF'
import sys, wave
path = sys.argv[1]
w = wave.open(path, "w")
w.setnchannels(1); w.setsampwidth(2); w.setframerate(22050)
w.writeframes(b"\x00\x00" * 22050)  # 1s
w.close()
PYEOF

# Tagged set: filenames deliberately out of track order to prove sort-by-tag wins.
lame --quiet --tt "Part One"   --ta "Folder Author" --tn 1 "$WAV_MP3" folder-book/b-second-on-disk.mp3
lame --quiet --tt "Part Two"   --ta "Folder Author" --tn 2 "$WAV_MP3" folder-book/a-first-on-disk.mp3
lame --quiet --tt "Part Three" --ta "Folder Author" --tn 3 "$WAV_MP3" folder-book/c-third-on-disk.mp3
echo "Wrote folder-book/ (tagged, track-ordered)"

# Untagged set: no ID3 tags at all -> falls back to filename order + folder-name title.
lame --quiet "$WAV_MP3" folder-book-no-tags/track1.mp3
lame --quiet "$WAV_MP3" folder-book-no-tags/track2.mp3
lame --quiet "$WAV_MP3" folder-book-no-tags/track10.mp3
echo "Wrote folder-book-no-tags/ (untagged, filename-ordered)"

# --- Misc rejects -----------------------------------------------------------
: > empty.bin
printf 'This is a plain text file, not a supported book format.\n' > unsupported.txt
echo "Wrote empty.bin, unsupported.txt"

rm -f cover.png
echo "Done."
