"""Expanded 2027 investor / partner outreach for GrowWithMe by TOVO LABs.

Built from verified public sources gathered on 16 Dec 2026. Every address below
is published by the organisation itself or by a reputable directory, and each
target carries an explicit fit note. Nothing is sent unless --confirm is used.

Usage (from repo root):
  python doc/outreach/send_expanded_outreach.py --export-drafts
  python doc/outreach/send_expanded_outreach.py --dry-run
  python doc/outreach/send_expanded_outreach.py --dry-run --ids AMA,VILGRO
  python doc/outreach/send_expanded_outreach.py --confirm --gap 150

Credentials: %TEMP%/opencode/smtp_tovolabs.json (never commit).
"""
import argparse
import csv
import html
import os
import sys
import time
from datetime import datetime
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from smtp_lib import SIGNOFF_HTML, SIGNOFF_TEXT, build_email, load_creds, send  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
VIDEO = ROOT / "demo-video/growwithme-outreach/renders/GrowWithMe-Demo-TOVO-LABs.mp4"
ONEPAGER = ROOT / "doc/outreach/GrowWithMe_H2i_One_Pager.pdf"
BRIEF = ROOT / "docs/GrowWithMe_Investor_Brief.pdf"
SEND_LOG = ROOT / "doc/outreach/send_log.csv"
DRAFTS = ROOT / "doc/outreach/expanded_outreach_drafts_2026-12-17.md"
SITE = "https://pious2847.github.io/GrowWithMe/"
GITHUB = "https://github.com/pious2847/GrowWithMe"

FEATURES = [
    "Offline IMCI-aligned triage for pregnancy and children under five — correct danger-sign verdicts with the network disabled.",
    "A spoken care calendar synced to Ghana's EPI schedule, designed for low-literacy caregivers.",
    "Nana, a voice-first health educator whose core commands work in airplane mode and never issue a diagnosis.",
    "WHO growth monitoring with automatic malnutrition flags, using locally relevant foods and measures.",
    "A closed referral loop: one tap sends a structured PDF patient report by SMS to the volunteer, CHPS compound and hospital, then tracks the case to confirmed arrival.",
    "Facility visibility into missed visits, growth faltering and lost-to-follow-up families.",
]


