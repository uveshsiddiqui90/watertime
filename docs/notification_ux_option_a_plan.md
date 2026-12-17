# Water Time — Notification UX v2 (Option A) — Detailed Plan

> **Status:** ✅ **Implemented (2026-11-25)** — P0 + P1 + P2 + P3 code me live hain.
> Implementation log + final file list: §13.
> **Package:** `com.uveshapps.watertime` · **Platform:** Android first (iOS parity = Phase 4)

---

## 1. Goal

Reminder notification aisa ho ki:

1. **1-tap logging** — user app khole bina bhi intake add kar sake (kill state me bhi).
2. **App kholna chahe to typing na kare** — notification body tap → app khule + **prefilled quick-add sheet** ("200 ml" pehle se bhara).
3. **Galat tap ka bachav** — add ke turant baad **UNDO**.
4. **Busy user ke liye Snooze** (Skip se behtar: skip = us slot ka loss).
5. **Duplicate add 0%** — ek notification = ek hi baar count (foreground + background dono isolate ki race se bachav).

### Non-goals (v2 me nahi)

- iOS notification actions (Darwin categories) → Phase 4.
- Reminder-wise alag amount log karna (Reminder model / DB schema change nahi).
- FCM notifications ka redesign (`showInstantNotification` jaisa hai waisa rahega).
- Custom snooze duration settings UI (Phase 3+).

---

## 2. As-is (aaj ke code ka behaviour)

| # | Cheez | File:Line | Abhi kya hota hai |
|---|---|---|---|
| 1 | Notification banti kahan hai | `lib/services/notification_service.dart:176-196` (`_waterReminderDetails()`) | static details, actions `done`/`skip`, `sound` nahi (phone default), channel `water_channel_v3` |
| 2 | Kill-safe show | `notification_service.dart:226-239` (`showWaterReminder`) + `:213-220` (`_ensureInitialized`) | background isolate me plugin init + channel create + `show()` |
| 3 | Alarm → callback | `lib/services/reminder_alarm_service.dart:29-60` (`waterReminderAlarmCallback`) | notification dikhao → kal ka alarm khud schedule |
| 4 | Alarm schedule | `reminder_alarm_service.dart:129-169` (`scheduleAlarmOnly`) | `oneShotAt(exact: perm?, allowWhileIdle: true, wakeup: true, rescheduleOnReboot: true)`, id = `reminder.id + 100000` |
| 5 | Payload | `notification_service.dart:198-208` (`_waterReminderPayload`) | `{scheduled_time, water_ml, reminder_id}` |
| 6 | Foreground action handler | `notification_service.dart:134-167` | `done` → `homeController.addWater(ml)` + `db.updateConsumedAmount(ml)`; `skip` → kuch nahi; body tap → sirf log |
| 7 | Kill-state action handler | `notification_service.dart:11-39` (`notificationTapBackground`) | `done` → `db.updateConsumedAmount(ml)` only |
| 8 | UI add | `lib/presentation/home/homecontroller.dart:400-404` (`addWater`) | sirf Rx + progress update (DB nahi) |
| 9 | DB add | `lib/database/app_database.dart:89-97` (`updateConsumedAmount`) | **additive** (`reset: true` par hi set) |
| 10 | Progress clamp | `lib/constants/waterprogress_indicator/waterprogress_controller.dart` (`updateConsumedAmount`) | `clamp(0, targetAmount)` |
| 11 | Startup | `lib/main.dart:27-29, 36-44, 62, 124` | alarm manager init → init notifications → reschedule → runApp |
| 12 | Bottom sheet style reference | `lib/presentation/home/homeview.dart:330-360` | `Get.bottomSheet` + `isScrollControlled` + rounded top |

### 2.1 Gaps jo Option A fix karta hai

| Gap | Detail | Asar |
|---|---|---|
| G1 | `done` **idempotent nahi** | `showsUserInterface: true` par foreground + background dono handler chal sakte hain → **200 → 400 ml** |
| G2 | `Get.find<Homecontroller>()` throw kare to DB add **skip** | same `try` block me `addWater()` pehle hai (`notification_service.dart:154-156`) → data loss |
| G3 | Body tap par **kuch nahi** | user ko dobara reminder set karna padta hai / manual add |
| G4 | **Undo nahi** | accidental tap = permanent galat data |
| G5 | Sirf Skip | busy user skip kar deta hai → us slot ka paani miss |
| G6 | Kill-state add ke baad UI stale | app background me thi to purana number dikhta hai (resume refresh nahi) |
| G7 | Action label static `Done` | "kitna ml" notification par action me nahi dikhta |


---

## 3. UX Spec

### 3.1 Notification (expanded)

```
┌─────────────────────────────────────────────┐
│ 💧 Water Reminder                    9:30 AM│
│ Time to drink 200 ml water — tap to log it   │
│                                             │
│       [ ✅ 200 ml ]     [ ⏰ 15 min ]        │
└─────────────────────────────────────────────┘
```

| Element | Value |
|---|---|
| Title | `💧 Water Reminder` |
| Body | `Time to drink $amount ml water — tap to log it` |
| Action 1 | id `done`, label `✅ $amount ml` (max ~14 chars — chhote screen pe truncate hota hai) |
| Action 2 | id `snooze`, label `⏰ 15 min` |
| Total actions | **2 hi** — alag `skip` action nahi (swipe-to-dismiss = skip, bilkul same result) |
| Channel | `water_channel_v3` (importance high, default sound) — **change nahi** |
| Tap body | app open + Quick Add sheet (§3.2) |

