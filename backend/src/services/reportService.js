const fs = require('fs');
const path = require('path');
const PDFDocument = require('pdfkit');
const cloudinary = require('cloudinary').v2;
const Assessment = require('../models/Assessment');
const Pregnancy = require('../models/Pregnancy');
const logger = require('../utils/logger');

/**
 * Compiles a clinician-facing PDF risk report for an urgent assessment:
 * patient details, danger signs, assessment answers, and recent history —
 * uploaded to Cloudinary so the link travels by SMS to the hospital where
 * the patient does her checks, closing the follow-up loop.
 * Returns the hosted URL, or null on any failure (reports are best-effort).
 */
async function buildRiskReport(caregiver, assessment, coordinates) {
  try {
    const [history, pregnancy] = await Promise.all([
      Assessment.find({
        owner: caregiver._id,
        deleted: false,
        _id: { $ne: assessment._id },
      })
        .sort({ completedAt: -1 })
        .limit(6)
        .lean(),
      assessment.pregnancy
        ? Pregnancy.findById(assessment.pregnancy).lean()
        : Promise.resolve(null),
    ]);

    const pdf = await renderPdf(caregiver, assessment, history, pregnancy, coordinates);
    const uploaded = await new Promise((resolve, reject) => {
      const stream = cloudinary.uploader.upload_stream(
        {
          folder: 'growwithme/reports',
          resource_type: 'raw',
          format: 'pdf',
          public_id: `risk-report-${assessment._id}`,
        },
        (err, result) => (err ? reject(err) : resolve(result))
      );
      stream.end(pdf);
    });
    logger.info(`[report] risk report uploaded: ${uploaded.secure_url}`);
    return uploaded.secure_url;
  } catch (err) {
    logger.error('[report] failed to build risk report:', err.message);
    return null;
  }
}

/* -------------------------------------------------------------------------- */
/*  Design tokens                                                              */
/* -------------------------------------------------------------------------- */

const NAVY = '#12263F';
const INK = '#1B2B3A';
const TEAL = '#0E8577';
const BLUE = '#1A5B8C';
const RED = '#B3261E';
const AMBER = '#A85A00';
const MUTED = '#5E6F7E';
const LINE = '#D9E1E7';
const SOFT = '#F4F7F9';
const SOFT_RED = '#FCEDEB';
const SOFT_BLUE = '#EDF4F9';
const WHITE = '#FFFFFF';

const MONTHS = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

const FONT_DIR = path.join(__dirname, '..', 'assets', 'fonts');
const LIGHT_LOGO = path.join(
  __dirname,
  '..',
  'assets',
  'brand',
  'growwithme-logo-light.png'
);
const hasLogo = () => fs.existsSync(LIGHT_LOGO);

/** Fonts are bundled with the backend; fall back to PDF base fonts if absent. */
function setupFonts(doc) {
  try {
    doc.registerFont('GW-Regular', path.join(FONT_DIR, 'inter-latin-500-normal.ttf'));
    doc.registerFont('GW-Bold', path.join(FONT_DIR, 'inter-latin-700-normal.ttf'));
    doc.registerFont('GW-Heavy', path.join(FONT_DIR, 'inter-latin-800-normal.ttf'));
    doc.registerFont('GW-Mono', path.join(FONT_DIR, 'jetbrains-mono-latin-500-normal.ttf'));
    return {
      regular: 'GW-Regular',
      bold: 'GW-Bold',
      heavy: 'GW-Heavy',
      mono: 'GW-Mono',
      custom: true,
    };
  } catch (err) {
    logger.warn('[report] bundled fonts unavailable, using base fonts:', err.message);
    return {
      regular: 'Helvetica',
      bold: 'Helvetica-Bold',
      heavy: 'Helvetica-Bold',
      mono: 'Courier',
      custom: false,
    };
  }
}

/* -------------------------------------------------------------------------- */
/*  Formatting helpers                                                         */
/* -------------------------------------------------------------------------- */

function subjectLabel(subjectType) {
  if (subjectType === 'child') return 'A child under 5';
  if (subjectType === 'pregnancy') return 'A pregnant mother';
  return 'A mother';
}

function riskColor(level) {
  if (level === 'urgent') return RED;
  if (level === 'moderate') return AMBER;
  return TEAL;
}

function toDate(value) {
  if (!value) return null;
  const date = value instanceof Date ? value : new Date(value);
  return Number.isNaN(date.getTime()) ? null : date;
}