# id, org, email, tier, subject, intro, fit, ask
TARGETS = [
    dict(
        id="AMA", org="Alliance for Medical Access", email="info@medicalaccess.org", tier="A",
        subject="GrowWithMe — Stream A / Stream B submission, 2027 Call for Proposals (offline maternal & digital health, Ghana)",
        intro="I am Abdul Hafis Mohammed, founder and CEO of TOVO LABs, a Ghanaian software studio. GrowWithMe is a working offline-first care companion for mothers and children under five in Northern Ghana. I am writing about your 2027 Call for Proposals, which closes 15 January 2027 — Stream A (Maternal & Child Health) and Stream B (Digital Health) map directly onto what we have built.",
        fit="GrowWithMe combines decentralised antenatal follow-up and child nutrition / immunisation tracking with a digital referral record: a danger-sign verdict is reached offline, a structured PDF patient report is SMSed to the facility, and the case is tracked to confirmed arrival. It fits both streams at once. One eligibility point we will confirm before submitting: the call asks for a registered organisation with a genuine presence in the target geography, and Ghana is not listed among your named partner countries — we would appreciate guidance on whether a Ghanaian entity can apply this round.",
        ask="We would value confirmation of Ghana eligibility and, if applicable, a short call to walk through the project dossier and provisional budget. We are founder-funded and pre-revenue; we are not claiming field outcomes yet. The funds would support a supervised district pilot in Northern Ghana.",
    ),
    dict(
        id="VILGRO", org="Villgro Africa", email="info@villgroafrica.org", tier="A",
        subject="GrowWithMe — offline-first maternal & child health venture (Ghana), enquiry for the next MedTech / health call",
        intro="I am Abdul Hafis Mohammed, founder of TOVO LABs in Ghana. GrowWithMe is an offline-first maternal and child health platform built for Northern Ghana, and I saw that maternal, newborn and child health technologies are an explicit focus of your MedTech and impact programmes. I am writing to introduce the product and ask about the next application window.",
        fit="Our core value is the closed referral loop: offline IMCI-aligned triage produces a danger-sign verdict, one tap generates a PDF patient report sent by SMS to volunteers, the CHPS compound and the referral hospital, and the case is followed to confirmed arrival. The rules engine — not the AI — owns the verdict and can only raise a suggestion, which matters for clinical review. We are pre-revenue with a working APK; the overarching next call appears to favour revenue-generating ventures, so we would welcome an honest read on stage fit.",
        ask="Could you point us to the right call for a prototype-stage, Ghana-registered venture, or to the person handling health ventures for West Africa? A 20-minute call would be enough. The demo video and one-page brief are attached.",
    ),
    dict(
        id="FUTURIZE", org="Futurize Incubator", email="hello@futurize.studio", tier="A",
        subject="GrowWithMe — application enquiry, Women & Maternal Health track (April 2027 cohort)",
        intro="I am Abdul Hafis Mohammed, founder of TOVO LABs, and I am writing about GrowWithMe — an offline-first care companion for mothers and children under five in Northern Ghana. I understand your next incubator applications open 1 April 2027 and that maternal health is a named track. We intend to apply and would like to introduce the venture ahead of the window.",
        fit="GrowWithMe is already a working Android product: offline triage, a spoken EPI care calendar, WHO growth monitoring, a voice-first educator and a referral flow that sends a PDF patient report by SMS and tracks the case to facility arrival. We have two complementary technical founders, a tested prototype and a clear 12-month supervised pilot plan with Ghana Health Service. We are honest that we are pre-revenue and have no field outcomes yet — generating that evidence is exactly what the cohort would fund.",
        ask="Would you confirm the 1 April 2027 date and the application route, and let us know if a Ghana-registered, pre-revenue team with a working prototype is eligible? The 2¾-minute demo and one-page brief are attached.",
    ),
    dict(
        id="HELPMUM", org="HelpMum Innovation Fund", email="info@helpmum.org", tier="A",
        subject="GrowWithMe — offline maternal & infant care from Northern Ghana (fund enquiry)",
        intro="I am Abdul Hafis Mohammed, founder of TOVO LABs in Ghana. GrowWithMe is a working offline-first platform for mothers and children under five in Northern Ghana. Your fund's dedicated focus on maternal and infant health across Africa is the closest mandate we have found, so I am introducing the product and asking about the next call.",
        fit="The product addresses the referral gap that kills rural pregnancies: danger signs are triaged with no network, a structured PDF patient report is sent by SMS to the nearest volunteer, CHPS compound and hospital, and each case is tracked to confirmed arrival. Mothers also get a spoken EPI/ANC calendar because literacy and data credit cannot be assumed. We have verified the full flow on physical Android devices and have not yet run a field trial.",
        ask="Could you let us know when the next funding window opens and whether a Ghana-based pre-revenue venture with a working prototype is eligible? A short call would be very welcome. Demo video and one-page brief are attached.",
    ),
    dict(
        id="GCC", org="Grand Challenges Canada — Stars in RMNCH", email="stars@grandchallenges.ca", tier="A",
        subject="GrowWithMe — Stars in RMNCH enquiry: offline referral loop for Northern Ghana",
        intro="I am Abdul Hafis Mohammed, founder and CEO of TOVO LABs, a Ghanaian software studio. GrowWithMe is a working offline-first care companion for mothers and children under five in Northern Ghana, and I am writing to ask about the Stars in Reproductive, Maternal, Newborn and Child Health programme and its next application window.",
        fit="Our contribution to RMNCH is continuity of care when the network is absent: offline triage, a spoken ANC/PNC and immunisation calendar, WHO growth monitoring, and a structured PDF patient report dispatched by SMS to responders and the facility, with every urgent case followed to confirmed arrival. The deterministic rules engine owns the verdict and can only raise an AI suggestion — an auditable safety floor for clinical review. The product is device-verified; field evidence is the next stage.",
        ask="Would you confirm the next Stars in RMNCH window and whether a Ghanaian founder-led venture at prototype stage can apply? We would value 20 minutes with the relevant programme lead. Demo video and one-page brief are attached.",
    ),
    dict(
        id="CBIV", org="Cross-Border Impact Ventures", email="info@crossborder.ventures", tier="A",
        subject="GrowWithMe — women's & children's health technology from Ghana (intro + fit check)",
        intro="I am Abdul Hafis Mohammed, founder of TOVO LABs in Ghana. GrowWithMe is an offline-first digital health platform for mothers and children under five in Northern Ghana. Your focus on technologies for women's, children's and adolescents' health is precisely the population we serve, so I am introducing the venture and checking whether there is a fit with your investment thesis.",
        fit="We built for the lowest-connectivity, lowest-literacy setting: offline IMCI-aligned triage, a spoken EPI care calendar, WHO growth monitoring, and a closed referral loop where a PDF patient report is SMSed to responders and the facility then tracked to confirmed arrival. A deterministic rules engine — never the language model — owns every verdict. We have a working APK and verified the journey end to end on physical devices; we are pre-revenue with no field outcomes yet.",
        ask="Would you be open to a 20-minute call, or is there a better person for early-stage African digital health? Attached: a 2¾-minute demo and a one-page brief. Full investor brief: " + SITE,
    ),
    dict(
        id="SAVECHILDREN", org="Save the Children — Immunisation Accelerator", email="immunisationaccelerator@savethechildren.org.uk", tier="A",
        subject="GrowWithMe — EPI-linked spoken care calendar, Ghana (interest in next Immunisation Accelerator call)",
        intro="I am Abdul Hafis Mohammed, founder of TOVO LABs in Ghana. GrowWithMe is an offline-first maternal and child health app. One of its core modules is a care calendar synced to Ghana's EPI schedule that speaks each visit aloud for low-literacy caregivers, and I am writing to register interest in the next Immunisation Accelerator call.",
        fit="The calendar schedules immunisation, ANC/PNC, Vitamin A and deworming by child age and works with the network switched off. It sits inside a wider referral loop: when triage finds a danger sign, a PDF patient report is SMSed to the facility and volunteers and the case is tracked to confirmed arrival. The full flow has been verified on Android devices; we have not yet measured field outcomes and would use accelerator support to do so in a supervised district pilot.",
        ask="Could you add us to the notification list for the next call, and tell us whether a Ghana-based venture with a working prototype but no field data is eligible? Demo video and one-page brief are attached.",
    ),
    dict(
        id="TIMBUKTOO", org="timbuktoo HealthTech Launchpad (UNDP)", email="loretta.awiapo@undp.org", tier="A",
        subject="GrowWithMe — Ghana healthtech prototype with AI, enquiry about Cohort 3 / 4",
        intro="I am Abdul Hafis Mohammed, founder of TOVO LABs in Ghana. GrowWithMe is an offline-first maternal and child health platform built in Ghana for Northern Ghana. I understand the timbuktoo HealthTech Launchpad takes rolling applications with cohorts from March and June 2027, and that AI in healthcare and digital health are in scope.",
        fit="We have a working prototype and MVP, a Ghana-based team and a defined care pathway: offline triage, spoken EPI calendar, WHO growth monitoring and an SMS/PDF referral loop tracked to confirmed arrival. Our AI is deliberately bounded — a deterministic IMCI-aligned rules engine owns the verdict and can only raise a language-model suggestion — which we believe is the right posture for frontline health AI. We are founder-funded and pre-revenue, with device verification but no field trial yet.",
        ask="Could you confirm the eligibility rules and application route for Cohort 3 or 4, and whether a pre-revenue Ghana venture is a fit? Attached: demo video and one-page brief; the full brief is at " + SITE,
    ),
    dict(
        id="I3", org="Investing in Innovation (i3) — Salient Advisory", email="hello@salientadvisory.com", tier="A",
        subject="GrowWithMe — Ghana offline-first healthtech seeking i3 grant guidance",
        intro="I am Abdul Hafis Mohammed, founder of TOVO LABs in Ghana. GrowWithMe is a working offline-first platform for mothers and children under five in Northern Ghana. I am writing to Salient Advisory as coordinator of the Investing in Innovation fund to ask about eligibility and the next application window.",
        fit="We are a Ghana-registered venture with a working Android product: offline IMCI-aligned triage, a spoken EPI care calendar, WHO growth monitoring and a closed referral loop that sends a PDF patient report by SMS and tracks the case to facility arrival. We have no field outcomes yet; a supervised district pilot is the next step and is what grant support would fund. We also have a live investor brief with architecture and pilot plan.",
        ask="Could you tell us when i3 expects to reopen and whether a prototype-stage, pre-revenue Ghana venture is eligible? Happy to send the technical dossier or take a 20-minute call. Demo and one-page brief attached.",
    ),
    dict(
        id="HTHA", org="HealthTech Hub Africa", email="info@thehealthtech.org", tier="A",
        subject="GrowWithMe — offline maternal & child health platform from Ghana (accelerator enquiry)",
        intro="I am Abdul Hafis Mohammed, founder of TOVO LABs in Ghana. GrowWithMe is an offline-first digital health platform serving mothers and children under five in Northern Ghana. I am writing to ask about HealthTech Hub Africa's next accelerator cycle and whether our stage is a fit.",
        fit="Our platform works where data and literacy are scarce: triage runs with no network, the EPI calendar is spoken aloud, and urgent cases produce a PDF patient report sent by SMS to responders and the facility, tracked to confirmed arrival. A deterministic rules engine owns clinical verdicts and can only raise an AI suggestion. We have a working APK and device-verified end-to-end flows, but no field trial yet.",
        ask="Could you share the next application window and eligibility criteria, or point us to the right programme lead? Demo video and one-page brief are attached; full brief at " + SITE,
    ),
    dict(
        id="MEST", org="MEST / Meltwater Foundation", email="info@meltwater.org", tier="B",
        subject="GrowWithMe — Ghana-built offline health AI, introducing a venture to MEST",
        intro="I am Abdul Hafis Mohammed, a Ghanaian software engineer and founder of TOVO LABs. I know MEST has already incubated maternal-health AI ventures in Ghana, including a voice-led postpartum companion, so I am introducing GrowWithMe: an offline-first care platform for mothers and children under five in Northern Ghana.",
        fit="GrowWithMe is fully built and device-verified: offline triage, a spoken EPI calendar, WHO growth monitoring, a voice-first educator whose core commands run without data, and a referral loop that sends a PDF patient report by SMS and follows the case to facility arrival. We are a solo technical founder, founder-funded and pre-revenue, with no field outcomes yet. I understand the 2027 AI programme window has closed, so this is an introduction rather than a late application.",
        ask="If there is a relevant 2027/2028 programme, an investor introduction, or a mentor who has scaled Ghanaian health AI, I would value a pointer. Attached: demo video and one-page brief. Full brief: " + SITE,
    ),
    dict(
        id="EHA", org="EHA Impact Ventures", email="evelyn@eha.ventures", tier="B",
        subject="GrowWithMe — women-led offline health venture from Ghana (intro)",
        intro="I am Abdul Hafis Mohammed, founder of TOVO LABs in Ghana, writing to introduce GrowWithMe — an offline-first maternal and child health platform for Northern Ghana — and to ask whether it fits your gender-lens health investment mandate.",
        fit="GrowWithMe serves mothers and children under five in a setting where connectivity, literacy and distance determine whether care arrives. The product runs offline triage, a spoken immunisation and ANC calendar, growth monitoring and an SMS/PDF referral loop tracked to confirmed arrival. It is working and device-verified, but pre-revenue with no field data yet; we are raising to run a supervised district pilot and produce that evidence.",
        ask="Would a short call with whoever reviews early-stage West African health ventures be possible? If the stage is too early, a pointer to a more suitable fund would still help. Demo and one-page brief attached.",
    ),
    dict(
        id="NOVASTAR", org="Novastar Ventures", email="info@novastarventures.com", tier="B",
        subject="GrowWithMe — mass-market offline health platform, Ghana (intro from founder)",
        intro="I am Abdul Hafis Mohammed, founder of TOVO LABs in Ghana. GrowWithMe is an offline-first care companion for mothers and children under five in Northern Ghana. Novastar's focus on essential services for the mass market is the reason I am writing — this is a product built for families with no data credit and no assumption of literacy.",
        fit="The caregiver app is free and works offline: triage, a spoken EPI calendar, WHO growth monitoring and an urgent referral path that sends a PDF patient report by SMS and tracks the case to facility arrival. The institutional revenue model is per-facility and per-CHW licensing to Ghana Health Service and districts. We are at working-prototype stage, founder-funded, pre-revenue, with device verification but no field outcomes — the $100K round we are preparing funds the supervised pilot that would produce them.",
        ask="I would value an honest read on whether this stage is investable for you, or a pointer to the right person for early-stage health. Demo video and one-page brief attached; full brief at " + SITE,
    ),
    dict(
        id="FIVE35", org="Five35 Ventures", email="info@five35.ventures", tier="B",
        subject="GrowWithMe — Ghana healthtech with a gender lens (intro / fit check)",
        intro="I am Abdul Hafis Mohammed, founder of TOVO LABs in Ghana, writing to introduce GrowWithMe — an offline-first maternal and child health platform for Northern Ghana — and to check whether it fits Five35's gender-lens, technology-led thesis.",
        fit="GrowWithMe is designed around the caregiver, typically a mother with a low-end Android phone, no data credit and limited literacy: triage and the EPI care calendar work offline and speak aloud, and urgent cases generate a PDF patient report sent by SMS to responders and the facility, then tracked to confirmed arrival. We have a working APK and end-to-end device verification; we are pre-revenue and have not yet run a field trial.",
        ask="Would you be open to a 20-minute introduction call, or is there a more suitable contact for pre-revenue African healthtech? Demo video and one-page brief are attached.",
    ),
    dict(
        id="AHB", org="Africa Health Business", email="info@africahb.com", tier="B",
        subject="GrowWithMe — Ghana offline health venture seeking investor / partner introductions",
        intro="I am Abdul Hafis Mohammed, founder of TOVO LABs in Ghana. GrowWithMe is an offline-first maternal and child health platform built for Northern Ghana. I am writing to Africa Health Business because your advisory work sits at the intersection of African health ventures and capital, and introductions matter more to us at this stage than a cold list of funds.",
        fit="We have a working Android product with no-network triage, a spoken Ghana EPI care calendar, WHO growth monitoring and a closed referral loop that sends a PDF patient report by SMS and tracks the case to facility arrival. We are founder-funded, pre-revenue, device-verified but without field outcomes yet, and preparing a $100K supervised district pilot with Ghana Health Service conversations underway.",
        ask="If you see a genuine fit with investors, pilot partners or health-system stakeholders you advise, I would value a short call or an introduction. Attached: a 2¾-minute demo and a one-page brief; full brief at " + SITE,
    ),
]


