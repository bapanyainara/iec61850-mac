# PDF build (Kujang-IEC61850-Specification.pdf)

Generates the combined, brand-styled specification from `../PRD.md`, `../SRS.md`, `../SAD.md`, `../UI-UX-SPEC.md`, `../TEST-PLAN.md`.

```bash
python3 build_pdf.py     # → ../Kujang-IEC61850-Specification.pdf (cover + TOC with page numbers + 5 docs + appendix, PDF bookmarks)
./preview.sh             # → preview/p-*.png and contact sheets for visual review
python3 testmm.py in.mmd out.png   # render a single Mermaid diagram for checking
```

Needs: Google Chrome at /usr/bin/google-chrome, Python `playwright`, `markdown`, `beautifulsoup4`, `pypdf`; poppler (`pdftotext`, `pdftoppm`); Pillow for contact sheets.
Not committed to the repository (fetch before building):
- `fonts/` — Inter, Plus Jakarta Sans and JetBrains Mono TTFs (SIL OFL 1.1) from the Kujang brand kit, named `inter-400.ttf`, `inter-400i.ttf`, `inter-500.ttf`, `inter-600.ttf`, `inter-700.ttf`, `jakarta-600.ttf`, `jakarta-700.ttf`, `jakarta-800.ttf`, `mono-400.ttf`, `mono-500.ttf`.
- `vendor/mermaid.min.js` — Mermaid 11 (MIT): `npm i mermaid@11 && cp node_modules/mermaid/dist/mermaid.min.js vendor/`.
Colors in `style.css` are Nara Pastel tokens (light mode).
