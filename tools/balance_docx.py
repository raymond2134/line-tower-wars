#!/usr/bin/env python3
"""由 docs/balance_table.md 產生可標改嘅 Word 屬性表（.docx）。

每張表最右邊自動加一欄「改動」；只用 Python 標準庫（zipfile 手砌 OOXML）。

用法：
    python3 tools/balance_docx.py
    python3 tools/balance_docx.py --in docs/balance_table.md --out docs/balance_table.docx
"""

from __future__ import annotations

import argparse
import re
import zipfile
from datetime import date
from pathlib import Path
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_IN = ROOT / "docs" / "balance_table.md"
DEFAULT_OUT = ROOT / "docs" / "balance_table.docx"

# A4 橫向（twips）；左右邊界各 600，可用寬度 15638。
PAGE_W = 16838
PAGE_H = 11906
MARGIN_LR = 600
TABLE_W = PAGE_W - 2 * MARGIN_LR

FONT_ASCII = "Calibri"
FONT_EAST_ASIA = "微軟正黑體"
COLOR_HEADER = "1F4E79"
COLOR_HEADER_EDIT = "9C6500"
COLOR_EDIT_CELL = "FFF9E6"
COLOR_ALT_ROW = "F4F7FB"
COLOR_BORDER = "9DB2CE"
COLOR_TEXT = "1F2937"
COLOR_MUTED = "5B6573"

# 每張表嘅欄寬（跟表頭文字對應；最後自動加「改動」欄）。
# key 係表頭第一格；values 係原本欄嘅 twips 寬度（唔包「改動」）。
COLUMN_WIDTHS = {
    "#|id|名稱|階|費用|HP|傷害|間隔(s)|射程(格)|對空|特性／備註": [
        400, 1150, 700, 480, 560, 620, 620, 680, 700, 560, 6100,
    ],
    "Lv|傷害|HP|射程|升級費（× 造價）|備註": [
        560, 1000, 1000, 1000, 1700, 7300,
    ],
    "塔|Lv3|Lv5": [1300, 5900, 5900],
    "#|id|名稱|階|單隻×數量=總價|收入+|HP|護甲|速度(格/秒)|漏怪|賞金|特性／備註": [
        440, 1300, 850, 560, 1320, 560, 740, 560, 740, 560, 740, 4400,
    ],
    "Lv|HP|護甲|速度|升級費（× 卡牌總價）|備註": [
        560, 1000, 1000, 1000, 1800, 7200,
    ],
    "怪獸|Lv3|Lv5": [1300, 5900, 5900],
}

# 每張表嘅內文字號（half-points）；闊表細少少。
FONT_SIZES = {
    "#|id|名稱|階|單隻×數量=總價|收入+|HP|護甲|速度(格/秒)|漏怪|賞金|特性／備註": 15,
    "Lv|HP|護甲|速度|升級費（× 卡牌總價）|備註": 18,
}

DEFAULT_FONT_SIZE = 17
EDIT_COL_W = 2868  # 改動欄；如果原本欄太闊會按比例縮返啱總寬


def clean_text(text: str) -> str:
    """移除 Markdown 標記，留返 Word 睇得明嘅文字。"""
    text = text.strip()
    text = text.replace("**", "")
    text = text.replace("`", "")
    text = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", text)
    return text


def rpr(size: int, bold: bool = False, italic: bool = False,
        color: str = COLOR_TEXT) -> str:
    parts = [
        f'<w:rFonts w:ascii="{FONT_ASCII}" w:hAnsi="{FONT_ASCII}" '
        f'w:eastAsia="{FONT_EAST_ASIA}" w:cs="{FONT_ASCII}"/>',
    ]
    if bold:
        parts.append("<w:b/><w:bCs/>")
    if italic:
        parts.append("<w:i/><w:iCs/>")
    parts.append(f'<w:color w:val="{color}"/>')
    parts.append(f'<w:sz w:val="{size}"/><w:szCs w:val="{size}"/>')
    return "<w:rPr>" + "".join(parts) + "</w:rPr>"


def run(text: str, size: int, bold: bool = False, italic: bool = False,
        color: str = COLOR_TEXT) -> str:
    return (
        f"<w:r>{rpr(size, bold, italic, color)}"
        f'<w:t xml:space="preserve">{escape(text)}</w:t></w:r>'
    )


