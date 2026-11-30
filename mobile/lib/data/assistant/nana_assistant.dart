import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/regions.dart';
import '../../domain/nutrition_tips.dart';
import '../api/api_client.dart';
import '../db/app_database.dart';
import '../model/nlu_service.dart';

class NanaAction {
  const NanaAction(this.name, this.params);

  final String name;
  final Map<String, dynamic> params;
}

/// A safe, deterministic slot-filling conversation for the one flow a
/// caregiver most often starts from chat: registering a baby. It runs BEFORE
/// the network call, so "add a baby" can never be mis-routed to the diet
/// planner and works instantly even with no signal on stage.
class _AddChildDraft {
  final Map<String, dynamic> slots = {};
  // 0 = name, 1 = sex, 2 = date of birth
  int step = 0;
}

const kSymptomWords = [
  'sick',
  'fever',
  'ill',
  'vomit',
  'bleed',
  'convuls',
  'fit',
  'diarrh',
  'cough',
  'pain',
  'weak',
  'not moving',
  'unwell',
  'hot body',
];

class NanaReply {
  const NanaReply(this.say, {this.action, this.source = 'keyword'});

  final String say;
  final NanaAction? action;

  /// Which brain answered: 'llm' (backend), 'nlu' (on-device model with a
  /// curated reply), or 'keyword' (basic offline matcher).
  final String source;

  bool get fromLlm => source == 'llm';
}

/// Nana's brain-glue. Builds the caregiver's context from the local database,
/// asks the backend LLM when online, and falls back offline to the on-device
/// NLU model (natural-language understanding, curated replies) or — when that
/// is not downloaded — the keyword parser. Nana always answers.
class NanaAssistant {
  NanaAssistant(this._db, this._api, [this._nlu]);

  final AppDatabase _db;
  final ApiClient _api;
  final NluService? _nlu;

  _AddChildDraft? _addChildDraft;

  Future<NanaReply> send(String text, List<Map<String, String>> history) async {
    // Local, deterministic flows first. They are instant, safe, and immune to
    // model latency or mis-classification on demo day.
    final guided = await _guideConversation(text);
    if (guided != null) return guided;

    final context = await buildContext();

    // Deadline race: a fast backend still answers normally, but a sleeping
    // Render instance or a dead venue connection can never leave the
    // caregiver staring at "Nana is thinking..." on stage. After 6 seconds
    // the local brain answers and the network call is left to finish quietly.
    final answer = await Future.any<NanaReply?>([
      _askBackend(text, history, context),
      Future.delayed(const Duration(seconds: 6), () => localIntent(text)),
    ]);
    if (answer != null) return answer;
    return localIntent(text);
  }

