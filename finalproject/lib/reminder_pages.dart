import 'package:flutter/material.dart';

import 'models/completion_history_entry.dart';
import 'models/reminder.dart';
import 'services/firebase_service.dart';
import 'services/reminder_scheduler.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({
    super.key,
    required this.reminders,
    required this.onCreate,
    required this.onEdit,
    required this.onDelete,
    required this.onComplete,
  });

  final List<Reminder> reminders;
  final VoidCallback onCreate;
  final ValueChanged<Reminder> onEdit;
  final ValueChanged<Reminder> onDelete;
  final ValueChanged<Reminder> onComplete;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final activeReminders = reminders.where((reminder) => reminder.isActive);
    final overdue = activeReminders.where((reminder) {
      if (reminder.type == ReminderType.location) return false;
      final next = ReminderScheduler.effectiveDueAt(reminder);
      return next.isBefore(now);
    }).length;
    final upcoming = activeReminders.where((reminder) {
      if (reminder.type == ReminderType.location) return false;
      final next = ReminderScheduler.effectiveDueAt(reminder);
      return !next.isBefore(now);
    }).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
      children: [
        Text(
          'Good morning',
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          '$overdue overdue · ${activeReminders.length} active',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final cardWidth = constraints.maxWidth >= 720
                ? (constraints.maxWidth - 12) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: cardWidth,
                  child: _SummaryCard(
                    icon: Icons.schedule,
                    title: 'Upcoming',
                    value: '$upcoming',
                    color: Theme.of(context).colorScheme.primaryContainer,
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: _SummaryCard(
                    icon: Icons.history,
                    title: 'Overdue',
                    value: '$overdue',
                    color: const Color(0xFFFFE8E6),
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 28),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Your reminders',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            TextButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add),
              label: const Text('Add'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (reminders.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('No reminders yet')),
            ),
          )
        else
          ...reminders.map(
            (reminder) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ReminderCard(
                reminder: reminder,
                onEdit: () => onEdit(reminder),
                onDelete: () => onDelete(reminder),
                onComplete: () => onComplete(reminder),
              ),
            ),
          ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: color,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Icon(icon),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.labelLarge),
                Text(
                  value,
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class ReminderCard extends StatelessWidget {
  const ReminderCard({
    super.key,
    required this.reminder,
    required this.onEdit,
    required this.onDelete,
    required this.onComplete,
  });

  final Reminder reminder;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onComplete;

  @override
  Widget build(BuildContext context) {
    final next = ReminderScheduler.effectiveDueAt(reminder);
    final isCompleted = !reminder.isActive;
    final overdue =
        reminder.isActive &&
        reminder.type != ReminderType.location &&
        next.isBefore(DateTime.now());
    final colors = Theme.of(context).colorScheme;

    return Card(
      color: colors.surface,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: isCompleted
                      ? colors.surfaceContainerHighest
                      : overdue
                      ? const Color(0xFFFFE8E6)
                      : colors.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isCompleted
                      ? Icons.check_circle_outline
                      : reminder.type == ReminderType.location
                      ? Icons.location_on_outlined
                      : Icons.notifications_outlined,
                  color: isCompleted
                      ? colors.onSurfaceVariant
                      : overdue
                      ? const Color(0xFFB42318)
                      : colors.primary,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reminder.title,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      reminder.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isCompleted
                          ? 'Completed'
                          : reminder.type == ReminderType.location
                          ? 'Will send a reminder when you enter the saved area'
                          : _nextReminderLabel(context, next),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Chip(
                          label: Text(reminder.type.label),
                          visualDensity: VisualDensity.compact,
                        ),
                        if (reminder.recurrenceInterval != null)
                          Chip(
                            avatar: const Icon(Icons.repeat, size: 16),
                            label: Text(
                              '${reminder.recurrenceInterval!.inHours}h',
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                    if (reminder.isActive) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.tonalIcon(
                          onPressed: onComplete,
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Mark complete'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') onEdit();
                  if (value == 'delete') onDelete();
                  if (value == 'complete') onComplete();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _nextReminderLabel(BuildContext context, DateTime next) {
    final time = TimeOfDay.fromDateTime(next).format(context);
    final now = DateTime.now();
    if (DateUtils.isSameDay(next, now)) return 'Due today at $time';
    if (DateUtils.isSameDay(next, DateTime(now.year, now.month, now.day + 1))) {
      return 'Due tomorrow at $time';
    }
    return 'Due ${next.month}/${next.day}/${next.year} at $time';
  }
}

class HistoryPage extends StatelessWidget {
  const HistoryPage({
    super.key,
    required this.entries,
    this.isLoading = false,
    this.error,
  });

  final List<CompletionHistoryEntry> entries;
  final bool isLoading;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Text(
          'Completion history',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        if (error != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'Could not load completion history: $error',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          )
        else if (isLoading)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          )
        else if (entries.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Center(
                child: Text('Completed reminders will appear here'),
              ),
            ),
          )
        else
          ...entries.map(
            (entry) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.check)),
                title: Text(entry.reminderTitle),
                subtitle: Text('Completed ${entry.completedAt.toLocal()}'),
              ),
            ),
          ),
      ],
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.firebaseStatus,
    required this.accountEmail,
    required this.onOpenAccount,
    required this.onSignOut,
    required this.notificationsSupported,
    required this.notificationsEnabled,
    required this.exactAlarmsEnabled,
    required this.onRequestNotificationPermissions,
    required this.locationSupported,
    required this.locationPermissionGranted,
    required this.locationError,
    required this.onRequestLocationPermissions,
  });

  final FirebaseStatus firebaseStatus;
  final String? accountEmail;
  final VoidCallback onOpenAccount;
  final VoidCallback onSignOut;
  final bool notificationsSupported;
  final bool notificationsEnabled;
  final bool exactAlarmsEnabled;
  final VoidCallback onRequestNotificationPermissions;
  final bool locationSupported;
  final bool locationPermissionGranted;
  final String? locationError;
  final VoidCallback onRequestLocationPermissions;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Text(
          'Settings',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.cloud_outlined),
                title: const Text('EasyReminders account'),
                subtitle: Text(
                  firebaseStatus.isConfigured
                      ? accountEmail == null
                            ? 'Sign in to sync reminders'
                            : 'Signed in as $accountEmail'
                      : firebaseStatus.error ?? 'Firebase is down.',
                ),
                trailing: FilledButton(
                  onPressed: accountEmail == null ? onOpenAccount : onSignOut,
                  child: Text(accountEmail == null ? 'Sign in' : 'Sign out'),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.notifications_outlined),
                title: const Text('Notifications'),
                subtitle: Text(
                  !notificationsSupported
                      ? 'Scheduled alerts are available in the Android app'
                      : !notificationsEnabled
                      ? 'Permission is required to deliver reminder alerts'
                      : exactAlarmsEnabled
                      ? 'Alerts can be scheduled at the requested time'
                      : 'Alerts are enabled',
                ),
                trailing:
                    notificationsSupported &&
                        (!notificationsEnabled || !exactAlarmsEnabled)
                    ? OutlinedButton(
                        onPressed: onRequestNotificationPermissions,
                        child: Text(
                          notificationsEnabled ? 'Improve timing' : 'Enable',
                        ),
                      )
                    : null,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.location_on_outlined),
                title: const Text('Location reminders'),
                subtitle: Text(
                  !locationSupported
                      ? 'Native geofencing is available in the Android app'
                      : locationError ??
                            (locationPermissionGranted
                                ? 'Background geofencing is enabled'
                                : 'Allow location access to activate saved geofences'),
                ),
                trailing: locationSupported && !locationPermissionGranted
                    ? OutlinedButton(
                        onPressed: onRequestLocationPermissions,
                        child: const Text('Enable'),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

typedef AccountAction = Future<void> Function(String email, String password);

class AccountSheet extends StatefulWidget {
  const AccountSheet({
    super.key,
    required this.isConfigured,
    required this.accountEmail,
    required this.onRegister,
    required this.onSignIn,
    required this.onSignOut,
  });

  final bool isConfigured;
  final String? accountEmail;
  final AccountAction onRegister;
  final AccountAction onSignIn;
  final Future<void> Function() onSignOut;

  @override
  State<AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends State<AccountSheet> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _register = false;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_register) {
        await widget.onRegister(
          _emailController.text.trim(),
          _passwordController.text,
        );
      } else {
        await widget.onSignIn(
          _emailController.text.trim(),
          _passwordController.text,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    if (!widget.isConfigured) {
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, bottom + 24),
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Firebase setup required',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            SizedBox(height: 8),
            Text(
              'Run FlutterFire configuration for this project, then restart the app.',
            ),
          ],
        ),
      );
    }

    if (widget.accountEmail != null) {
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Signed in',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(widget.accountEmail!),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () async {
                  final navigator = Navigator.of(context);
                  await widget.onSignOut();
                  if (mounted) navigator.pop();
                },
                child: const Text('Sign out'),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _register ? 'Create account' : 'Sign in',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passwordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Password',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _loading ? null : _submit,
                child: Text(_register ? 'Create account' : 'Sign in'),
              ),
            ),
            TextButton(
              onPressed: _loading
                  ? null
                  : () => setState(() => _register = !_register),
              child: Text(
                _register
                    ? 'Already have an account? Sign in'
                    : 'Need an account? Create one',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ReminderEditorSheet extends StatefulWidget {
  const ReminderEditorSheet({super.key, required this.onSave, this.reminder});

  final Reminder? reminder;
  final ValueChanged<Reminder> onSave;

  @override
  State<ReminderEditorSheet> createState() => _ReminderEditorSheetState();
}

class _ReminderEditorSheetState extends State<ReminderEditorSheet> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _latitudeController = TextEditingController();
  final _longitudeController = TextEditingController();
  final _radiusController = TextEditingController();
  late ReminderType _type;
  late DateTime _scheduledAt;
  int _recurrenceHours = 24;
  bool _missedRetriesEnabled = false;
  int _missedRetryIntervalMinutes = 15;
  int _missedRetryDurationHours = 2;
  bool _allowedWindowEnabled = false;
  TimeOfDay _allowedWindowStart = const TimeOfDay(hour: 7, minute: 0);
  TimeOfDay _allowedWindowEnd = const TimeOfDay(hour: 22, minute: 0);
  String? _windowError;
  String? _locationError;

  @override
  void initState() {
    super.initState();
    final reminder = widget.reminder;
    _titleController.text = reminder?.title ?? '';
    _descriptionController.text = reminder?.description ?? '';
    _latitudeController.text = reminder?.latitude?.toString() ?? '';
    _longitudeController.text = reminder?.longitude?.toString() ?? '';
    _radiusController.text = reminder?.triggerRadiusMeters?.toString() ?? '250';
    _type = reminder?.type ?? ReminderType.fixed;
    _scheduledAt =
        reminder?.nextScheduledAt ??
        reminder?.scheduledAt ??
        DateTime.now().add(const Duration(hours: 1));
    _recurrenceHours = reminder?.recurrenceInterval?.inHours ?? 24;
    _missedRetriesEnabled =
        reminder?.missedRetryInterval != null &&
        reminder?.missedRetryDuration != null;
    _missedRetryIntervalMinutes =
        reminder?.missedRetryInterval?.inMinutes ?? 15;
    _missedRetryDurationHours = (reminder?.missedRetryDuration?.inHours ?? 2)
        .clamp(1, 8);
    _allowedWindowEnabled =
        reminder?.allowedWindowStart != null &&
        reminder?.allowedWindowEnd != null;
    _allowedWindowStart = reminder?.allowedWindowStart ?? _allowedWindowStart;
    _allowedWindowEnd = reminder?.allowedWindowEnd ?? _allowedWindowEnd;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _latitudeController.dispose();
    _longitudeController.dispose();
    _radiusController.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledAt,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledAt),
    );
    if (!mounted || time == null) return;
    setState(() {
      _scheduledAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _pickAllowedWindowTime({required bool isStart}) async {
    final selected = await showTimePicker(
      context: context,
      initialTime: isStart ? _allowedWindowStart : _allowedWindowEnd,
    );
    if (!mounted || selected == null) return;
    setState(() {
      if (isStart) {
        _allowedWindowStart = selected;
      } else {
        _allowedWindowEnd = selected;
      }
      _windowError = null;
    });
  }

  void _save() {
    final title = _titleController.text.trim();
    if (title.isEmpty) return;
    final existing = widget.reminder;
    double? latitude;
    double? longitude;
    double? radius;
    if (_type == ReminderType.location) {
      latitude = double.tryParse(_latitudeController.text.trim());
      longitude = double.tryParse(_longitudeController.text.trim());
      radius = double.tryParse(_radiusController.text.trim());
      if (latitude == null ||
          longitude == null ||
          radius == null ||
          latitude < -90 ||
          latitude > 90 ||
          longitude < -180 ||
          longitude > 180 ||
          radius < 100 ||
          radius > 10000) {
        setState(() {
          _locationError =
              'Enter valid coordinates and a radius from 100 to 10,000 meters.';
        });
        return;
      }
    }
    if (_allowedWindowEnabled &&
        _type != ReminderType.location &&
        _allowedWindowStart == _allowedWindowEnd) {
      setState(() {
        _windowError = 'Choose different start and end times.';
      });
      return;
    }
    setState(() => _windowError = null);
    setState(() => _locationError = null);
    final recurrence =
        _type == ReminderType.fixed || _type == ReminderType.location
        ? null
        : Duration(hours: _recurrenceHours);
    final windowStart =
        _allowedWindowEnabled && _type != ReminderType.location
        ? _allowedWindowStart
        : null;
    final windowEnd =
        _allowedWindowEnabled && _type != ReminderType.location
        ? _allowedWindowEnd
        : null;
    final nextScheduledAt = _type == ReminderType.location
        ? _scheduledAt
        : ReminderScheduler.applyAllowedWindow(
            _scheduledAt,
            windowStart,
            windowEnd,
          );
    final isActive = existing != null && !existing.isActive
        ? _type != ReminderType.fixed || nextScheduledAt.isAfter(DateTime.now())
        : existing?.isActive ?? true;
    widget.onSave(
      Reminder(
        id: existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        title: title,
        description: _descriptionController.text.trim(),
        type: _type,
        scheduledAt: _scheduledAt,
        recurrenceInterval: recurrence,
        missedRetryInterval:
            _missedRetriesEnabled && _type != ReminderType.location
            ? Duration(minutes: _missedRetryIntervalMinutes)
            : null,
        missedRetryDuration:
            _missedRetriesEnabled && _type != ReminderType.location
            ? Duration(hours: _missedRetryDurationHours)
            : null,
        allowedWindowStart: windowStart,
        allowedWindowEnd: windowEnd,
        latitude: latitude,
        longitude: longitude,
        triggerRadiusMeters: radius,
        nextScheduledAt: nextScheduledAt,
        isActive: isActive,
        lastCompletedAt: existing?.lastCompletedAt,
        completions: existing?.completions,
      ),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.reminder == null ? 'New reminder' : 'Edit reminder',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _titleController,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Title',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descriptionController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Description',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<ReminderType>(
              initialValue: _type,
              decoration: const InputDecoration(
                labelText: 'Reminder type',
                border: OutlineInputBorder(),
              ),
              items: ReminderType.values
                  .map(
                    (type) =>
                        DropdownMenuItem(value: type, child: Text(type.label)),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _type = value);
              },
            ),
            const SizedBox(height: 12),
            if (_type != ReminderType.location)
              OutlinedButton.icon(
                onPressed: _pickDateTime,
                icon: const Icon(Icons.calendar_month),
                label: Text(
                  '${_scheduledAt.month}/${_scheduledAt.day}/${_scheduledAt.year} '
                  '${TimeOfDay.fromDateTime(_scheduledAt).format(context)}',
                ),
              ),
            if (_type == ReminderType.location) ...[
              const SizedBox(height: 12),
              const Text(
                'You will get a notification when you enter this area.',
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _latitudeController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Latitude',
                        hintText: 'e.g. 34.0522',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _longitudeController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Longitude',
                        hintText: 'e.g. -118.2437',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _radiusController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Trigger radius (meters)',
                  helperText: 'Choose between 100 and 10,000 meters',
                  border: OutlineInputBorder(),
                ),
              ),
              if (_locationError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _locationError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
            if (_type != ReminderType.location) ...[
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Limit reminders to a time window'),
                subtitle: const Text(
                  'This will limit reminders to being scheduled only during the selected window.',
                ),
                value: _allowedWindowEnabled,
                onChanged: (value) {
                  setState(() {
                    _allowedWindowEnabled = value;
                    _windowError = null;
                  });
                },
              ),
              if (_allowedWindowEnabled) ...[
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickAllowedWindowTime(isStart: true),
                        child: Text(
                          'From ${_allowedWindowStart.format(context)}',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickAllowedWindowTime(isStart: false),
                        child: Text(
                          'Until ${_allowedWindowEnd.format(context)}',
                        ),
                      ),
                    ),
                  ],
                ),
                if (_windowError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _windowError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ],
            if (_type != ReminderType.fixed &&
                _type != ReminderType.location) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _recurrenceHours,
                decoration: const InputDecoration(
                  labelText: 'Repeat every',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('1 hour')),
                  DropdownMenuItem(value: 2, child: Text('2 hours')),
                  DropdownMenuItem(value: 12, child: Text('12 hours')),
                  DropdownMenuItem(value: 24, child: Text('24 hours')),
                  DropdownMenuItem(value: 168, child: Text('1 week')),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _recurrenceHours = value);
                  }
                },
              ),
            ],
            if (_type != ReminderType.location) ...[
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Repeat reminders if missed'),
                subtitle: const Text(
                  'Stop retrying after the selected time limit.',
                ),
                value: _missedRetriesEnabled,
                onChanged: (value) {
                  setState(() => _missedRetriesEnabled = value);
                },
              ),
              if (_missedRetriesEnabled) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: _missedRetryIntervalMinutes,
                  decoration: const InputDecoration(
                    labelText: 'Retry interval',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 15,
                      child: Text('Every 15 minutes'),
                    ),
                    DropdownMenuItem(
                      value: 30,
                      child: Text('Every 30 minutes'),
                    ),
                    DropdownMenuItem(value: 60, child: Text('Every hour')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _missedRetryIntervalMinutes = value);
                    }
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: _missedRetryDurationHours,
                  decoration: const InputDecoration(
                    labelText: 'Stop retrying after',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 1, child: Text('1 hour')),
                    DropdownMenuItem(value: 2, child: Text('2 hours')),
                    DropdownMenuItem(value: 4, child: Text('4 hours')),
                    DropdownMenuItem(value: 8, child: Text('8 hours')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _missedRetryDurationHours = value);
                    }
                  },
                ),
              ],
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _save,
                child: const Text('Save reminder'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
