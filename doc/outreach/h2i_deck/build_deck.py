"""Build the H2i intake deck for GrowWithMe (by TOVO LABs)."""

from pptx import Presentation
from pptx.util import Inches, Pt, Emu
from pptx.dml.color import RGBColor
from pptx.enum.text import PP_ALIGN, MSO_ANCHOR
from pptx.enum.shapes import MSO_SHAPE
from pptx.oxml.ns import qn
import os

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(HERE, "assets")
OUT = os.path.join(os.path.dirname(HERE), "GrowWithMe_H2i_Intake_Deck.pptx")

# ---------------------------------------------------------------- brand system
FOREST = RGBColor(0x0A, 0x23, 0x18)
GREEN = RGBColor(0x0D, 0x2A, 0x1C)
SAGE = RGBColor(0x43, 0x52, 0x48)
MUTED = RGBColor(0x9D, 0xB3, 0xA2)
LIME = RGBColor(0xC9, 0xF5, 0x6A)
CREAM = RGBColor(0xF8, 0xF7, 0xF0)
PAPER = RGBColor(0xEF, 0xF4, 0xE4)
WHITE = RGBColor(0xFF, 0xFF, 0xFF)
LINE = RGBColor(0xC6, 0xD5, 0xC9)

DISPLAY = "Georgia"
BODY = "Arial"

prs = Presentation()
prs.slide_width = Inches(13.333)
prs.slide_height = Inches(7.5)
BLANK = prs.slide_layouts[6]

W = 13.333
H = 7.5
M = 0.62
CW = W - 2 * M


# ---------------------------------------------------------------- helpers
def slide(bg=CREAM):
    s = prs.slides.add_slide(BLANK)
    fill = s.background.fill
    fill.solid()
    fill.fore_color.rgb = bg
    return s


def rect(s, x, y, w, h, color, radius=False, line=None, lw=1):
    shp = s.shapes.add_shape(
        MSO_SHAPE.ROUNDED_RECTANGLE if radius else MSO_SHAPE.RECTANGLE,
        Inches(x), Inches(y), Inches(w), Inches(h)
    )
    shp.fill.solid()
    shp.fill.fore_color.rgb = color
    if line is None:
        shp.line.fill.background()
    else:
        shp.line.color.rgb = line
        shp.line.width = Pt(lw)
    if radius:
        try:
            shp.adjustments[0] = 0.12
        except Exception:
            pass
    return shp


def line(s, x1, y1, x2, y2, color=LINE, width=1):
    shp = s.shapes.add_shape(
        MSO_SHAPE.RECTANGLE, Inches(x1), Inches(y1),
        Inches(max(x2 - x1, 0.001)), Inches(max(y2 - y1, 0.001))
    )
    shp.fill.solid()
    shp.fill.fore_color.rgb = color
    shp.line.fill.background()
    return shp


def text(s, x, y, w, h, value, size=16, color=FOREST, bold=False,
         font=BODY, align=PP_ALIGN.LEFT, valign=MSO_ANCHOR.TOP,
         spacing=1.15, italic=False, cap=False):
    box = s.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    tf = box.text_frame
    tf.word_wrap = True
    tf.margin_left = tf.margin_right = 0
    tf.margin_top = tf.margin_bottom = 0
    tf.vertical_anchor = valign
    for i, chunk in enumerate(str(value).split("\n")):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.alignment = align
        p.line_spacing = spacing
        p.space_after = Pt(0)
        r = p.add_run()
        r.text = chunk.upper() if cap else chunk
        r.font.name = font
        r.font.size = Pt(size)
        r.font.bold = bold
        r.font.italic = italic
        r.font.color.rgb = color
        if cap:
            r._r.get_or_add_rPr().set("spc", "180")
    return box