function fmtDate(value) {
  const date = toDate(value);
  if (!date) return 'Not provided';
  return `${String(date.getUTCDate()).padStart(2, '0')} ${
    MONTHS[date.getUTCMonth()]
  } ${date.getUTCFullYear()}`;
}

function fmtTime(value) {
  const date = toDate(value);
  if (!date) return '--:-- UTC';
  return `${String(date.getUTCHours()).padStart(2, '0')}:${String(
    date.getUTCMinutes()
  ).padStart(2, '0')} UTC`;
}

function fmtDateTime(value) {
  const date = toDate(value);
  return date ? `${fmtDate(date)} · ${fmtTime(date)}` : 'Not provided';
}

function text(value, fallback = '—') {
  if (value === undefined || value === null || value === '') return fallback;
  if (value instanceof Date) return fmtDate(value);
  return String(value);
}

function shortRef(id) {
  const value = String(id || '');
  return value.length > 8 ? value.slice(-8).toUpperCase() : value.toUpperCase() || 'N/A';
}

function gestationalAge(pregnancy, assessment) {
  if (!pregnancy || !pregnancy.lastMenstrualPeriod) return null;
  const start = toDate(pregnancy.lastMenstrualPeriod);
  const end = toDate(assessment.completedAt) || new Date();
  if (!start || !start.getTime() || end < start) return null;
  const days = Math.floor((end - start) / 86400000);
  if (days > 300) return null;
  return `${Math.floor(days / 7)} weeks ${days % 7} days`;
}

/* -------------------------------------------------------------------------- */
/*  PDF rendering                                                              */
/* -------------------------------------------------------------------------- */

