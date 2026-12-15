import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'models/completion_history_entry.dart';
import 'models/reminder.dart';
import 'reminder_pages.dart';
import 'services/reminder_repository.dart';
import 'services/reminder_scheduler.dart';
import 'services/firebase_service.dart';
import 'services/reminder_notification_service.dart';
import 'services/location_geofence_service.dart';

const _systemUiOverlayStyle = SystemUiOverlayStyle(
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FirebaseService.initialize();
  await ReminderNotificationService.instance.initialize();
  await LocationGeofenceService.instance.initialize();
  runApp(const EasyRemindersApp());
}

class EasyRemindersApp extends StatelessWidget {
  const EasyRemindersApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _systemUiOverlayStyle,
      child: MaterialApp(
        title: 'EasyReminders',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4F46E5)),
          scaffoldBackgroundColor: const Color(0xFFF7F8FC),
          appBarTheme: const AppBarTheme(
            systemOverlayStyle: _systemUiOverlayStyle,
          ),
          cardTheme: const CardThemeData(
            elevation: 0,
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(16)),
            ),
          ),
        ),
        home: const ReminderHomePage(),
      ),
    );
  }
}

class ReminderHomePage extends StatefulWidget {
  const ReminderHomePage({super.key});

  @override
  State<ReminderHomePage> createState() => _ReminderHomePageState();
}

