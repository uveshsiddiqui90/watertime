import 'dart:convert';
import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:watertime/database/remider.dart';
import 'user.dart';
part 'app_database.g.dart'; 

@DriftDatabase(tables: [Users, Reminders])
class AppDatabase extends _$AppDatabase {
  AppDatabase._internal() : super(_openConnection());

  /// ✅ SINGLE shared connection.
  /// Pehle har controller/view `AppDatabase()` bana raha tha (18 instances),
  /// jisse kai sqlite connections khulte the aur delete/logout par DB file lock reh jati thi.
  static AppDatabase? _instance;
  factory AppDatabase() => _instance ??= AppDatabase._internal();

  /// DB band karo aur singleton reset karo (logout / deleteDbFile ke liye).
  static Future<void> closeDb() async {
    try {
      await _instance?.close();
    } catch (_) {}
    _instance = null;
  }

  @override
  int get schemaVersion => 15;



  Future<int> insertUser(String name, {String? gender, double? weight, double consumedAmount = 0.0,}) {
  return into(users).insert(
    UsersCompanion(
      name: Value(name),
      gender: Value(gender),
      weight: Value(weight),
      consumedAmount: Value(consumedAmount),
    ),
  );
}


Future<void> updateUserData(int id,
    {String? name,
    String? gender,
    double? weight,
    String? historyJson,
    double? consumedAmount}) async {
  await (update(users)..where((u) => u.id.equals(id))).write(
    UsersCompanion(
      name: name != null ? Value(name) : const Value.absent(),
      gender: gender != null ? Value(gender) : const Value.absent(),
      weight: weight != null ? Value(weight) : const Value.absent(),
      historyJson: historyJson != null ? Value(historyJson) : const Value.absent(),
      consumedAmount: consumedAmount != null ? Value(consumedAmount) : const Value.absent(),
    ),
  );
}


Future<void> updateConsumedAmount(double amount, {bool reset = false}) async {
  final user = await getLatestUser();
  if (user != null) {
    await (update(users)..where((u) => u.id.equals(user.id)))
        .write(UsersCompanion(
          consumedAmount: Value(reset ? amount : user.consumedAmount + amount),
        ));
  }
}




Future<User?> getLatestUser() async {
  return (select(users)
          ..orderBy([(u) => OrderingTerm.desc(u.id)])
          ..limit(1))
      .getSingleOrNull();
}

// Delete
Future<void> deleteReminder(int id) {
  return (delete(reminders)..where((r) => r.id.equals(id))).go();
}

Future<void> deleteAllReminders() async {
  await delete(reminders).go();
}

// 🔹 Get all reminders (no user filtering)
Future<List<Reminder>> getAllReminders() {
  return select(reminders).get();
}


Future<void> addDailyHistory(double consumed, {DateTime? forDate}) async {
  final user = await getLatestUser();
  if (user == null) return;

  // Agar date di gayi hai to wo use karo, warna current date lo
  final saveDate = forDate ?? DateTime.now();

  // Parse old history
  final oldHistory = List<Map<String, dynamic>>.from(
    jsonDecode(user.historyJson ?? '[]'),
  );

  // Add entry
  oldHistory.add({
    "date": DateFormat('yyyy-MM-dd').format(saveDate), // sirf date part
    "consumedAmount": consumed,
  });

  // Keep last 7 days only
  while (oldHistory.length > 7) {
    oldHistory.removeAt(0);
  }

  // Save back to DB
  await (update(users)..where((u) => u.id.equals(user.id))).write(
    UsersCompanion(historyJson: Value(jsonEncode(oldHistory))),
  );
}

@override
MigrationStrategy get migration => MigrationStrategy(
  onCreate: (m) async {
    await m.createAll();
    // Purane null crash se bachne ke liye default value set
    await customStatement("UPDATE users SET history_json = '[]'");
  },
  onUpgrade: (m, from, to) async {
    // ⚠️ Earlier this also ran `UPDATE users SET history_json = '[]'`
    //    which WIPED the user's 7-day history on every schema upgrade.
    //    Only create missing tables; never destroy data.
    await m.createAll();
  },
);







}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'app.sqlite'));
    return NativeDatabase(file);
  });
}
