#!/usr/bin/env python3
"""Combine designs/<slug>.html + <slug>.md into one self-contained designs/gallery.html.

Each mockup is embedded via iframe srcdoc so the gallery is a single file (works in an HTML preview without a server).
"""
import html
import pathlib
import re

HERE = pathlib.Path(__file__).resolve().parent

DESIGNS = [
    ("motion", "Swipe motion lab", "Claude Opus 5.5 · high · v2 video by GPT 6.2 Sol xhigh"),
    ("spatial", "Spatial Mission Control", "GPT 6.2 Sol · xhigh"),
    ("keyboard", "Keyboard command grid", "Claude Opus 5.5 · high · v2 video by GPT 6.2 Sol xhigh"),
    ("filmstrip", "Stage filmstrip HUD", "GPT 6.2 Astra · high"),
    ("glass", "Liquid Glass native", "Claude Sonnet 5.5 · high · v2 video by GPT 6.2 Astra high"),
    ("blueprint", "Tiling blueprint", "Gemini 4 Neon · high"),
    ("canvas", "Bold editorial spaces", "Gemini 4 Hydrogen · high"),
]


def inline(text: str) -> str:
    text = html.escape(text)
    text = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", text)
    text = re.sub(r"`([^`]+)`", r"<code>\1</code>", text)
    text = re.sub(r"(?<![*\w])\*(?!\s)(.+?)(?<!\s)\*(?!\w)", r"<em>\1</em>", text)
    return text


def markdown(md: str) -> str:
    out, para, in_list = [], [], None

    def flush():
        nonlocal para, in_list
        if para:
            out.append("<p>" + inline(" ".join(para)) + "</p>")
            para = []
        if in_list:
            out.append(f"</{in_list}>")
            in_list = None

    for raw in md.splitlines():
        line = raw.rstrip()
        if not line.strip():
            flush()
            continue
        m = re.match(r"^(#{1,6})\s+(.*)", line)
        if m:
            flush()
            level = min(len(m.group(1)) + 1, 5)
            out.append(f"<h{level}>{inline(m.group(2))}</h{level}>")
            continue
        m = re.match(r"^\s*([-*]|\d+\.)\s+(.*)", line)
        if m:
            if para:
                out.append("<p>" + inline(" ".join(para)) + "</p>")
                para = []
            kind = "ol" if m.group(1)[0].isdigit() else "ul"
            if in_list != kind:
                if in_list:
                    out.append(f"</{in_list}>")
                out.append(f"<{kind}>")
                in_list = kind
            out.append(f"<li>{inline(m.group(2))}</li>")
            continue
        if line.startswith("|"):
            # Render tables as preformatted rows (rare in these notes).
            if not set(line) <= set("|-: "):
                cells = [c.strip() for c in line.strip("|").split("|")]
                para.append(" · ".join(cells))
            continue
        if in_list:
            out.append(f"</{in_list}>")
            in_list = None
        para.append(line.strip())
    flush()
    return "\n".join(out)


KIT_START = "/* AeroOverview DemoKit"
KIT_END = "window.DemoKit = { create };\n})();"


def sync_kit(page: str, slug: str) -> str:
    """Swap the design's inlined copy of DemoKit for the current demo-kit.js (kit fixes reach every design)."""
    kit = (HERE / "demo-kit.js").read_text(encoding="utf-8").strip()
    start = page.find(KIT_START)
    end = page.find(KIT_END, start)
    if start < 0 or end < 0:
        print(f"  {slug}: no inlined DemoKit found (no video mode)")
        return page
    print(f"  {slug}: DemoKit synced")
    return page[:start] + kit + page[end + len(KIT_END):]


def main() -> None:
    items = []
    for slug, name, model in DESIGNS:
        page = HERE / f"{slug}.html"
        notes = HERE / f"{slug}.md"
        if not page.exists():
            continue
        items.append({
            "slug": slug,
            "name": name,
            "model": model,
            "srcdoc": html.escape(sync_kit(page.read_text(encoding="utf-8"), slug), quote=True),
            "notes": markdown(notes.read_text(encoding="utf-8")) if notes.exists() else "<p>No notes.</p>",
        })

    tabs = "\n".join(
        f'<button class="tab" role="tab" data-i="{i}" aria-selected="false">'
        f'<span class="num">{i + 1}</span><span class="tname">{html.escape(it["name"])}</span>'
        f'<span class="tmodel">{html.escape(it["model"])}</span></button>'
        for i, it in enumerate(items)
    )
    panes = "\n".join(
        f'<section class="pane" data-i="{i}" hidden>'
        f'<div class="stage"><iframe title="{html.escape(it["name"])}" loading="lazy" srcdoc="{it["srcdoc"]}"></iframe></div>'
        f'<aside class="notes"><div class="byline">{html.escape(it["model"])}</div>{it["notes"]}</aside>'
        f'</section>'
        for i, it in enumerate(items)
    )
    grid = "\n".join(
        f'<button class="mini" data-i="{i}"><div class="mini-frame"><iframe tabindex="-1" loading="lazy" '
        f'srcdoc="{it["srcdoc"]}"></iframe></div><div class="mini-cap"><b>{i + 1}. {html.escape(it["name"])}</b>'
        f'<span>{html.escape(it["model"])}</span></div></button>'
        for i, it in enumerate(items)
    )

    out = TEMPLATE.replace("{{TABS}}", tabs).replace("{{PANES}}", panes).replace("{{GRID}}", grid) \
        .replace("{{COUNT}}", str(len(items)))
    (HERE / "gallery.html").write_text(out, encoding="utf-8")
    print(f"wrote {HERE / 'gallery.html'} with {len(items)} designs: {', '.join(i['slug'] for i in items)}")