> Android shade me max 3 actions dikhte hain; hum sirf **2** use karenge — bade touch targets, kam clutter. Teesra action mat add karna.

**Behaviour matrix**

| Action | App killed | App background | App foreground |
|---|---|---|---|
| ✅ 200 ml | DB +200 (UI next open par) | DB +200 + UI + Undo | DB +200 + UI + Undo |
| ⏰ 15 min | 15 min baad naya notification | same | same |
| Swipe dismiss (= skip) | dismiss, koi add nahi | same | same |
| Body tap | app launch → sheet | app foreground → sheet | sheet turant |

### 3.2 Quick Add sheet (body tap par)

```
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
 💧 Reminder: 200 ml
 How much did you drink?

  [ 150 ]  [ 200 ]  [ 250 ]  [ 300 ]  [ Custom ]

 ┌──────────────────────────────────┐
 │       Add to today's intake       │   ← primary
 └──────────────────────────────────┘
           Later                       ← text button (dismiss)
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
```

- Chips: reminder sheet wale hi presets — `150 / 200 / 250 / 300` (`homeview.dart:418`), reminder ka amount **default selected** (agar custom amount jaise 175 ho to `175` chip pehle).
- `Custom` → chhota number input (100–1000, 50 step), `TextInputType.number`.
- Primary → **same add path** jo Done use karta hai (`ReminderActions.addWater`) + snackbar with **UNDO**.
- `Later` → dismiss + Home par pending card (`pending_reminder_card`, implemented).
- Style: `homeview.dart:330-360` jaisa hi (`Get.bottomSheet`, `isScrollControlled`, rounded top, Poppins).
- Sheet **sirf tab** jab notification se aaya ho (`pendingQuickAdd` set ho) — normal app open par kabhi nahi.

### 3.3 Undo

- Snackbar: `✅ 200 ml added` + **UNDO** action (6 s, `SnackPosition.TOP`).
- Undo → `db.updateConsumedAmount(-200)` + `homecontroller.getConsumedAmount()` (UI DB se recalc).
- ⚠️ `WaterController.updateConsumedAmount` `clamp(0, target)` karta hai — isliye undo ke baad UI ko **DB se** refresh karna zaroori hai (raw minus se UI galat dikhega).

### 3.4 Snooze

- `⏰ 15 min` → **15 minute baad wahi reminder, same amount**.
- Daily chain tootta nahi: snoozed alarm fire hone par `waterReminderAlarmCallback` phir se **kal ka slot** schedule kar deta hai (`reminder_alarm_service.dart:51-59`).
- Notification body me suffix: `(snoozed)` — user ko pata rahe ki repeat hai.
- Max snooze: **3** — 3 ke baad notification me sirf `✅ amount ml` rehta hai (snooze action hide), taaki nagging unlimited na ho.

### 3.5 Skip (= swipe dismiss)

Dismiss; DB me kuch nahi; kal ka reminder intact (chain pehle se lagi hui hai).

### 3.6 Home par "Pending reminder" card ✅ (implemented)

Agar user notification tap karke sheet dismiss kar de:
- `SharedPreferences` me `pending_reminder_card` = `{ml, reminder_id, scheduled_time, saved_at}`.
- Home par chip/card: `💧 200 ml pending reminder — [Add] [Later]`.
- Din badalne par (midnight reset ke baad) peek par purge.

---

## 4. Technical Design

### 4.1 Action IDs (canonical)

| `actionId` | Meaning | Handler |
|---|---|---|
| `done` | ml add karo | `ReminderActions.addWater(...)` |
| `snooze` | 15 min baad dobara | `ReminderActions.snooze(...)` |
| `skip` | **v2 me action hi nahi** — swipe dismiss = skip | — |
| `null` / `''` | **body tap** | quick-add sheet (foreground) / pending cache (background) |

Dono handlers (foreground `onDidReceiveNotificationResponse` + background `notificationTapBackground`) **same switch** use karenge — logic duplicate nahi hoga.

### 4.2 Payload (extended)

```json
{
  "scheduled_time": 1712345678901,
  "water_ml": "200",
  "reminder_id": 1,
  "hour": 9,
  "minute": 30,
  "snooze_count": 0
}
```

- `hour` / `minute` **naye** hain → snooze ke baad chain ko daily slot pata rehta hai (aaj callback ke `params` me hote hain par handler ko sirf payload milta hai).
- `snooze_count` → body me `(snoozed)` suffix; 3 ke baad `⏰ 15 min` action hide.
- `water_ml` **String** hi rahega (`int.tryParse(data['water_ml'] ?? '0')` — existing code `notification_service.dart:24` isi par depend karta hai).
- **Backward compat:** purani (already-shown) notifications me `hour`/`minute` nahi honge → `snooze` par bina-chain 15 min alarm; Done/Add normally chalega.

### 4.3 New file — `lib/services/reminder_actions.dart`

