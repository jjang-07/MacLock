import re
from pptx import Presentation
from pptx.util import Inches, Pt
from pptx.dml.color import RGBColor
from pptx.enum.shapes import MSO_SHAPE, MSO_CONNECTOR
from pptx.enum.text import PP_ALIGN, MSO_ANCHOR
from pptx.chart.data import CategoryChartData
from pptx.enum.chart import XL_CHART_TYPE, XL_LABEL_POSITION
from lxml import etree

RED = RGBColor(0x8C, 0x15, 0x15); RED2 = RGBColor(0xB8, 0x3A, 0x3A)
INK = RGBColor(0x2E, 0x2D, 0x29); MUTED = RGBColor(0x63, 0x5B, 0x53)
GRAY = RGBColor(0xF3, 0xF1, 0xEE); LINE = RGBColor(0xC9, 0xC2, 0xB9); MID = RGBColor(0xE4, 0xDF, 0xD8)
SOFT = RGBColor(0xF8, 0xEA, 0xEA); GREEN = RGBColor(0x17, 0x5E, 0x54); GREENS = RGBColor(0xE3, 0xF0, 0xEC)
WHITE = RGBColor(0xFF, 0xFF, 0xFF); NAVY = RGBColor(0x2B, 0x35, 0x4F)
MONO = 'Courier New'
A = 'http://schemas.openxmlformats.org/drawingml/2006/main'

prs = Presentation('template.pptx')
slide = prs.slides[0]
shp = {s.shape_id: s for s in slide.shapes}
# remove the template's placeholder body boxes; keep header bars, title, seal
for sid in (63, 64, 65, 66, 67):
    el = shp[sid]._element; el.getparent().remove(el)

def I(v): return Inches(v)

def runs(p, text, size, color=INK, bold=False, font=None, italic=False):
    for i, part in enumerate(re.split(r'\*\*', text)):
        if not part: continue
        r = p.add_run(); r.text = part
        r.font.size = Pt(size); r.font.bold = bold or (i % 2 == 1); r.font.italic = italic
        r.font.color.rgb = color
        if font: r.font.name = font

def bullet(p, size):
    pPr = p._p.get_or_add_pPr(); pPr.set('marL', '274320'); pPr.set('indent', '-274320')
    sz = etree.SubElement(pPr, f'{{{A}}}buSzPts'); sz.set('val', str(int(size * 100)))
    clr = etree.SubElement(pPr, f'{{{A}}}buClr'); c = etree.SubElement(clr, f'{{{A}}}srgbClr'); c.set('val', '8C1515')
    ch = etree.SubElement(pPr, f'{{{A}}}buChar'); ch.set('char', '\u25a0')
    pPr.insert(0, clr); pPr.insert(1, sz)

def nobullet(p):
    pPr = p._p.get_or_add_pPr(); pPr.set('marL', '0'); pPr.set('indent', '0'); etree.SubElement(pPr, f'{{{A}}}buNone')

def tb(x, y, w, h, paras, align=PP_ALIGN.LEFT, anchor=MSO_ANCHOR.TOP, m=0.05, shape=None, fill=None, line=None, radius=0.05, lsp=None, ml=None):
    """paras: list of (text, size, color, opts) opts: b=bullet, B=bold, f=font, a=align, after=pts"""
    if shape is None and fill is None and line is None:
        s = slide.shapes.add_textbox(I(x), I(y), I(w), I(h))
    else:
        s = slide.shapes.add_shape(shape or MSO_SHAPE.ROUNDED_RECTANGLE, I(x), I(y), I(w), I(h))
        if (shape or MSO_SHAPE.ROUNDED_RECTANGLE) == MSO_SHAPE.ROUNDED_RECTANGLE: s.adjustments[0] = radius
        if fill is None: s.fill.background()
        else: s.fill.solid(); s.fill.fore_color.rgb = fill
        if line is None: s.line.fill.background()
        else: s.line.color.rgb = line; s.line.width = Pt(2)
        s.shadow.inherit = False
    tf = s.text_frame; tf.word_wrap = True
    tf.margin_left = tf.margin_right = I(m); tf.margin_top = tf.margin_bottom = I(m * 0.7)
    if ml is not None: tf.margin_left = I(ml)
    tf.vertical_anchor = anchor
    for i, para in enumerate(paras):
        t, size, color = para[0], para[1], para[2]
        o = para[3] if len(para) > 3 else {}
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.alignment = o.get('a', align)
        if o.get('b'): bullet(p, size)
        else: nobullet(p)
        p.space_after = Pt(o.get('after', 3)); p.space_before = Pt(o.get('before', 0))
        if lsp: p.line_spacing = lsp
        runs(p, t, size, color, bold=o.get('B', False), font=o.get('f'), italic=o.get('i', False))
    return s

