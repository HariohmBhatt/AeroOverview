#!/usr/bin/env python3
"""Compact gallery for showing inline in T3 Code (html_render): designs/gallery-t3.html.

Same designs as gallery.html, but each design is stored once, gzip+base64, and decompressed in the browser on demand,
so the page fits the inline-render size limit. Styling uses T3 theme variables (no page background, no banner).
"""
import base64
import gzip
import html
import json

from build_gallery import DESIGNS, HERE, markdown, sync_kit


def main() -> None:
    items = []
    for slug, name, model in DESIGNS:
        page = HERE / f"{slug}.html"
        if not page.exists():
            continue
        notes = HERE / f"{slug}.md"
        src = sync_kit(page.read_text(encoding="utf-8"), slug)
        items.append({
            "slug": slug, "name": name, "model": model,
            "video": "DemoKit" in src,
            "notes": markdown(notes.read_text(encoding="utf-8")) if notes.exists() else "",
            "gz": base64.b64encode(gzip.compress(src.encode("utf-8"), 9)).decode("ascii"),
        })
    data = json.dumps(items).replace("</", "<\\/")
    out = TEMPLATE.replace("{{DATA}}", data)
    (HERE / "gallery-t3.html").write_text(out, encoding="utf-8")
    print(f"wrote gallery-t3.html: {len(out) / 1024:.0f} KB, {len(items)} designs")


TEMPLATE = r"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>AeroOverview Directions</title>
<style>
* { box-sizing: border-box; }
body { margin: 0; font-family: var(--font-sans); color: var(--foreground); }
.bar { display: flex; align-items: center; gap: 8px; flex-wrap: wrap; margin-bottom: 10px; }
.seg { display: inline-flex; gap: 2px; padding: 2px; border: 1px solid var(--border); border-radius: var(--radius); }
.seg button { border: 0; background: none; color: var(--muted-foreground); font: inherit; font-size: 12px; padding: 4px 10px;
  border-radius: calc(var(--radius) - 2px); cursor: pointer; }
.seg button[aria-pressed="true"] { background: var(--secondary); color: var(--secondary-foreground); font-weight: 600; }
.count { font-size: 12px; color: var(--muted-foreground); margin-left: auto; }
.tabs { display: flex; flex-wrap: wrap; gap: 6px; margin-bottom: 10px; }
.tab { display: inline-flex; align-items: baseline; gap: 6px; border: 1px solid var(--border); background: none;
  color: var(--foreground); font: inherit; font-size: 13px; padding: 5px 10px; border-radius: var(--radius); cursor: pointer; }
.tab small { color: var(--muted-foreground); font-size: 11px; }
.tab .n { font-size: 11px; color: var(--muted-foreground); font-variant-numeric: tabular-nums; }
.tab[aria-selected="true"] { border-color: var(--primary); box-shadow: inset 0 0 0 1px var(--primary); }
.tab[aria-selected="true"] .n { color: var(--primary); font-weight: 700; }
.stage { position: relative; width: 100%; aspect-ratio: 16 / 9; border-radius: var(--radius); overflow: hidden;
  border: 1px solid var(--border); background: #0b0c10; }
.stage iframe { position: absolute; inset: 0; width: 100%; height: 100%; border: 0; }
.loading { position: absolute; inset: 0; display: grid; place-items: center; color: #9a9aa3; font-size: 13px; }
.meta { display: flex; gap: 8px; align-items: baseline; flex-wrap: wrap; margin: 10px 0 6px; }
.meta b { font-size: 15px; }
.meta span { color: var(--muted-foreground); font-size: 12px; }
.meta .pill { font-size: 11px; padding: 1px 7px; border-radius: 999px; background: var(--accent-surface, var(--secondary));
  color: var(--accent-foreground, var(--foreground)); }
details.notes { border: 1px solid var(--border); border-radius: var(--radius); background: var(--card); color: var(--card-foreground); }
details.notes summary { cursor: pointer; padding: 10px 16px; font-size: 13px; font-weight: 600; }
details.notes .body { padding: 0 16px 14px; max-height: 300px; overflow: auto; font-size: 13px; line-height: 1.5; }
.body h2, .body h3, .body h4, .body h5 { font-size: 13px; margin: 12px 0 4px; }
.body p, .body li { margin: 3px 0; }
.body ul, .body ol { padding-left: 18px; margin: 4px 0; }
.body code { font-family: var(--font-mono); font-size: 12px; background: var(--code-background); padding: 0 4px; border-radius: 4px; }
.hint { font-size: 12px; color: var(--muted-foreground); margin: 8px 0 0; }
.grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(320px, 1fr)); gap: 10px; }
.cell { border: 1px solid var(--border); border-radius: var(--radius); overflow: hidden; background: none; padding: 0;
  text-align: left; color: var(--foreground); font: inherit; cursor: pointer; }
