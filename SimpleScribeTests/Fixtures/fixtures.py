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


def make_multipage_pdf(path: str, title: str, author: str, page_count: int = 5) -> None:
    """A `page_count`-page PDF, each page's content stream reading "Page N of
    `page_count`" -- for resume-flow tests that need a locator pointing at a page other
    than the first (a single-page fixture can't tell "restored page 0" apart from
    "never restored anything").

    Object numbering is computed up front (all cross-references are by object number,
    fixed at write time): 1 Catalog, 2 Pages, one Page object per page, one shared Font,
    then one content-stream object per page, and finally the /Info dict.
    """
    catalog_num = 1
    pages_num = 2
    page_nums = [3 + i for i in range(page_count)]
    font_num = page_nums[-1] + 1
    content_nums = [font_num + 1 + i for i in range(page_count)]

    objs: list[str] = [""] * content_nums[-1]
    objs[catalog_num - 1] = f"<< /Type /Catalog /Pages {pages_num} 0 R >>"
    kids = " ".join(f"{n} 0 R" for n in page_nums)
    objs[pages_num - 1] = f"<< /Type /Pages /Kids [{kids}] /Count {page_count} >>"
    for i, page_num in enumerate(page_nums):
        objs[page_num - 1] = (
            f"<< /Type /Page /Parent {pages_num} 0 R /MediaBox [0 0 200 200] "
            f"/Resources << /Font << /F1 {font_num} 0 R >> >> /Contents {content_nums[i]} 0 R >>"
        )
    objs[font_num - 1] = "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"
    for i, content_num in enumerate(content_nums):
        text = f"Page {i + 1} of {page_count}"
        stream_content = f"BT /F1 18 Tf 20 100 Td ({text}) Tj ET"
        objs[content_num - 1] = f"<< /Length {len(stream_content)} >>\nstream\n{stream_content}\nendstream"

    info_num = content_nums[-1] + 1
    objs.append(f"<< /Title ({title}) /Author ({author}) >>")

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

    out += (
        f"trailer\n<< /Size {n} /Root {catalog_num} 0 R /Info {info_num} 0 R >>\n"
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
    make_multipage_pdf(
        os.path.join(here, "multipage.pdf"),
        title="SimpleScribe Multi-Page Test", author="Fixture Author", page_count=5,
    )
    make_cover_png(os.path.join(here, "cover.png"))
    print("fixtures.py: wrote sample.pdf, sample-no-title.pdf, corrupt.pdf, multipage.pdf, cover.png")