```dart
/// Notification actions ka single source of truth.
/// Background isolate se bhi call hota hai -> yahan koi GetX / UI / snackbar
/// dependency nahi (jab tak fromBackground == true).
class ReminderActions {
  ReminderActions._();

  /// Ek notification ko sirf ek baar process karne ke liye key.
  static String _handledKey(int scheduledTime) => 'reminder_handled_$scheduledTime';

  static Future<bool> isHandled(int scheduledTime) async =>
      (await SharedPreferences.getInstance()).getBool(_handledKey(scheduledTime)) ?? false;

  /// ✅ Add water + (foreground me) undo snackbar.
  ///
  /// [scheduledTime] payload ka `scheduled_time` — idempotency key.
  /// [fromBackground] true => DB only (koi UI / Get / snackbar nahi).
  static Future<bool> addWater({
    required int ml,
    required int reminderId,
    required int scheduledTime,
    bool fromBackground = false,
  }) async {
    if (ml <= 0) return false;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_handledKey(scheduledTime)) ?? false) {
      debugPrint('⏭️ Reminder $reminderId already handled -> skip double add');
      return false;
    }
    await prefs.setBool(_handledKey(scheduledTime), true);

    final db = AppDatabase();
    await db.updateConsumedAmount(ml.toDouble());   // additive (app_database.dart:89-97)

    if (!fromBackground) {
      // UI sync — controller ho to hi, warna chhod do (bug G2)
      if (Get.isRegistered<Homecontroller>()) {
        Get.find<Homecontroller>().addWater(ml.toDouble());
      }
      Get.snackbar(
        '✅ $ml ml added',
        'Aaj ka total: progress me dekh lein.',
        snackPosition: SnackPosition.TOP,
        duration: const Duration(seconds: 6),
        mainButton: TextButton(
          onPressed: () => undoWater(ml: ml),
          child: const Text('UNDO', style: TextStyle(color: Colors.white)),
        ),
      );
    }
    return true;
  }

  /// ↩️ Galat tap undo — DB se minus + UI ko DB se refresh (clamp issue).
  static Future<void> undoWater({required int ml}) async {
    final db = AppDatabase();
    await db.updateConsumedAmount(-ml.toDouble());
    if (Get.isRegistered<Homecontroller>()) {
      await Get.find<Homecontroller>().getConsumedAmount(); // DB se recalc
    }
  }

  /// ⏰ 15 min baad wahi reminder.
  static Future<void> snooze({
    required int reminderId,
    required String amount,
    required int hour,
    required int minute,
    int snoozeCount = 0,
  }) => ReminderAlarmService.snooze(
        id: reminderId,
        hour: hour,
        minute: minute,
        amount: amount,
        snoozeCount: snoozeCount,
      );

  /// Daily cleanup: purani handled keys hata do (prefs bloat se bachav).
  static Future<void> cleanUpOldHandledKeys() async { /* prefix scan + remove */ }
}
```

> `addWater` **DB pehle, UI baad me** — G2 ka fix. `Get.isRegistered` guard ki wajah se background/early-launch par bhi crash nahi.

### 4.4 `ReminderAlarmService.snooze()` (naya method, ~30 lines)

```dart
/// Snooze: 15 min baad **same reminder** (same amount).
/// Same request code (id + offset) -> purana daily alarm replace ho jata hai,
/// lekin fire hone par `waterReminderAlarmCallback` kal ka slot dobara
/// schedule kar deta hai (reminder_alarm_service.dart:51-59) -> chain safe.
static Future<bool> snooze({
  required int id,
  required int hour,
  required int minute,
  required String amount,
  int minutes = 15,
  int snoozeCount = 0,
}) async {
  if (!Platform.isAndroid) return false;          // iOS: Phase 4
  final at = DateTime.now().add(Duration(minutes: minutes));
  final exact = await canScheduleExactAlarms();
  try {
    return await AndroidAlarmManager.oneShotAt(
      at, id + reminderAlarmIdOffset, waterReminderAlarmCallback,
      exact: exact, allowWhileIdle: true, wakeup: true, rescheduleOnReboot: true,
      params: <String, dynamic>{
        'reminder_id': id, 'amount': amount,
        'hour': hour, 'minute': minute,
        'snooze_count': snoozeCount + 1,
      },
    );
  } catch (e) {
    debugPrint('❌ Snooze failed: $e');
    return false;
  }
}
```

- `waterReminderAlarmCallback` ko `snooze_count` param forward karna hoga → `showWaterReminder(..., snoozeCount: ...)` → body suffix.
- **Edge:** snooze 23:50 par + 15 min = agle din 00:05 → `at` valid rehta hai; notification aati hai, aur chain `hour/minute` se **kal ka** slot lagata hai. Midnight reset ke baad ka add "aaj" me count hoga — acceptable (documented).

### 4.5 Navigation + "notification tap se app launch" handling

**Case A — app already running/background me hai:**
```dart
// notification_service.dart -> onDidReceiveNotificationResponse, actionId == null
NotificationService.pendingQuickAdd.value = QuickAddRequest(
  ml: waterML, reminderId: reminderId, scheduledTime: scheduledTime,
);
if (Get.currentRoute != AppRoutes.HOME) Get.toNamed(AppRoutes.HOME);
```
`HomeView` ka `build()` → `addPostFrameCallback` (already hai, `homeview.dart:27-36`) → pending consume karke sheet dikhata hai.

**Case B — app killed thi, notification tap se launch hui:**
```dart
// main.dart, runApp se pehle (NotificationService.initialize() ke baad)
await NotificationService.captureLaunchQuickAdd();   // getNotificationAppLaunchDetails()
```
```dart
static Future<void> captureLaunchQuickAdd() async {
  final details = await _notifications.getNotificationAppLaunchDetails();
  if (details?.didNotificationLaunchApp != true) return;
  final payload = details!.notificationResponse?.payload;
  // actionId == null => body tap; payload parse -> pendingQuickAdd.value = ...
}
```
- `QuickAddRequest` holder (koi naya package nahi, GetX already hai):
  ```dart
  class QuickAddRequest {
    final int ml; final int reminderId; final int scheduledTime; final bool fromSnooze;
  }
  static final Rx<QuickAddRequest?> pendingQuickAdd = Rx<QuickAddRequest?>(null);
  ```
