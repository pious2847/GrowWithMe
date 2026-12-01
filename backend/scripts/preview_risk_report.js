/* Local visual QA helper — renders a representative risk report PDF to disk.
 * Usage: node scripts/preview_risk_report.js [output-path]
 */
const fs = require('fs');
const path = require('path');
const { renderPdf } = require('../src/services/reportService');

const questions = [
  'Is the mother bleeding from the vagina?',
  'Does she have a severe headache that will not go away?',
  'Is she having difficulty breathing?',
  'Has she had a fever in the last 24 hours?',
  'Is she vomiting and unable to keep down food or water?',
  'Has she had any convulsions or fits?',
  'Are her hands or face swollen?',
  'Has she noticed any reduction in fetal movement?',
  'Is there any fluid leaking from the vagina?',
  'Does she feel faint or dizzy when standing?',
  'Has she taken her iron and folate tablets today?',
  'Is she eating at least three meals a day?',
  'Is she sleeping at least six hours each night?',
  'Has she attended her most recent antenatal visit?',
  'Does she have any pain in the lower abdomen?',
  'Is there any unusual discharge or odour?',
  'Has anyone in the household been diagnosed with malaria recently?',
  'Is she able to walk without support?',
];

const assessment = {
  _id: '68f3a2b1c9d4e77f0a12bc34',
  subjectType: 'pregnancy',
  riskLevel: 'urgent',
  completedAt: new Date('2026-12-01T09:23:00Z'),
  dangerSigns: [
    'Vaginal bleeding',
    'Severe headache',
    'Difficulty breathing',
  ],
  answers: questions.map((question, i) => ({
    question,
    questionId: `q${i + 1}`,
    answer: i < 3,
  })),
  pregnancy: 'preg-001',
};

const caregiver = {
  _id: 'caregiver-001',
  name: 'Aisha Mohammed',
  phone: '0599880977',
  community: 'Zogbeli',
  district: 'Tamale Metropolitan',
  language: 'dag',
};

const pregnancy = {
  expectedDueDate: new Date('2027-03-14T00:00:00Z'),
  lastMenstrualPeriod: new Date('2026-06-07T00:00:00Z'),
  hospitalName: 'Tamale Central Hospital',
  hospitalPhone: '0241234567',
};

const history = [
  { completedAt: new Date('2026-11-24T08:10:00Z'), subjectType: 'pregnancy', riskLevel: 'low', dangerSigns: [] },
  { completedAt: new Date('2026-11-17T10:42:00Z'), subjectType: 'pregnancy', riskLevel: 'moderate', dangerSigns: ['Swollen hands'] },
  { completedAt: new Date('2026-11-10T07:05:00Z'), subjectType: 'pregnancy', riskLevel: 'low', dangerSigns: [] },
  { completedAt: new Date('2026-11-03T13:30:00Z'), subjectType: 'pregnancy', riskLevel: 'low', dangerSigns: [] },
  { completedAt: new Date('2026-10-27T09:15:00Z'), subjectType: 'child', riskLevel: 'urgent', dangerSigns: ['Fever', 'Not feeding'] },
  { completedAt: new Date('2026-10-20T11:00:00Z'), subjectType: 'pregnancy', riskLevel: 'low', dangerSigns: [] },
];

const output = process.argv[2] || path.join(__dirname, '..', 'risk-report-preview.pdf');

renderPdf(caregiver, assessment, history, pregnancy, [-0.0107, 9.4034])
  .then((buffer) => {
    fs.writeFileSync(output, buffer);
    process.stdout.write(`Wrote ${output} (${buffer.length} bytes)\n`);
  })
  .catch((err) => {
    process.stderr.write(`Failed: ${err.stack}\n`);
    process.exitCode = 1;
  });
