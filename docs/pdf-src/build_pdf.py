#!/usr/bin/env python3
"""Build Kujang-IEC61850-Specification.pdf from PRD/SRS/SAD/UI-UX-SPEC/TEST-PLAN markdown.
Usage: python3 build_pdf.py   (needs playwright + google-chrome, markdown, bs4, pypdf, pdftotext)"""
import asyncio, html, re, subprocess, json, os, sys
from pathlib import Path
import markdown
from bs4 import BeautifulSoup
from playwright.async_api import async_playwright
from pypdf import PdfReader, PdfWriter

HERE = Path(__file__).resolve().parent
DOCS = HERE.parent
OUT = DOCS / "Kujang-IEC61850-Specification.pdf"
TMP = HERE / "tmp"; TMP.mkdir(exist_ok=True)
SOURCES = [("01", "PRD.md", "Product Requirements"), ("02", "SRS.md", "Software Requirements Specification"),
           ("03", "SAD.md", "Software Architecture"), ("04", "UI-UX-SPEC.md", "UI / UX Specification"),
           ("05", "TEST-PLAN.md", "Test Plan")]
DATE = "30 November 2026"

def md_to_html(text, docnum, doclabel):
    blocks = []
    def grab(m):
        blocks.append(m.group(1)); return f"\n\nMERMAIDBLOCK{len(blocks)-1}\n\n"
    text = re.sub(r"```mermaid\n(.*?)```", grab, text, flags=re.S)
    # python-markdown needs a blank line before a list (GitHub does not)
    out, fence = [], False
    for ln in text.split("\n"):
        if ln.startswith("```"): fence = not fence
        if (not fence and re.match(r"^(\s*)([-*]|\d+\.) ", ln) and out and out[-1].strip()
                and not re.match(r"^\s*([-*]|\d+\.) ", out[-1]) and not out[-1].startswith("|")
                and not out[-1].startswith("  ")):
            out.append("")
        out.append(ln)
    text = "\n".join(out)
    h = markdown.markdown(text, extensions=["tables", "fenced_code", "sane_lists", "attr_list"])
    for i, b in enumerate(blocks):
        cls = "mermaid-wrap tall" if ("stateDiagram" in b or "sequenceDiagram" in b) else "mermaid-wrap"
        h = h.replace(f"<p>MERMAIDBLOCK{i}</p>", f'<div class="{cls}"><pre class="mermaid">{html.escape(b)}</pre></div>')
    soup = BeautifulSoup(h, "html.parser")
    # metadata tables (empty header)
    for t in soup.find_all("table"):
        ths = t.find_all("th")
        if ths and all(not th.get_text(strip=True) for th in ths):
            t["class"] = t.get("class", []) + ["meta"]
    # executive summary cards
    for p in soup.find_all("p"):
        s = p.find("strong")
        if s and p.contents and p.contents[0] == s:
            lab = s.get_text(strip=True)
            if lab.startswith("English"): p["class"] = ["sum", "sum-en"]; s.string = "English"
            elif lab.startswith("Bahasa Indonesia"): p["class"] = ["sum", "sum-id"]; s.string = "Bahasa Indonesia"
            elif lab.startswith("Ringkasan"): p["class"] = ["sum", "sum-id"]
    # keep short ID cells on one line
    for tr in soup.find_all("tr"):
        c = tr.find(["td", "th"])
        if c is not None and len(c.get_text(strip=True)) <= 12:
            c["class"] = c.get("class", []) + ["nowrap"]
    # IDs like NFR-REL-01 / TC-GOOSE-04 never break at hyphens
    from bs4 import NavigableString
    idre = re.compile(r"\b((?:NFR|FR|TC|US|OQ|ADR|F|C|P|G|NG)-[A-Z0-9]+(?:-[A-Z0-9]+)?)\b")
    for td in soup.find_all(["td", "li", "p"]):
        for t in list(td.find_all(string=True)):
            if t.parent.name in ("code", "span") or not idre.search(t):
                continue
            frag = BeautifulSoup(idre.sub(lambda m: f'<span class="rid">{m.group(1)}</span>', html.escape(str(t))), "html.parser")
            t.replace_with(frag)
    # open-question chips
    for s in soup.find_all("strong"):
        if re.fullmatch(r"\[OQ[^\]]*\]", s.get_text(strip=True)):
            s.name = "span"; s["class"] = ["oq"]
            texts = [t for t in s.find_all(string=True)]
            texts[0].replace_with(texts[0].lstrip("["))
            texts = [t for t in s.find_all(string=True)]
            texts[-1].replace_with(texts[-1].rstrip("]"))
    # checkbox list items
    for li in soup.find_all("li"):
        if li.contents and isinstance(li.contents[0], str) and li.contents[0].startswith("[ ] "):
            li.contents[0].replace_with("☐ " + li.contents[0][4:])
    # opener
    h1 = soup.find("h1")
    title = h1.get_text()
    short = title.split("—")[-1].strip()
    opener = BeautifulSoup(f'<div class="doc-opener"><div><div class="eyebrow">Document {docnum} · Kujang IEC 61850</div>'
                           f'<h1 id="doc{docnum}">{html.escape(short)}</h1></div><div class="doc-num">{docnum}</div></div>', "html.parser")
    h1.replace_with(opener)
    # ids for h2
    for k, h2 in enumerate(soup.find_all("h2")):
        h2["id"] = f"d{docnum}s{k}"
    # first hr after meta table is redundant visually -> keep
    return str(soup), short, [h2.get_text() for h2 in soup.find_all("h2")]