- `HomeView` postFrame: `final req = NotificationService.pendingQuickAdd.value; if (req != null) { NotificationService.pendingQuickAdd.value = null; showQuickAddSheet(...); }`

**New widget — `lib/presentation/home/quick_add_sheet.dart`**
```dart
Future<void> showQuickAddSheet({
  required int ml,
  required int reminderId,
  required int scheduledTime,
}) { /* Get.bottomSheet + chips + Add + Later (§3.2) */ }
```

### 4.6 Resume sync (G6 fix)

`Homecontroller` me `AppLifecycleListener` (final implementation):
```dart
_lifecycleListener = AppLifecycleListener(
  onResume: () {
    getConsumedAmount();      // DB -> UI
    loadPendingReminder();    // din badla ho to card purge
  },
);
// onClose me: _lifecycleListener?.dispose();
```
- Kill-state Done (background isolate) ka data app resume par turant dikhega.
- `WidgetsBindingObserver` mixin ke bajaye `AppLifecycleListener` use kiya — mixin ka koi conflict nahi aur dispose clean hai.

### 4.7 `notification_service.dart` refactor summary

| Function | Change |
|---|---|
| `_waterReminderDetails()` :176-196 | param `String amount`, `int snoozeCount = 0` → dynamic labels + body suffix + 3 actions |
| `_waterReminderPayload()` :198-208 | params me `hour`, `minute`, `snoozeCount` add |
| `showWaterReminder()` :226-239 | `hour`/`minute`/`snoozeCount` optional params → payload me pass |
| `onDidReceiveNotificationResponse` :134-167 | switch → `ReminderActions.addWater` / `.snooze` / no-op / quick-add sheet. **`Get.find` direct use hatao** (G2) |
| `notificationTapBackground()` :11-39 | same switch, sab `fromBackground: true`; body tap → `quick_add` ka sirf cache (Phase 3), warna no-op |
| `initialize()` :126-172 | `_initialized = true` (already), `captureLaunchQuickAdd()` ke liye accessor |
| `_createNotificationChannel()` :324-352 | **change nahi** (channel v3, default sound) |

> `waterReminderAlarmCallback` (`reminder_alarm_service.dart:29-60`) me `snooze_count` param read karke `showWaterReminder(..., snoozeCount: ...)` pass karna hai.

### 4.8 DB / data

- **Schema change nahi.** `updateConsumedAmount` additive hai; undo = negative value.
- `addDailyHistory` / history screen untouched.
- Naye SharedPreferences keys:
  - `reminder_handled_<reminderId>_<scheduled_time>_<yyyyMMdd>` (bool) — idempotency
  - `pending_quick_add` (json) — body tap se launch hua request (ek baar consume)
  - `pending_reminder_card` (json) — sheet par "Later" (Home card, same-day purge)

---

## 5. Flows (text diagrams)

### 5.1 Killed + ✅ Done
```
AlarmManager → AlarmService(isolate) → waterReminderAlarmCallback
  → NotificationService.showWaterReminder()  (notification dikhi)
  → ReminderAlarmService.scheduleAlarmOnly()  (kal ka alarm)
User taps "✅ 200 ml"
  → ActionBroadcastReceiver → notificationTapBackground()
  → ReminderActions.addWater(fromBackground: true)
      → isHandled(scheduledTime)? no → mark → db +200
App next open → Homecontroller.getConsumedAmount() → 200
```

### 5.2 Foreground + ✅ Done
```
User taps "✅ 200 ml" → MainActivity (showsUserInterface)
  → onDidReceiveNotificationResponse → ReminderActions.addWater(fromBackground: false)
      → idempotency → db +200 → controller.addWater(200) → snackbar + UNDO
  → _notifications.cancel(id)  (pehle se hai)
```

### 5.3 Body tap (killed)
```
Tap body → app launch → main() → NotificationService.captureLaunchQuickAdd()
  → pendingQuickAdd = (200, reminder 1)
  → HomeView postFrame → showQuickAddSheet(200)
  → [Add to today's intake] → ReminderActions.addWater(...) → snackbar + UNDO
```

### 5.4 Snooze
```
Tap "⏰ 15 min" → ReminderActions.snooze(...) → oneShotAt(now+15m, same request code)
  → (15 min baad) callback → showWaterReminder(snoozeCount+1) + kal ka chain intact
```

---

## 6. File-by-file change list

| # | File | Change | Approx size | Risk |
|---|---|---|---|---|
| 1 | `lib/services/reminder_actions.dart` **(new)** | `addWater` / `undoWater` / `snooze` / `isHandled` / `cleanUpOldHandledKeys` | ~130 lines | 🟢 low (naya file) |
| 2 | `lib/services/notification_service.dart` | dynamic action labels, payload me `hour/minute/snooze_count`, dono handlers ka switch refactor, `captureLaunchQuickAdd()`, `pendingQuickAdd` holder | ~110 lines touched | 🟠 medium (kill-state path) |
| 3 | `lib/services/reminder_alarm_service.dart` | `snooze()` method + `snooze_count` param forwarding | ~35 lines | 🟢 low |
| 4 | `lib/presentation/home/quick_add_sheet.dart` **(new)** | sheet UI + chips + Add/Later | ~150 lines | 🟢 low |
| 5 | `lib/presentation/home/homeview.dart` | postFrame me `pendingQuickAdd` consume → sheet (imports + ~15 lines) | ~15 lines | 🟢 low |
| 6 | `lib/presentation/home/homecontroller.dart` | `AppLifecycleListener` resume sync + pending reminder card state | ~40 lines | 🟡 low-medium |
| 7 | `lib/main.dart` | `await NotificationService.captureLaunchQuickAdd();` (initialize ke baad, runApp se pehle) | ~3 lines | 🟢 low |
| 8 | `android/**`, channel id, manifest | **koi change nahi** | — | 🟢 none |