def rich(s, x, y, w, h, parts, align=PP_ALIGN.LEFT, spacing=1.15):
    """parts = list of (text, size, color, bold, font)"""
    box = s.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    tf = box.text_frame
    tf.word_wrap = True
    tf.margin_left = tf.margin_right = tf.margin_top = tf.margin_bottom = 0
    p = tf.paragraphs[0]
    p.alignment = align
    p.line_spacing = spacing
    for item in parts:
        t, sz, col, bd, ft = item
        r = p.add_run()
        r.text = t
        r.font.name = ft
        r.font.size = Pt(sz)
        r.font.bold = bd
        r.font.color.rgb = col
    return box


def image(s, name, x, y, w=None, h=None):
    path = os.path.join(ASSETS, name)
    kw = {}
    if w is not None:
        kw["width"] = Inches(w)
    if h is not None:
        kw["height"] = Inches(h)
    return s.shapes.add_picture(path, Inches(x), Inches(y), **kw)


def image_cover(s, name, x, y, w, h):
    """Fill a box, centre-cropping the image."""
    from PIL import Image
    path = os.path.join(ASSETS, name)
    iw, ih = Image.open(path).size
    target = w / h
    src = iw / ih
    pic = image(s, name, x, y, w=w, h=h)
    if src > target:
        crop = (1 - target / src) / 2
        pic.crop_left = crop
        pic.crop_right = crop
    else:
        crop = (1 - src / target) / 2
        pic.crop_top = crop
        pic.crop_bottom = crop
    return pic


def master(s, section, title, n, dark=False):
    fg = CREAM if dark else FOREST
    sub = MUTED if dark else SAGE
    rule = SAGE if dark else LINE
    text(s, M, 0.42, 9, 0.25, section, size=10.5, color=LIME if dark else SAGE,
         bold=True, cap=True)
    text(s, M, 0.78, CW, 0.62, title, size=30, color=fg, font=DISPLAY, bold=True)
    line(s, M, 1.52, W - M, 1.522, rule, 1)
    text(s, W - M - 2.6, 0.42, 2.6, 0.25, "GROWWITHME  /  H2i", size=9.5,
         color=sub, align=PP_ALIGN.RIGHT, cap=True)
    text(s, M, 7.06, 8, 0.22,
         "GrowWithMe by TOVO LABs  |  H2i HENT intake  |  18 Jan 2027",
         size=9, color=sub)
    text(s, W - M - 1, 7.06, 1, 0.22, f"{n:02d}", size=9, color=sub,
         align=PP_ALIGN.RIGHT)


def stat(s, x, y, w, value, label, note="", dark=False):
    text(s, x, y, w, 0.8, value, size=48, color=LIME if dark else FOREST,
         font=DISPLAY, bold=True)
    text(s, x, y + 0.86, w, 0.42, label, size=15, color=CREAM if dark else GREEN,
         bold=True, spacing=1.2)
    if note:
        text(s, x, y + 1.3, w, 0.5, note, size=11.5,
             color=MUTED if dark else SAGE, spacing=1.25)


def pill(s, x, y, w, label, fill=GREEN, fg=CREAM, size=11):
    rect(s, x, y, w, 0.36, fill, radius=True)
    text(s, x, y + 0.085, w, 0.22, label, size=size, color=fg, bold=True,
         align=PP_ALIGN.CENTER, cap=True)


def numbered(s, x, y, num, title, body, dark=False, accent=LIME):
    rect(s, x, y + 0.03, 0.46, 0.46, accent, radius=True)
    text(s, x, y + 0.11, 0.46, 0.25, f"{num:02d}", size=12,
         color=FOREST, bold=True, align=PP_ALIGN.CENTER)
    text(s, x + 0.68, y, 4.7, 0.36, title, size=17,
         color=CREAM if dark else FOREST, bold=True)
    text(s, x + 0.68, y + 0.42, 4.7, 0.68, body, size=13,
         color=MUTED if dark else SAGE, spacing=1.3)


