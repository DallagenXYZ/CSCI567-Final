import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/reminder.dart';
import '../models/completion_history_entry.dart';
import '../firebase_options.dart';

class FirebaseStatus {
  const FirebaseStatus({required this.isConfigured, this.error});

  final bool isConfigured;
  final String? error;
}

class FirebaseService {
  FirebaseService._();

  static FirebaseStatus status = const FirebaseStatus(isConfigured: false);

  static Future<FirebaseStatus> initialize() async {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      status = const FirebaseStatus(isConfigured: true);
    } on FirebaseException catch (error) {
      status = FirebaseStatus(
        isConfigured: false,
        error: error.message ?? error.code,
      );
    } catch (error) {
      status = FirebaseStatus(isConfigured: false, error: error.toString());
    }
    return status;
  }

  static Stream<User?> authChanges() {
    if (!status.isConfigured) return const Stream<User?>.empty();
    return FirebaseAuth.instance.authStateChanges();
  }

  static User? get currentUser =>
      status.isConfigured ? FirebaseAuth.instance.currentUser : null;

  static Future<UserCredential> register(String email, String password) {
    if (!status.isConfigured) {
      throw StateError('Firebase is not configured');
    }
    return FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  static Future<UserCredential> signIn(String email, String password) {
    if (!status.isConfigured) {
      throw StateError('Firebase is not configured');
    }
    return FirebaseAuth.instance.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  static Future<void> signOut() {
    if (!status.isConfigured) return Future<void>.value();
    return FirebaseAuth.instance.signOut();
  }

  static CollectionReference<Map<String, Object?>> _reminders(String uid) {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('reminders');
  }

  static Future<void> saveReminder(String uid, Reminder reminder) async {
    await _reminders(uid).doc(reminder.id).set(reminder.toJson());
  }

  static Future<void> deleteReminder(String uid, String reminderId) async {
    await _reminders(uid).doc(reminderId).delete();
  }

  static Future<void> recordCompletion(String uid, Reminder reminder) async {
    if (reminder.completions.isEmpty) {
      throw ArgumentError.value(
        reminder,
        'reminder',
        'At least one completion is required to record history.',
      );
    }
    final completion = reminder.completions.last;
    final completionId =
        '${reminder.id}_${completion.completedAt.microsecondsSinceEpoch}';
    final userDocument = FirebaseFirestore.instance
        .collection('users')
        .doc(uid);
    final batch = FirebaseFirestore.instance.batch();
    batch.set(userDocument.collection('reminders').doc(reminder.id), {
      ...reminder.toJson(),
      'id': reminder.id,
    });
    batch.set(userDocument.collection('completion_history').doc(completionId), {
      'completionId': completionId,
      'reminderId': reminder.id,
      'reminderTitle': reminder.title,
      'userId': uid,
      'completedAt': Timestamp.fromDate(completion.completedAt.toUtc()),
      'scheduledAt': Timestamp.fromDate(completion.scheduledAt.toUtc()),
      // Keep the original field names readable for documents written by older builds.
      'completionTimestamp': completion.completedAt.toUtc().toIso8601String(),
      'scheduledReminderTimestamp': completion.scheduledAt
          .toUtc()
          .toIso8601String(),
    });
    await batch.commit();
  }

  static Stream<List<CompletionHistoryEntry>> watchCompletionHistory(
    String uid,
  ) {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('completion_history')
        .snapshots()
        .map((snapshot) {
          final entries = snapshot.docs.map((document) {
            final data = document.data();
            return CompletionHistoryEntry(
              id: document.id,
              reminderId: data['reminderId'] as String? ?? '',
              reminderTitle: data['reminderTitle'] as String? ?? 'Reminder',
              completedAt: _readFirestoreDate(
                data['completedAt'] ?? data['completionTimestamp'],
              ),
              scheduledAt: _readFirestoreDate(
                data['scheduledAt'] ?? data['scheduledReminderTimestamp'],
              ),
            );
          }).toList()..sort((a, b) => b.completedAt.compareTo(a.completedAt));
          return entries;
        });
  }

  static DateTime _readFirestoreDate(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.parse(value);
    throw FormatException('Unsupported Firestore date value: $value');
  }

  static Stream<List<Reminder>> watchReminders(String uid) {
    return _reminders(uid).snapshots().map(
      (snapshot) => snapshot.docs.map((document) {
        final data = <String, Object?>{...document.data(), 'id': document.id};
        return Reminder.fromJson(data);
      }).toList(),
    );
  }
}
