import pdfplumber

from tools.cuc_layout import sources


def test_pdf_cached():
    path = sources.pdf_path()
    assert path.read_bytes()[:4] == b"%PDF"
    words = {w["text"] for w in pdfplumber.open(path).pages[0].extract_words()}
    assert "McConomy" in words


def test_osm_outline():
    pts = sources.osm_outline_latlon()
    assert len(pts) >= 20
    assert pts[0] == pts[-1], "outline ring must be closed"
    for lat, lon in pts:
        assert 40.44 <= lat <= 40.45
        assert -79.95 <= lon <= -79.93