class _ReminderHomePageState extends State<ReminderHomePage>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;
  late List<Reminder> _reminders;
  ReminderRepository? _repository;
  User? _firebaseUser;
  StreamSubscription<User?>? _firebaseAuthSubscription;
  StreamSubscription<List<Reminder>>? _firebaseReminderSubscription;
  StreamSubscription<List<CompletionHistoryEntry>>?
  _firebaseHistorySubscription;
  List<CompletionHistoryEntry> _cloudHistory = [];
  bool _isCloudHistoryLoading = false;
  String? _cloudHistoryError;
  final Set<String> _pendingNotificationCompletions = {};
  bool _hasLoadedReminders = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reminders = [];
    ReminderNotificationService.instance.setOnCompleteReminder(
      _handleNotificationCompletion,
    );
    ReminderNotificationService.instance.setOnDeviceUnlocked(
      _handleDeviceUnlocked,
    );
    _loadReminders();
    if (FirebaseService.status.isConfigured) {
      _firebaseAuthSubscription = FirebaseService.authChanges().listen(
        _handleAuthChange,
        onError: (Object error, StackTrace stackTrace) {
          if (!mounted) return;
          setState(() => _cloudHistoryError = error.toString());
        },
      );
    }
  }

  Future<void> _handleAuthChange(User? user) async {
    if (!mounted) return;
    _firebaseReminderSubscription?.cancel();
    _firebaseHistorySubscription?.cancel();
    setState(() {
      _firebaseUser = user;
      _cloudHistory = [];
      _isCloudHistoryLoading = user != null;
      _cloudHistoryError = null;
      if (user == null && _repository != null) {
        _reminders = _repository!.load();
      }
    });

    if (user == null) {
      _hasLoadedReminders = true;
      await ReminderNotificationService.instance.syncReminders(_reminders);
      await _syncLocationGeofences(_reminders);
      await _processPendingNotificationCompletions();
      return;
    }

    _firebaseReminderSubscription = FirebaseService.watchReminders(user.uid)
        .listen(
          (reminders) async {
            if (!mounted) return;
            setState(() => _reminders = reminders);
            await ReminderNotificationService.instance.syncReminders(reminders);
            await _syncLocationGeofences(reminders);
            _hasLoadedReminders = true;
            await _processPendingNotificationCompletions();
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!mounted) return;
            setState(() => _cloudHistoryError = error.toString());
          },
        );
    _firebaseHistorySubscription =
        FirebaseService.watchCompletionHistory(user.uid).listen(
          (history) {
            if (!mounted) return;
            setState(() {
              _cloudHistory = history;
              _isCloudHistoryLoading = false;
              _cloudHistoryError = null;
            });
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!mounted) return;
            setState(() {
              _isCloudHistoryLoading = false;
              _cloudHistoryError = error.toString();
            });
          },
        );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_handleDeviceUnlocked());
    }
  }

  Future<void> _handleDeviceUnlocked() async {
    if (!_hasLoadedReminders) return;
    await ReminderNotificationService.instance.notifyUnlockedWindowReminders(
      _reminders,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _firebaseAuthSubscription?.cancel();
    _firebaseReminderSubscription?.cancel();
    _firebaseHistorySubscription?.cancel();
    ReminderNotificationService.instance.setOnCompleteReminder(null);
    ReminderNotificationService.instance.setOnDeviceUnlocked(null);
    super.dispose();
  }

  Future<void> _loadReminders() async {
    final repository = await ReminderRepository.create();
    var stored = repository.load();
    if (stored.isEmpty && FirebaseService.currentUser == null) {
      stored = _createStarterReminders();
      await repository.save(stored);
    }
    if (!mounted) return;
    setState(() {
      _repository = repository;
      if (_firebaseUser == null && FirebaseService.currentUser == null) {
        _reminders = stored;
        _hasLoadedReminders = true;
      }
    });
    await ReminderNotificationService.instance.syncReminders(_reminders);
    await _syncLocationGeofences(_reminders);
    await _processPendingNotificationCompletions();
  }

  Future<void> _handleNotificationCompletion(String reminderId) async {
    if (!_hasLoadedReminders) {
      _pendingNotificationCompletions.add(reminderId);
      return;
    }
    final index = _reminders.indexWhere(
      (reminder) => reminder.id == reminderId,
    );
    if (index == -1) return;
    await _complete(_reminders[index]);
  }

  Future<void> _processPendingNotificationCompletions() async {
    if (!_hasLoadedReminders || _pendingNotificationCompletions.isEmpty) return;
    final reminderIds = _pendingNotificationCompletions.toList();
    _pendingNotificationCompletions.clear();
    for (final reminderId in reminderIds) {
      await _handleNotificationCompletion(reminderId);
    }
  }

  Future<void> _syncLocationGeofences(Iterable<Reminder> reminders) async {
    await LocationGeofenceService.instance.syncGeofences(reminders);
    if (mounted) setState(() {});
  }

  List<Reminder> _createStarterReminders() {
    final now = DateTime.now();
    return [
      Reminder(
        id: '1',
        title: 'Morning walk',
        description: 'A 20 minute walk around the neighborhood.',
        type: ReminderType.recurring,
        scheduledAt: now.add(const Duration(hours: 2)),
        nextScheduledAt: ReminderScheduler.applyAllowedWindow(
          now.add(const Duration(hours: 2)),
          const TimeOfDay(hour: 7, minute: 0),
          const TimeOfDay(hour: 10, minute: 0),
        ),
        recurrenceInterval: const Duration(hours: 24),
        allowedWindowStart: const TimeOfDay(hour: 7, minute: 0),
        allowedWindowEnd: const TimeOfDay(hour: 10, minute: 0),
      ),
      Reminder(
        id: '2',
        title: 'Drink water',
        description: 'Drink a glass of water.',
        type: ReminderType.dynamic,
        scheduledAt: now.subtract(const Duration(hours: 2)),
        nextScheduledAt: now.add(const Duration(hours: 5)),
        recurrenceInterval: const Duration(hours: 2),
      ),
      Reminder(
        id: '3',
        title: 'Buy groceries',
        description: 'Pick up milk and fresh produce.',
        type: ReminderType.location,
        scheduledAt: now.add(const Duration(days: 1)),
        nextScheduledAt: now.add(const Duration(days: 1)),
        latitude: 34.0522,
        longitude: -118.2437,
        triggerRadiusMeters: 250,
      ),
    ];
  }

  Future<void> _persist() async {
    await _repository?.save(_reminders);
  }

  Future<void> _syncReminder(Reminder reminder) async {
    await _persist();
    await ReminderNotificationService.instance.scheduleReminder(reminder);
    await _syncLocationGeofences(_reminders);
    final user = _firebaseUser;
    if (user != null) {
      await FirebaseService.saveReminder(user.uid, reminder);
    }
  }

  Future<void> _syncDelete(String reminderId) async {
    await _persist();
    await ReminderNotificationService.instance.cancelReminder(reminderId);
    await LocationGeofenceService.instance.removeGeofence(reminderId);
    final user = _firebaseUser;
    if (user != null) {
      await FirebaseService.deleteReminder(user.uid, reminderId);
    }
  }

  Future<void> _syncCompletion(Reminder reminder) async {
    await _persist();
    await ReminderNotificationService.instance.scheduleReminder(reminder);
    await _syncLocationGeofences(_reminders);
    final user = _firebaseUser;
    if (user != null) {
      await FirebaseService.recordCompletion(user.uid, reminder);
    }
  }

  void _openAccountSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => AccountSheet(
        isConfigured: FirebaseService.status.isConfigured,
        accountEmail: _firebaseUser?.email,
        onRegister: (email, password) async {
          await FirebaseService.register(email, password);
        },
        onSignIn: (email, password) async {
          await FirebaseService.signIn(email, password);
        },
        onSignOut: FirebaseService.signOut,
      ),
    );
  }

  void _openEditor({Reminder? reminder}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => ReminderEditorSheet(
        reminder: reminder,
        onSave: (saved) {
          setState(() {
            final index = _reminders.indexWhere((item) => item.id == saved.id);
            if (index == -1) {
              _reminders.insert(0, saved);
            } else {
              _reminders[index] = saved;
            }
          });
          _syncReminder(saved);
        },
      ),
    );
  }

  Future<void> _complete(Reminder reminder) async {
    final index = _reminders.indexWhere((item) => item.id == reminder.id);
    if (index == -1) return;
    final updated = ReminderScheduler.complete(reminder);
    setState(() {
      _reminders[index] = updated;
    });
    await _syncCompletion(updated);
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 800;
    final pages = [
      DashboardPage(
        reminders: _reminders,
        onCreate: () => _openEditor(),
        onEdit: (reminder) => _openEditor(reminder: reminder),
        onDelete: (reminder) {
          setState(() {
            _reminders.removeWhere((item) => item.id == reminder.id);
          });
          _syncDelete(reminder.id);
        },
        onComplete: _complete,
      ),
      HistoryPage(
        entries: _firebaseUser == null ? _localHistory() : _cloudHistory,
        isLoading: _firebaseUser != null && _isCloudHistoryLoading,
        error: _cloudHistoryError,
      ),
      SettingsPage(
        firebaseStatus: FirebaseService.status,
        accountEmail: _firebaseUser?.email,
        onOpenAccount: () => _openAccountSheet(),
        onSignOut: () => FirebaseService.signOut(),
        notificationsSupported:
            ReminderNotificationService.instance.isSupported,
        notificationsEnabled:
            ReminderNotificationService.instance.notificationsEnabled,
        exactAlarmsEnabled:
            ReminderNotificationService.instance.exactAlarmsEnabled,
        onRequestNotificationPermissions: () async {
          await ReminderNotificationService.instance.requestPermissions();
          await ReminderNotificationService.instance.syncReminders(_reminders);
          await _syncLocationGeofences(_reminders);
          if (mounted) setState(() {});
        },
        locationSupported: LocationGeofenceService.instance.isSupported,
        locationPermissionGranted:
            LocationGeofenceService.instance.permissionGranted,
        locationError: LocationGeofenceService.instance.error,
        onRequestLocationPermissions: () async {
          final granted = await LocationGeofenceService.instance
              .requestPermissions();
          if (granted) {
            await _syncLocationGeofences(_reminders);
          }
          if (mounted) setState(() {});
        },
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'EasyReminders',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: 'Add reminder',
            onPressed: () => _openEditor(),
            icon: const Icon(Icons.add_circle_outline),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Row(
        children: [
          if (isWide)
            NavigationRail(
              selectedIndex: _selectedIndex,
              labelType: NavigationRailLabelType.all,
              onDestinationSelected: (index) {
                setState(() => _selectedIndex = index);
              },
              destinations: const [
                NavigationRailDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  selectedIcon: Icon(Icons.dashboard),
                  label: Text('Dashboard'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.history),
                  label: Text('History'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.settings_outlined),
                  selectedIcon: Icon(Icons.settings),
                  label: Text('Settings'),
                ),
              ],
            ),
          Expanded(child: pages[_selectedIndex]),
        ],
      ),
      bottomNavigationBar: isWide
          ? null
          : NavigationBar(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (index) {
                setState(() => _selectedIndex = index);
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  selectedIcon: Icon(Icons.dashboard),
                  label: 'Dashboard',
                ),
                NavigationDestination(
                  icon: Icon(Icons.history),
                  label: 'History',
                ),
                NavigationDestination(
                  icon: Icon(Icons.settings_outlined),
                  selectedIcon: Icon(Icons.settings),
                  label: 'Settings',
                ),
              ],
            ),
      floatingActionButton: isWide
          ? FloatingActionButton.extended(
              onPressed: () => _openEditor(),
              icon: const Icon(Icons.add),
              label: const Text('New reminder'),
            )
          : null,
    );
  }

  List<CompletionHistoryEntry> _localHistory() {
    final entries =
        _reminders
            .expand(
              (reminder) => reminder.completions.map(
                (completion) => CompletionHistoryEntry(
                  id: '${reminder.id}_${completion.completedAt.microsecondsSinceEpoch}',
                  reminderId: reminder.id,
                  reminderTitle: reminder.title,
                  completedAt: completion.completedAt,
                  scheduledAt: completion.scheduledAt,
                ),
              ),
            )
            .toList()
          ..sort((a, b) => b.completedAt.compareTo(a.completedAt));
    return entries;
  }
}
