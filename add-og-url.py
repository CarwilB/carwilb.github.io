#!/usr/bin/env python3
"""
Inject og:url and og:type into every HTML page under docs/ that has
Open Graph tags but lacks them.

Facebook's Sharing Debugger flags og:url and og:type as missing required
properties. og:url is per-page (site-url + page path), so it cannot be
supplied via include-in-header; this script stamps it after render.
og:type is "article" for pages carrying a dcterms.date (posts, micro
items, talks...) and "website" otherwise.

fb:app_id is intentionally not added: it is only used for Facebook
Insights analytics and requires registering a Facebook app.

Idempotent: pages that already have og:url are left untouched.
Registered under project: post-render: in _quarto.yml.
"""
import os
import re
import sys

PROJECT = sys.argv[1] if len(sys.argv) > 1 else "."
OUTPUT = os.path.join(PROJECT, "docs")

with open(os.path.join(PROJECT, "_quarto.yml"), encoding="utf-8") as f:
    m = re.search(r"^\s*site-url:\s*(\S+)", f.read(), re.MULTILINE)
SITE_URL = m.group(1).rstrip("/") if m else ""
if not SITE_URL:
    sys.exit("site-url not found in _quarto.yml")


def canonical_url(rel_path):
    if rel_path == "index.html":
        return SITE_URL + "/"
    return SITE_URL + "/" + rel_path.replace(os.sep, "/")


def inject(path, rel_path):
    with open(path, encoding="utf-8") as f:
        text = f.read()
    if 'property="og:url"' in text:
        return False
    if 'property="og:' not in text:
        return False
    og_type = "article" if 'name="dcterms.date"' in text else "website"
    tags = (
        '<meta property="og:url" content="%s">\n'
        '<meta property="og:type" content="%s">' % (canonical_url(rel_path), og_type)
    )
    # Insert before the first og: meta tag so the OG block stays contiguous.
    new_text, n = re.subn(r'<meta property="og:', tags + '\n<meta property="og:', text, count=1)
    if n != 1:
        return False
    with open(path, "w", encoding="utf-8") as f:
        f.write(new_text)
    return True


count = 0
for dirpath, _dirnames, filenames in os.walk(OUTPUT):
    for name in filenames:
        if name.endswith(".html"):
            full = os.path.join(dirpath, name)
            rel = os.path.relpath(full, OUTPUT)
            if inject(full, rel):
                count += 1
print("add-og-url.py: stamped og:url/og:type on %d pages" % count)
