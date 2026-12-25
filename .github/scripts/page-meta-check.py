"""Fail when a docs page has no title or description of its own, or shares one.

usage: python3 .github/scripts/page-meta-check.py <docs_dir> <site_dir>

Run it after `zensical build`. For every page in the built site it checks that:
  - the Markdown source sets `title` and `description` in its front matter. Without them
    Zensical falls back to the nav label and to site_description, so the built HTML looks
    complete while every page says the same thing;
  - both reach <title> and <meta name="description"> in the built HTML;
  - no other page has the same title or the same description.

Each problem is one ERROR line, and the exit code is 1 if there is any.
Needs PyYAML, which Zensical installs.
"""

import re
import sys
from html.parser import HTMLParser
from pathlib import Path

import yaml

FRONT_MATTER = re.compile(r"\A---\s*\n(.*?)\n---\s*(?:\n|\Z)", re.S)


class Head(HTMLParser):
    """The first <title> and the meta description. Later <title>s belong to inline SVGs."""

    def __init__(self, text: str):
        super().__init__()
        self.title = None
        self.description = None
        self._in_title = False
        self.feed(text)
        self.close()

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == "title" and self.title is None:
            self.title = ""
            self._in_title = True
        elif tag == "meta" and (attrs.get("name") or "").lower() == "description":
            self.description = attrs.get("content") or ""

    def handle_endtag(self, tag):
        if tag == "title":
            self._in_title = False

    def handle_data(self, data):
        if self._in_title:
            self.title += data


def norm(value) -> str:
    """Collapse whitespace, so two texts that read the same compare the same."""
    return " ".join(str(value or "").split())


def front_matter(source: Path) -> dict:
    match = FRONT_MATTER.match(source.read_text(encoding="utf-8"))
    data = yaml.safe_load(match.group(1)) if match else None
    return data if isinstance(data, dict) else {}


def main(docs_dir: str, site_dir: str) -> int:
    docs, site = Path(docs_dir), Path(site_dir)
    errors = []
    seen = {"title": {}, "description": {}}
    pages = sorted(site.rglob("index.html"))
    if not pages:
        errors.append(f"{site_dir}: no index.html (did the build run?)")

    for page in pages:
        folder = page.parent.relative_to(site)
        candidates = [docs / folder / "index.md", docs / f"{folder}.md"] if folder.name else [docs / "index.md"]
        source = next((c for c in candidates if c.is_file()), None)
        if source is None:
            errors.append(f"{page}: no Markdown source found under {docs_dir}")
            continue
        try:
            meta = front_matter(source)
        except yaml.YAMLError as err:
            errors.append(f"{source}: front matter is not valid YAML: {norm(err)}")
            continue
        head = Head(page.read_text(encoding="utf-8"))
        for key, built in (("title", norm(head.title)), ("description", norm(head.description))):
            want = norm(meta.get(key))
            if not want:
                errors.append(f"{source}: no {key} in the front matter")
                continue
            # Zensical adds " - <site name>" to the title.
            if built != want and not (key == "title" and built.startswith(want + " - ")):
                errors.append(f"{source}: {key} did not reach {page}, which has {built!r}")
            first = seen[key].setdefault(want.casefold(), source)
            if first != source:
                errors.append(f"{source}: same {key} as {first}")

    for error in errors:
        print("ERROR", error)
    print(f"page-meta-check: {len(pages)} pages, {len(errors)} errors")
    return 1 if errors else 0


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("usage: page-meta-check.py <docs_dir> <site_dir>")
    sys.exit(main(sys.argv[1], sys.argv[2]))
