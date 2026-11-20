import 'package:flutter/material.dart';

import 'models/reminder.dart';
import 'reminder_pages.dart';
import 'services/reminder_repository.dart';
import 'services/reminder_scheduler.dart';

void main() {
  runApp(const EasyRemindersApp());
}

class EasyRemindersApp extends StatelessWidget {
  const EasyRemindersApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'EasyReminders',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4F46E5)),
        scaffoldBackgroundColor: const Color(0xFFF7F8FC),
        cardTheme: const CardThemeData(
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(16)),
          ),
        ),
      ),
      home: const ReminderHomePage(),
    );
  }
}

class ReminderHomePage extends StatefulWidget {
  const ReminderHomePage({super.key});

  @override
  State<ReminderHomePage> createState() => _ReminderHomePageState();
}

class _ReminderHomePageState extends State<ReminderHomePage> {
  int _selectedIndex = 0;
  late List<Reminder> _reminders;
  ReminderRepository? _repository;

  @override
  void initState() {
    super.initState();
    _reminders = [];
    _loadReminders();
  }

  Future<void> _loadReminders() async {
    final repository = await ReminderRepository.create();
    var stored = repository.load();
    if (stored.isEmpty) {
      stored = _createStarterReminders();
      await repository.save(stored);
    }
    if (!mounted) return;
    setState(() {
      _repository = repository;
      _reminders = stored;
    });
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
        nextScheduledAt: now.add(const Duration(hours: 2)),
        recurrenceInterval: const Duration(hours: 24),
        allowedWindowStart: const TimeOfDay(hour: 7, minute: 0),
        allowedWindowEnd: const TimeOfDay(hour: 10, minute: 0),
      ),
      Reminder(
        id: '2',
        title: 'Drink water',
        description: 'Complete a glass of water.',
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
          _persist();
        },
      ),
    );
  }

  void _complete(Reminder reminder) {
    final updated = ReminderScheduler.complete(reminder);
    setState(() {
      final index = _reminders.indexWhere((item) => item.id == reminder.id);
      _reminders[index] = updated;
    });
    _persist();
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
          _persist();
        },
        onComplete: _complete,
      ),
      HistoryPage(reminders: _reminders),
      const SettingsPage(),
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
}