**Total:** ~2 naye files, ~350-400 lines, koi DB/schema/manifest/plugin change nahi.

---

## 7. Edge cases

| Case | Behaviour (decided) |
|---|---|
| Done do baar / foreground + background dono | `reminder_handled_<reminderId>_<scheduledTime>_<yyyyMMdd>` → dusra add skip (best-effort; §9 me limitation) |
| Notification purani (payload me `hour/minute` nahi) | Done/Add chalta hai; `snooze` → bina-chain 15 min alarm |
| Reminder DB se delete ho gaya, notification abhi bhi shade me | Done still adds (payload self-contained); Notification already dikhi thi → koi re-chain issue nahi (chain fire par lagti hai) |
| Reminder delete karke phir wahi id reuse | `scheduled_time` different hota hai → idempotency key clash nahi |
| Midnight ke aas-paas Done | Aaj ke total me add (reset ke baad wala add "aaj" count hoga) — documented, acceptable |
| Snooze 23:50 → 00:05 | Notification agle din aati hai, chain `hour/minute` se kal ka slot lagata hai |
| Undo ke baad value negative | DB additive minus; UI `getConsumedAmount()` se recalc (clamp 0..target UI-level) |
| Undo app restart ke baad | Snackbar gaya → undo nahi (acceptable) |
| App notification tap se launch, Home already initial route | Sheet turant postFrame me (double navigation nahi) |
| Permission OFF (inexact alarm) | Reminder late aa sakta hai; baaki sab same |
| DND / silent mode | Sound OS handle karta hai (channel default) — app ka control nahi |
| Sheet tab dikhe jab user normal app open kare | ❌ `pendingQuickAdd` sirf notification tap par set hota hai |
| iOS | Actions nahi (v2) → body tap par sheet chalta hai; `zonedSchedule` untouched |

---

## 8. Testing checklist (device par)

### 8.1 Functional

- [ ] **Killed + Done:** reminder aaye → app recents se kill → notification par `✅ 200 ml` → app kholein → total **exactly 200** (400 nahi)
- [ ] **Killed + Done (do baar tap):** double tap par bhi **200 hi** (idempotency)
- [ ] **Alive + Done:** progress turant badhe + `✅ 200 ml added` snackbar + **UNDO** → wapas original value
- [ ] **Body tap (killed):** app khule → sheet me **200 ml** prefilled → Add → 200 add + snackbar/UNDO
- [ ] **Body tap (app already Home par):** sheet turant, koi double navigation nahi
- [ ] **Snooze:** `⏰ 15 min` → ~15 min baad wahi notification, body me `(snoozed)`
- [ ] **Snooze ke baad agla din:** us slot ka normal reminder **time par** aata hai (chain intact)
- [ ] **Swipe dismiss (= skip):** koi add nahi; kal ka reminder aata hai
- [ ] **Custom amount** (sheet `Custom`): 350 ml → 350 add
- [ ] **Purani notification (update ke baad):** Done kaam kare (payload backward compat)
- [ ] **Reminder delete** → us reminder ki notification aage na aaye
- [ ] **Reboot:** alarm + notification dono survive
- [ ] **Midnight reset + Done:** 00:00 ke baad Done → aaj ke total me (crash/corruption nahi)
- [ ] **Background → resume:** kill-state Done ke baad app resume par number sync

### 8.2 Commands

```powershell
# pending alarms (kill ke baad bhi dikhna chahiye)
adb shell dumpsys alarm | findstr watertime

# notification channel (sound default check)
adb shell dumpsys notification --noredact | findstr water_channel

# logs
adb logcat -s flutter | findstr /i "Reminder added handled snooze"

# SharedPreferences (idempotency keys)
adb shell run-as com.uveshapps.watertime cat shared_prefs/FlutterSharedPreferences.xml | findstr reminder_handled
```

### 8.3 Regression (jo pehle fix hua tha)

- [ ] Kill-state reminder **time par** aata hai (root-cause fix intact)
- [ ] Duplicate notifications nahi (zonedSchedule + alarm sath me nahi)
- [ ] Sound **phone ka default** (custom ringtone/loop nahi)
- [ ] Midnight reset reboot ke baad din ke beech me data wipe nahi karta
- [ ] `flutter analyze` → 0 error

---

## 9. Risks & limitations

| Risk | Asar | Mitigation |
|---|---|---|
| Idempotency race (do isolate ek hi waqt read karein) | theoretically double add | Read→mark→add order; `showsUserInterface: true` normally sirf foreground handler chalata hai; payload key per-notification unique. **Honest limitation:** prefs me atomic CAS nahi hai |
| Action label truncation | chhote screen par `✅ 200 ml` cut | Label ≤14 chars (`✅ 200 ml` / `⏰ 15 min`) |
| `pendingQuickAdd` app restart par kho jaye | sheet na aaye | Phase 3 pending card (prefs-backed) |
| Undo + clamp mismatch | UI me negative na dikhe | UI DB se refresh (`getConsumedAmount`) |
| Snooze se daily alarm replace | 1 slot temporarily shift | Snooze fire hone par chain turant wapas lag jati hai |
| SharedPreferences keys badhna | prefs bloat | `cleanUpOldHandledKeys()` (aaj se purani keys remove) |
| Background isolate me `Get`/snackbar accidentally | `MissingPluginException`/crash | `fromBackground: true` par **sirf** DB + prefs |