def rect(x, y, w, h, fill, line=None, shape=MSO_SHAPE.ROUNDED_RECTANGLE, radius=0.08, lw=2):
    s = slide.shapes.add_shape(shape, I(x), I(y), I(w), I(h))
    if shape == MSO_SHAPE.ROUNDED_RECTANGLE: s.adjustments[0] = radius
    if fill is None: s.fill.background()
    else: s.fill.solid(); s.fill.fore_color.rgb = fill
    if line is None: s.line.fill.background()
    else: s.line.color.rgb = line; s.line.width = Pt(lw)
    s.shadow.inherit = False
    return s

def line(x1, y1, x2, y2, color=LINE, w=2.5, head=False, tail=True, dash=False):
    c = slide.shapes.add_connector(MSO_CONNECTOR.STRAIGHT, I(x1), I(y1), I(x2), I(y2))
    c.line.color.rgb = color; c.line.width = Pt(w)
    ln = c.line._get_or_add_ln()
    if dash:
        d = etree.SubElement(ln, f'{{{A}}}prstDash'); d.set('val', 'dash')
    if head:
        e = etree.SubElement(ln, f'{{{A}}}headEnd'); e.set('type', 'triangle'); e.set('w', 'med'); e.set('len', 'med')
    if tail:
        e = etree.SubElement(ln, f'{{{A}}}tailEnd'); e.set('type', 'triangle'); e.set('w', 'med'); e.set('len', 'med')
    return c

def path(points, color=LINE, w=2.5, head=False, dash=False):
    """Elbow path through points; arrowhead on the last segment."""
    for i in range(len(points) - 1):
        (x1, y1), (x2, y2) = points[i], points[i + 1]
        line(x1, y1, x2, y2, color, w, head=(head and i == 0), tail=(i == len(points) - 2), dash=dash)

def marker(x, y, n, d=0.42, fill=RED):
    s = rect(x, y, d, d, fill, shape=MSO_SHAPE.OVAL)
    tf = s.text_frame; tf.margin_left = tf.margin_right = tf.margin_top = tf.margin_bottom = 0
    tf.vertical_anchor = MSO_ANCHOR.MIDDLE
    p = tf.paragraphs[0]; p.alignment = PP_ALIGN.CENTER; runs(p, str(n), 15, WHITE, bold=True)
    return s

def label(x, y, w, text, size=14, color=MUTED, bold=True, align=PP_ALIGN.LEFT):
    """Small caps-style technical label."""
    return tb(x, y, w, 0.4, [(text.upper(), size, color, {'B': bold})], align=align, m=0)

def table(x, y, w, colw, rows, size=17, header_fill=RED, rowh=0.5, zebra=True, center=()):
    t = slide.shapes.add_table(len(rows), len(colw), I(x), I(y), I(w), I(rowh * len(rows))).table
    for j, cw in enumerate(colw): t.columns[j].width = I(cw)
    tblPr = t._tbl.tblPr
    for attr in ('bandRow', 'firstRow'): tblPr.set(attr, '0')
    for i, row in enumerate(rows):
        t.rows[i].height = I(rowh)
        for j, val in enumerate(row):
            c = t.cell(i, j); c.margin_left = c.margin_right = I(0.1); c.margin_top = c.margin_bottom = I(0.05)
            c.vertical_anchor = MSO_ANCHOR.MIDDLE
            c.fill.solid(); c.fill.fore_color.rgb = header_fill if i == 0 else (GRAY if (zebra and i % 2 == 0) else WHITE)
            tf = c.text_frame; tf.word_wrap = True
            p = tf.paragraphs[0]
            col = WHITE if i == 0 else INK
            if isinstance(val, tuple): val, col2 = val; col = col2
            if j in center: p.alignment = PP_ALIGN.CENTER
            runs(p, val, size if i else size - 1, col, bold=(i == 0))
    return t

# ===================== HEADER =====================
t = shp[55].text_frame.paragraphs
t[0].runs[0].text = 'MacLock: An AI Focus Planner with a Lock It Can\u2019t Loosen'
t[1].runs[0].text = '[Your Name]'
t[1].runs[2].text = 'Stanford University / CS193T: Thinking with AI  \xb7  a multi-agent system on Claude Haiku 5.5'
shp[60].text_frame.paragraphs[0].runs[0].text = 'Testing & Evaluation'