def para(text: str = "", size: int = 20, bold: bool = False,
         italic: bool = False, color: str = COLOR_TEXT,
         before: int = 0, after: int = 100, align: str = "",
         indent_left: int = 0, hanging: int = 0,
         keep_next: bool = False, line: int = 276) -> str:
    ppr = []
    if keep_next:
        ppr.append("<w:keepNext/>")
    ppr.append(f'<w:spacing w:before="{before}" w:after="{after}" '
               f'w:line="{line}" w:lineRule="auto"/>')
    if align:
        ppr.append(f'<w:jc w:val="{align}"/>')
    if indent_left or hanging:
        ppr.append(f'<w:ind w:left="{indent_left}" w:hanging="{hanging}"/>')
    body = run(text, size, bold, italic, color) if text != "" else ""
    return "<w:p><w:pPr>" + "".join(ppr) + "</w:pPr>" + body + "</w:p>"


def page_break() -> str:
    return '<w:p><w:r><w:br w:type="page"/></w:r></w:p>'


def cell(text: str, width: int, size: int, *, header: bool = False,
         edit_col: bool = False, fill: str = "", bold: bool = False) -> str:
    shading = fill
    if header:
        shading = COLOR_HEADER_EDIT if edit_col else COLOR_HEADER
        color = "FFFFFF"
        bold = True
    else:
        color = COLOR_TEXT
        if edit_col and not shading:
            shading = COLOR_EDIT_CELL
    tcpr = [
        f'<w:tcW w:w="{width}" w:type="dxa"/>',
        f'<w:shd w:val="clear" w:color="auto" w:fill="{shading or "FFFFFF"}"/>',
        '<w:vAlign w:val="center"/>',
    ]
    if edit_col or header:
        tcpr.append('<w:tcMar>'
                    '<w:top w:w="40" w:type="dxa"/>'
                    '<w:left w:w="70" w:type="dxa"/>'
                    '<w:bottom w:w="40" w:type="dxa"/>'
                    '<w:right w:w="70" w:type="dxa"/>'
                    '</w:tcMar>')
    ppr = (f'<w:pPr><w:spacing w:before="0" w:after="0" '
           f'w:line="240" w:lineRule="auto"/></w:pPr>')
    body = run(text, size, bold=bold, color=color) if text != "" else ""
    return ("<w:tc><w:tcPr>" + "".join(tcpr) + "</w:tcPr>"
            "<w:p>" + ppr + body + "</w:p></w:tc>")


