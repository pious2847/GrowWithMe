import 'package:drift/drift.dart' hide Column, Table;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/ui/app_widgets.dart';
import '../../data/db/app_database.dart';
import '../../domain/care_plan.dart';
import '../../domain/pregnancy_guide.dart';
import '../children/add_child_screen.dart';
import 'checkin_screen.dart';
import 'pregnancy_records_screen.dart';

/// The pregnancy journey card: gestational progress, local baby-size analogy,
/// last check-in risk, the "check-in due" prompt, week-aware do's & don'ts,
/// registered hospital, and the "Baby is born" transition into postnatal care.
class PregnancyCard extends ConsumerWidget {
  const PregnancyCard({super.key, required this.pregnancy});

  final PregnancyRow pregnancy;

  bool get _checkinDue {
    final last = pregnancy.lastCheckinAt;
    if (last == null) return true;
    return DateTime.now().difference(last).inHours >= 48;
  }

  Future<void> _editHospital(BuildContext context, WidgetRef ref) async {
    final nameController = TextEditingController(
      text: pregnancy.hospitalName ?? '',
    );
    final phoneController = TextEditingController(
      text: pregnancy.hospitalPhone ?? '',
    );
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            24 + MediaQuery.of(sheetContext).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Icon(
                      Icons.local_hospital,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'My check-up hospital',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Where you go for your checks and scans. If a check-in finds '
                'a risk, they receive your report.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: nameController,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'Hospital name',
                  hintText: 'e.g. Tamale Teaching Hospital',
                  prefixIcon: const Icon(Icons.apartment),
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'Hospital phone',
                  hintText: 'e.g. 037 202 2454',
                  prefixIcon: const Icon(Icons.call),
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () => Navigator.pop(sheetContext, false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () => Navigator.pop(sheetContext, true),
                      icon: const Icon(Icons.check),
                      label: const Text('Save'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
    if (saved != true) return;
    final db = ref.read(dbProvider);
    await (db.update(
      db.pregnancies,
    )..where((t) => t.id.equals(pregnancy.id))).write(
      PregnanciesCompanion(
        hospitalName: Value(nameController.text.trim()),
        hospitalPhone: Value(phoneController.text.trim()),
        clientUpdatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        synced: const Value(false),
      ),
    );
    ref.read(syncControllerProvider.notifier).sync();
  }

  Future<void> _babyBorn(BuildContext context, WidgetRef ref) async {
    final delivered = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 60)),
      lastDate: DateTime.now(),
      helpText: 'When was the baby born?',
    );
    if (delivered == null || !context.mounted) return;

    final db = ref.read(dbProvider);
    final now = DateTime.now();
    await db.transaction(() async {
      await (db.update(
        db.pregnancies,
      )..where((t) => t.id.equals(pregnancy.id))).write(
        PregnanciesCompanion(
          status: const Value('delivered'),
          deliveredAt: Value(delivered),
          clientUpdatedAt: Value(now.millisecondsSinceEpoch),
          synced: const Value(false),
        ),
      );
      await (db.update(db.reminders)..where(
            (t) =>
                t.pregnancyId.equals(pregnancy.id) &
                t.status.equals('upcoming') &
                t.type.equals('anc'),
          ))
          .write(
            RemindersCompanion(
              status: const Value('done'),
              clientUpdatedAt: Value(now.millisecondsSinceEpoch),
              synced: const Value(false),
            ),
          );
      for (final r in generatePostnatalCarePlan(pregnancy.id, delivered)) {
        await db.into(db.reminders).insert(r);
      }
    });
    ref.read(syncControllerProvider.notifier).sync();

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Congratulations! Postnatal visits added to your calendar.',
        ),
      ),
    );
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const AddChildScreen()));
  }

  Widget _riskPill(String? risk) {
    if (risk == null) return const SizedBox.shrink();
    final (label, background, foreground) = switch (risk) {
      'urgent' => (
        'High risk',
        AppColors.coralSoft,
        AppColors.coral
      ),
      'moderate' => (
        'Watch',
        AppColors.amberSoft,
        AppColors.amber
      ),
      _ => (
        'All well',
        AppColors.tealSoft,
        AppColors.teal
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _guidanceRow({
    required BuildContext context,
    required IconData icon,
    required Color color,
    required String text,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.inkSoft,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final conception = pregnancy.expectedDueDate.subtract(
      const Duration(days: 280),
    );
    final week = (now.difference(conception).inDays / 7).floor().clamp(1, 42);
    final progress = (week / 40).clamp(0.0, 1.0);
    final daysLeft = pregnancy.expectedDueDate.difference(now).inDays;
    final guide = guidanceForWeek(week);

    return SurfaceCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconBubble(
                icon: Icons.pregnant_woman_rounded,
                color: AppColors.rose,
                background: AppColors.roseSoft,
                size: 46,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Week $week',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      week >= 37
                          ? 'Baby is fully grown and ready to meet you'
                          : 'Baby is about the size of ${babySize(week)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
              _riskPill(pregnancy.lastRiskLevel),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text(
                'Week $week of 40',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: AppColors.forest,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                daysLeft > 0
                    ? '$daysLeft days to go'
                    : 'Due date passed — stay close to your midwife',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.pill),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 9,
              color: AppColors.forest,
              backgroundColor: AppColors.sand,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('First trimester', style: theme.textTheme.labelSmall),
              Text('Second', style: theme.textTheme.labelSmall),
              Text('Third', style: theme.textTheme.labelSmall),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.limeSoft,
              borderRadius: BorderRadius.circular(AppRadii.md),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_month_rounded,
                  size: 19,
                  color: AppColors.limeInk,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Due: ${DateFormat.MMMMd().format(pregnancy.expectedDueDate)}'
                    '${daysLeft > 0 ? ' · $daysLeft days away' : ''}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.limeInk,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_checkinDue)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => CheckinScreen(pregnancy: pregnancy),
                  ),
                ),
                icon: const Icon(Icons.favorite_rounded),
                label: const Text('Check-in due — how are you feeling?'),
              ),
            )
          else
            Row(
              children: [
                const Icon(Icons.check_circle, size: 18, color: AppColors.teal),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Checked in '
                    '${DateFormat('EEE d MMM').format(pregnancy.lastCheckinAt!)}'
                    ' — next in a few days',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => CheckinScreen(pregnancy: pregnancy),
                    ),
                  ),
                  child: const Text('Check now'),
                ),
              ],
            ),
          const SizedBox(height: 10),
          Theme(
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 4),
              leading: IconBubble(
                icon: Icons.menu_book_rounded,
                color: AppColors.violet,
                background: AppColors.violetSoft,
                size: 32,
                iconSize: 17,
              ),
              title: Text(
                'Do\'s & don\'ts for week $week',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              children: [
                for (final d in guide.dos)
                  _guidanceRow(
                    context: context,
                    icon: Icons.check_circle_rounded,
                    color: AppColors.teal,
                    text: d,
                  ),
                for (final d in guide.donts)
                  _guidanceRow(
                    context: context,
                    icon: Icons.block_rounded,
                    color: AppColors.coral,
                    text: d,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () => _editHospital(context, ref),
                  icon: const Icon(Icons.local_hospital, size: 19),
                  label: Text(
                    pregnancy.hospitalName?.isNotEmpty == true
                        ? pregnancy.hospitalName!
                        : 'Add my hospital',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const PregnancyRecordsScreen(),
                    ),
                  ),
                  icon: const Icon(Icons.show_chart, size: 19),
                  label: const Text('Records'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onPressed: () => _babyBorn(context, ref),
              icon: const Icon(Icons.child_friendly, size: 19),
              label: const Text('Baby is born'),
            ),
          ),
        ],
      ),
    );
  }
}