# ================================================================= 01 COVER
s = slide(FOREST)
rect(s, 0, 0, 0.16, H, LIME)
# soft geometric motif
rect(s, 8.5, -1.4, 6.2, 6.2, GREEN, radius=True)
rect(s, 9.6, -0.4, 4.0, 4.0, SAGE, radius=True)
image(s, "logo_light.png", 9.05, 0.62, 3.35, 0.43)
text(s, M, 1.35, 7.6, 0.35, "HEALTH INNOVATION HUB  /  HENT INTAKE", size=11.5,
     color=LIME, bold=True, cap=True)
text(s, M, 1.9, 7.7, 1.5, "Care that works\nwhere the network doesn't",
     size=43, color=CREAM, font=DISPLAY, bold=True, spacing=1.06)
line(s, M, 3.72, M + 2.3, 3.724, LIME, 3)
text(s, M, 4.02, 7.2, 0.9,
     "GrowWithMe — an offline-first maternal and child health platform "
     "built in Northern Ghana", size=17.5, color=MUTED, spacing=1.3)
rect(s, M, 5.55, 7.45, 0.9, GREEN, radius=True)
text(s, M + 0.28, 5.72, 6.9, 0.28, "ABDUL HAFIS MOHAMMED", size=13,
     color=CREAM, bold=True, cap=True)
text(s, M + 0.28, 6.02, 6.9, 0.26,
     "Founder & CEO, TOVO LABs   |   18 January 2027", size=11.5,
     color=MUTED)
image_cover(s, "beneficiary.png", 9.05, 2.0, 3.35, 4.05)

# ================================================================= 02 AGENDA
s = slide(CREAM)
master(s, "The conversation", "What we will cover", 2)
items = [
    ("The context", "Maternal and child health in Northern Ghana, and where care breaks down."),
    ("The product", "A working offline-first platform, not a concept — and how the referral loop closes."),
    ("The evidence", "What is verified today, what is planned, and the supervised pilot we are preparing."),
    ("The collaboration", "Where H2i's mentorship, network and programmes could accelerate that pilot."),
]
for i, (t, b) in enumerate(items):
    y = 1.92 + i * 1.22
    numbered(s, M + 0.1, y, i + 1, t, b)
    if i < 3:
        line(s, M + 0.68, y + 1.02, W - M, y + 1.021, LINE, 1)

# ================================================================= 03 PROBLEM
s = slide(CREAM)
master(s, "01  /  The context", "The need is defined by the numbers", 3)
stat(s, M + 0.1, 1.95, 2.7, "234", "maternal deaths per\n100,000 live births", "Ghana national ratio; northern regions above average")
stat(s, M + 3.05, 1.95, 2.7, "~30%", "of children under five\nare stunted")
stat(s, M + 6.0, 1.95, 2.7, "3 in 4", "households face\nfood insecurity")
stat(s, M + 8.95, 1.95, 2.7, "1 in 4", "children receive a\nminimum acceptable diet")
line(s, M, 3.75, W - M, 3.751, LINE, 1)
text(s, M + 0.1, 4.02, 7.2, 0.36, "But the numbers are only half the story",
     size=21, color=FOREST, font=DISPLAY, bold=True)
text(s, M + 0.1, 4.55, 7.25, 1.6,
     "Long distances to facilities. Poor connectivity. Low literacy. "
     "Referrals that quietly die between CHPS compounds and hospitals. "
     "Working mothers miss immunisation, growth monitoring and ANC/PNC visits; "
     "facilities cannot see which families in their catchment are overdue.",
     size=14.5, color=SAGE, spacing=1.35)
rect(s, 8.6, 3.98, 4.1, 2.35, PAPER, radius=True)
text(s, 8.9, 4.22, 3.5, 0.3, "DEFINED WITH THE PEOPLE IT SERVES", size=10.5,
     color=SAGE, bold=True, cap=True)
text(s, 8.9, 4.65, 3.5, 1.45,
     "Mothers, CHPS nurses and community health volunteers in Northern Ghana "
     "defined this problem with us — not a desk assumption.",
     size=14, color=FOREST, spacing=1.32)