# ===================== LEFT COLUMN (x 0.12\u20139.72) =====================
LX, LW = 0.3, 9.25
# --- Motivation ---
tb(LX, 3.3, LW, 2.4, [
    ('**My habit:** I clicked the date and time in my Mac\u2019s menu bar **dozens of times a session** to check messages, even when nothing was there. Every check broke my focus.', 16, INK, {'b': True}),
    ('**Not just me:** students study on the same laptop that holds every chat, feed and notification, one click away.', 16, INK, {'b': True}),
    ('**Willpower fails in the moment:** the blockers I tried have an off switch, and none block Notification Center.', 16, INK, {'b': True}),
    ('**The need:** a lock decided in advance, impossible to undo mid-session, that fits around real classes and deadlines.', 16, INK, {'b': True}),
], m=0)
# menu bar sketch
rect(LX, 5.8, LW, 0.55, GRAY, LINE, radius=0.15)
tb(LX + 0.15, 5.8, 4.0, 0.55, [('\uf8ff   File   Edit   View   Window', 15, MUTED)], anchor=MSO_ANCHOR.MIDDLE, m=0)
rect(LX + 3.7, 5.85, 2.3, 0.45, SOFT, RED, radius=0.2, lw=3)
tb(LX + 3.7, 5.85, 2.3, 0.45, [('Mon 9:41 AM', 16, RED, {'B': True})], align=PP_ALIGN.CENTER, anchor=MSO_ANCHOR.MIDDLE, m=0)
line(LX + 6.05, 6.08, LX + 6.55, 6.08, RED, 3)
rect(LX + 6.6, 5.85, 2.6, 0.45, RED, radius=0.2)
tb(LX + 6.6, 5.85, 2.6, 0.45, [('Notification Center', 15, WHITE, {'B': True})], align=PP_ALIGN.CENTER, anchor=MSO_ANCHOR.MIDDLE, m=0)
label(LX, 6.5, LW, 'Fig. 1  What I needed vs. the blockers I tried', 14, RED)
table(LX, 6.85, LW, [5.25, 2.0, 2.0], [
    ['', 'Blockers I tried', 'MacLock'],
    ['Blocks websites and apps', ('\u2713', GREEN), ('\u2713', GREEN)],
    ['Blocks Notification Center, the clock, fn + N', ('\u2717', RED), ('\u2713', GREEN)],
    ['Survives quit, force-quit, restart, clock change', ('\u2717', RED), ('\u2713', GREEN)],
    ['No off switch mid-session (only \u201cmake it longer\u201d)', ('\u2717', RED), ('\u2713', GREEN)],
    ['AI plans what and when, and can only make it stricter', ('\u2014', MUTED), ('\u2713', GREEN)],
], size=16, rowh=0.5, center=(1, 2))
# center the check columns
# --- Testing & Evaluation (10.81 \u2013 18.75) ---
tb(LX, 10.85, LW, 0.95, [('**26 made-up scenarios** run against the real prompts and agents; every answer is **scored by code**. About **2\xa2 a run** on Claude Haiku 5.5. Plus **98 unit tests** and 9 live-test scripts.', 18, INK)], m=0)
label(LX, 11.85, LW, 'Fig. 5  The AI test suite (final run)', 14, RED)
table(LX, 12.2, LW, [1.75, 1.0, 5.25, 1.25], [
    ['Suite', 'Cases', 'Checked automatically', 'Passed'],
    ['Weekly review', '5', 'no invented days or counts; never suggests loosening the lock', ('5 / 5', GREEN)],
    ['Session intent', '5', 'keeps what the task needs; no distractions or blocked apps', ('5 / 5', GREEN)],
    ['Week planner', '4', 'no calendar clashes; \u2264 5 h a day; follows the deadline', ('4 / 4', GREEN)],
    ['Checker alone', '12', '9 deliberately bad plans + 3 good ones', ('12 / 12', GREEN)],
], size=15, rowh=0.48, center=(1, 3))
# chart
cd = CategoryChartData(); cd.categories = ['Run 1', 'Run 2', 'Run 3', 'Run 4', 'Final']
cd.add_series('Scenarios passed (of 26)', (23, 22, 23, 25, 26))
gf = slide.shapes.add_chart(XL_CHART_TYPE.COLUMN_CLUSTERED, I(LX - 0.05), I(14.85), I(5.7), I(2.55), cd)
ch = gf.chart; ch.has_legend = False; ch.has_title = True
ch.chart_title.text_frame.text = 'Scenarios passed (of 26), by run'
r0 = ch.chart_title.text_frame.paragraphs[0].runs[0]; r0.font.size = Pt(15); r0.font.bold = True; r0.font.color.rgb = INK
pl = ch.plots[0]; pl.gap_width = 55; pl.vary_by_categories = False; pl.has_data_labels = True
dl = pl.data_labels; dl.font.size = Pt(16); dl.font.bold = True; dl.font.color.rgb = INK; dl.position = XL_LABEL_POSITION.OUTSIDE_END
sr = pl.series[0]; sr.format.fill.solid(); sr.format.fill.fore_color.rgb = RGBColor(0xD2, 0xA0, 0xA0)
pt = sr.points[4]; pt.format.fill.solid(); pt.format.fill.fore_color.rgb = RED
va = ch.value_axis; va.minimum_scale = 0; va.maximum_scale = 30; va.visible = False; va.has_major_gridlines = False
ca = ch.category_axis; ca.tick_labels.font.size = Pt(14); ca.tick_labels.font.color.rgb = MUTED; ca.format.line.color.rgb = LINE
for i, (big, small) in enumerate([('9 / 9', 'bad plans the checker caught'), ('3 / 3', 'good plans it approved')]):
    tb(LX + 5.8, 14.9 + i * 1.27, 3.45, 1.17, [(big, 32, RED, {'B': True, 'after': 0}), (small, 14, MUTED)],
       align=PP_ALIGN.CENTER, anchor=MSO_ANCHOR.MIDDLE, fill=GRAY, m=0.06)
