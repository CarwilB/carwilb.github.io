#!/usr/bin/env python3
"""
Fix links in feed XML files.

1. Pull items (feed-pulls/*.yml) with external URLs get the site root as
   their <link>/<guid>, since Quarto's listing RSS generator only links
   to local pages; they are matched by title (after XML unescaping) and
   rewritten to the external URL.
2. Micro items (micro/*.qmd) have generated titles and their canonical
   permalink is the monthly archive page (months/<yyyy>-mm.html) — or
   the thread page (threads/<slug>.html) for threaded items — anchored
   at the item (#feed-<slug>). Their <link>/<guid> are rewritten
   accordingly, matched on the /micro/<slug>.html URL Quarto generates.
3. The thread-nav block injected by thread-nav.lua is stripped from RSS
   descriptions.

Applies to docs/feed.xml plus docs/tags/*.xml, docs/threads/*.xml, and
docs/months/*.xml. Registered under project: post-render: in
_quarto.yml.
"""
import glob
import html
import os
import re
import sys

PROJECT = sys.argv[1] if len(sys.argv) > 1 else "."
OUTPUT = os.path.join(PROJECT, "docs")


def parse_simple_yaml(path):
    """Extract scalar fields from a flat pull .yml file."""
    fields = {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = re.match(r"^([A-Za-z-]+):\s*(.+?)\s*$", line)
            if m:
                fields[m.group(1)] = m.group(2).strip("\"'")
    return fields


def slugify(x):
    return re.sub(r"^-+|-+$", "", re.sub(r"[^a-z0-9]+", "-", x.lower()))


def micro_permalinks():
    """Map each micro item's slug to its canonical site-root-relative
    permalink path (month page, or thread page for threaded items)."""
    out = {}
    for qmd in glob.glob(f"{PROJECT}/micro/*.qmd"):
        slug = os.path.basename(qmd)[:-4]
        lines = open(qmd, encoding="utf-8").read().splitlines()
        if not lines or lines[0].strip() != "---":
            continue
        try:
            end = lines[1:].index("---") + 1
        except ValueError:
            continue
        fm = lines[1:end]

        def field(name):
            for ln in fm:
                m = re.match(r"^" + name + r":\s*(.*?)\s*$", ln)
                if m:
                    return m.group(1).strip().strip('"')
            return None

        date = field("date") or ""
        ym = re.match(r"^(\d{4}-\d{2})", date)
        if not ym:
            continue
        thread = field("thread")
        if thread:
            target = f"threads/{slugify(thread)}.html#feed-{slug}"
        else:
            target = f"months/{ym.group(1)}.html#feed-{slug}"
        out[slug] = target
    return out


def feed_files():
    return (
        glob.glob(f"{OUTPUT}/feed.xml")
        + glob.glob(f"{OUTPUT}/tags/*.xml")
        + glob.glob(f"{OUTPUT}/threads/*.xml")
        + glob.glob(f"{OUTPUT}/months/*.xml")
    )


def main():
    # External pulls: {plain-text title: external url}
    external = {}
    for yml in sorted(glob.glob(f"{PROJECT}/feed-pulls/*.yml")):
        fields = parse_simple_yaml(yml)
        target = fields.get("path", fields.get("url", ""))
        title = fields.get("title", "")
        if target.startswith("http") and title:
            external[title] = target

    micro_map = micro_permalinks()
    if not external and not micro_map:
        return

    def fix_item(match):
        block = match.group(0)
        # Strip the thread-nav block from RSS descriptions.
        block = re.sub(r'<div class="thread-nav">.*?</div>\s*', "", block, flags=re.S)
        if external:
            title_m = re.search(r"<title>(.*?)</title>", block, re.S)
            if title_m:
                plain = html.unescape(title_m.group(1)).strip()
                if plain in external:
                    target = external[plain]
                    block = re.sub(r"(<link>)[^<]*(</link>)",
                                   lambda m: m.group(1) + target + m.group(2), block)
                    block = re.sub(r"(<guid>)[^<]*(</guid>)",
                                   lambda m: m.group(1) + target + m.group(2), block)
        if micro_map:
            link_m = re.search(r"<link>([^<]*)</link>", block)
            if link_m:
                m = re.match(r"(.*/micro/)([^/?#]+)\.html$", link_m.group(1))
                if m and m.group(2) in micro_map:
                    target = re.sub(r"micro/$", "", m.group(1)) + micro_map[m.group(2)]
                    block = re.sub(r"(<link>)[^<]*(</link>)",
                                   lambda mm: mm.group(1) + target + mm.group(2), block)
                    block = re.sub(r"(<guid>)[^<]*(</guid>)",
                                   lambda mm: mm.group(1) + target + mm.group(2), block)
        return block

    for feed_path in feed_files():
        try:
            with open(feed_path, encoding="utf-8") as f:
                feed = f.read()
        except FileNotFoundError:
            continue
        base = ""
        base_m = re.search(r"<channel>.*?<link>([^<]+)</link>", feed, re.S)
        if base_m:
            base = base_m.group(1).rstrip("/")
        fixed = re.sub(r"<item>.*?</item>", fix_item, feed, flags=re.S)
        if fixed != feed:
            with open(feed_path, "w", encoding="utf-8") as f:
                f.write(fixed)
            print(f"fix-feed-rss.py: fixed external links in {feed_path}")


if __name__ == "__main__":
    main()