TEMPLATE = r"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>AeroOverview Directions</title>
<style>
:root {
  --bg: #f4f4f2; --surface: #ffffff; --ink: #1b1b1f; --muted: #6b6b73; --line: #e2e2df;
  --accent: #3b5bdb; --accent-soft: #e7ecfd; --stage: #0d0e12;
}
@media (prefers-color-scheme: dark) {
  :root:not([data-theme="light"]) {
    --bg: #121316; --surface: #1b1c20; --ink: #ececef; --muted: #9a9aa3; --line: #2b2c31;
    --accent: #8ea2ff; --accent-soft: #232946; --stage: #07080a;
  }
}
:root[data-theme="dark"] {
  --bg: #121316; --surface: #1b1c20; --ink: #ececef; --muted: #9a9aa3; --line: #2b2c31;
  --accent: #8ea2ff; --accent-soft: #232946; --stage: #07080a;
}
* { box-sizing: border-box; }
html, body { margin: 0; background: var(--bg); color: var(--ink);
  font: 14px/1.5 -apple-system, BlinkMacSystemFont, "SF Pro Text", "Segoe UI", system-ui, sans-serif; }
header { display: flex; align-items: baseline; gap: 16px; flex-wrap: wrap; padding: 20px 24px 8px; }
h1 { font-size: 20px; margin: 0; letter-spacing: -0.01em; }
.sub { color: var(--muted); }
.views { margin-left: auto; display: flex; gap: 4px; background: var(--surface); border: 1px solid var(--line);
  border-radius: 9px; padding: 3px; }
.views button { border: 0; background: none; color: var(--muted); padding: 5px 12px; border-radius: 6px;
  font: inherit; cursor: pointer; }
.views button[aria-pressed="true"] { background: var(--accent-soft); color: var(--accent); font-weight: 600; }
nav.tabs { display: flex; gap: 6px; padding: 8px 24px 12px; overflow-x: auto; }
.tab { flex: 0 0 auto; display: grid; grid-template-columns: auto 1fr; column-gap: 8px; text-align: left;
  background: var(--surface); border: 1px solid var(--line); border-radius: 10px; padding: 8px 14px 8px 10px;
  color: var(--ink); font: inherit; cursor: pointer; }
.tab .num { grid-row: span 2; align-self: center; width: 22px; height: 22px; border-radius: 6px; display: grid;
  place-items: center; background: var(--bg); color: var(--muted); font-size: 12px; font-weight: 600; }
.tab .tname { font-weight: 600; }
.tab .tmodel { color: var(--muted); font-size: 12px; }
.tab[aria-selected="true"] { border-color: var(--accent); box-shadow: 0 0 0 1px var(--accent) inset; }
.tab[aria-selected="true"] .num { background: var(--accent); color: #fff; }
main { padding: 0 24px 32px; }
.pane { display: grid; grid-template-columns: minmax(0, 1fr) 320px; gap: 16px; }
.pane[hidden] { display: none; }
.stage { background: var(--stage); border-radius: 12px; overflow: hidden; aspect-ratio: 16 / 9;
  border: 1px solid var(--line); }
.stage iframe { width: 100%; height: 100%; border: 0; display: block; }
.notes { background: var(--surface); border: 1px solid var(--line); border-radius: 12px; padding: 16px 18px;
  max-height: calc((100vw - 48px - 336px) * 9 / 16); overflow: auto; }
.notes .byline { font-size: 12px; color: var(--accent); font-weight: 600; text-transform: uppercase;
  letter-spacing: .04em; }
.notes h2, .notes h3, .notes h4, .notes h5 { font-size: 14px; margin: 14px 0 4px; }
.notes h2:first-of-type { font-size: 16px; margin-top: 6px; }
.notes p, .notes li { color: var(--ink); margin: 4px 0; }
.notes ul, .notes ol { padding-left: 18px; margin: 4px 0; }
.notes code { font: 12px ui-monospace, SFMono-Regular, Menlo, monospace; background: var(--bg); padding: 1px 4px;
  border-radius: 4px; }
.hint { color: var(--muted); font-size: 12px; margin: 10px 0 0; }
.grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(420px, 1fr)); gap: 16px; }
.grid[hidden] { display: none; }
.mini { background: var(--surface); border: 1px solid var(--line); border-radius: 12px; padding: 0; overflow: hidden;
  text-align: left; cursor: pointer; color: var(--ink); font: inherit; }
