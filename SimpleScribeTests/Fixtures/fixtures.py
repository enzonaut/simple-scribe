#!/usr/bin/env python3
"""Generates the dependency-free fixtures for make-fixtures.sh: hand-built minimal PDFs
(with/without an /Info metadata dict, and one deliberately corrupt) and a 1x1 PNG used as
the EPUB cover image. No PDF/PNG library needed -- both formats are simple enough to write
by hand, and doing so keeps fixture generation reproducible without extra dependencies.
"""
from __future__ import annotations

import base64
import os


def _pdf_object(objnum: int, body: str) -> str:
    return f"{objnum} 0 obj\n{body}\nendobj\n"


def make_pdf(path: str, title: str | None = None, author: str | None = None) -> None:
    objs = [
        "<< /Type /Catalog /Pages 2 0 R >>",
        "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] "
        "/Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>",
        "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
    ]
    stream_content = "BT /F1 18 Tf 20 100 Td (SimpleScribe test fixture) Tj ET"
    objs.append(f"<< /Length {len(stream_content)} >>\nstream\n{stream_content}\nendstream")

    info_parts = []
    if title is not None:
        info_parts.append(f"/Title ({title})")
    if author is not None:
        info_parts.append(f"/Author ({author})")
    has_info = bool(info_parts)
    if has_info:
        objs.append("<< " + " ".join(info_parts) + " >>")

    out = bytearray()
    out += b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n"
    offsets = [0]
    for i, body in enumerate(objs, start=1):
        offsets.append(len(out))
        out += _pdf_object(i, body).encode("latin-1")

    xref_offset = len(out)
    n = len(objs) + 1
    out += f"xref\n0 {n}\n".encode()
    out += b"0000000000 65535 f \n"
    for i in range(1, n):
        out += f"{offsets[i]:010d} 00000 n \n".encode()

    trailer_extra = f" /Info {len(objs)} 0 R" if has_info else ""
    out += (
        f"trailer\n<< /Size {n} /Root 1 0 R{trailer_extra} >>\n"
        f"startxref\n{xref_offset}\n%%EOF"
    ).encode()

    with open(path, "wb") as f:
        f.write(out)


def make_cover_png(path: str) -> None:
    # 1x1 red pixel, valid minimal PNG.
    png_b64 = (
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
    )
    with open(path, "wb") as f:
        f.write(base64.b64decode(png_b64))


if __name__ == "__main__":
    here = os.path.dirname(os.path.abspath(__file__))
    make_pdf(os.path.join(here, "sample.pdf"), title="SimpleScribe Test PDF", author="Fixture Author")
    make_pdf(os.path.join(here, "sample-no-title.pdf"))  # no /Info dict -> title/author both nil
    with open(os.path.join(here, "corrupt.pdf"), "wb") as f:
        f.write(b"%PDF-1.4\n" + os.urandom(400))  # sniffable header, unparsable body
    make_cover_png(os.path.join(here, "cover.png"))
    print("fixtures.py: wrote sample.pdf, sample-no-title.pdf, corrupt.pdf, cover.png")