label(LX, 17.5, LW, 'What the tests found (all fixed)', 14, RED)
tb(LX, 17.82, LW, 2.45, [
    ('**The checker didn\u2019t know MacLock\u2019s rules:** for \u201cstudy with my group on Discord\u201d (always blocked) it rejected a correct plan twice, so the student got **no plan at all**.', 16, INK, {'b': True}),
    ('**Placeholder plans:** Haiku proposed an empty plan before reading the calendar.', 16, INK, {'b': True}),
    ('**5 failures were bugs in my own graders.** Tests for AI need tests too.', 16, INK, {'b': True}),
], m=0)
# --- Future work (19.61 \u2013 23.9) ---
tb(LX, 19.45, LW, 0.8, [('**Live tests:** a release build locked for 5 min; force-quit \u2192 back in < 1 s; app deleted mid-session \u2192 sites stayed blocked until the end.', 15, MUTED)], fill=GRAY, m=0.12, anchor=MSO_ANCHOR.MIDDLE)
fw = shp[61]; fw.top = I(20.35)
tb(LX, 21.15, LW, 1.6, [
    ('**Known gap:** one live summary said \u201cfive blocks\u201d for six, and the checker approved it.', 17, INK, {'b': True}),
    ('Run each scenario 5\u201310 times and report pass rates; AI output varies.', 17, INK, {'b': True}),
    ('A two-week study with real students: do they focus longer, and do they feel trapped?', 17, INK, {'b': True}),
    ('Count blocked websites too, and ship a signed, notarized release.', 17, INK, {'b': True}),
], m=0)
tb(LX, 22.85, LW, 1.0, [('**What it can\u2019t do:** you\u2019re an admin on your own Mac, so with Terminal and your password you could still stop the helper. It\u2019s built to be slow and annoying to break, not impossible.', 15, INK)],
   fill=SOFT, m=0.12, anchor=MSO_ANCHOR.MIDDLE)

# ===================== MIDDLE COLUMN (x 9.85\u201325.65) =====================
X0, W = 9.95, 15.6
tb(X0, 3.33, W, 0.75, [('Hard-lock your distractions. **AI agents plan the lock, but can never loosen it.**', 28, RED)], align=PP_ALIGN.CENTER, m=0)
# row 1: what a session locks
cards = [('Notification Center', 'Invisible overlay on the clock (every display); fn + N swallowed; any other way in closed in ~30 ms'),
         ('Apps & websites', 'Apps closed the instant they open; sites blocked system-wide, in every browser'),
         ('No early exit', 'Quit, force-quit, restart or change the clock: the root helper keeps the session'),
         ('Safety nets', 'Confirm first \xb7 10-second undo \xb7 apps can ask you to save before closing')]
cw = (W - 3 * 0.25) / 4
for i, (h, d) in enumerate(cards):
    tb(X0 + i * (cw + 0.25), 4.18, cw, 1.95, [(h, 20, RED, {'B': True, 'after': 2}), (d, 16, INK)], fill=GRAY, m=0.16, align=PP_ALIGN.CENTER, anchor=MSO_ANCHOR.MIDDLE)

# row 2: MULTI-AGENT FIGURE (6.3 \u2013 15.05)
FY = 6.3
rect(X0, FY, W, 8.75, WHITE, LINE, radius=0.03, lw=1.5)
tb(X0 + 0.25, FY + 0.12, W - 0.5, 0.6, [('Fig. 2  How the AI plans a session: **a multi-agent system**', 26, INK)], m=0)
tb(X0 + 0.25, FY + 0.7, W - 0.5, 0.45, [('Two Claude Haiku agents with different jobs, a rule layer with no AI in it, and a human who approves. Nothing locks until step 7.', 16, MUTED)], m=0)
# lane headers
lanes = [(X0 + 0.25, 2.75, 'Human'), (X0 + 3.35, 5.0, 'Agent 1 \xb7 Planner (Haiku)'), (X0 + 8.7, 3.05, 'Agent 2 \xb7 Checker (Haiku)'), (X0 + 12.1, 3.25, 'Rules \xb7 no AI')]
for lx, lw, name in lanes:
    tb(lx, FY + 1.25, lw, 0.42, [(name.upper(), 13, WHITE, {'B': True})], align=PP_ALIGN.CENTER, anchor=MSO_ANCHOR.MIDDLE,
       fill=NAVY if name.startswith('Agent') else (MUTED if name.startswith('Rules') else RED), m=0.04, radius=0.2)
# lane guides (dashed)
for lx, lw, _ in lanes[1:]:
    line(lx - 0.18, FY + 1.3, lx - 0.18, FY + 8.55, MID, 1.25, tail=False, dash=True)