**Rollback:** koi schema/manifest/channel change nahi → revert karna safe; purani notifications ka `done` path naye code se bhi compatible (payload backward compat).

---

## 10. Implementation phases

| Phase | Content | Est. | Deliverable |
|---|---|---|---|
| **P0 (bugfix)** ✅ | idempotency key, `Get.isRegistered` guard, DB-first add, resume refresh | 0.5 day | Double-add zero, G2/G6 fixed |
| **P1** ✅ | dynamic action labels (`✅ 200 ml`), `Snooze` (service + handler + suffix), `UNDO` | 1 day | 2 actions live (Done + Snooze) |
| **P2** ✅ | body tap → Quick Add sheet + `captureLaunchQuickAdd()` (killed-launch) | 1–1.5 day | Tumhara main idea live |
| **P3** ✅ | pending reminder card (prefs-backed), snooze counter limit | 0.5 day | Sheet dismiss ka backup |

Har phase ke baad: `flutter analyze` + device smoke test (§8.1 ke relevant boxes).

---

## 11. Decisions (final — 2026-11-25)

> Ye section **open questions nahi**, final calls hain. Implementation inhi ke hisaab se hoga.

| # | Sawaal | **Final decision** | Kyun |
|---|---|---|---|
| 1 | Snooze duration | **Fixed 15 min** (koi setting nahi) | 15 min = standard "abhi busy hoon" window; settings screen banane ki zarurat nahi. Label me hi `⏰ 15 min` likha hai, ambiguity zero. Baad me maangein to setting add karenge |
| 2 | Snooze limit | **3**, uske baad `⏰ 15 min` action **hide** (sirf `✅ amount ml`) | 3 se zyada snooze = user ne aaj nahi peena chaaha; unlimited nagging se notification mute ho jati hai |
| 3 | Kal ka missed reminder ka Done | **Aaj ke total me add** | User ne paani piya hai — actual intake important hai, perfect accounting nahi. Daily history unaffected |
| 4 | Undo timeout | **6 sec**, `SnackPosition.TOP` | Room me rakhne ke liye kaafi, aur accidental tap turant pakda jata hai |
| 5 | Quick-add chips | **`150 / 200 / 250 / 300`** (reminder sheet ke same presets, `homeview.dart:418`) + reminder amount pre-selected | Naya pattern nahi — user pehle se ye chips dekhta hai; consistency = kam confusion |
| 6 | iOS actions | **Phase 4 me bhi nahi — jab tak demand na ho** | Darwin categories + `actionPlan` alag setup hai, device testing bina Mac ke risky; iOS par tap → sheet se core value mil jati hai |
| 7 | Language | **English** (notification + sheet dono) | Poora app English hai (`Set Water Reminder`, `Time to drink 200 ml water!`, `Water amount (ml)`). Hinglish notification = off-brand |

### 11.1 Final copy (lock kar diya)

```
NOTIFICATION
  Title : 💧 Water Reminder
  Body  : Time to drink 200 ml water — tap to log it
  Btn 1 : ✅ 200 ml            (action: done)
  Btn 2 : ⏰ 15 min            (action: snooze, 3 tak)
  Snoozed body suffix: (snoozed)

QUICK ADD SHEET
  Title  : 💧 Reminder: 200 ml
  Sub    : How much did you drink?
  Chips  : 150 / 200 (selected) / 250 / 300 / Custom
  Primary: Add 200 ml
  Text   : Later

SNACKBAR
  ✅ 200 ml added        [UNDO]        (6 s, top)
```

### 11.2 Final scope (jo actually banana hai)

- ✅ P0 + P1 + P2 (doc §10) — ek hi sprint me
- ✅ P3 pending card — **implemented** (`pending_reminder_card`, sheet "Later")
- ❌ Custom snooze setting, iOS actions, 4th action, custom sound, inline reply


---

## 12. Sign-off

- [x] UX spec (§3) approved
- [x] §11 ke answers decided
- [x] Phase order approved (P0 → P1 → P2)
- [x] Sab phases implement ho gaye (P0 + P1 + P2 + P3)

---

## 13. Implementation log (2026-11-25)

### 13.1 Naye files

| File | Kya hai |
|---|---|
| `lib/model/quick_add_request.dart` | `QuickAddRequest` (ml, reminderId, scheduledTime) + JSON |
| `lib/model/reminder_payload.dart` | Notification payload ka typed parse (`hour`/`minute`/`snooze_count`, backward compatible) |
| `lib/services/reminder_actions.dart` | add / undo / snooze / idempotency / pending cache — single source of truth |
| `lib/presentation/home/quick_add_sheet.dart` | Prefilled Quick Add sheet (chips + Custom + Add/Later) |
| `lib/presentation/home/pending_reminder_card.dart` | Home ka `200 ml pending reminder [Add] [Later]` card |

### 13.2 Badle hue files

| File | Change |
|---|---|
| `lib/services/notification_service.dart` | 2 actions (`✅ <amount> ml`, `⏰ 15 min`), dynamic title/body, extended payload, single `handleNotificationResponse()` (foreground + background), `captureLaunchQuickAdd()`, `pendingQuickAdd` holder |
| `lib/services/reminder_alarm_service.dart` | `snooze()` (same request code → chain safe), `snooze_count` forwarding |
| `lib/presentation/home/homecontroller.dart` | `AppLifecycleListener` → resume par DB se total sync, pending reminder card state |
| `lib/presentation/home/homeview.dart` | postFrame me `pendingQuickAdd` consume → sheet, pending card render |
| `lib/main.dart` | `captureLaunchQuickAdd()` + `ReminderActions.cleanUpOldHandledKeys()` |

