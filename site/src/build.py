#!/usr/bin/env python3
"""Sinh site/index.html (vi) và site/en/index.html (en) từ src/page.html.

Chuỗi song ngữ viết [[tiếng Việt||English]]. Phiên bản lấy từ Info.plist,
ghi chú phát hành từ Resources/ReleaseNotes/*.json. Chạy: python3 site/src/build.py
"""
import html, json, plistlib, re
from pathlib import Path

SRC = Path(__file__).resolve().parent
SITE = SRC.parent
REPO = SITE.parent
SIZE_MB = 21  # cỡ file .dmg (MB), sửa khi bản mới nặng hơn nhiều

version = plistlib.loads((REPO / "Info.plist").read_bytes())["CFBundleShortVersionString"]
dmg = f"https://github.com/letoan1/notch-app/releases/download/v{version}/Roost-{version}.dmg"


def vkey(p):
    return tuple(int(x) for x in p.stem.split("."))


notes = sorted((REPO / "Resources/ReleaseNotes").glob("*.json"), key=vkey, reverse=True)[:4]


def releases(lang):
    out = []
    for i, p in enumerate(notes):
        v = p.stem
        items = "".join(f"<li>{html.escape(x)}</li>" for x in json.loads(p.read_text())[lang])
        latest = f"<small>{'Mới nhất' if lang == 'vi' else 'Latest'}</small>" if i == 0 else ""
        more = "Ghi chú đầy đủ" if lang == "vi" else "Full notes"
        out.append(
            f'<article class="rv"><div class="v">{latest}{v}</div><div><ul>{items}</ul>'
            f'<a class="more" href="https://github.com/letoan1/notch-app/releases/tag/v{v}">{more} →</a></div></article>'
        )
    return "\n".join(out)


NAMES = {"standard": ("Mặc định", "Default"), "pixel": ("Pixel 8-bit",) * 2, "cassette": ("Cassette",) * 2,
         "vangogh": ("Van Gogh",) * 2, "beret": ("Béret",) * 2}
TABS = {"media": ("nhạc", "music"), "ai": ("mức dùng AI", "AI usage"), "tray": ("khay file", "file tray"),
        "system": ("hệ thống", "system")}
ROW1 = [(t, "media") for t in NAMES] + [("pixel", "ai"), ("vangogh", "system"), ("cassette", "tray")]
ROW2 = [("beret", "ai"), ("standard", "system"), ("vangogh", "tray"), ("cassette", "ai"), ("pixel", "system"),
        ("beret", "tray"), ("standard", "ai"), ("vangogh", "ai")]
DOT = {"standard": "var(--ink)", "pixel": "var(--lime)", "cassette": "var(--o)", "vangogh": "var(--blue)", "beret": "var(--pink)"}


def marquee(row, lang, root, alt=True):
    """Một hàng thẻ ảnh chụp (giao diện, tab), lặp hai lần để băng chạy liền."""
    li = 0 if lang == "vi" else 1

    def card(t, k, a):
        name, tab = NAMES[t][li], TABS[k][li]
        return (f'<figure class="cap"><img loading="lazy" src="{root}assets/shots/m/{t}-{k}.webp" width="1104" '
                f'height="288" alt="{f"{name}, {tab}" if a else ""}"><figcaption class="mono">'
                f'<i style="--c:{DOT[t]}"></i>{name}<span>{tab}</span></figcaption></figure>')
    return "".join(card(t, k, alt) for t, k in row) + "".join(card(t, k, False) for t, k in row)


page = (SRC / "page.html").read_text()
for lang, out, root, path, other in [
    ("vi", SITE / "index.html", "", "", "en/"),
    ("en", SITE / "en" / "index.html", "../", "en/", "../"),
]:
    net, perm = (SRC / f"privacy.{lang}.html").read_text().split("\n<!--split-->\n")
    s = re.sub(r"\[\[(.*?)\|\|(.*?)\]\]", lambda m: m.group(1 if lang == "vi" else 2), page, flags=re.S)
    for k, val in {
        "lang": lang, "root": root, "path": path, "other": other, "version": version,
        "dmg": dmg, "size": f"{SIZE_MB} MB", "privacy_net": net, "privacy_perm": perm,
        "releases": releases(lang), "marq1": marquee(ROW1, lang, root), "marq2": marquee(ROW2, lang, root, False),
    }.items():
        s = s.replace("{{" + k + "}}", val)
    left = re.findall(r"\{\{\w+\}\}|\[\[|\]\]", s)
    assert not left, f"{lang}: còn chỗ chưa thay {left[:5]}"
    out.parent.mkdir(exist_ok=True)
    out.write_text(s)
    print(f"{out.relative_to(REPO)}  {len(s) // 1024} KB")


# Mèo trên bàn phím chạy thật trên trang: chép mã canvas (src/cat) sang site/cat, bộ lông gộp thành coats.js.
CAT = SITE / "cat"
CAT.mkdir(exist_ok=True)
for f in sorted((SRC / "cat").glob("*")):
    if f.suffix in (".js", ".txt"):
        (CAT / f.name).write_bytes(f.read_bytes())
APP_ONLY = {"Tam-The"}  # bộ lông chỉ có trong app, không lên web
coats = {p.stem.lower(): {"id": p.stem, "json": json.loads(p.read_text())}
         for p in sorted((REPO / "Resources/DesktopPet").glob("*.kurocat")) if p.stem not in APP_ONLY}
(CAT / "coats.js").write_text("// Bộ lông từ Resources/DesktopPet, do build.py sinh ra.\nexport default "
                              + json.dumps(coats, ensure_ascii=False, separators=(",", ":")) + ";\n")
print(f"site/cat  {len(coats)} bộ lông")
