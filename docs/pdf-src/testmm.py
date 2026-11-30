"""Render one mermaid file to PNG for quick review: python3 testmm.py in.mmd out.png"""
import asyncio, sys, html
from pathlib import Path
from playwright.async_api import async_playwright
import build_pdf as B
async def main():
    src = Path(sys.argv[1]).read_text()
    body = f'<div style="width:178mm;padding:4mm"><div class="mermaid-wrap"><pre class="mermaid">{html.escape(src)}</pre></div></div>'
    f = B.TMP / "mm.html"; f.write_text(B.page_html(body))
    async with async_playwright() as p:
        b = await p.chromium.launch(executable_path="/usr/bin/google-chrome")
        pg = await b.new_page(viewport={"width": 760, "height": 1000}, device_scale_factor=1.5)
        await pg.goto(f.as_uri()); await pg.wait_for_function("window.__done===true")
        print("err:", await pg.evaluate("window.__err||null"))
        el = await pg.query_selector(".mermaid-wrap"); await el.screenshot(path=sys.argv[2]); await b.close()
asyncio.run(main())