.mini:hover { border-color: var(--accent); }
.mini-frame { aspect-ratio: 16 / 9; position: relative; overflow: hidden; background: var(--stage); }
.mini-frame iframe { position: absolute; left: 0; top: 0; width: 400%; height: 400%; border: 0;
  transform: scale(.25); transform-origin: 0 0; pointer-events: none; }
.mini-cap { display: flex; justify-content: space-between; gap: 8px; padding: 10px 14px; }
.mini-cap span { color: var(--muted); font-size: 12px; }
@media (max-width: 900px) {
  .pane { grid-template-columns: 1fr; }
  .notes { max-height: none; }
  header, nav.tabs, main { padding-left: 16px; padding-right: 16px; }
  .grid { grid-template-columns: 1fr; }
}
</style>
</head>
<body>
<header>
  <h1>AeroOverview — {{COUNT}} design directions</h1>
  <span class="sub">Each plays a ~50 s video walkthrough of the four-finger model (open · scrub · dig in · act · back · tap to go) on your real workspace data. Use the timeline chapters to jump; click inside to take over and try it yourself, ▶ to resume.</span>
  <div class="views" role="group" aria-label="View">
    <button data-view="focus" aria-pressed="true">One at a time</button>
    <button data-view="grid" aria-pressed="false">Compare all</button>
  </div>
</header>
<nav class="tabs" role="tablist">{{TABS}}</nav>
<main>
  <div id="focus">{{PANES}}
    <p class="hint">Switch designs with the tabs, or press [ and ] when focus is outside a mockup.</p>
  </div>
  <div class="grid" id="grid" hidden>{{GRID}}</div>
</main>
<script>
(() => {
  const tabs = [...document.querySelectorAll('.tab')];
  const panes = [...document.querySelectorAll('.pane')];
  const focusView = document.getElementById('focus');
  const gridView = document.getElementById('grid');
  const viewButtons = [...document.querySelectorAll('.views button')];
  let current = 0;
  const send = (frame, action) => { try { frame.contentWindow.postMessage({ aeroDemo: action }, '*'); } catch (e) {} };
  const paneFrames = panes.map(p => p.querySelector('iframe'));
  const miniFrames = [...document.querySelectorAll('.mini iframe')];
  function syncPlayback(view) {
    // Only the visible "videos" play: the selected pane in focus view, every thumbnail in grid view.
    paneFrames.forEach((f, j) => send(f, view === 'focus' && j === current ? 'restart' : 'pause'));
    miniFrames.forEach(f => send(f, view === 'grid' ? 'play' : 'pause'));
  }
  paneFrames.concat(miniFrames).forEach(f => f.addEventListener('load', () => syncPlayback(gridView.hidden ? 'focus' : 'grid')));
  function select(i) {
    current = (i + panes.length) % panes.length;
    tabs.forEach((t, j) => t.setAttribute('aria-selected', String(j === current)));
    panes.forEach((p, j) => { p.hidden = j !== current; });
    setView('focus');
    try { localStorage.setItem('aero-gallery-tab', String(current)); } catch (e) {}
  }
  function setView(v) {
    focusView.hidden = v !== 'focus';
    gridView.hidden = v !== 'grid';
    document.querySelector('nav.tabs').style.display = v === 'grid' ? 'none' : '';
    viewButtons.forEach(b => b.setAttribute('aria-pressed', String(b.dataset.view === v)));
    if (v === 'grid') miniFrames.forEach(f => f.loading = 'eager');
    syncPlayback(v);
  }
  tabs.forEach(t => t.addEventListener('click', () => select(+t.dataset.i)));
  document.querySelectorAll('.mini').forEach(m => m.addEventListener('click', () => select(+m.dataset.i)));
  viewButtons.forEach(b => b.addEventListener('click', () => setView(b.dataset.view)));
  document.addEventListener('keydown', e => {
    if (e.key === '[') select(current - 1);
    if (e.key === ']') select(current + 1);
  });
  let saved = 0;
  try { saved = +(localStorage.getItem('aero-gallery-tab') || 0); } catch (e) {}
  if (panes.length) select(Math.min(saved, panes.length - 1));
})();
</script>
</body>
</html>
"""

if __name__ == "__main__":
    main()