  Future<NanaReply?> _askBackend(
    String text,
    List<Map<String, String>> history,
    String context,
  ) async {
    try {
      final res = await _api.dio.post(
        '/assistant/chat',
        data: {
          'messages': [
            ...history,
            {'role': 'user', 'content': text},
          ],
          'context': context,
        },
        options: Options(
          connectTimeout: const Duration(seconds: 5),
          sendTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 6),
        ),
      );
      final reply = res.data['reply'] as Map<String, dynamic>;
      final actionJson = reply['action'] as Map<String, dynamic>?;
      return NanaReply(
        reply['say'] as String? ?? '',
        action: actionJson == null
            ? null
            : NanaAction(
                actionJson['name'] as String? ?? '',
                (actionJson['params'] as Map<String, dynamic>?) ?? {},
              ),
        source: (reply['source'] as String?) ?? 'llm',
      );
    } catch (_) {
      // A failed route is re-probed on the next turn (USB bridge may have
      // died — Wi-Fi can take over mid-conversation).
      _api.invalidateBaseUrl();
      return null;
    }
  }

  /// Handles the add-baby conversation locally. Returns null when this turn
  /// is not part of a guided flow, so the normal LLM/offline path continues.
  Future<NanaReply?> _guideConversation(String text) async {
    final t = text.toLowerCase().trim();

    // Safety floor: a symptom mention anywhere ends any guided flow and goes
    // straight to the deterministic health checker.
    if (kSymptomWords.any(t.contains)) {
      _addChildDraft = null;
      return const NanaReply(
        'I hear you. Let us check this properly and safely right now.',
        action: NanaAction('start_health_check', {}),
        source: 'flow',
      );
    }

    final draft = _addChildDraft;
    if (draft != null) {
      if (_isCancel(t)) {
        _addChildDraft = null;
        return const NanaReply(
          'Okay, we will stop there. You can add a baby any time.',
          source: 'flow',
        );
      }
      switch (draft.step) {
        case 0: // name
          final name = cleanName(text);
          if (name.isEmpty || name.length > 60) {
            return const NanaReply(
              'Please tell me the baby\'s name — for example, "Ama".',
              source: 'flow',
            );
          }
          draft.slots['name'] = name;
          draft.step = 1;
          return const NanaReply(
            'Thank you. Is the baby a girl or a boy?',
            source: 'flow',
          );
        case 1: // sex
          String? sex;
          if (t.contains('girl') ||
              t.contains('female') ||
              t.contains('she') ||
              t.startsWith('f')) {
            sex = 'female';
          } else if (t.contains('boy') ||
              t.contains('male') ||
              t.contains('he') ||
              t.startsWith('m')) {
            sex = 'male';
          }
          if (sex == null) {
            return const NanaReply(
              'Please say "girl" or "boy".',
              source: 'flow',
            );
          }
          draft.slots['sex'] = sex;
          draft.step = 2;
          return const NanaReply(
            'When was the baby born? You can say a date like 12 March 2026, '
            'or simply how old the baby is, like "3 months".',
            source: 'flow',
          );
        case 2: // date of birth / age
          final dob = parseBirthDate(text);
          if (dob == null) {
            return const NanaReply(
              'I did not catch the date. Please say a date like 12 March '
              '2026, or "3 months old".',
              source: 'flow',
            );
          }
          draft.slots['dateOfBirth'] = dob;
          _addChildDraft = null;
          return NanaReply(
            'I have the baby\'s details. Please confirm and I will add them '
            'and prepare their care calendar.',
            action: NanaAction('add_child', Map<String, dynamic>.from(draft.slots)),
            source: 'flow',
          );
      }
    }

    if (asksToAddChild(t)) {
      _addChildDraft = _AddChildDraft();
      return const NanaReply(
        'Let us add your baby. What is the baby\'s name?',
        source: 'flow',
      );
    }
    return null;
  }

  static bool _isCancel(String t) =>
      t == 'no' ||
      t == 'stop' ||
      t == 'cancel' ||
      t.contains('never mind') ||
      t.contains('forget it');

  static bool asksToAddChild(String t) {
    final hasNoun = ['baby', 'child', 'kid', 'newborn', 'infant']
        .any((w) => t.contains(w));
    if (hasNoun &&
        RegExp(r'\b(add|register|new|another)\b').hasMatch(t)) {
      return true;
    }
    return RegExp(r'\b(i had|we had|just had|gave birth)\b').hasMatch(t);
  }

  static String cleanName(String text) {
    var s = text.trim();
    for (final prefix in [
      'her name is ',
      'his name is ',
      'she is called ',
      'he is called ',
      'name is ',
      'called ',
      'named ',
      'it is ',
      'it\'s ',
    ]) {
      if (s.toLowerCase().startsWith(prefix)) {
        s = s.substring(prefix.length).trim();
        break;
      }
    }
    s = s.replaceAll(RegExp(r'[.!?,]'), '').replaceAll('"', '').replaceAll("'", '').trim();
    if (s.isEmpty) return '';
    return s[0].toUpperCase() + s.substring(1);
  }

  /// Accepts ISO dates, D/M/Y, "12 March 2026", "3 months", "2 weeks", etc.
  /// Returns YYYY-MM-DD or null. Future dates and ages over five years are
  /// rejected so a misheard word can never create a nonsense care calendar.
  static String? parseBirthDate(String text) {
    final t = text.toLowerCase().trim();
    final now = DateTime.now();
    DateTime? parsed;

    final iso = RegExp(r'\b(20\d{2})[-/](\d{1,2})[-/](\d{1,2})\b').firstMatch(t);
    if (iso != null) {
      parsed = DateTime(
        int.parse(iso.group(1)!),
        int.parse(iso.group(2)!),
        int.parse(iso.group(3)!),
      );
    }
    final numeric = RegExp(r'\b(\d{1,2})[-/](\d{1,2})[-/](\d{2,4})\b')
        .firstMatch(t);
    if (parsed == null && numeric != null) {
      var year = int.parse(numeric.group(3)!);
      if (year < 100) year += 2000;
      parsed = DateTime(year, int.parse(numeric.group(2)!), int.parse(numeric.group(1)!));
    }

    const monthNames = [
      'january', 'february', 'march', 'april', 'may', 'june',
      'july', 'august', 'september', 'october', 'november', 'december',
    ];
    if (parsed == null) {
      for (var i = 0; i < monthNames.length; i++) {
        final name = monthNames[i];
        final dayFirst = RegExp(r'\b(\d{1,2})\s+(?:of\s+)?' + name + r'\b')
            .firstMatch(t);
        final monthFirst = RegExp(r'\b' + name + r'\s+(\d{1,2})\b')
            .firstMatch(t);
        final day = dayFirst?.group(1) ?? monthFirst?.group(1);
        if (day != null) {
          parsed = DateTime(now.year, i + 1, int.parse(day));
          if (parsed.isAfter(now)) parsed = DateTime(now.year - 1, i + 1, int.parse(day));
          break;
        }
      }
    }

    if (parsed == null) {
      final age = RegExp(r'\b(\d{1,2})\s*(day|week|month|year)s?\b')
          .firstMatch(t);
      if (age != null) {
        final n = int.parse(age.group(1)!);
        final unit = age.group(2)!;
        final days = unit == 'day'
            ? n
            : unit == 'week'
                ? n * 7
                : unit == 'month'
                    ? (n * 30.44).round()
                    : n * 365;
        parsed = now.subtract(Duration(days: days));
      } else if (RegExp(r'\b(today|newborn|just born)\b').hasMatch(t)) {
        parsed = now;
      }
    }

    if (parsed == null) return null;
    // DateTime rolls invalid days (31 Feb) into the next month — catch that.
    if (parsed.month < 1 || parsed.month > 12 || parsed.day > 31) return null;
    if (parsed.isAfter(now) || now.difference(parsed).inDays > 5 * 365) {
      return null;
    }
    return DateFormat('yyyy-MM-dd').format(parsed);
  }

  /// Offline fallback: the deterministic symptom-keyword net ALWAYS runs
  /// first (a symptom mention must open the health check no matter what any
  /// model thinks), then the on-device NLU if downloaded, then keywords.
  Future<NanaReply> localIntent(String text) async {
    final t = text.toLowerCase();
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString('userName') ?? '';
    final greetingName = name.isNotEmpty ? name : 'my daughter';

    if (kSymptomWords.any(t.contains)) {
      return NanaReply(
        'I hear you, $greetingName. Let us check this properly and safely right now.',
        action: const NanaAction('start_health_check', {}),
      );
    }

    final understood = _nlu?.classify(text);
    if (understood != null) {
      final reply = await _replyForIntent(understood, greetingName);
      if (reply != null) {
        return NanaReply(reply.say, action: reply.action, source: 'nlu');
      }
    }

    return _keywordIntent(t, greetingName);
  }

  /// Curated (never generated) replies for what the NLU understood.
  Future<NanaReply?> _replyForIntent(NluResult r, String greetingName) async {
    switch (r.intent) {
      case 'start_health_check':
        return NanaReply(
          'I hear you. Let us check this properly and safely right now.',
          action: NanaAction('start_health_check', {
            if (r.subject != 'unknown') 'subject': r.subject,
          }),
        );
      case 'open_add_child':
        return const NanaReply(
          'Let us add your child together. I will open the form for you.',
          action: NanaAction('open_add_child', {}),
        );
      case 'open_add_pregnancy':
        return const NanaReply(
          'Wonderful news. Let us start tracking your pregnancy.',
          action: NanaAction('open_add_pregnancy', {}),
        );
      case 'plan_diet':
        return const NanaReply(
          'Let us plan good food that fits your pocket. Opening the kitchen.',
          action: NanaAction('plan_diet', {}),
        );
      case 'read_today':
        return NanaReply(await buildBriefing());
      case 'get_tip':
        return NanaReply(await _tipText());
      case 'log_weight':
        return const NanaReply(
          'To save a weight, open your child\'s page and tap "Add weight" — '
          'it works even without internet. I can also do it for you here '
          'when we are back online.',
        );
      case 'set_reminder':
        return const NanaReply(
          'I can set reminders for you when we are back online. For now, '
          'your clinic visits are already in the Calendar tab.',
        );
      case 'greeting':
        return NanaReply(
          'Hello, $greetingName. I am here. Ask me about food, your visits, '
          'or tell me if someone is unwell.',
        );
      // v2 intents — curated GHS-based teaching, available fully offline.
      case 'ask_danger_signs':
        return const NanaReply(
          'Listen well, because this can save a life. For a pregnant woman, '
          'go to the clinic NOW if you see: bleeding, severe headache or '
          'blurred vision, swollen face and hands, fever, strong belly pain, '
          'the waters breaking early, or the baby not moving. For a baby or '
          'child: convulsions, cannot drink or breastfeed, vomits everything, '
          'very sleepy or hard to wake, fast or difficult breathing, or blood '
          'in the stool. If you see ANY of these, tell me the symptoms and I '
          'will check it with you right away.',
        );
      case 'ask_feeding_question':
        return NanaReply(
          'Remember: for the first 6 months, breast milk ALONE — no water, no '
          'koko. From 6 months, start soft foods like enriched koko and '
          'mashed foods while you keep breastfeeding up to 2 years. '
          '${await _tipText()} For questions about your own child, the nurse '
          'at weighing can help you best.',
        );
      case 'ask_vaccine':
        return const NanaReply(
          'Vaccines protect your baby from killer diseases, and they are '
          'free. The visits follow the weighing card: at birth, then 6, 10 '
          'and 14 weeks, then 9 and 18 months. Your own child\'s dates are in '
          'the Calendar tab, and I remind you before each one. If a vaccine '
          'was missed, do not fear — go to the next weighing and the nurse '
          'will continue from where you stopped.',
        );
      case 'open_calendar':
        return NanaReply(
          'Here is your calendar, $greetingName — all your visits in one place.',
          action: const NanaAction('open_calendar', {}),
        );
      case 'open_tips':
        return const NanaReply(
          'Here are all the lessons I have shared with you.',
          action: NanaAction('open_tips', {}),
        );
      case 'start_checkin':
        return const NanaReply(
          'Good. Let us check on you and the baby with a few short questions.',
          action: NanaAction('start_checkin', {}),
        );
      case 'find_clinic':
        return const NanaReply(
          'Your clinic visits in the Calendar tab show your facility. If '
          'someone is unwell RIGHT NOW, tell me the symptoms — if it is '
          'serious, the app alerts the nearest facility and a health '
          'responder with your location so help can find you.',
        );
      default:
        return null; // help_other and anything else → generic helper below
    }
  }

  /// Last-resort keyword matching — the pre-NLU behavior, kept as the floor.
  Future<NanaReply> _keywordIntent(String t, String greetingName) async {
    if ((t.contains('child') ||
            t.contains('baby') ||
            t.contains('newborn') ||
            t.contains('infant')) &&
        (t.contains('add') ||
            t.contains('new') ||
            t.contains('register') ||
            t.contains('had'))) {
      return const NanaReply(
        'Let us add your child together. I will open the form for you.',
        action: NanaAction('open_add_child', {}),
      );
    }
    if (t.contains('pregnan')) {
      return const NanaReply(
        'Wonderful news. Let us start tracking your pregnancy.',
        action: NanaAction('open_add_pregnancy', {}),
      );
    }
    if (t.contains('today') ||
        t.contains('visit') ||
        t.contains('remind') ||
        t.contains('calendar')) {
      return NanaReply(await buildBriefing());
    }
    if (t.contains('tip') ||
        t.contains('food') ||
        t.contains('feed') ||
        t.contains('eat')) {
      return NanaReply(await _tipText());
    }
    return NanaReply(
      'I am Nana, $greetingName. You can ask me to add a child, track a '
      'pregnancy, tell you today\'s visits, share a feeding tip, or check '
      'symptoms when someone is unwell.',
    );
  }

  /// Check-in specific context: gestational week + her past check-in history
  /// with the exact questions she answered YES to — this is what lets the AI
  /// genuinely follow up ("last time your feet were swollen — and now?")
  /// instead of guessing.
  Future<String> buildCheckinContext(PregnancyRow pregnancy) async {
    final now = DateTime.now();
    final conception = pregnancy.expectedDueDate.subtract(
      const Duration(days: 280),
    );
    final week = (now.difference(conception).inDays / 7).floor().clamp(1, 42);

    final b = StringBuffer()
      ..writeln(
        'Gestational week: $week of 40 '
        '(due ${DateFormat('yyyy-MM-dd').format(pregnancy.expectedDueDate)})',
      );

    final past =
        await (_db.select(_db.assessments)
              ..where(
                (t) =>
                    t.deleted.equals(false) &
                    t.pregnancyId.equals(pregnancy.id),
              )
              ..orderBy([(t) => OrderingTerm.desc(t.completedAt)])
              ..limit(5))
            .get();
    if (past.isEmpty) {
      b.writeln('Past check-ins: none yet — this is her first.');
    } else {
      b.writeln('Past check-ins (newest first):');
      for (final a in past) {
        final yes = <String>[];
        try {
          for (final ans in jsonDecode(a.answersJson) as List) {
            if (ans is Map && ans['answer'] == true) {
              yes.add(ans['question'] as String? ?? '');
            }
          }
        } catch (_) {}
        b.writeln(
          '- ${DateFormat('yyyy-MM-dd').format(a.completedAt)}: '
          'risk ${a.riskLevel}'
          '${yes.isEmpty ? ', no symptoms reported' : ', answered YES to: ${yes.join('; ')}'}',
        );
      }
    }

    b.write(await buildContext());
    return b.toString();
  }

  /// The compact data summary sent to the LLM — built entirely from the
  /// local database, so nothing extra is stored server-side.
  Future<String> buildContext() async {
    final now = DateTime.now();
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString('userName') ?? '';

    final children = await (_db.select(
      _db.children,
    )..where((t) => t.deleted.equals(false))).get();
    final pregnancies = await (_db.select(
      _db.pregnancies,
    )..where((t) => t.deleted.equals(false) & t.status.equals('active'))).get();
    final upcoming =
        await (_db.select(_db.reminders)
              ..where(
                (t) =>
                    t.deleted.equals(false) &
                    t.status.isIn(['upcoming', 'snoozed']),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.dueDate)])
              ..limit(5))
            .get();

    final b = StringBuffer(
      'Today: ${DateFormat('yyyy-MM-dd (EEEE)').format(now)}\n',
    );
    if (name.isNotEmpty) {
      b.writeln('Caregiver Name: $name');
    }
    // Country/region/language keep Nana's food and emergency guidance local
    // without hard-coding one market.
    final rawRegion = prefs.getString('regionSettings');
    if (rawRegion != null) {
      try {
        final m = jsonDecode(rawRegion) as Map<String, dynamic>;
        final code = m['countryCode'] as String? ?? 'GH';
        final region = m['region'] as String?;
        final language = m['languageCode'] as String? ?? 'en';
        final country = countryByCode(code);
        b.writeln(
          'Country: ${country.name} ($code)'
          '${region == null ? '' : ' · $region'}',
        );
        b.writeln('Preferred language: $language');
      } catch (_) {}
    }
    b.writeln('Children:');
    if (children.isEmpty) b.writeln('- none registered yet');
    for (final c in children) {
      final months = now.difference(c.dateOfBirth).inDays ~/ 30;
      b.writeln('- ${c.name}, ${c.sex ?? 'sex unknown'}, $months months old');
    }
    if (pregnancies.isNotEmpty) {
      for (final p in pregnancies) {
        b.writeln(
          'Active pregnancy, due ${DateFormat('yyyy-MM-dd').format(p.expectedDueDate)}',
        );
      }
    }
    b.writeln('Next visits:');
    if (upcoming.isEmpty) b.writeln('- none scheduled');
    for (final r in upcoming) {
      b.writeln('- ${DateFormat('yyyy-MM-dd').format(r.dueDate)}: ${r.title}');
    }

    // Health status — lets Nana summarize trends and advise like a companion.
    for (final p in pregnancies) {
      if (p.lastRiskLevel != null) {
        b.writeln(
          'Last pregnancy check-in: ${p.lastRiskLevel}${p.lastCheckinAt != null ? ' on ${DateFormat('yyyy-MM-dd').format(p.lastCheckinAt!)}' : ''}',
        );
      }
    }
    final dietLogs =
        await (_db.select(_db.dietLogs)
              ..where((t) => t.deleted.equals(false))
              ..orderBy([(t) => OrderingTerm.desc(t.day)])
              ..limit(7))
            .get();
    if (dietLogs.isNotEmpty) {
      b.writeln(
        'Diet diversity last days (0-8 food groups, 5+ is good): ${dietLogs.reversed.map((l) => '${l.day.substring(5)}=${l.score}').join(', ')}',
      );
      final latestLog = dietLogs.first;
      if (latestLog.eatenMealsJson != null) {
        b.writeln(
          'Meals she prepared most recently: ${latestLog.eatenMealsJson}',
        );
      }
    }
    final weights =
        await (_db.select(_db.growthRecords)
              ..where((t) => t.deleted.equals(false))
              ..orderBy([(t) => OrderingTerm.desc(t.measuredAt)])
              ..limit(3))
            .get();
    for (final w in weights) {
      b.writeln(
        'Child weight: ${w.weightKg}kg on ${DateFormat('yyyy-MM-dd').format(w.measuredAt)}',
      );
    }
    return b.toString();
  }

  /// Spoken daily briefing: visits due soon + today's feeding tip.
  Future<String> buildBriefing() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final soon =
        await (_db.select(_db.reminders)
              ..where(
                (t) =>
                    t.deleted.equals(false) &
                    t.status.isIn(['upcoming', 'snoozed']),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.dueDate)])
              ..limit(10))
            .get();
    final dueSoon = soon
        .where(
          (r) => !DateTime(
            r.dueDate.year,
            r.dueDate.month,
            r.dueDate.day,
          ).isAfter(today.add(const Duration(days: 7))),
        )
        .toList();

    final b = StringBuffer();
    if (dueSoon.isEmpty) {
      b.write(
        'You have no clinic visits due this week. Well done, you are on track. ',
      );
    } else {
      b.write(
        'You have ${dueSoon.length} visit${dueSoon.length == 1 ? '' : 's'} coming up. ',
      );
      for (final r in dueSoon.take(3)) {
        b.write('${DateFormat('EEEE d MMMM').format(r.dueDate)}: ${r.title}. ');
      }
    }
    b.write(await _tipText());
    return b.toString();
  }

  Future<String> _tipText() async {
    final countryCode = await savedCountryCode();
    final children = await (_db.select(
      _db.children,
    )..where((t) => t.deleted.equals(false))).get();
    final pregnancies = await (_db.select(
      _db.pregnancies,
    )..where((t) => t.deleted.equals(false) & t.status.equals('active'))).get();
    if (pregnancies.isNotEmpty) {
      final t = dailyPregnancyTip(countryCode: countryCode);
      return 'Today\'s tip for you: ${t.title}. ${t.body}';
    }
    if (children.isNotEmpty) {
      children.sort((a, b) => b.dateOfBirth.compareTo(a.dateOfBirth));
      final months =
          DateTime.now().difference(children.first.dateOfBirth).inDays ~/ 30;
      final t = dailyChildTip(months, countryCode: countryCode);
      return 'Today\'s feeding tip: ${t.title}. ${t.body}';
    }
    return 'Add a child or pregnancy and I will give you a feeding tip every day.';
  }
}