def page_html(body):
    return f"""<!doctype html><html lang="en"><head><meta charset="utf-8">
<link rel="stylesheet" href="{HERE}/style.css"><script src="{HERE}/vendor/mermaid.min.js"></script></head>
<body>{body}
<script>
mermaid.initialize({{startOnLoad:false, securityLevel:'loose', theme:'base',
 flowchart:{{useMaxWidth:true, htmlLabels:true, curve:'basis'}}, sequence:{{useMaxWidth:true, mirrorActors:false, messageFontSize:15, actorFontSize:14, noteFontSize:14, actorMargin:30}},
 gantt:{{useMaxWidth:true, barHeight:16, fontSize:11}},
 themeVariables:{{fontFamily:'Inter K, Inter, sans-serif', fontSize:'13px',
  primaryColor:'#EDE3FB', primaryBorderColor:'#6F58B8', primaryTextColor:'#2A2438',
  secondaryColor:'#D5EAF8', tertiaryColor:'#F7F3FB', lineColor:'#524C62', textColor:'#2A2438',
  clusterBkg:'#F7F3FB', clusterBorder:'#D0C8DC', edgeLabelBackground:'#FFFBFE',
  actorBkg:'#EDE3FB', actorBorder:'#6F58B8', actorTextColor:'#2A2438', signalColor:'#524C62', signalTextColor:'#2A2438',
  noteBkgColor:'#FBEFC2', noteBorderColor:'#8A6A10', noteTextColor:'#6A5208', activationBkgColor:'#D5EAF8',
  labelBoxBkgColor:'#EDE3FB', labelBoxBorderColor:'#6F58B8',
  taskBkgColor:'#B8A6EC', taskBorderColor:'#6F58B8', activeTaskBkgColor:'#6F58B8', sectionBkgColor:'#F7F3FB',
  sectionBkgColor2:'#EDE3FB', altSectionBkgColor:'#FFFBFE', gridColor:'#E6E0EE', taskTextColor:'#2A2438', taskTextOutsideColor:'#2A2438',
  todayLineColor:'#C02832'}} }});
window.__done=false;
document.fonts.ready.then(()=>mermaid.run({{querySelector:'pre.mermaid'}})).then(()=>{{window.__done=true}}).catch(e=>{{window.__err=String(e);window.__done=true}});
</script></body></html>"""

def toc_html(docs, pages):
    out = ['<section class="toc"><div class="doc-opener"><div><div class="eyebrow">Contents · Daftar isi</div><h1>Contents</h1></div></div>']
    for (num, _, _), (short, secs) in zip(SOURCES, docs):
        p = pages.get(f"doc{num}", "")
        out.append(f'<div class="toc-doc"><span class="n">{num}</span><span class="t">{html.escape(short)}</span><span class="p">{p}</span></div>')
        for k, s in enumerate(secs):
            out.append(f'<div class="toc-sec"><span class="t">{html.escape(s)}</span><span class="p">{pages.get(f"d{num}s{k}", "")}</span></div>')
    out.append(f'<div class="toc-doc" style="margin-top:14pt"><span class="n">A</span><span class="t">About this document · Tentang dokumen ini</span><span class="p">{pages.get("about","")}</span></div>')
    out.append("</section>")
    return "\n".join(out)

