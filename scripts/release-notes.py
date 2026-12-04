"""Render versioned Roost notes for Sparkle and GitHub Releases."""
import html
import json
import sys
from pathlib import Path

source, html_path, markdown_path = map(Path, sys.argv[1:])
notes = json.loads(source.read_text())
sections = []
markdown = []
for language, title in [("vi", "Có gì mới"), ("en", "What's new")]:
    items = notes[language]
    if not isinstance(items, list) or not items or not all(isinstance(s, str) and s.strip() for s in items):
        raise ValueError(f"Missing release notes for {language}")
    bullets = "".join(f"<li>{html.escape(s)}</li>" for s in items)
    sections.append(f'<section lang="{language}"><h3>{title}</h3><ul>{bullets}</ul></section>')
    markdown.append(f"## {title}\n\n" + "\n".join(f"- {s}" for s in items))
html_path.write_text("\n".join(sections))
markdown_path.write_text("\n\n".join(markdown) + "\n")