text(s, M, 6.62, 11, 0.24,
     "Source: GrowWithMe venture application (Nov 2026), citing Ghana national maternal and child health indicators.",
     size=9.5, color=SAGE)

# ================================================================= 04 WHY TOOLS FAIL
s = slide(PAPER)
master(s, "01  /  The context", "Why existing digital tools fail here", 4)
text(s, M + 0.1, 1.85, 11.8, 0.5,
     "Four assumptions that exclude the families with the greatest need",
     size=19, color=FOREST, font=DISPLAY, bold=True)
fails = [
    ("Assumes a smartphone", "Most tools need a data connection and a modern handset. The households we serve often have neither."),
    ("Assumes literacy", "Text-heavy symptom checkers and forms do not work for low-literacy caregivers."),
    ("Stops at advice", "They tell a mother what might be wrong, but do not trigger a real response from a facility."),
    ("Reports upward only", "Facility dashboards such as DHIMS2 summarise data for managers; they never reach the household."),
]
for i, (t, b) in enumerate(fails):
    x = M + 0.1 + (i % 2) * 6.05
    y = 2.6 + (i // 2) * 1.95
    rect(s, x, y, 5.65, 1.65, CREAM, radius=True)
    rect(s, x, y, 0.07, 1.65, LIME)
    text(s, x + 0.32, y + 0.22, 5.0, 0.36, t, size=17.5, color=FOREST, bold=True)
    text(s, x + 0.32, y + 0.68, 5.0, 0.82, b, size=13, color=SAGE, spacing=1.3)

# ================================================================= 05 SOLUTION
s = slide(FOREST)
master(s, "02  /  The product", "One platform, built for this context", 5, dark=True)
text(s, M + 0.1, 1.85, 7.1, 0.9,
     "Four capabilities that work with the data switched off",
     size=25, color=CREAM, font=DISPLAY, bold=True)
caps = [
    ("Triage", "IMCI-aligned questions for pregnancy and children under five, with deterministic danger rules."),
    ("Care calendar", "EPI-synced reminders for immunisation, Vitamin A, deworming, ANC/PNC and growth checks — spoken aloud."),
    ("Growth & nutrition", "WHO growth monitoring and Nana's Kitchen meal plans using locally available foods."),
    ("Nana", "A voice-first AI educator with a Ghanaian-elder persona; core commands work offline."),
]
for i, (t, b) in enumerate(caps):
    y = 2.9 + i * 0.98
    text(s, M + 0.12, y, 2.05, 0.32, t, size=15.5, color=LIME, bold=True)
    text(s, M + 2.2, y - 0.02, 5.35, 0.85, b, size=12.8, color=MUTED, spacing=1.28)
phone_y = 1.95
for i, name in enumerate(["triage.png", "calendar.png", "nana.png"]):
    x = 8.35 + i * 1.42
    rect(s, x - 0.05, phone_y - 0.05, 1.31, 3.62, GREEN, radius=True)
    image_cover(s, name, x, phone_y, 1.21, 3.52)
text(s, 8.35, 5.82, 4.2, 0.6,
     "Working Android app — shown live or on video at your convenience.",
     size=11.5, color=MUTED, spacing=1.3)

# ================================================================= 06 LOOP
s = slide(CREAM)
master(s, "02  /  The product", "The referral loop is what closes", 6)
text(s, M + 0.1, 1.85, 11.5, 0.45,
     "From a danger sign at home to a confirmed arrival at care",
     size=19, color=FOREST, font=DISPLAY, bold=True)
steps = [
    ("1", "Screen", "Caregiver answers adaptive triage questions — fully offline."),
    ("2", "Classify", "Deterministic danger rules own the verdict and can only raise an AI suggestion."),
    ("3", "Report", "One tap generates a structured PDF patient report."),
    ("4", "Refer", "SMS goes to the nearest geo-routed volunteer, CHPS compound and hospital."),
    ("5", "Track", "Every alert is tracked to facility arrival; misses trigger a nudge."),
]
box_w = 2.31
for i, (n, t, b) in enumerate(steps):
    x = M + 0.05 + i * 2.47
    rect(s, x, 2.62, box_w, 2.5, WHITE, radius=True)
    rect(s, x, 2.62, box_w, 0.09, LIME)
    text(s, x + 0.18, 2.9, 0.5, 0.4, n, size=26, color=SAGE, font=DISPLAY, bold=True)
    text(s, x + 0.18, 3.42, box_w - 0.36, 0.35, t, size=16, color=FOREST, bold=True)
    text(s, x + 0.18, 3.88, box_w - 0.36, 1.1, b, size=11.8, color=SAGE, spacing=1.28)
    if i < 4:
        text(s, x + box_w + 0.02, 3.6, 0.14, 0.3, "›", size=22, color=SAGE, bold=True)
rect(s, M + 0.05, 5.45, CW - 0.1, 0.82, GREEN, radius=True)
text(s, M + 0.32, 5.68, CW - 0.65, 0.4,
     "The same report that reaches the facility is the one a responder can navigate to — no app switch required.",
     size=14, color=CREAM)

# ================================================================= 07 DIFFERENTIATION
s = slide(PAPER)
master(s, "03  /  Why us", "Three things that are hard to copy", 7)
diffs = [
    ("Offline-first", "Triage, calendar, growth monitoring and core Nana commands run with data off. Connectivity and data credit stop being barriers.",
     "VERIFIED ON DEVICE"),
    ("Bounded AI", "A deterministic IMCI-aligned engine owns every verdict and can only raise, never lower, an AI suggestion. Decisions are auditable.",
     "SAFETY BY DESIGN"),
    ("Closed referral loop", "Most tools stop at 'alert sent'. We track each urgent case to confirmed arrival and nudge when visits are missed.",
     "MEASURABLE OUTCOME"),
]
for i, (t, b, tag) in enumerate(diffs):
    y = 1.92 + i * 1.66
    rect(s, M + 0.1, y, CW - 0.2, 1.45, CREAM, radius=True)
    rect(s, M + 0.1, y, 0.09, 1.45, LIME if i == 1 else GREEN)
    text(s, M + 0.42, y + 0.2, 3.4, 0.4, t, size=19, color=FOREST, font=DISPLAY, bold=True)
    text(s, M + 4.0, y + 0.17, 5.15, 0.95, b, size=13.5, color=SAGE, spacing=1.3)
    pill(s, W - M - 2.35, y + 0.52, 2.0, tag, fill=GREEN, fg=LIME, size=9.5)

# ================================================================= 08 SHIPPED
s = slide(CREAM)
master(s, "03  /  Why us", "Working product, not a pitch", 8)
text(s, M + 0.1, 1.85, 11.5, 0.4,
     "Shipped and verified end-to-end today", size=19, color=FOREST,
     font=DISPLAY, bold=True)
cols = [
    ("Caregiver app", ["Phone/OTP auth with consent-first onboarding",
                       "Offline child and pregnancy triage",
                       "EPI-synced care calendar",
                       "WHO growth monitoring",
                       "Nana's Kitchen meal plans"]),
    ("Response & evidence", ["Urgent geo-routed volunteer alerts",
                             "Structured PDF patient report",
                             "SMS referral with closure tracking",
                             "Facility dashboard API",
                             "Redesigned clinician risk report"]),
    ("Intelligence", ["Nana chat and voice, with voice selection",
                      "Natural and on-device voice modes",
                      "Offline basic helper fallback",
                      "Care Signals scan",
                      "Voice-first onboarding"]),
]
for i, (head, rows) in enumerate(cols):
    x = M + 0.1 + i * 4.16
    rect(s, x, 2.5, 3.9, 3.65, WHITE, radius=True)
    rect(s, x, 2.5, 3.9, 0.52, GREEN)
    text(s, x + 0.24, 2.64, 3.5, 0.26, head, size=13, color=CREAM, bold=True, cap=True)
    for j, r in enumerate(rows):
        y = 3.22 + j * 0.57
        rect(s, x + 0.26, y + 0.12, 0.09, 0.09, LIME, radius=True)
        text(s, x + 0.5, y, 3.18, 0.5, r, size=11.8, color=SAGE, spacing=1.2)
text(s, M + 0.1, 6.42, 11.5, 0.35,
     "Public code: github.com/pious2847/GrowWithMe   |   Live site: pious2847.github.io/GrowWithMe   |   Demo video and APK available now",
     size=11.5, color=FOREST, bold=True)

# ================================================================= 09 PILOT
s = slide(FOREST)
master(s, "04  /  The plan", "A supervised district pilot — 12 months", 9, dark=True)
phases = [
    ("MONTHS 1–3", "Foundation", "Register TOVO LABs. Sign a supervised-pilot agreement with GHS or the Northern Region Health Directorate. Complete consent and data-protection review."),
    ("MONTHS 4–6", "Launch", "Train about 40 community health workers. Open in one Northern Region district across roughly five CHPS facilities."),
    ("MONTHS 7–12", "Evidence", "Target 1,500–2,000 mother-child registrations. Timestamp every urgent alert to facility arrival. Measure EPI, ANC and PNC against district baseline."),
]
for i, (tag, t, b) in enumerate(phases):
    x = M + 0.1 + i * 4.16
    rect(s, x, 2.05, 3.9, 3.55, GREEN, radius=True)
    text(s, x + 0.26, 2.3, 3.4, 0.28, tag, size=10.5, color=LIME, bold=True, cap=True)
    text(s, x + 0.26, 2.75, 3.4, 0.45, t, size=22, color=CREAM, font=DISPLAY, bold=True)
    line(s, x + 0.26, 3.35, x + 3.6, 3.352, SAGE, 1)
    text(s, x + 0.26, 3.6, 3.38, 1.8, b, size=13, color=MUTED, spacing=1.35)
rect(s, M + 0.1, 5.9, CW - 0.2, 0.72, LIME, radius=True)
text(s, M + 0.35, 6.09, CW - 0.6, 0.35,
     "Deliverable: a pilot report and multi-district scale-up plan with GHS — plus open-source components.",
     size=13.5, color=FOREST, bold=True)

# ================================================================= 10 ASK
s = slide(CREAM)
master(s, "05  /  The ask", "What the $100,000 funds", 10)
text(s, M + 0.1, 1.9, 4.3, 0.9, "$100K", size=62, color=FOREST, font=DISPLAY, bold=True)
text(s, M + 0.1, 2.85, 4.3, 0.9,
     "to convert a working prototype into field evidence",
     size=17, color=SAGE, spacing=1.3)
line(s, M + 0.1, 3.85, M + 4.15, 3.852, LIME, 3)
text(s, M + 0.1, 4.1, 4.2, 1.2,
     "Revenue is not the near-term driver. A supervised district pilot, measured outcomes and a GHS scale-up pathway are.",
     size=13, color=SAGE, spacing=1.35)
uses = [
    ("Pilot operations", "CHW devices, training and field support"),
    ("SMS & data", "Referral messaging and connectivity costs"),
    ("Clinical review", "Content validation before the pilot"),
    ("Independent evaluation", "Outcome measurement against baseline"),
]
for i, (t, b) in enumerate(uses):
    y = 1.98 + i * 1.18
    rect(s, 5.25, y, 7.42, 1.0, WHITE, radius=True)
    rect(s, 5.25, y, 0.08, 1.0, LIME)
    text(s, 5.55, y + 0.16, 3.0, 0.3, t, size=15.5, color=FOREST, bold=True)
    text(s, 8.6, y + 0.18, 3.8, 0.55, b, size=12.5, color=SAGE, spacing=1.25)
text(s, M, 6.6, 11.5, 0.25,
     "Model: caregiver app free at point of use; institutional licences, donor subsidy and telecom zero-rating for sustainability.",
     size=10.5, color=SAGE)

# ================================================================= 11 H2I
s = slide(PAPER)
master(s, "06  /  Collaboration", "What we are asking H2i for", 11)
text(s, M + 0.1, 1.85, 11.5, 0.4,
     "Selected on the venture application — and two questions still unanswered",
     size=19, color=FOREST, font=DISPLAY, bold=True)
asks = [
    ("Mentorship", "Especially on clinical validation, health-system procurement and trial design."),
    ("Translational & commercialisation", "Turning a supervised pilot into a GHS scale-up and institutional procurement route."),
    ("Funding opportunities", "Bridging from prototype to field evidence; and the Mastercard Foundation African programme."),
    ("Network introductions", "Ghana Health Service, U of T public-health researchers, pilot funders, HENT community."),
]
for i, (t, b) in enumerate(asks):
    y = 2.48 + i * 0.95
    rect(s, M + 0.1, y, 7.3, 0.82, CREAM, radius=True)
    text(s, M + 0.36, y + 0.13, 3.1, 0.3, t, size=14.5, color=FOREST, bold=True)
    text(s, M + 3.55, y + 0.13, 3.6, 0.58, b, size=11.5, color=SAGE, spacing=1.22)
rect(s, 8.05, 2.48, 4.62, 3.68, FOREST, radius=True)
text(s, 8.35, 2.75, 4.0, 0.3, "TWO OPEN QUESTIONS", size=10.5, color=LIME,
     bold=True, cap=True)
text(s, 8.35, 3.2, 4.0, 0.85,
     "How does a Ghanaian venture formally join the HENT community?",
     size=15, color=CREAM, spacing=1.3)
line(s, 8.35, 4.18, 12.35, 4.182, SAGE, 1)
text(s, 8.35, 4.42, 4.0, 1.0,
     "What does a strong Health Innovation Festival 2027 pitch look like?",
     size=15, color=CREAM, spacing=1.3)
text(s, 8.35, 5.62, 4.0, 0.4,
     "Both were asked in our first email in October and remain unanswered.",
     size=11, color=MUTED, spacing=1.25)

# ================================================================= 12 CLOSE
s = slide(FOREST)
rect(s, 0, 0, 0.16, H, LIME)
text(s, M, 1.15, 10, 0.32, "LET'S BUILD THE EVIDENCE TOGETHER", size=11.5,
     color=LIME, bold=True, cap=True)
text(s, M, 1.75, 11.3, 1.3, "Ready for a supervised pilot.\nReady to show what works.",
     size=39, color=CREAM, font=DISPLAY, bold=True, spacing=1.08)
line(s, M, 3.55, M + 2.3, 3.552, LIME, 3)
rect(s, M, 3.95, 6.2, 1.75, GREEN, radius=True)
text(s, M + 0.3, 4.2, 5.6, 0.28, "ABDUL HAFIS MOHAMMED", size=12,
     color=CREAM, bold=True, cap=True)
text(s, M + 0.3, 4.6, 5.6, 0.85,
     "Founder & CEO, TOVO LABs\n059 988 0977  |  abdulhafis2847@gmail.com",
     size=13, color=MUTED, spacing=1.35)
rect(s, 7.1, 3.95, 5.55, 1.75, GREEN, radius=True)
text(s, 7.4, 4.2, 4.9, 0.28, "H2i HENT INTAKE MEETING", size=12,
     color=CREAM, bold=True, cap=True)
text(s, 7.4, 4.6, 4.9, 0.85,
     "18 January 2027  |  9:00–10:00 AM ET\nZoom ID 811 1187 0427",
     size=13, color=MUTED, spacing=1.35)
text(s, M, 6.55, 11.5, 0.3,
     "GrowWithMe by TOVO LABs   |   github.com/pious2847/GrowWithMe   |   pious2847.github.io/GrowWithMe",
     size=10.5, color=MUTED)

prs.save(OUT)
print("Saved:", OUT)
print("Slides:", len(prs.slides.__iter__.__self__._sldIdLst))