ABOUT = f"""<section class="doc" id="about"><div class="doc-opener"><div><div class="eyebrow">Appendix A</div>
<h1 id="aboutH">About this document</h1></div><div class="doc-num">A</div></div>
<p class="sum sum-en"><strong>English</strong>This specification bundles the PRD, SRS, SAD, UI/UX specification and test plan for Kujang IEC 61850 v0.2-draft (updated 30 November 2026 with owner decisions on distribution, signing, simulator scope and platform). The Markdown sources in the repository's <code>docs/</code> folder are authoritative; this PDF is generated from them. Items marked <span class="oq">OQ-n</span> are open questions awaiting a decision; resolved ones are marked “Resolved” with the decision date.</p>
<p class="sum sum-id"><strong>Bahasa Indonesia</strong>Spesifikasi ini menggabungkan PRD, SRS, SAD, spesifikasi UI/UX, dan rencana uji Kujang IEC 61850 v0.2-draft (diperbarui 30 November 2026 dengan keputusan pemilik terkait distribusi, penandatanganan, cakupan simulator, dan platform). Sumber Markdown di folder <code>docs/</code> pada repositori adalah acuan utama; PDF ini dibangkitkan dari sumber tersebut. Butir bertanda <span class="oq">OQ-n</span> adalah pertanyaan terbuka yang menunggu keputusan; yang sudah diputuskan ditandai “Resolved” beserta tanggalnya.</p>
<div class="about-grid">
<div class="card"><h4>Product</h4><p>Kujang IEC 61850 · repository <code>bapanyainara/iec61850-mac</code><br>Native macOS (SwiftUI, macOS 14+, universal) IEC 61850 client and GOOSE/SV monitor (IED simulator planned for a future release). Bundle ID <code>org.kujang.iec61850</code>; MVP ships as an ad-hoc-signed DMG on GitHub Releases; Mac App Store is the long-term target.</p></div>
<div class="card"><h4>Author</h4><p>Alli Nur Magribi — Industrial IoT Engineer<br>GitHub <code>bapanyainara</code> · kujang.org</p></div>
<div class="card"><h4>License</h4><p>Kujang IEC 61850: GPL-3.0-or-later.<br>Built on libiec61850 © MZ Automation GmbH, used under GPLv3 (also available under a commercial licence). Not affiliated with or endorsed by MZ Automation.</p></div>
<div class="card"><h4>Design</h4><p>Nara Pastel v1.0.0 tokens · Kujang Brand Guide v1.0<br>Typefaces: Plus Jakarta Sans, Inter, JetBrains Mono (SIL OFL 1.1). Diagrams: Mermaid.</p></div>
</div>
<h3>Protocol &amp; status colour legend</h3>
<div class="legend">
<span class="chip" style="background:#D2E8F8;color:#1A5278"><i style="background:#2C6FA0"></i>MMS</span>
<span class="chip" style="background:#FFE0D2;color:#8A3416"><i style="background:#C05228"></i>GOOSE</span>
<span class="chip" style="background:#CFF0EA;color:#146058"><i style="background:#1A7A70"></i>Sampled Values</span>
<span class="chip" style="background:#F8EBB8;color:#6A5208"><i style="background:#8A6A10"></i>Report</span>
<span class="chip" style="background:#D2F2E0;color:#145C3A"><i style="background:#187A4C"></i>Online · Good</span>
<span class="chip" style="background:#FBEBB8;color:#6A5200"><i style="background:#8A6A08"></i>Warning</span>
<span class="chip" style="background:#F8D4D6;color:#8A1820"><i style="background:#C02832"></i>Alarm</span>
<span class="chip" style="background:#E6E2EE;color:#3E3A4C"><i style="background:#5A5468"></i>Offline · Stale</span>
<span class="chip" style="background:#E8D6F4;color:#5C2878"><i style="background:#7A3A9A"></i>Invalid</span>
</div>
<h3>Visual reference — Nara Pastel &amp; IEC 61850 browser mock</h3>
<img class="figure" style="width:92%;display:block;margin:0 auto" src="{DOCS}/assets/palette-preview.png">
<div class="figcap">palette-preview.png — shared theme swatches and the IEC 61850 Browser mock in light and dark mode.</div>
<h3>Sources consulted</h3>
<p>libiec61850 v1.6.2.x README, CHANGELOG and public API headers (github.com/mz-automation/libiec61850, libiec61850.com); OMICRON IEDScout product page; IEDExplorer project page (SourceForge); OpenSCD (openscd.org); Wireshark User’s Guide §2.5 (ChmodBPF on macOS). Generated {DATE}.</p>
</section>"""