def table(header: list[str], rows: list[list[str]], widths: list[int],
          font_size: int) -> str:
    """建立有框線、重複表頭、最右「改動」欄嘅表格。"""
    ncols = len(header) + 1
    # 如果冇指定寬度，平均分配。
    base_widths = list(widths) if len(widths) == len(header) else [1] * len(header)
    total = sum(base_widths)
    edit_w = min(EDIT_COL_W, max(1700, int(TABLE_W * 0.19)))
    remain = TABLE_W - edit_w
    scaled = [max(360, int(w * remain / total)) for w in base_widths]
    # 修正捨入誤差，確保總寬啱啱好。
    diff = remain - sum(scaled)
    scaled[-1] += diff
    widths_all = scaled + [edit_w]
    assert len(widths_all) == ncols

    out = []
    out.append(
        "<w:tbl><w:tblPr>"
        f'<w:tblW w:w="{sum(widths_all)}" w:type="dxa"/>'
        '<w:tblLayout w:type="fixed"/>'
        '<w:tblBorders>'
        f'<w:top w:val="single" w:sz="6" w:space="0" w:color="{COLOR_BORDER}"/>'
        f'<w:left w:val="single" w:sz="6" w:space="0" w:color="{COLOR_BORDER}"/>'
        f'<w:bottom w:val="single" w:sz="6" w:space="0" w:color="{COLOR_BORDER}"/>'
        f'<w:right w:val="single" w:sz="6" w:space="0" w:color="{COLOR_BORDER}"/>'
        f'<w:insideH w:val="single" w:sz="4" w:space="0" w:color="{COLOR_BORDER}"/>'
        f'<w:insideV w:val="single" w:sz="4" w:space="0" w:color="{COLOR_BORDER}"/>'
        '</w:tblBorders>'
        '<w:tblCellMar>'
        '<w:top w:w="40" w:type="dxa"/><w:left w:w="70" w:type="dxa"/>'
        '<w:bottom w:w="40" w:type="dxa"/><w:right w:w="70" w:type="dxa"/>'
        '</w:tblCellMar>'
        '</w:tblPr>'
        '<w:tblGrid>' + "".join(
            f'<w:gridCol w:w="{w}"/>' for w in widths_all) + '</w:tblGrid>'
    )

    # 表頭
    header_cells = [cell(h, w, font_size, header=True) for h, w in
                    zip(header, widths_all)]
    header_cells.append(cell("改動", widths_all[-1], font_size,
                             header=True, edit_col=True))
    out.append('<w:tr><w:trPr><w:cantSplit/><w:tblHeader/>'
               '<w:trHeight w:val="460" w:hRule="atLeast"/></w:trPr>'
               + "".join(header_cells) + '</w:tr>')

    # 內文
    for i, row in enumerate(rows):
        fill = COLOR_ALT_ROW if i % 2 == 1 else ""
        cells = []
        for j, w in enumerate(widths_all[:-1]):
            txt = clean_text(row[j]) if j < len(row) else ""
            cells.append(cell(txt, w, font_size, fill=fill))
        cells.append(cell("", widths_all[-1], font_size,
                          edit_col=True, fill=COLOR_EDIT_CELL))
        height = "420" if len(widths_all) <= 8 else "400"
        out.append('<w:tr><w:trPr><w:cantSplit/>'
                   f'<w:trHeight w:val="{height}" w:hRule="atLeast"/></w:trPr>'
                   + "".join(cells) + '</w:tr>')

    out.append("</w:tbl>")
    return "".join(out)


def parse_md(md: str):
    """將 balance_table.md 拆成 blocks：heading / note / table / bullet / para。"""
    lines = md.splitlines()
    blocks = []
    i = 0
    while i < len(lines):
        line = lines[i]
        stripped = line.strip()
        if not stripped:
            i += 1
            continue
        if stripped.startswith("# "):
            i += 1
            continue
        m = re.match(r"^(#{2,3})\s+(.*)$", stripped)
        if m:
            blocks.append(("h" + str(len(m.group(1))), clean_text(m.group(2))))
            i += 1
            continue
        if stripped.startswith("|"):
            rows = []
            while i < len(lines) and lines[i].strip().startswith("|"):
                raw = lines[i].strip().strip("|")
                cells = [c.strip() for c in raw.split("|")]
                rows.append(cells)
                i += 1
            # 第二行係分隔線
            if len(rows) >= 2 and all(
                    re.fullmatch(r":?-{2,}:?", c) for c in rows[1]):
                rows = [rows[0]] + rows[2:]
            if rows:
                blocks.append(("table", rows))
            continue
        if stripped.startswith(">"):
            note_lines = []
            while i < len(lines) and lines[i].strip().startswith(">"):
                note_lines.append(lines[i].strip().lstrip(">").strip())
                i += 1
            blocks.append(("note", " ".join(x for x in note_lines if x)))
            continue
        m = re.match(r"^(\s*)[-*]\s+(.*)$", line)
        if m:
            level = 1 if len(m.group(1)) >= 2 else 0
            blocks.append(("bullet", (level, clean_text(m.group(2)))))
            i += 1
            continue
        m = re.match(r"^(\s*)(\d+)\.\s+(.*)$", line)
        if m:
            level = 1 if len(m.group(1)) >= 2 else 0
            blocks.append(("num", (level, m.group(2), clean_text(m.group(3)))))
            i += 1
            continue
        # 普通段落（連續行合併）
        para_lines = []
        while i < len(lines):
            s = lines[i].strip()
            if (not s or s.startswith("#") or s.startswith("|")
                    or s.startswith(">") or re.match(r"^[-*]\s+", s)
                    or re.match(r"^\d+\.\s+", s)):
                break
            para_lines.append(clean_text(s))
            i += 1
        if para_lines:
            blocks.append(("para", " ".join(para_lines)))
    return blocks