# Human: task
tb(X0 + 0.25, FY + 1.9, 2.75, 1.55, [('You type the task', 15, MUTED, {'B': True}), ('\u201cWrite the intro of my CS193T poster\u201d', 17, INK)], fill=SOFT, m=0.12, ml=0.42)
marker(X0 + 0.08, FY + 1.95, 1, d=0.38)
# Human: answers
tb(X0 + 0.25, FY + 4.0, 2.75, 1.45, [('You answer', 15, MUTED, {'B': True}), ('Word \xb7 Chrome \xb7 Music \xb7 25 min', 17, INK)], fill=SOFT, m=0.12)
# Human: approve
tb(X0 + 0.25, FY + 6.2, 2.75, 2.2, [('You approve', 19, WHITE, {'B': True}), ('Edit the plan, see the \u201cChecked\u201d badge, confirm. Only then does anything lock.', 15, WHITE)], fill=RED, m=0.14, ml=0.42)
marker(X0 + 0.08, FY + 6.25, 7, d=0.38, fill=NAVY)
# Agent 1: tool calls
calls = [('list_installed_apps()', 'Google Chrome, Word, Spotify\u2026'),
         ('get_blocklist()', 'Messages, Discord \xb7 youtube.com\u2026'),
         ('get_focus_history()', 'median 50 min, mostly mornings'),
         ('ask_user(question, options)', '\u201cDo you want music?\u201d (2\u20134 questions)'),
         ('propose_session(\u2026)', 'keep Word, Chrome, Music \xb7 25 min \xb7 +2 sites')]
ax = X0 + 3.35
for i, (fn, res) in enumerate(calls):
    y = FY + 1.9 + i * 1.0
    hot = i == 4
    tb(ax, y, 5.0, 0.88, [(fn, 16, WHITE if hot else NAVY, {'B': True, 'f': MONO, 'after': 1}), ('\u2192 ' + res, 14, WHITE if hot else MUTED)],
       fill=NAVY if hot else RGBColor(0xE8, 0xEB, 0xF2), m=0.12, radius=0.12, ml=0.5)
marker(ax + 0.07, FY + 1.95, 2, d=0.38)
marker(ax + 0.07, FY + 4.95, 3, d=0.38)
marker(ax + 0.07, FY + 5.95, 4, d=0.38)
tb(ax, FY + 7.4, 5.0, 0.85, [('One tool-use loop: the model **chooses which tool to call next**, up to 12 steps.', 15, MUTED)], m=0.05)
# arrows: task -> planner; ask_user <-> answers
line(X0 + 3.0, FY + 2.34, ax - 0.05, FY + 2.34, RED, 2.5)
line(ax - 0.05, FY + 5.25, X0 + 3.0, FY + 5.25, NAVY, 2.5, head=True)
tb(X0 + 3.0, FY + 5.0, 0.4, 0.3, [('', 8, MUTED)], m=0)
# Agent 2: checker
cx = X0 + 8.7
tb(cx, FY + 1.9, 3.05, 2.35, [('Reviews each plan against the task', 16, INK, {'B': True, 'after': 2}),
                              ('Returns JSON:', 14, MUTED, {'after': 0}), ('{approved, problems}', 15, NAVY, {'f': MONO, 'B': True})], fill=RGBColor(0xE8, 0xEB, 0xF2), m=0.14, ml=0.5)
marker(cx + 0.07, FY + 1.95, 5, d=0.38)
tb(cx, FY + 4.45, 3.05, 1.45, [('\u2717 sent back:', 14, RED, {'B': True, 'after': 1}), ('\u201cSteam isn\u2019t needed for an essay\u201d', 15, INK, {'i': True})], fill=SOFT, m=0.12)
path([(ax + 5.0, FY + 6.2), (cx - 0.38, FY + 6.2), (cx - 0.38, FY + 3.05), (cx - 0.05, FY + 3.05)], NAVY, 2.5)   # propose -> checker
path([(cx + 1.5, FY + 5.9), (cx + 1.5, FY + 7.05), (ax + 3.2, FY + 7.05), (ax + 3.2, FY + 6.8)], RED, 2.5)   # reject loop back
tb(cx - 0.2, FY + 7.08, 2.4, 0.4, [('rejected \u2192 revise (\u2264 2\u00d7)', 14, RED, {'B': True})], m=0)
# Rules
rx = X0 + 12.1
tb(rx, FY + 1.9, 3.25, 4.0, [
    ('Enforced in code, whatever the AI says:', 15, INK, {'B': True, 'after': 4}),
    ('blocklisted apps stay blocked', 15, INK, {'b': True}),
    ('Finder, Terminal, System Settings never closed', 15, INK, {'b': True}),
    ('made-up app names dropped', 15, INK, {'b': True}),
    ('5 min \u2013 8 h; no calendar clashes', 15, INK, {'b': True}),
    ('checked again by the root helper', 15, INK, {'b': True}),
], fill=GRAY, m=0.14, ml=0.5)
marker(rx + 0.07, FY + 1.95, 6, d=0.38)
line(cx + 3.05, FY + 3.05, rx - 0.05, FY + 3.05, GREEN, 3)           # approved -> rules
tb(cx + 3.0, FY + 2.62, 0.45, 0.4, [('\u2713', 16, GREEN, {'B': True})], align=PP_ALIGN.CENTER, m=0)
path([(rx + 1.6, FY + 5.9), (rx + 1.6, FY + 8.3), (X0 + 3.0, FY + 8.3)], GREEN, 3)   # safe plan -> you approve
tb(rx + 1.7, FY + 6.3, 1.5, 0.4, [('safe plan', 14, GREEN, {'B': True})], m=0)
tb(rx + 1.75, FY + 6.75, 1.5, 1.4, [('then the root helper enforces it', 14, MUTED, {'B': True})], m=0)
# Agent 3 strip
tb(X0, 15.18, W, 1.0, [
    ('**Agent 3 \u00b7 Deep work planner** reuses the same loop and the same checker, with calendar tools:', 16, INK, {'after': 2}),
    ('get_calendar_events()  get_focus_stats()  get_schedules()  \u2192  propose_focus_blocks()  \u2192  checker  \u2192  rules (no clashes, 15\u2013240 min)', 14, NAVY, {'f': MONO, 'B': True}),
], fill=RGBColor(0xE8, 0xEB, 0xF2), m=0.14, anchor=MSO_ANCHOR.MIDDLE)