def p(text):
    return "<p style='margin:0 0 12px;font-size:14px;line-height:1.6;color:#1b2430;'>" + html.escape(text) + "</p>"


def compose(t):
    subject = t["subject"]
    parts = [
        p("Dear " + t["org"] + " team,"),
        p(t["intro"]),
        p("What is working today:"),
        "<ul style='margin:0 0 12px 18px;padding:0;font-size:14px;line-height:1.6;color:#1b2430;'>"
        + "".join("<li style='margin-bottom:6px;'>" + html.escape(f) + "</li>" for f in FEATURES)
        + "</ul>",
        p(t["fit"]),
        p(t["ask"]),
        p("Attachments: a 2¾-minute demo video and a one-page brief. Live investor brief: " + SITE
          + " | Public repository: " + GITHUB),
        SIGNOFF_HTML,
    ]
    text = (
        "Dear " + t["org"] + " team,\n\n" + t["intro"] + "\n\n"
        + "What is working today:\n" + "\n".join("- " + f for f in FEATURES) + "\n\n"
        + t["fit"] + "\n\n" + t["ask"] + "\n\n"
        + "Attachments: a 2¾-minute demo video and a one-page brief.\n"
        + "Live investor brief: " + SITE + "\nPublic repository: " + GITHUB + "\n\n"
        + SIGNOFF_TEXT
    )
    return subject, "".join(parts), text