def read_version() -> str:
    try:
        main = (ROOT / "scripts" / "main.gd").read_text(encoding="utf-8")
        m = re.search(r'const VERSION := "([^"]+)"', main)
        if m:
            return m.group(1)
    except OSError:
        pass
    return ""


def build_document(md: str) -> str:
    blocks = parse_md(md)
    version = read_version()
    body = []

    # 封面標題
    body.append(para("LANE TOWER WARS — 屬性表", size=40, bold=True,
                     color="1F4E79", before=0, after=60))
    meta_line = "可標改版（每張表最右邊多咗「改動」欄）"
    if version:
        meta_line += f"　·　快照版本 {version}"
    meta_line += f"　·　{date.today().isoformat()}"
    body.append(para(meta_line, size=19, color=COLOR_MUTED, after=180))

    # 使用說明
    intro = (
        "點樣用：喺每張表最右邊嘅「改動」欄填低你想改嘅數值或效果，"
        "例如「傷害 11→14」、「費用 40→45」、「Lv3 改做：…」。"
        "填完交返 Claude，或自己改 scripts/game_data.gd；"
        "改完數值請跑 tests/test_sim.gd、tests/test_ui.gd、tests/test_ai.gd、"
        "tests/test_meta.gd 確認冇爆。"
    )
    body.append(intro_box(intro))
    body.append(para(
        "注意：真正生效嘅數值只有一個來源 —— scripts/game_data.gd。"
        "呢份 Word 只係方便標改嘅快照；改完要同步改返 GameData。",
        size=18, italic=True, color=COLOR_MUTED, before=80, after=200))

    first_h2 = True
    for kind, payload in blocks:
        if kind == "h2":
            if not first_h2:
                body.append(page_break())
            first_h2 = False
            body.append(para(clean_text(payload), size=30, bold=True,
                             color="1F4E79", before=0, after=100,
                             keep_next=True, line=320))
        elif kind == "h3":
            body.append(para(clean_text(payload), size=24, bold=True,
                             color="2E5C8A", before=220, after=90,
                             keep_next=True, line=300))
        elif kind == "note":
            # 頂部 md 提示同上面提示框重複，Word 版略過。
            if payload.startswith("這是俾人睇"):
                continue
            body.append(para(clean_text(payload), size=18, italic=True,
                             color=COLOR_MUTED, before=20, after=100))
        elif kind == "table":
            rows = payload
            header = [clean_text(c) for c in rows[0]]
            body_rows = rows[1:]
            key = "|".join(header)
            widths = COLUMN_WIDTHS.get(key)
            size = FONT_SIZES.get(key, DEFAULT_FONT_SIZE)
            body.append(table(header, body_rows, widths or [], size))
            body.append(para("", size=8, after=80))
        elif kind == "bullet":
            level, text = payload
            prefix = "•  " if level == 0 else "–  "
            body.append(para(prefix + text, size=19,
                             indent_left=260 + level * 320,
                             hanging=220, before=0, after=40))
        elif kind == "num":
            level, num, text = payload
            body.append(para(f"{num}. {text}", size=19,
                             indent_left=300 + level * 320,
                             hanging=240, before=0, after=40))
        elif kind == "para":
            body.append(para(clean_text(payload), size=19, before=40, after=100))

    return document_xml(body)


def intro_box(text: str) -> str:
    """淡藍底提示框（用單格表做底色）。"""
    return (
        "<w:tbl><w:tblPr>"
        f'<w:tblW w:w="{TABLE_W}" w:type="dxa"/>'
        '<w:tblBorders>'
        '<w:top w:val="single" w:sz="8" w:space="0" w:color="2E75B6"/>'
        '<w:left w:val="single" w:sz="8" w:space="0" w:color="2E75B6"/>'
        '<w:bottom w:val="single" w:sz="8" w:space="0" w:color="2E75B6"/>'
        '<w:right w:val="single" w:sz="8" w:space="0" w:color="2E75B6"/>'
        '</w:tblBorders>'
        '<w:tblCellMar>'
        '<w:top w:w="100" w:type="dxa"/><w:left w:w="140" w:type="dxa"/>'
        '<w:bottom w:w="100" w:type="dxa"/><w:right w:w="140" w:type="dxa"/>'
        '</w:tblCellMar>'
        '</w:tblPr>'
        f'<w:tblGrid><w:gridCol w:w="{TABLE_W}"/></w:tblGrid>'
        '<w:tr><w:trPr><w:cantSplit/></w:trPr><w:tc><w:tcPr>'
        f'<w:tcW w:w="{TABLE_W}" w:type="dxa"/>'
        '<w:shd w:val="clear" w:color="auto" w:fill="EAF3FB"/>'
        '</w:tcPr><w:p><w:pPr><w:spacing w:before="0" w:after="0" '
        'w:line="276" w:lineRule="auto"/></w:pPr>'
        + run(text, 19, color="1F2937") +
        '</w:p></w:tc></w:tr></w:tbl>'
    )