# row 3: real runs (16.35 \u2013 20.35)
RY = 16.35
label(X0, RY, 7.6, 'Fig. 3  Real run: session intent', 14, RED)
qa = [('Which app will you write the intro in?', 'Microsoft Word'), ('Do you need a browser for research?', 'Google Chrome'),
      ('Do you want music during the session?', 'Music'), ('How long do you want to focus?', '25 minutes')]
for i, (q, a) in enumerate(qa):
    y = RY + 0.4 + i * 0.68
    tb(X0, y, 4.75, 0.58, [(q, 15, INK)], fill=GRAY, anchor=MSO_ANCHOR.MIDDLE, m=0.1, radius=0.25)
    tb(X0 + 4.9, y, 2.6, 0.58, [(a, 15, WHITE, {'B': True})], fill=RED, align=PP_ALIGN.CENTER, anchor=MSO_ANCHOR.MIDDLE, m=0.06, radius=0.25)
tb(X0, RY + 3.2, 7.5, 0.85, [('\u2713 Plan: 25 min \xb7 keep Word, Chrome, Music \xb7 close all else \xb7 also block netflix.com, twitch.tv', 15, GREEN, {'B': True})],
   fill=GREENS, anchor=MSO_ANCHOR.MIDDLE, m=0.12)
# week grid
gx = X0 + 7.9; gw = W - 7.9
label(gx, RY, gw, 'Fig. 4  Real run: week planner, \u201cposter due Monday\u201d', 14, RED)
days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
colw2 = (gw - 0.55) / 7
top, hrs = RY + 0.75, 3.0   # 9:00 \u2013 18:00
for d, name in enumerate(days):
    tb(gx + 0.55 + d * colw2, RY + 0.4, colw2, 0.35, [(name, 14, MUTED, {'B': True})], align=PP_ALIGN.CENTER, m=0)
    rect(gx + 0.55 + d * colw2 + 0.04, top, colw2 - 0.08, hrs, GRAY if name != 'Sat' else MID, radius=0.04)
for h, lab in [(9, '9'), (12, '12'), (15, '3'), (18, '6')]:
    yy = top + (h - 9) / 9 * hrs
    tb(gx, yy - 0.15, 0.45, 0.3, [(lab, 12, MUTED)], align=PP_ALIGN.RIGHT, m=0)
tb(gx + 0.55 + 5 * colw2, top + 1.3, colw2, 0.6, [('booked', 12, MUTED, {'B': True})], align=PP_ALIGN.CENTER, m=0)
blocks = [(0, 16.5, 17.5), (1, 15.08, 16.08), (2, 13.58, 14.58), (3, 13.0, 14.5), (4, 9.0, 10.5), (6, 10.0, 11.5)]
for d, s, e in blocks:
    yy = top + (s - 9) / 9 * hrs; hh = (e - s) / 9 * hrs
    rect(gx + 0.55 + d * colw2 + 0.08, yy, colw2 - 0.16, hh, RED, radius=0.12)
tb(gx, top + hrs + 0.05, gw, 0.5, [('6 blocks around 14 events (sent as \u201cbusy\u201d only), 15+ min buffers \xb7 \u2713 checked', 14, MUTED)], m=0)