COVER = f"""<!doctype html><html><head><meta charset="utf-8"><link rel="stylesheet" href="{HERE}/style.css">
<style>
@page{{size:A4;margin:0}} body{{margin:0}}
.cover{{width:210mm;height:297mm;position:relative;overflow:hidden;
 background:linear-gradient(150deg,#F4EEFB 0%,#EDE3FB 30%,#DCE9F8 66%,#D5F3E6 100%)}}
.rings{{position:absolute;right:-60mm;top:2mm;width:250mm;height:250mm}}
.blade{{position:absolute;right:14mm;top:70mm;width:118mm;opacity:.96}}
.top{{position:absolute;left:20mm;top:20mm;right:20mm;display:flex;justify-content:space-between;align-items:center}}
.top img{{height:15mm}}
.tag{{font-family:"Jakarta K";font-weight:700;font-size:7.5pt;letter-spacing:.2em;color:#6F58B8;text-transform:uppercase}}
.main{{position:absolute;left:20mm;top:96mm;width:112mm}}
.icon{{width:30mm;height:30mm;border-radius:7mm;box-shadow:0 6mm 14mm rgba(42,36,56,.16)}}
.main h1{{font-size:38pt;line-height:1.02;letter-spacing:-.03em;margin:9mm 0 3mm}}
.sub{{font-family:"Jakarta K";font-weight:600;font-size:14pt;color:#4A3680;line-height:1.3}}
.id{{font-style:italic;color:#524C62;font-size:10pt;margin-top:3mm}}
.docs{{position:absolute;left:20mm;bottom:44mm;display:flex;gap:2.4mm;flex-wrap:wrap;width:170mm}}
.docs span{{background:rgba(255,251,254,.78);border:1px solid #D0C8DC;border-radius:99pt;padding:1.6mm 4mm;font-size:8.4pt;font-weight:600;color:#4A3680}}
.docs b{{color:#6F58B8;margin-right:1.5mm}}
.foot{{position:absolute;left:20mm;right:20mm;bottom:18mm;display:flex;justify-content:space-between;font-size:8.2pt;color:#524C62;
 border-top:1px solid rgba(111,88,184,.3);padding-top:4mm}}
.foot b{{color:#2A2438}}
</style></head><body><div class="cover">
<svg class="rings" viewBox="0 0 500 500"><g fill="none" stroke="#6F58B8" stroke-opacity=".13" stroke-width="1.4">
<circle cx="250" cy="250" r="60"/><circle cx="250" cy="250" r="105"/><circle cx="250" cy="250" r="150"/><circle cx="250" cy="250" r="195"/><circle cx="250" cy="250" r="240"/></g></svg>
<img class="blade" src="{DOCS}/assets/kujang-symbol.svg">
<div class="top"><img src="{DOCS}/assets/kujang-horizontal.png"><div class="tag">Specification · Spesifikasi · v0.2 draft</div></div>
<div class="main"><img class="icon" src="{DOCS}/assets/iec61850-mac-appicon.png">
<h1>Kujang<br>IEC 61850</h1>
<div class="sub">Product &amp; engineering specification for a native, open-source IEC 61850 workbench on macOS</div>
<div class="id">Spesifikasi produk &amp; rekayasa — klien MMS, GOOSE, Sampled Values &amp; SCL untuk macOS</div></div>
<div class="docs"><span><b>01</b>PRD</span><span><b>02</b>SRS</span><span><b>03</b>Architecture</span><span><b>04</b>UI / UX</span><span><b>05</b>Test plan</span></div>
<div class="foot"><div><b>Alli Nur Magribi</b> · Industrial IoT Engineer · github.com/bapanyainara</div><div>kujang.org · GPL-3.0 · {DATE}</div></div>
</div></body></html>"""

HEADER = """<div style="width:100%;font-family:Inter,sans-serif;font-size:7pt;color:#6A6478;padding:0 16mm;display:flex;justify-content:space-between;-webkit-print-color-adjust:exact">
<span><b style="color:#6F58B8">Kujang</b> IEC 61850 · Specification v0.2 draft</span><span>github.com/bapanyainara/iec61850-mac</span></div>"""
FOOTER = """<div style="width:100%;font-family:Inter,sans-serif;font-size:7pt;color:#6A6478;padding:0 16mm;display:flex;justify-content:space-between">
<span>GPL-3.0 · built on libiec61850 by MZ Automation</span><span>kujang.org · <span class="pageNumber"></span> / <span class="totalPages"></span></span></div>"""