def document_xml(body_parts: list[str]) -> str:
    sect = (
        "<w:sectPr>"
        f'<w:pgSz w:w="{PAGE_W}" w:h="{PAGE_H}" w:orient="landscape"/>'
        f'<w:pgMar w:top="720" w:right="{MARGIN_LR}" w:bottom="720" '
        f'w:left="{MARGIN_LR}" w:header="360" w:footer="360" w:gutter="0"/>'
        '<w:cols w:space="720"/>'
        '<w:docGrid w:linePitch="360"/>'
        "</w:sectPr>"
    )
    return (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<w:document '
        'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        "<w:body>" + "".join(body_parts) + sect + "</w:body></w:document>"
    )


CONTENT_TYPES = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
<Default Extension="xml" ContentType="application/xml"/>
<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>
</Types>
"""

ROOT_RELS = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>
</Relationships>
"""

DOC_RELS = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
</Relationships>
"""

STYLES = f"""<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
<w:docDefaults>
<w:rPrDefault><w:rPr>
<w:rFonts w:ascii="{FONT_ASCII}" w:hAnsi="{FONT_ASCII}" w:eastAsia="{FONT_EAST_ASIA}" w:cs="{FONT_ASCII}"/>
<w:sz w:val="20"/><w:szCs w:val="20"/>
</w:rPr></w:rPrDefault>
<w:pPrDefault><w:pPr><w:spacing w:after="100" w:line="276" w:lineRule="auto"/></w:pPr></w:pPrDefault>
</w:docDefaults>
<w:style w:type="paragraph" w:default="1" w:styleId="Normal">
<w:name w:val="Normal"/><w:qFormat/>
<w:pPr><w:spacing w:after="100" w:line="276" w:lineRule="auto"/></w:pPr>
</w:style>
</w:styles>
"""

CORE = f"""<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties"
 xmlns:dc="http://purl.org/dc/elements/1.1/"
 xmlns:dcterms="http://purl.org/dc/terms/"
 xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
<dc:title>Lane Tower Wars 屬性表（可改動版）</dc:title>
<dc:creator>Lane Tower Wars</dc:creator>
<cp:lastModifiedBy>Lane Tower Wars</cp:lastModifiedBy>
<dcterms:created xsi:type="dcterms:W3CDTF">{date.today().isoformat()}T00:00:00Z</dcterms:created>
<dcterms:modified xsi:type="dcterms:W3CDTF">{date.today().isoformat()}T00:00:00Z</dcterms:modified>
</cp:coreProperties>
"""

APP = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties"
 xmlns:vt="http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes">
<Application>Lane Tower Wars balance_docx.py</Application>
</Properties>
"""


def write_docx(out_path: Path, document: str) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(out_path, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("[Content_Types].xml", CONTENT_TYPES)
        z.writestr("_rels/.rels", ROOT_RELS)
        z.writestr("word/document.xml", document)
        z.writestr("word/_rels/document.xml.rels", DOC_RELS)
        z.writestr("word/styles.xml", STYLES)
        z.writestr("docProps/core.xml", CORE)
        z.writestr("docProps/app.xml", APP)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--in", dest="in_path", default=str(DEFAULT_IN))
    ap.add_argument("--out", dest="out_path", default=str(DEFAULT_OUT))
    args = ap.parse_args()
    md = Path(args.in_path).read_text(encoding="utf-8")
    doc = build_document(md)
    write_docx(Path(args.out_path), doc)
    print(f"wrote {args.out_path} ({Path(args.out_path).stat().st_size} bytes)")


if __name__ == "__main__":
    main()