# row 4: bottom cards (20.55 \u2013 23.85)
BY, BH = 20.55, 3.3
bw = (W - 2 * 0.25) / 3
# architecture
bx = X0
tb(bx, BY, bw, BH, [], fill=GRAY, m=0.1)
label(bx + 0.15, BY + 0.1, bw - 0.3, 'Fig. 6  Under the hood', 14, RED)
tb(bx + 0.15, BY + 0.5, 2.05, 1.25, [('MacLock app', 15, INK, {'B': True}), ('menu bar, enforcers, AI agents', 13, MUTED)], fill=WHITE, line=LINE, m=0.08, align=PP_ALIGN.CENTER, anchor=MSO_ANCHOR.MIDDLE)
tb(bx + 2.85, BY + 0.5, 2.0, 1.25, [('Root helper', 15, WHITE, {'B': True}), ('root daemon; owns the session', 13, WHITE)], fill=NAVY, m=0.08, align=PP_ALIGN.CENTER, anchor=MSO_ANCHOR.MIDDLE)
line(bx + 2.22, BY + 1.12, bx + 2.83, BY + 1.12, MUTED, 2, head=True)
tb(bx + 2.05, BY + 0.72, 1.0, 0.35, [('XPC', 12, MUTED, {'B': True})], align=PP_ALIGN.CENTER, m=0)
tb(bx + 0.15, BY + 1.85, bw - 0.3, 1.4, [
    ('The helper relaunches the app in < 1 s, undoes clock changes and keeps the website block.', 13, INK),
    ('Swift 6 \xb7 SwiftUI \xb7 XPC \xb7 launchd \xb7 EventKit \xb7 Claude API', 13, MUTED),
], m=0)
# distraction stats
dx = X0 + bw + 0.25
tb(dx, BY, bw, BH, [], fill=GRAY, m=0.1)
label(dx + 0.15, BY + 0.1, bw - 0.3, 'Fig. 7  When distractions happen', 14, RED)
bars = [('First 10 min', 6), ('10\u201330 min', 0), ('30\u201360 min', 0), ('After 60 min', 0)]
for i, (lab, n) in enumerate(bars):
    yy = BY + 0.55 + i * 0.42
    tb(dx + 0.15, yy, 1.55, 0.36, [(lab, 13, INK)], anchor=MSO_ANCHOR.MIDDLE, m=0)
    if n: rect(dx + 1.75, yy + 0.06, 2.6 * n / 6, 0.26, RED, radius=0.3)
    else: rect(dx + 1.75, yy + 0.15, 0.06, 0.08, LINE, shape=MSO_SHAPE.RECTANGLE)
    tb(dx + 1.8 + (2.6 * n / 6 if n else 0.1), yy, 0.4, 0.36, [(str(n), 13, MUTED, {'B': True})], anchor=MSO_ANCHOR.MIDDLE, m=0)
tb(dx + 0.15, BY + 2.3, bw - 0.3, 0.95, [('Logged in a real test session: Chess \xd72, Calculator, 3 clock clicks. Counts only, no timestamps, go to the AI.', 13, MUTED)], m=0)
# weekly review
wx = X0 + 2 * (bw + 0.25)
tb(wx, BY, bw, BH, [], fill=GRAY, m=0.1)
label(wx + 0.15, BY + 0.1, bw - 0.3, 'Weekly review (single AI call)', 14, RED)
tb(wx + 0.15, BY + 0.5, bw - 0.3, 2.75, [
    ('\u201cThe lock logged 6 blocked attempts, **all within the first 10 minutes** of a session. Chess was the app you reached for most.\u201d', 16, INK, {'i': True, 'after': 6}),
    ('\u2713 matched the log exactly, line by line', 14, GREEN, {'B': True}),
], m=0)

# ===================== RIGHT COLUMN (x 25.78\u201335.83) =====================
RX, RW = 25.95, 9.75
# --- Design process (3.32 \u2013 11.6) ---
tb(RX, 3.33, RW, 0.95, [('Built by **directing an AI coding agent (Claude Code)**: it wrote the code and ran live tests itself; I chose the design and approved every milestone.', 18, INK)], m=0)
label(RX, 4.35, RW, 'Fig. 8  22 milestones, Oct 13 \u2192 Nov 30', 14, RED)
phases = [('M0\u2013M3', 'Clock block, session, toast', 2.1), ('M4\u2013M10', 'Shortcut, apps, root helper, websites, settings', 2.9),
          ('M11\u2013M14', 'Schedules, stats, hardening', 2.1), ('M15\u2013M21', 'AI agents + evaluation', 2.6)]
px = RX
fills = [MID, RGBColor(0xD9, 0xD2, 0xC9), RGBColor(0xC9, 0xC0, 0xB5), RED]
for i, (m_, d, w_) in enumerate(phases):
    w_ = w_ * RW / 9.7
    tb(px, 4.72, w_ - 0.06, 0.55, [(m_, 15, WHITE if i == 3 else INK, {'B': True})], fill=fills[i], align=PP_ALIGN.CENTER, anchor=MSO_ANCHOR.MIDDLE, m=0.02, radius=0.1)
    tb(px, 5.3, w_ - 0.06, 0.8, [(d, 13, MUTED)], align=PP_ALIGN.CENTER, m=0.02)
    px += w_
# build loop
label(RX, 6.15, 4.7, 'Fig. 9  Every milestone', 14, RED)
loop = ['Plan', 'Build', 'Test live', 'Commit']
for i, s_ in enumerate(loop):
    x_ = RX + i * 1.2
    tb(x_, 6.5, 1.02, 0.55, [(s_, 13, WHITE, {'B': True})], fill=NAVY, align=PP_ALIGN.CENTER, anchor=MSO_ANCHOR.MIDDLE, m=0.02, radius=0.2)
    if i < 3: line(x_ + 1.03, 6.78, x_ + 1.18, 6.78, MUTED, 2)
