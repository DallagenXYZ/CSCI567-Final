import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/reminder.dart';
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
    await saveReminder(uid, reminder);
    final completion = reminder.completions.last;
    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('completion_history')
        .add({
          'completionId':
              '${reminder.id}_${completion.completedAt.microsecondsSinceEpoch}',
          'reminderId': reminder.id,
          'userId': uid,
          'completionTimestamp': completion.completedAt
              .toUtc()
              .toIso8601String(),
          'scheduledReminderTimestamp': completion.scheduledAt
              .toUtc()
              .toIso8601String(),
        });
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