async def render(pw_browser, html_text, path, header=True):
    f = TMP / (path.stem + ".html"); f.write_text(html_text, encoding="utf-8")
    pg = await pw_browser.new_page()
    await pg.goto(f.as_uri()); await pg.wait_for_function("window.__done === true || !window.mermaid", timeout=60000)
    err = await pg.evaluate("window.__err || null")
    if err: print("MERMAID ERROR:", err, file=sys.stderr)
    await pg.wait_for_timeout(400)
    kw = dict(path=str(path), format="A4", print_background=True, prefer_css_page_size=True)
    if header: kw.update(display_header_footer=True, header_template=HEADER, footer_template=FOOTER)
    await pg.pdf(**kw); await pg.close()

def find_pages(pdf, targets):
    """targets: {key: heading text}; returns {key: page number (1-based)} by searching pdftotext output."""
    n = len(PdfReader(str(pdf)).pages); res = {}
    texts = []
    for i in range(1, n + 1):
        t = subprocess.run(["pdftotext", "-f", str(i), "-l", str(i), str(pdf), "-"], capture_output=True, text=True).stdout
        texts.append(re.sub(r"\s+", " ", t))
    norm = lambda s: re.sub(r"\s+", " ", s).strip()
    start = 2  # skip TOC page(s)
    for key, head in targets.items():
        h = norm(head)[:48]
        for i in range(start, n):
            if h in texts[i]:
                res[key] = i + 1; start = i; break
    return res

async def main():
    docs, bodies = [], []
    for num, fn, label in SOURCES:
        body, short, secs = md_to_html((DOCS / fn).read_text(encoding="utf-8"), num, label)
        docs.append((short, secs)); bodies.append(f'<section class="doc">{body}</section>')
    targets = {}
    for (num, _, _), (short, secs) in zip(SOURCES, docs):
        targets[f"doc{num}"] = f"Document {num} · Kujang IEC 61850".upper() if False else short
        for k, s in enumerate(secs): targets[f"d{num}s{k}"] = s
    targets["about"] = "About this document"
    async with async_playwright() as p:
        b = await p.chromium.launch(executable_path="/usr/bin/google-chrome")
        pages = {}
        for it in range(2):
            body = toc_html(docs, pages) + "".join(bodies) + ABOUT
            await render(b, page_html(body), TMP / "body.pdf")
            pages = find_pages(TMP / "body.pdf", targets)
        await render(b, COVER, TMP / "cover.pdf", header=False)
        await b.close()
    missing = [k for k in targets if k not in pages]
    if missing: print("TOC entries not located:", missing, file=sys.stderr)
    w = PdfWriter()
    for src in (TMP / "cover.pdf", TMP / "body.pdf"):
        for pg in PdfReader(str(src)).pages: w.add_page(pg)
    # outline (body page n -> pdf index n, cover = index 0)
    for (num, _, _), (short, secs) in zip(SOURCES, docs):
        if f"doc{num}" in pages:
            parent = w.add_outline_item(title=f"{num} {short}", page_number=pages[f"doc{num}"])
            for k, s in enumerate(secs):
                if f"d{num}s{k}" in pages: w.add_outline_item(title=s, page_number=pages[f"d{num}s{k}"], parent=parent)
    if "about" in pages: w.add_outline_item(title="A About this document", page_number=pages["about"])
    w.set_page_label(0, 0, prefix="Cover")
    w.set_page_label(1, len(w.pages) - 1, style="/D", start=1)
    w.add_metadata({"/Title": "Kujang IEC 61850 — Product & Engineering Specification", "/Author": "Alli Nur Magribi",
                    "/Subject": "PRD, SRS, SAD, UI/UX spec and test plan", "/Keywords": "IEC 61850, libiec61850, macOS, SwiftUI, GOOSE, MMS, Sampled Values, SCL"})
    with open(OUT, "wb") as fh: w.write(fh)
    print("wrote", OUT, "pages:", len(w.pages), "toc:", json.dumps({k: pages[k] for k in list(pages)[:6]}))

if __name__ == "__main__":
    asyncio.run(main())