path([(RX + 4.1, 7.06), (RX + 4.1, 7.3), (RX + 0.5, 7.3), (RX + 0.5, 7.08)], MUTED, 2)
# stats
for k, (big, small) in enumerate([('~5,400', 'lines of Swift'), ('98', 'unit tests'), ('26', 'commits')]):
    tb(RX + 5.0 + k * 1.6, 6.15, 1.5, 1.2, [(big, 22, RED, {'B': True, 'after': 0}), (small, 12, MUTED)], fill=GRAY, align=PP_ALIGN.CENTER, anchor=MSO_ANCHOR.MIDDLE, m=0.04)
tb(RX, 7.55, RW, 3.95, [
    ('Key design choices', 19, RED, {'B': True, 'after': 2}),
    ('**Only the root helper decides** whether a session runs, so killing the app ends nothing.', 17, INK, {'b': True}),
    ('**Prove the risky parts first:** small experiments on undocumented macOS behavior (finding the clock and the panel) before building on them.', 17, INK, {'b': True}),
    ('**AI behind three layers:** a checker model, then plain code, then the human.', 17, INK, {'b': True}),
    ('**Live tests caught what unit tests missed:** a crash that let a double-click on the clock through, and a crash whenever the helper was unreachable.', 17, INK, {'b': True}),
], m=0)

label(RX, 10.2, RW, 'Who did what', 14, RED)
table(RX, 10.52, RW, [4.875, 4.875], [
    ['Claude Code (AI agent)', 'Me'],
    ['Wrote the Swift, the tests and the eval; ran live tests; fixed what broke', 'Chose the design (hard lock, root helper, AI only stricter); approved each milestone; hands-on checks'],
], size=14, rowh=0.55, header_fill=NAVY)

# --- Ethical considerations (12.49 \u2013 23.9) ---
tb(RX, 12.5, RW, 2.6, [
    ('The problems these decisions address', 17, RED, {'B': True, 'after': 2}),
    ('**Emergencies:** a lock you can’t undo can trap you, e.g. a parent calling or texting in an emergency while Messages is blocked, or losing an unsaved essay when apps close.', 14, INK, {'b': True}),
    ('**AI errors:** a model can invent facts (a session that never happened), block an app the task needs, keep a distraction open, or suggest loosening the lock.', 14, INK, {'b': True}),
    ('**Privacy:** MacLock tracks your activity (sessions, apps you try to open, your calendar) and sends it to an AI model to analyze, which could reveal habits, schedules and personal life to a third party.', 14, INK, {'b': True}),
], m=0)
label(RX, 15.15, RW, 'Fig. 10  Each safeguard is a decision with a cost', 14, RED)
table(RX, 15.5, RW, [3.35, 3.2, 3.2], [
    ['Decision', 'Why', 'Trade-off'],
    ['AI can only make the lock stricter; you approve everything', 'A bad suggestion can\u2019t trap you or free you', 'It can\u2019t help in a real emergency'],
    ['A checker model, then code rules', 'Don\u2019t trust one model\u2019s output', 'More cost; the checker still misses things'],
    ['AI off by default; only counts and times sent; event titles off; key in Keychain', 'Your activity leaves the Mac only if you opt in, and you see exactly what', 'Weaker plans'],
    ['Confirm, 10-s undo, save before closing', 'Hard locks harm through accidents', 'A tiny window to change your mind'],
], size=13, rowh=0.6)
tb(RX, 18.65, RW, 1.0, [('Rejected: an AI \u201cemergency unlock\u201d', 17, RED, {'B': True, 'after': 2}),
                       ('An AI shouldn\u2019t judge your emergency, or teach people to argue their way out of their own commitments.', 15, INK)],
   fill=SOFT, line=RED, m=0.14)
tb(RX, 19.8, RW, 4.1, [
    ('Who could be harmed', 16, RED, {'B': True, 'after': 1}),
    ('**You, in an emergency:** keep your phone nearby; a documented admin recovery exists.', 15, INK, {'b': True}),
    ('**People trying to reach you:** the planner asks if you need Slack or Messages.', 15, INK, {'b': True}),
    ('**Someone else:** a parent, partner or employer could lock another person\u2019s Mac. Only an admin password stands in the way: the biggest misuse risk.', 15, INK, {'b': True}),
    ('Responsibility', 16, RED, {'B': True, 'after': 1, 'before': 4}),
    ('The AI wrote code that runs with full system rights. Whoever ships it answers for it, which is why the testing mattered.', 15, INK, {'b': True}),
    ('If everyone used it', 16, RED, {'B': True, 'after': 1, 'before': 4}),
    ('Self-control handed to software; \u201clocked-in hours\u201d as a school or workplace metric; slower replies become normal.', 15, INK, {'b': True}),
], m=0)

for sh in slide.shapes:
    frames = []
    if sh.has_text_frame: frames.append(sh.text_frame)
    if sh.has_table:
        frames += [c.text_frame for r in sh.table.rows for c in r.cells]
    for tf in frames:
        for p in tf.paragraphs:
            for r in p.runs:
                if r.font.name != MONO: r.font.name = 'Calibri'
    if sh.has_chart: sh.chart.font.name = 'Calibri'
prs.save('MacLock-poster-v2.pptx'); print('saved')