.cell:hover { border-color: var(--primary); }
.cell .mini { position: relative; aspect-ratio: 16 / 9; overflow: hidden; background: #0b0c10; }
.cell .mini iframe { position: absolute; left: 0; top: 0; width: 300%; height: 300%; border: 0; transform: scale(calc(1 / 3));
  transform-origin: 0 0; pointer-events: none; }
.cell .cap { display: flex; justify-content: space-between; gap: 6px; padding: 7px 10px; font-size: 12px; }
.cell .cap span { color: var(--muted-foreground); }
[hidden] { display: none !important; }
</style>
</head>
<body>
<div class="bar">
  <div class="seg" role="group" aria-label="View">
    <button data-view="one" aria-pressed="true">One at a time</button>
    <button data-view="all" aria-pressed="false">Compare all</button>
  </div>
  <span class="count" id="count"></span>
</div>
<div id="one">
  <div class="tabs" id="tabs" role="tablist"></div>
  <div class="stage" id="stage"><div class="loading">Loading…</div></div>
  <div class="meta" id="meta"></div>
  <details class="notes" id="notes"><summary>Design notes — concept, pros &amp; cons, native cost</summary><div class="body" id="notesBody"></div></details>
  <p class="hint">Each mockup plays a ~50 s walkthrough of the four-finger model: swipe up to open → swipe ← → to scrub workspaces →
  swipe up again to dig into a workspace's windows &amp; app actions → send a window → swipe down to back out → four-finger tap to go → peek &amp; cancel.
  Click the timeline chapters to jump. Click inside to take over and try it yourself; ▶ resumes.</p>
</div>
<div id="all" hidden><div class="grid" id="grid"></div></div>
<script>
(() => {
  const DESIGNS = {{DATA}};
  const cache = new Map();
  async function source(d) {
    if (cache.has(d.slug)) return cache.get(d.slug);
    const bytes = Uint8Array.from(atob(d.gz), c => c.charCodeAt(0));
    const stream = new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'));
    const text = await new Response(stream).text();
    cache.set(d.slug, text);
    return text;
  }
  const $ = id => document.getElementById(id);
  const stage = $('stage'), tabs = $('tabs');
  $('count').textContent = DESIGNS.length + ' directions · ' + DESIGNS.filter(d => d.video).length + ' with video walkthroughs';
  let current = 0;
  current = Math.min(1, DESIGNS.length - 1); // open on the first video walkthrough
  try { const saved = localStorage.getItem('aero-t3-tab'); if (saved !== null) current = Math.min(+saved, DESIGNS.length - 1); } catch (e) {}

  DESIGNS.forEach((d, i) => {
    const b = document.createElement('button');
    b.className = 'tab'; b.setAttribute('role', 'tab');
    b.innerHTML = `<span class="n">${i + 1}</span><span></span><small></small>`;
    b.children[1].textContent = d.name; b.children[2].textContent = d.model.split(' · ')[0];
    b.addEventListener('click', () => select(i));
    tabs.appendChild(b);
  });

  async function select(i) {
    current = i;
    try { localStorage.setItem('aero-t3-tab', String(i)); } catch (e) {}
    [...tabs.children].forEach((t, j) => t.setAttribute('aria-selected', String(j === i)));
    const d = DESIGNS[i];
    $('meta').innerHTML = '';
    const name = document.createElement('b'); name.textContent = d.name;
    const by = document.createElement('span'); by.textContent = d.model;
    const pill = document.createElement('span'); pill.className = 'pill'; pill.textContent = d.video ? 'video walkthrough' : 'interactive lab';
    $('meta').append(name, by, pill);
    $('notesBody').innerHTML = d.notes || '<p>No notes.</p>';
    stage.innerHTML = '<div class="loading">Loading…</div>';
    const html = await source(d);
    if (current !== i) return;
    const f = document.createElement('iframe');
    f.title = d.name; f.srcdoc = html;
    stage.innerHTML = ''; stage.appendChild(f);
  }

  let gridBuilt = false;
  async function buildGrid() {
    if (gridBuilt) return; gridBuilt = true;
    for (const [i, d] of DESIGNS.entries()) {
      const cell = document.createElement('button'); cell.className = 'cell';
      cell.innerHTML = `<div class="mini"></div><div class="cap"><b></b><span></span></div>`;
      cell.querySelector('b').textContent = `${i + 1}. ${d.name}`;
      cell.querySelector('span').textContent = d.model.split(' · ')[0];
      cell.addEventListener('click', () => { setView('one'); select(i); });
      $('grid').appendChild(cell);
      const f = document.createElement('iframe'); f.tabIndex = -1; f.title = d.name;
      f.srcdoc = await source(d);
      cell.querySelector('.mini').appendChild(f);
    }
  }
  function setView(v) {
    $('one').hidden = v !== 'one'; $('all').hidden = v !== 'all';
    document.querySelectorAll('.seg button').forEach(b => b.setAttribute('aria-pressed', String(b.dataset.view === v)));
    const pane = stage.querySelector('iframe');
    if (v === 'all') { if (pane) pane.remove(); stage.innerHTML = '<div class="loading">Paused</div>'; buildGrid(); }
    else {
      document.querySelectorAll('#grid iframe').forEach(f => f.contentWindow && f.contentWindow.postMessage({ aeroDemo: 'pause' }, '*'));
      if (!stage.querySelector('iframe')) select(current);
    }
    if (v === 'all') document.querySelectorAll('#grid iframe').forEach(f => f.contentWindow && f.contentWindow.postMessage({ aeroDemo: 'play' }, '*'));
  }
  document.querySelectorAll('.seg button').forEach(b => b.addEventListener('click', () => setView(b.dataset.view)));
  select(current);
})();
</script>
</body>
</html>
"""

if __name__ == "__main__":
    main()