### 13.3 Implementation-time decisions

| # | Decision | Kyun |
|---|---|---|
| 1 | Idempotency key me **din** bhi: `reminder_handled_<reminderId>_<scheduledTime>_<yyyyMMdd>` | `zonedSchedule` daily repeat me same payload reuse karta hai — bina date ke doosre din ka `done` block ho jata |
| 2 | `handleNotificationResponse()` **ek** jagah (foreground + background); background par sirf DB/prefs | Logic duplicate nahi + background isolate me `Get`/snackbar crash nahi |
| 3 | Body tap par notification `cancel` **nahi** hoti | Android khud dismiss karta hai; pehle iOS ka daily `zonedSchedule` reminder bhi cancel ho jata tha |
| 4 | Done/Add ke baad UI `addWater()` ke bajaye `getConsumedAmount()` (DB se) | `WaterController` clamp(0..target) karta hai — DB hi truth hai |
| 5 | Undo par handled key bhi delete | User dobara add kar sake |
| 6 | Pending card alag key (`pending_reminder_card`) me | Restart par dismissed reminder ka sheet dobara na khule |

### 13.4 Verification

- `flutter analyze lib` → **0 error** (sirf pehle se maujood `info`/`warning`: `avoid_print`, deprecated `withOpacity` etc.)
- `flutter test test/watertime_test.dart` → **19/19 passed**:
  - `ReminderPayload.parse` (v2 + legacy + invalid payload)
  - `ReminderActions.handledKey` (same day = same key, next day = different, reminder/time differ)
  - `QuickAddRequest` json round-trip
  - `calculateWaterTarget` / `formatTime` / `getTimeRemaining` / `WaterController` (purane tests the — ye pehle compile hi nahi ho rahe the, ab instance methods se sahi call hote hain)
- Device checklist (§8.1) manually chalani hai — bina device/emulator automated test possible nahi.

### 13.5 Killed-state fix (2026-11-25, device test ke baad)

**Reported bug:** app kill hone ke baad notification par `Done` dabane ya body tap karne par sirf app khulti thi — na water add hota, na Quick Add sheet aati.

**Root cause (plugin 17.2.4 source se confirm):**

1. `captureLaunchQuickAdd()` me gate tha `actionId.isEmpty` → killed state me `Done`/`Snooze` tap bhi **launch details** se aata hai (`showsUserInterface: true` ki wajah se activity launch hoti hai, `actionId = "done"`), aur gate use skip kar deta tha → DB add kabhi chalta hi nahi.
2. Cold start me UI ready nahi hoti, isliye sheet/UNDO ke liye koi post-UI drain nahi tha — sheet route transition ke beech kholne par band bhi ho sakti thi.

**Fix:**

| File | Change |
|---|---|
| `notification_service.dart` | `captureLaunchQuickAdd()` ab **saare** actionIds handle karta hai (`_handleColdStartResponse`): `done` → DB add (`fromBackground: true`), `snooze` → 15 min alarm, body tap → `pendingQuickAdd`. Launch details ka debug log add kiya. Naya `pendingUndoRequest` holder. |
| `reminder_actions.dart` | `_showAddedSnackbar` → public `showAddedSnackbar` (cold start ke baad HomeView UNDO dikhata hai). |
| `homeview.dart` | postFrame me `pendingUndoRequest` consume → UNDO snackbar; `_presentQuickAddSheet()` helper — 450 ms delay (route transition ke baad), bottom-sheet-busy par retry, fail par request wapas `pendingQuickAdd` me (data loss nahi). |
| `main.dart` | Comment update: killed-state me body/Done/Snooze kaise handle hote hain. |

**Verify:** `flutter analyze lib` → No issues; `flutter test` → 19/19 pass.
**Debug tip:** `adb logcat -s flutter | findstr "Launch check Cold start Quick add"` — launch details, action id aur payload dikhte hain.

### 13.6 Killed-state: "notification hi nahi aati" (2026-11-25, naya APK install ke baad)

**Reported bug:** naya build install karne ke baad app kill + screen lock par koi reminder notification nahi aati (pehle aa rahi thi).

**Root cause:**

1. Android **app update / reinstall** par app ke saare `AlarmManager` alarms **cancel** kar deta hai. `android_alarm_manager_plus` (4.0.7) ka `RebootBroadcastReceiver` sirf `ACTION_BOOT_COMPLETED` handle karta hai — `MY_PACKAGE_REPLACED` / `REBOOT` ignore hote hain (plugin source se confirm). Isliye update ke baad reminders tab tak band rehte the jab tak user app na khole.
2. OEM battery savers / Android "unused app" hibernation bhi background alarms hata dete hain — koi self-heal nahi tha (sirf app start par `rescheduleAllNotifications()`).
3. Notifications OFF hone par bhi app chup rehta tha — user ko kahin pata nahi chalta tha.

**Fix:**

| File | Change |
|---|---|
| `android/.../PackageReplacedReceiver.kt` *(new)* | `MY_PACKAGE_REPLACED` / `BOOT_COMPLETED` / `QUICKBOOT_POWERON` par `AlarmService.reschedulePersistentAlarms(context)` — plugin ke persist kiye hue alarms dobara arm, Dart engine ke bina |
| `AndroidManifest.xml` | `<receiver android:name=".PackageReplacedReceiver">` in 3 actions ke saath register |
| `reminder_alarm_service.dart` | Naya `rearmAllFromDb()` — DB se reminders padh kar `oneShotAt` (same request code = replace, isliye idempotent; dikhi hui notification cancel nahi hoti) |
| `homecontroller.dart` | `AppLifecycleListener.onResume` me `ReminderAlarmService.rearmAllFromDb()` → app kholte hi alarms self-heal |
| `main.dart` | Startup diagnostics: `📅 Reschedule: N reminder(s)` + notifications OFF hone par warning log |
| `notification_service.dart` | Naya `areNotificationsEnabled()` (Android 13+ permission / OEM toggle check) |
| `setting_view.dart` + `app_string.dart` | Settings me **"Send test notification"** tile — permission OFF ho to snackbar + system settings khulti hai, warna test notification turant dikhti hai |