def export_drafts():
    lines = [
        "# Expanded GrowWithMe outreach drafts — 17 December 2026",
        "",
        "Prepared from verified public research on 2027 African digital-health and maternal/child-health "
        "opportunities. Every address below is publicly published. Tier A = direct MNCH or digital-health "
        "mandate / live window; Tier B = strategic fit or introduction request. No claims of field outcomes "
        "are made. All messages link to the live investor brief and attach the 2¾-minute demo video and "
        "one-page PDF.",
        "",
        "| ID | Organisation | Email | Tier |",
        "| --- | --- | --- | --- |",
    ]
    lines += ["| {id} | {org} | {email} | {tier} |".format(**t) for t in TARGETS]
    lines += ["", "---", ""]
    for t in TARGETS:
        subject, _, text = compose(t)
        lines += [
            "## " + t["id"] + " — " + t["org"],
            "",
            "**To:** " + t["email"] + "  ",
            "**Subject:** " + subject,
            "",
            "```text",
            text,
            "```",
            "",
        ]
    DRAFTS.write_text("\n".join(lines), encoding="utf-8")
    print("Drafts written to", DRAFTS)


def log_send(row):
    with open(SEND_LOG, "a", newline="", encoding="utf-8") as f:
        csv.writer(f).writerow(row)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--confirm", action="store_true", help="actually send; default is dry run")
    ap.add_argument("--dry-run", action="store_true", help="print composed emails without sending")
    ap.add_argument("--export-drafts", action="store_true", help="write the drafts markdown file")
    ap.add_argument("--ids", default="", help="comma-separated target IDs, e.g. AMA,VILGRO")
    ap.add_argument("--gap", type=int, default=150, help="seconds between sends (default 150)")
    ap.add_argument("--no-attachments", action="store_true", help="send links only")
    a = ap.parse_args()

    if a.export_drafts:
        export_drafts()
        return

    selected = [t for t in TARGETS if not a.ids or t["id"] in {x.strip() for x in a.ids.split(",")}]
    if not selected:
        print("No targets matched.")
        return

    attachments = [] if a.no_attachments else [str(p) for p in (VIDEO, ONEPAGER) if p.exists()]
    for pth in attachments:
        if not Path(pth).exists():
            print("Missing attachment:", pth)
            return

    print("Targets:", ", ".join(t["id"] for t in selected))
    print("Attachments:", [Path(x).name for x in attachments] or "none (links only)")

    if not a.confirm:
        for t in selected:
            subject, _, text = compose(t)
            print("\n--- " + t["id"] + " -> " + t["email"] + " ---")
            print("SUBJECT:", subject)
            print("BODY:\n" + text[:900] + "\n... [truncated]")
        print("\nDRY RUN ONLY — nothing sent. Use --confirm to send.")
        return

    creds = load_creds()
    print("Sending from", creds["email"])
    stamp = datetime.now().isoformat(timespec="seconds")
    for i, t in enumerate(selected):
        try:
            subject, body_html, body_text = compose(t)
            msg, creds = build_email(t["email"], subject, body_html, body_text, attachments=attachments)
            refused = send(msg, creds)
            status = "sent" if not refused else "deferred"
            note = "expanded-2027 batch; " + ", ".join(Path(x).name for x in attachments)
            log_send([stamp, t["id"], t["org"], t["email"], status, note])
            print(f"[{i + 1}/{len(selected)}] {t['id']} -> {t['email']}: {status}")
        except Exception as exc:  # noqa: BLE001 - log and continue to next recipient
            log_send([stamp, t["id"], t["org"], t["email"], "failed", str(exc)[:200]])
            print(f"[{i + 1}/{len(selected)}] {t['id']} -> {t['email']}: FAILED {exc}")
        if i < len(selected) - 1 and a.gap:
            time.sleep(a.gap)


if __name__ == "__main__":
    main()