function renderPdf(caregiver, assessment, history, pregnancy, coordinates, knownPages = 0) {
  return new Promise((resolve) => {
    const doc = new PDFDocument({
      size: 'A4',
      margins: { top: 0, bottom: 0, left: 0, right: 0 },
      autoFirstPage: true,
      info: {
        Title: `GrowWithMe Clinical Risk Report — ${shortRef(assessment._id)}`,
        Author: 'GrowWithMe',
        Subject: 'Urgent maternal and child health triage summary',
        Keywords: 'triage, maternal health, risk report, GrowWithMe',
      },
    });

    // PDFKit flushes pages as they are added, so the total is discovered on
    // a first pass and reused on the final pass for "Page X of Y" footers.
    const chunks = [];
    let pageCount = 1;
    doc.on('pageAdded', () => { pageCount += 1; });

    const F = setupFonts(doc);
    const W = doc.page.width;
    const H = doc.page.height;
    const M = 42;
    const CONTENT_W = W - M * 2;
    const BOTTOM = H - 62;
    const ref = shortRef(assessment._id);
    const generated = new Date();

    const set = (font, size, color) => {
      doc.font(F[font] || F.regular).fontSize(size).fillColor(color);
      return doc;
    };

    /* --- Running furniture ------------------------------------------------ */

    const drawRunningHeader = () => {
      doc.rect(0, 0, W, 44).fill(NAVY);
      doc.rect(0, 0, 5, 44).fill(TEAL);
      if (hasLogo()) {
        doc.image(LIGHT_LOGO, M, 13, { width: 92 });
      } else {
        set('bold', 11, WHITE).text('GrowWithMe', M, 14);
      }
      set('mono', 7.2, '#9CC4C0').text('CLINICAL RISK REPORT', M, 29);
      set('mono', 7.5, '#C6D4DF').text(`REF ${ref}`, W - M - 160, 18, {
        width: 160,
        align: 'right',
      });
      doc.y = 62;
    };

    const drawCoverHeader = () => {
      doc.rect(0, 0, W, 100).fill(NAVY);
      doc.rect(0, 0, 6, 100).fill(TEAL);

      if (hasLogo()) {
        doc.image(LIGHT_LOGO, M, 20, { width: 172 });
      } else {
        set('bold', 16.5, WHITE).text('GrowWithMe', M, 24);
      }
      set('mono', 7.4, '#9CC4C0').text(
        'MATERNAL & CHILD CARE PLATFORM',
        M,
        52
      );

      set('mono', 8, '#D8E3EB').text('CLINICAL RISK REPORT', W - M - 210, 24, {
        width: 210,
        align: 'right',
      });
      set('mono', 7.2, '#9CC4C0').text('CONFIDENTIAL · FOR CLINICAL USE', W - M - 210, 40, {
        width: 210,
        align: 'right',
      });
      set('mono', 7.2, '#9CC4C0').text(
        `ISSUED ${fmtDate(generated)} · ${fmtTime(generated)}`,
        W - M - 210,
        56,
        { width: 210, align: 'right' }
      );

      doc.rect(0, 100, W, 3).fill(TEAL);
      doc.y = 120;
    };

    const drawFooter = () => {
      const savedY = doc.y;
      doc.moveTo(M, H - 52).lineTo(W - M, H - 52)
        .lineWidth(0.7).strokeColor(LINE).stroke();
      set('mono', 7, MUTED).text(
        'GROWWITHME  ·  CONFIDENTIAL PATIENT INFORMATION',
        M,
        H - 42,
        { width: 300 }
      );
      set('mono', 7, MUTED).text(
        `REF ${ref}     PAGE ${pageCount}${knownPages ? ` OF ${knownPages}` : ''}`,
        W - M - 220,
        H - 42,
        { width: 220, align: 'right' }
      );
      doc.y = savedY;
    };

    const ensureSpace = (needed) => {
      if (doc.y + needed <= BOTTOM) return;
      doc.addPage();
      drawRunningHeader();
      drawFooter();
    };

    /* --- Reusable blocks --------------------------------------------------- */

    const sectionHeading = (number, title, subtitle, reserve = 96) => {
      ensureSpace(Math.max(52, reserve));
      const y = doc.y;
      set('heavy', 9, TEAL).text(number, M, y + 2, { width: 26 });
      set('bold', 12, INK).text(title.toUpperCase(), M + 30, y - 1);
      if (subtitle) {
        set('regular', 8.5, MUTED).text(subtitle, M + 30, y + 16);
      }
      const lineY = subtitle ? y + 33 : y + 20;
      doc.moveTo(M + 30, lineY).lineTo(W - M, lineY)
        .lineWidth(0.8).strokeColor(LINE).stroke();
      doc.y = lineY + 12;
    };

    const infoCard = (x, y, width, title, rows) => {
      const rowH = 19;
      const height = 27 + rows.length * rowH + 8;
      doc.roundedRect(x, y, width, height, 5)
        .lineWidth(0.8).strokeColor(LINE)
        .fillAndStroke(WHITE, LINE);
      doc.rect(x, y + 10, 3, height - 20).fill(TEAL);
      set('bold', 8.6, INK).text(title.toUpperCase(), x + 14, y + 10);

      let ry = y + 28;
      rows.forEach(([label, value]) => {
        set('mono', 6.7, MUTED).text(label.toUpperCase(), x + 14, ry + 2, {
          width: 88,
          wordWrap: false,
        });
        set('regular', 9.2, INK).text(text(value), x + 106, ry, {
          width: width - 120,
        });
        ry += rowH;
      });
      return height;
    };

    const drawTableHeader = (columns) => {
      const y = doc.y;
      doc.rect(M, y, CONTENT_W, 23).fill(NAVY);
      let cx = M;
      columns.forEach((col) => {
        set('bold', 7.2, WHITE).text(col.label.toUpperCase(), cx + 8, y + 8, {
          width: col.width - 16,
          align: col.align || 'left',
          wordWrap: false,
        });
        cx += col.width;
      });
      doc.y = y + 23;
    };

    const drawTable = (columns, rows) => {
      if (!rows.length) return;
      ensureSpace(70);
      drawTableHeader(columns);
      let y = doc.y;

      rows.forEach((row, rowIndex) => {
        const cells = columns.map((col, i) => {
          const cell = row[i] === undefined || row[i] === null ? '' : row[i];
          const isObject = typeof cell === 'object';
          const value = isObject ? String(cell.text || '') : String(cell);
          const font = isObject && cell.font ? cell.font : 'regular';
          const size = isObject && cell.size ? cell.size : 9;
          const height = doc.font(F[font] || F.regular).fontSize(size)
            .heightOfString(value, { width: col.width - 16 });
          return { value, font, size, height, link: isObject ? cell.link : null };
        });

        const rowHeight = Math.max(23, ...cells.map((c) => c.height + 10));
        if (y + rowHeight > BOTTOM) {
          doc.addPage();
          drawRunningHeader();
          drawFooter();
          drawTableHeader(columns);
          y = doc.y;
        }

        if (rowIndex % 2 === 1) doc.rect(M, y, CONTENT_W, rowHeight).fill('#F7F9FB');

        let cx = M;
        columns.forEach((col, i) => {
          const cell = cells[i];
          const cellFont = F[cell.font] || F.regular;
          const options = {
            width: col.width - 16,
            align: col.align || 'left',
            link: cell.link,
            underline: Boolean(cell.link),
          };
          set(cell.font, cell.size, col.color || INK);
          doc.font(cellFont).text(
            cell.value,
            cx + 8,
            y + (rowHeight - cell.height) / 2,
            options
          );
          cx += col.width;
        });

        doc.moveTo(M, y + rowHeight).lineTo(M + CONTENT_W, y + rowHeight)
          .lineWidth(0.5).strokeColor(LINE).stroke();
        y += rowHeight;
      });

      doc.y = y + 10;
    };

    /* --- 1. Cover ---------------------------------------------------------- */

    drawCoverHeader();
    drawFooter();

    const isUrgent = assessment.riskLevel === 'urgent';
    const riskLevel = assessment.riskLevel || 'low';
    const riskLabel = String(riskLevel).toUpperCase();
    const tone = isUrgent
      ? { bg: SOFT_RED, border: '#F0C9C5', icon: RED }
      : riskLevel === 'moderate'
        ? { bg: '#FFF4E6', border: '#F0D6A8', icon: AMBER }
        : { bg: '#EAF5F1', border: '#BFE0D5', icon: TEAL };

    set('heavy', 21, INK).text(
      isUrgent ? 'Urgent care referral' : 'Care review summary',
      M,
      doc.y
    );
    set('regular', 9.4, MUTED).text(
      isUrgent
        ? 'Screening summary prepared for clinical assessment'
        : 'Screening summary for routine clinical review',
      M,
      doc.y + 2
    );

    const badgeW = 158;
    const badgeX = W - M - badgeW;
    const badgeY = 118;
    doc.roundedRect(badgeX, badgeY, badgeW, 44, 5).fillAndStroke(tone.bg, tone.border);
    doc.rect(badgeX, badgeY + 7, 4, 30).fill(riskColor(assessment.riskLevel));
    set('heavy', 13, riskColor(assessment.riskLevel)).text(riskLabel, badgeX + 16, badgeY + 9);
    set('regular', 8.2, MUTED).text(
      isUrgent ? 'Immediate attention required' : 'Clinical review advised',
      badgeX + 16,
      badgeY + 27
    );

    doc.y = 176;

    const metaY = doc.y;
    doc.roundedRect(M, metaY, CONTENT_W, 58, 5)
      .lineWidth(0.8).strokeColor(LINE).fillAndStroke(SOFT, LINE);
    const meta = [
      ['REPORT ID', `#${ref}`, true],
      ['ISSUED', `${fmtDate(generated)}\n${fmtTime(generated)}`, true],
      ['SCREENING SUBJECT', subjectLabel(assessment.subjectType), false],
      ['COMPLETED', `${fmtDate(assessment.completedAt)}\n${fmtTime(assessment.completedAt)}`, true],
    ];
    const colW = CONTENT_W / meta.length;
    meta.forEach(([label, value, mono], i) => {
      const x = M + i * colW;
      set('mono', 6.8, MUTED).text(label.toUpperCase(), x + 14, metaY + 10, {
        width: colW - 20,
        wordWrap: false,
      });
      set(mono ? 'mono' : 'bold', mono ? 8.6 : 9.4, INK).text(
        value,
        x + 14,
        metaY + 26,
        { width: colW - 20 }
      );
      if (i < meta.length - 1) {
        doc.moveTo(x + colW, metaY + 10).lineTo(x + colW, metaY + 48)
          .lineWidth(0.7).strokeColor(LINE).stroke();
      }
    });
    doc.y = metaY + 78;

    /* --- 2. Patient and care context -------------------------------------- */

    sectionHeading('01', 'Patient & care context', 'Information captured during onboarding and screening', 150);

    const cardY = doc.y;
    const cardW = (CONTENT_W - 14) / 2;
    const leftRows = [
      ['Caregiver', caregiver.name],
      ['Phone number', caregiver.phone],
      ['Community', caregiver.community],
      ['District', caregiver.district],
      ['Language', caregiver.language || 'English'],
    ];
    const rightRows = [
      ['Screening for', subjectLabel(assessment.subjectType)],
      [
        pregnancy ? 'Expected due date' : 'Record',
        pregnancy ? fmtDate(pregnancy.expectedDueDate) : 'No pregnancy record',
      ],
      [
        pregnancy ? 'Gestational age' : 'Facility',
        pregnancy
          ? gestationalAge(pregnancy, assessment) || 'Not recorded'
          : text(pregnancy && pregnancy.hospitalName),
      ],
      [
        'Usual facility',
        pregnancy && pregnancy.hospitalName
          ? pregnancy.hospitalName
          : 'Not recorded',
      ],
      [
        'Facility phone',
        pregnancy && pregnancy.hospitalPhone
          ? pregnancy.hospitalPhone
          : 'Not recorded',
      ],
    ];
    const cardH = infoCard(M, cardY, cardW, 'Patient details', leftRows);
    infoCard(M + cardW + 14, cardY, cardW, 'Care context', rightRows);
    doc.y = cardY + cardH + 14;

    /* --- 3. Triage outcome -------------------------------------------------- */

    sectionHeading('02', 'Triage outcome', 'Danger signs reported by the caregiver', 125);

    ensureSpace(78);
    const bannerY = doc.y;
    doc.roundedRect(M, bannerY, CONTENT_W, 50, 5).fillAndStroke(tone.bg, tone.border);
    doc.rect(M, bannerY, 4, 50).fill(tone.icon);
    doc.circle(M + 26, bannerY + 25, 12).fill(tone.icon);
    set('heavy', 14, WHITE).text('!', M + 14, bannerY + 15, {
      width: 24,
      align: 'center',
    });
    set('bold', 11.4, tone.icon).text(
      `${riskLabel} — ${subjectLabel(assessment.subjectType)} requires clinical review`,
      M + 48,
      bannerY + 12
    );
    set('regular', 8.8, MUTED).text(
      'Findings below are caregiver-reported. Confirm the patient’s condition on arrival.',
      M + 48,
      bannerY + 30
    );
    doc.y = bannerY + 62;

    const signs = assessment.dangerSigns || [];
    const signRows = signs.length
      ? signs.map((sign, index) => [
          String(index + 1).padStart(2, '0'),
          { text: String(sign).replace(/\?$/, ''), font: 'bold', size: 9.2 },
          { text: 'YES', font: 'bold', size: 9, color: RED },
        ])
      : [['—', 'No individual danger sign was recorded for this screening.', '—']];
    drawTable(
      [
        { label: 'No.', width: 42, align: 'center' },
        { label: 'Danger sign reported', width: 367 },
        { label: 'Response', width: CONTENT_W - 409, align: 'center' },
      ],
      signRows
    );

    sectionHeading('03', 'Recommended immediate actions', 'Standard precautions until the patient is assessed', 112);
    const actions = [
      `Call the caregiver on ${text(caregiver.phone)} and confirm the patient is conscious and breathing.`,
      'Arrange immediate transport to the nearest facility able to manage the reported signs.',
      'Share this report with the receiving facility and record the clinical outcome.',
    ];
    actions.forEach((action, index) => {
      ensureSpace(26);
      const y = doc.y;
      doc.circle(M + 8, y + 7, 8).fill(TEAL);
      set('bold', 8, WHITE).text(String(index + 1), M, y + 2.5, {
        width: 16,
        align: 'center',
      });
      set('regular', 9.2, INK).text(action, M + 26, y + 2, {
        width: CONTENT_W - 26,
      });
      doc.y = y + Math.max(22, doc.heightOfString(action, { width: CONTENT_W - 26 }) + 8);
    });
    doc.y += 6;

    /* --- 4. Location -------------------------------------------------------- */

    sectionHeading('04', 'Locating the patient', 'Captured only with the caregiver’s consent', 90);

    ensureSpace(72);
    const locY = doc.y;
    doc.roundedRect(M, locY, CONTENT_W, 62, 5)
      .lineWidth(0.8).strokeColor('#C7DAE7')
      .fillAndStroke(SOFT_BLUE, '#C7DAE7');
    doc.rect(M, locY, 4, 62).fill(BLUE);

    if (coordinates && coordinates.length === 2) {
      const [lng, lat] = coordinates;
      const mapsUrl = `https://maps.google.com/?q=${lat},${lng}`;
      set('bold', 10.2, BLUE).text(
        'Open patient location in Google Maps  ↗',
        M + 18,
        locY + 13,
        { link: mapsUrl, underline: true, width: CONTENT_W - 36 }
      );
      set('mono', 8.4, INK).text(
        `LAT ${lat.toFixed(6)}   LON ${lng.toFixed(6)}`,
        M + 18,
        locY + 35,
        { width: CONTENT_W - 36 }
      );
    } else {
      set('bold', 10.2, INK).text('No GPS position was captured for this alert.', M + 18, locY + 13);
      set('regular', 8.8, '#4B5F70').text(
        `Call the caregiver on ${text(caregiver.phone)} to confirm the patient’s location.`,
        M + 18,
        locY + 35,
        { width: CONTENT_W - 36 }
      );
    }
    doc.y = locY + 74;

    /* --- 5. Screening answers ---------------------------------------------- */

    const answers = (assessment.answers || []).filter((a) => a.question || a.questionId);
    if (answers.length) {
      sectionHeading('05', 'Full screening record', `${answers.length} questions answered by the caregiver`, 112);
      drawTable(
        [
          { label: 'No.', width: 42, align: 'center' },
          { label: 'Question', width: 367 },
          { label: 'Answer', width: CONTENT_W - 409, align: 'center' },
        ],
        answers.slice(0, 24).map((a, index) => {
          const yes = a.answer === true || a.answer === 'true';
          return [
            String(index + 1).padStart(2, '0'),
            String(a.question || a.questionId).replace(/\?$/, ''),
            {
              text: yes ? 'YES' : 'No',
              font: 'bold',
              size: 9,
              color: yes ? RED : TEAL,
            },
          ];
        })
      );
    }

    /* --- 6. Recent assessments --------------------------------------------- */

    sectionHeading('06', 'Recent screening history', 'Earlier assessments recorded for this caregiver', 118);
    if (!history.length) {
      ensureSpace(30);
      set('regular', 9.2, MUTED).text(
        'No earlier assessments are on record.',
        M,
        doc.y + 2
      );
      doc.y += 24;
    } else {
      drawTable(
        [
          { label: 'Date', width: 104 },
          { label: 'Subject', width: 82 },
          { label: 'Risk', width: 76 },
          { label: 'Danger signs', width: CONTENT_W - 262 },
        ],
        history.map((h) => [
          fmtDate(h.completedAt),
          h.subjectType === 'child' ? 'Child' : h.subjectType === 'pregnancy' ? 'Pregnancy' : 'Mother',
          {
            text: String(h.riskLevel || '—').toUpperCase(),
            font: 'bold',
            size: 8.6,
            color: riskColor(h.riskLevel),
          },
          (h.dangerSigns || []).length ? h.dangerSigns.join('; ') : 'None recorded',
        ])
      );
    }

    /* --- 7. Clinician record ------------------------------------------------ */

    sectionHeading('07', 'Clinician record', 'Complete on arrival — this section is intentionally left blank', 160);
    ensureSpace(146);
    const recordY = doc.y;
    doc.roundedRect(M, recordY, CONTENT_W, 132, 5)
      .lineWidth(0.8).strokeColor(LINE).fillAndStroke(WHITE, LINE);
    const fields = [
      'Arrival time',
      'Assessed by / facility',
      'Findings and action taken',
      'Outcome and follow-up',
    ];
    fields.forEach((field, i) => {
      const fy = recordY + 14 + i * 30;
      set('mono', 6.8, MUTED).text(field.toUpperCase(), M + 14, fy, { width: 130 });
      doc.moveTo(M + 150, fy + 13).lineTo(W - M - 14, fy + 13)
        .lineWidth(0.6).strokeColor('#C4CFD8').stroke();
    });
    doc.y = recordY + 148;

    /* --- 8. Disclaimer ------------------------------------------------------ */

    ensureSpace(52);
    doc.moveTo(M, doc.y).lineTo(W - M, doc.y)
      .lineWidth(0.7).strokeColor(LINE).stroke();
    doc.y += 9;
    set('regular', 7.8, MUTED).text(
      'This report was generated automatically by GrowWithMe from caregiver-reported symptoms using WHO IMCI-aligned screening logic. '
        + 'It is a referral summary, not a diagnosis. Clinical judgement and examination take precedence. '
        + 'Handle as confidential patient information.',
      M,
      doc.y,
      { width: CONTENT_W, lineGap: 2 }
    );

    doc.end();

    doc.on('data', (c) => chunks.push(c));
    doc.on('end', () => {
      const buffer = Buffer.concat(chunks);
      if (knownPages) {
        resolve(buffer);
        return;
      }
      renderPdf(caregiver, assessment, history, pregnancy, coordinates, pageCount)
        .then(resolve)
        .catch(() => resolve(buffer));
    });
  });
}

module.exports = { buildRiskReport, renderPdf };