**Verify:**
- `flutter analyze lib test` → **No issues found**
- `flutter test` → sab pass
- `flutter build apk --debug` → BUILD SUCCESS (Kotlin receiver compile check)
- **Device tip:** Home par "⏰ Next reminder" pill na dikhe to DB me reminder hi nahi hai (uninstall/reinstall se data clear) → reminder dobara add karein. Settings → "Send test notification" se permission/channel turant verify ho jata hai.
- **Log tip:** `adb logcat -s flutter | findstr "Reschedule Reminder #"` → reminders count + har alarm ka scheduled time.

### 13.7 Exact-alarm permission banner + "Enable" fix (2026-12-16)

**Reported bug:** Reminder sheet ke banner par **"Alarms & reminders"** ke liye **Enable** tap karne par sirf snackbar dikhta tha — system settings screen khulti hi nahi thi. Banner amber hi atka rehta tha, jabki OS me permission already granted thi.

**Root cause (device par confirm — realme RMX3430, Android 13):**

1. `MainActivity.isExactAlarmAllowed()` sirf `AppOpsManager.checkOpNoThrow("android:schedule_exact_alarm") == MODE_ALLOWED` dekhta tha. Naye install par ye app-op **`MODE_DEFAULT`** me hota hai (Android 13 me exact alarms pre-granted) → native check galti se `false` return karta tha → banner permanently amber.
2. Tap karne par `requestExactAlarmPermission()` `Permission.scheduleExactAlarm.request()` par nirbhar tha. permission_handler pehle `canScheduleExactAlarms()` check karta hai (jo `true` tha) aur settings kholne ko **skip** kar deta hai → user ko sirf snackbar dikhta tha, koi settings screen nahi.
3. Banner ka text/icon hardcoded tha ("Battery optimization is ON") — exact alarm OFF hone par bhi galat message dikhta tha.

**Fix:**

| File | Change |
|---|---|
| `android/.../MainActivity.kt` | `isExactAlarmAllowed()` ab `AlarmManager.canScheduleExactAlarms()` (official API) + app-op modes dono dekhta hai: explicit `errored/ignored` → `false`, explicit `allowed` → `true`, `default/foreground` → official API ka jawab. Naya `openExactAlarmSettings` MethodChannel method → `Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM` (fallback `ACTION_APPLICATION_DETAILS_SETTINGS`) `startActivityForResult` se kholta hai; result `onActivityResult` me (request code 4711) resolve hota hai — user ke wapas aane tak Dart ka `await` pause rehta hai. |
| `reminder_alarm_service.dart` | Naya `openExactAlarmSettings()` (native channel). `requestExactAlarmPermission()` pehle wahi call karta hai aur `Permission.scheduleExactAlarm.request()` sirf tab jab native intent kisi OEM par fail ho. |
| `app_string.dart` | Naye strings: `reminderPermissionExactTitle/Body` (sirf exact alarm OFF) aur `reminderPermissionBothTitle/Body` (dono missing). |
| `homeview.dart` | `_ReminderPermissionBannerState` ab `_exactOk` / `_batteryOk` alag track karta hai, uske hisaab se title/body/icon (`alarm_off` vs `battery_alert`), aur dono OK hone par tap = settings review page; wapas aane par state OS se dobara padhi jaati hai. |

**Verify (realme RMX3430, Android 13, debug APK):**
- `flutter analyze --no-pub lib` → **No issues found!**
- `flutter build apk --debug` → **Built build\app\outputs\flutter-apk\app-debug.apk** (`adb install -r` → Success)
- Intent resolution: `cmd package resolve-activity -a android.settings.REQUEST_SCHEDULE_EXACT_ALARM -d package:com.uveshapps.watertime` → `com.android.settings/.Settings$AlarmsAndRemindersAppActivity`
- Dono granted (app-op `default` + exemption ON) → banner **green** "Reminders are ready" (log: `⚪ Exact alarm access (native app-op): true`)
- Sheet ke banner se settings page → toggle **OFF** → back → banner **amber**: title `"Alarms & reminders" is OFF`, icon `alarm_off`, chip **Enable ›** (log: `⚙️ Exact alarm settings screen opened: true`, `⚪ Exact alarm access (native app-op): false`)
- **Enable** tap → system ka "Alarms and reminders" page khula (focus = `Settings$AlarmsAndRemindersAppActivity`) ✅ (pehle yahi step fail hota tha)
- Toggle **ON** → back → banner wapas **green** + snackbar "Reminders ready"
- Reminder save → log `📅 Reminder #1 alarm -> … (exact: true, ok: true)`; `dumpsys alarm` me `exactAllowReason=permission` (plugin `setExactAndAllowWhileIdle` use karta hai)

**Note:** shell se `cmd appops set` / `pm revoke` realme user-build par `SecurityException` dete hain — toggle OFF/ON sirf Settings UI se possible hai.

_Last updated: 2026-12-16 · Author: implementation session · Code changes: yes (see §13)_

