#!/usr/bin/env bash
# Regenerates Resources/sample.epub — a minimal valid EPUB 3 used only by the Phase 1
# Readium de-risk spike. Network-free and reproducible. Run from anywhere.
set -euo pipefail
RES="$(cd "$(dirname "$0")" && pwd)"
BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT
mkdir -p "$BUILD/META-INF" "$BUILD/OEBPS"

printf 'application/epub+zip' > "$BUILD/mimetype"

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
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:identifier id="bookid">urn:uuid:simplescribe-spike-0001</dc:identifier>
    <dc:title>SimpleScribe Spike Sample</dc:title>
    <dc:creator>Readium De-Risk Spike</dc:creator>
    <dc:language>en</dc:language>
    <meta property="dcterms:modified">2026-07-03T00:00:00Z</meta>
  </metadata>
  <manifest>
    <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
    <item id="ch1" href="chapter1.xhtml" media-type="application/xhtml+xml"/>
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
  <body>
    <h1>Chapter One</h1>
    <p id="spike-marker">Readium spike renders this EPUB inside SimpleScribe.</p>
    <p>If you can read this paragraph in the simulator, the EPUB rendering risk is retired.</p>
  </body>
</html>
EOF

cd "$BUILD"
rm -f "$RES/sample.epub"
zip -X -0 "$RES/sample.epub" mimetype >/dev/null
zip -X -9 -r "$RES/sample.epub" META-INF OEBPS >/dev/null
echo "Wrote $RES/sample.epub"
