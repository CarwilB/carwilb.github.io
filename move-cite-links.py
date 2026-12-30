# Post-render script: in rendered footnotes, remove the URL (and "accessed"
# clause) printed by the chicago-notes CSL and move the link onto the title.
# URLs that cannot be paired with a title are left in place.
#
# Handles two Quarto footnote pathways:
#   - endnotes: <li id="fnN"> items (citation text is bare; URLs moved onto
#     the first quoted or italic title inside the note)
#   - margin notes (reference-location: margin): <div id="fnN"> items whose
#     content starts with <sup>N</sup> and is the bare citation
import re
import sys
import glob

TITLE = re.compile(r'<span>“.*?”</span>|<span>«.*?»</span>|<em>.*?</em>', re.S)
URL = re.compile(r'<a\s+href="(https?://[^"]+)"[^>]*>(.*?)</a>', re.S)
CITE = re.compile(r'<span class="citation"[^>]*>.*?\)</span>', re.S)
NOTE = re.compile(r'<li id="fn\d+".*?</li>|<div id="fn\d+".*?</div>', re.S)
MARGIN = re.compile(r'<div id="fn\d+"><p><sup>\d+</sup>')


def move_urls(text):
    out = []
    pos = 0
    while True:
        um = URL.search(text, pos)
        if um is None:
            break
        if um.group(2).strip() != um.group(1):
            # link text is not the URL itself; leave this link untouched
            out.append(text[pos:um.end()])
            pos = um.end()
            continue
        url, start, end = um.group(1), um.start(), um.end()
        head = re.sub(r',?\s*accessed\b.*$', '', text[pos:start], flags=re.S)
        titles = list(TITLE.finditer(head))
        if not titles:
            # no title to attach the link to: keep the URL visible
            out.append(text[pos:end])
            pos = end
            continue
        # the citation title is the first quoted or italic element
        t = titles[0]
        out.append(head[:t.start()]
                   + f'<a href="{url}">{t.group(0)}</a>'
                   + head[t.end():])
        pos = end
    out.append(text[pos:])
    # drop separators left dangling where the URL ended the citation
    return re.sub(r',\s*([;.)])', r'\1', ''.join(out))


def process_note(m):
    block = m.group(0)
    if '<span class="citation"' in block:
        return CITE.sub(move_urls, block)
    if MARGIN.match(block) or block.startswith('<li id="fn'):
        return move_urls(block)
    return block


# Quarto passes changed output files as arguments; fall back to all site HTML
files = sys.argv[1:] or glob.glob('docs/**/*.html', recursive=True)
for path in files:
    html = open(path, encoding='utf-8').read()
    out = NOTE.sub(process_note, html)
    if out != html:
        with open(path, 'w', encoding='utf-8') as fh:
            fh.write(out)
