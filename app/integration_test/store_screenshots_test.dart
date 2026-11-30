// App Store screenshots for iPhone Duo, taken from the real app running on
// Apple's iPhone Duo simulator (see .github/workflows/screenshots.yml).
//
// The app opens with made-up demo data ("Sam"), nothing from a real person.
// For each scene this prints "SNAP <name>" and holds still while the build
// machine takes the screenshot. "FOLD open" asks it to unfold the simulator.
//
// Run by the screenshot workflow only; `flutter test` doesn't run this folder.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:fitapp/src/app.dart';
import 'package:fitapp/src/calc/calc.dart';
import 'package:fitapp/src/data/models.dart';
import 'package:fitapp/src/data/starter.dart';
import 'package:fitapp/src/data/store.dart';
import 'package:fitapp/src/screens/logger_screen.dart';
import 'package:fitapp/src/services/reminders.dart';
import 'package:fitapp/src/state/app_state.dart';
import 'package:fitapp/src/widgets/pie_menu.dart';

/// How long each scene holds still for its screenshot.
const _hold = Duration(seconds: 10);

final _today = dateOnly(DateTime.now());
DateTime _day(int offset) => DateTime(_today.year, _today.month, _today.day + offset);

const _settings = AppSettings(
  onboarded: true,
  nickname: 'Sam',
  nicknameAsked: true,
  tourSeen: true,
  foldTourSeen: true,
  restAlertAsked: true,
  aiNoticeOff: true,
  units: Units.imperial,
  waterGoalMl: 2500,
);

// ------------------------------------------------------------ demo data

/// Starting weights in pounds for the starter plan's lifts (null: body weight).
const _startLb = <String, double?>{
  'bench_press': 165, 'barbell_row': 145, 'ohp': 100, 'lat_pulldown': 130,
  'lateral_raise': 20, 'triceps_pushdown': 55,
  'back_squat': 215, 'rdl': 185, 'walking_lunge': 40, 'leg_curl': 90, 'calf_raise': 140,
  'incline_db_press': 55, 'cable_row': 125, 'arnold_press': 35, 'pull_up': null,
  'hammer_curl': 30, 'dip': null,
  'deadlift': 255, 'front_squat': 155, 'bulgarian_split_squat': 35, 'leg_extension': 100,
  'hanging_leg_raise': null,
};

/// Rounds pounds to the nearest 5 (2.5 under 50 lb), as plates and dumbbells go.
double _plate(double lb) => lb < 50 ? (lb / 2.5).round() * 2.5 : (lb / 5).round() * 5;

StoredData _baseData(List<Workout> plan) {
  // Ten weeks of morning weigh-ins, from about 199 lb down to about 187.
  final weighIns = <WeighIn>[];
  for (var d = 70; d >= 1; d--) {
    final trend = 186.8 + 12.0 * d / 70;
    final wobble = ((d * 37) % 11 - 5) * 0.16;
    if (d % 7 == 3) continue; // a missed morning now and then
    weighIns.add(WeighIn(date: _day(-d), weightKg: lbToKg(double.parse((trend + wobble).toStringAsFixed(1)))));
  }
  weighIns.add(WeighIn(date: _today, weightKg: lbToKg(186.6)));

  // Eight weeks of the starter plan, four days a week, slowly getting stronger.
  final sessions = <Session>[];
  var n = 0;
  for (var week = 8; week >= 1; week--) {
    for (var k = 0; k < 4; k++) {
      final day = _day(-(week * 7) + const [1, 2, 4, 5][k]);
      if (!day.isBefore(_today)) continue;
      final w = plan[k];
      final start = DateTime(day.year, day.month, day.day, 17, 40);
      final sets = <SetEntry>[];
      for (final item in w.items) {
        final base = _startLb[item.exerciseId];
        final lb = base == null ? null : _plate(base * (1 + 0.012 * (8 - week)));
        for (var i = 0; i < item.sets; i++) {
          final reps = item.repsHigh - ((i + week) % 2 == 0 ? 0 : 1);
          sets.add(SetEntry(
            exerciseId: item.exerciseId,
            weightKg: lb == null ? null : lbToKg(lb),
            reps: reps < item.repsLow ? item.repsLow : reps,
            restSec: item.restSec,
            done: true,
          ));
        }
      }
      sessions.add(Session(
        id: 'demo-s${n++}',
        date: dateOnly(day),
        name: w.name,
        workoutId: w.id,
        startedAt: start,
        endedAt: start.add(const Duration(minutes: 62)),
        sets: sets,
      ));
    }
  }

  final sleep = [
    for (var d = 14; d >= 1; d--)
      SleepEntry(
        date: _day(-d + 1),
        bedMinute: 23 * 60 - (d % 3) * 10,
        wakeMinute: 6 * 60 + 45 + (d % 4) * 5,
        durationMin: 7 * 60 + 20 + (d % 5) * 9,
        quality: 3 + d % 3,
      ),
  ];

  return StoredData(
    settings: _settings,
    profile: Profile(birthday: DateTime(1994, 5, 14), heightCm: 180, sex: Sex.male, activity: Activity.moderate),
    goal: Goal(mode: GoalMode.lose, targetWeightKg: lbToKg(180), paceKgPerWeek: lbToKg(1)),
    weighIns: weighIns,
    workouts: plan,
    sessions: sessions,
    sleep: sleep,
  );
}

/// Today's meals, this week's plan, recipes and groceries, added the way
/// the app itself adds them.
void _addDay(AppState s, List<Workout> plan) {
  Food f(String id) => s.food(id)!;

  final bowl = Recipe(id: 'demo-r1', name: 'Chicken rice bowl', servings: 4, items: const [
    RecipeItem(foodId: 'chicken_breast', grams: 800),
    RecipeItem(foodId: 'jasmine_rice', grams: 300),
    RecipeItem(foodId: 'broccoli', grams: 400),
    RecipeItem(foodId: 'olive_oil', grams: 20),
  ]);
  final oats = Recipe(id: 'demo-r2', name: 'Protein overnight oats', servings: 1, items: const [
    RecipeItem(foodId: 'oats', grams: 60),
    RecipeItem(foodId: 'greek_yogurt_0', grams: 170),
    RecipeItem(foodId: 'whey', grams: 30),
    RecipeItem(foodId: 'blueberries', grams: 75),
  ]);
  final salmon = Recipe(id: 'demo-r3', name: 'Salmon, potatoes and green beans', servings: 2, items: const [
    RecipeItem(foodId: 'salmon', grams: 340),
    RecipeItem(foodId: 'potato', grams: 500),
    RecipeItem(foodId: 'green_beans', grams: 250),
    RecipeItem(foodId: 'butter', grams: 10),
  ]);
  final tacos = Recipe(id: 'demo-r4', name: 'Turkey tacos', servings: 3, items: const [
    RecipeItem(foodId: 'ground_turkey_93', grams: 450),
    RecipeItem(foodId: 'tortilla', grams: 270),
    RecipeItem(foodId: 'bell_pepper', grams: 150),
    RecipeItem(foodId: 'onion', grams: 100),
    RecipeItem(foodId: 'cheddar', grams: 60),
  ]);
  for (final r in [bowl, oats, salmon, tacos]) {
    s.saveRecipe(r);
  }

  // Today so far: breakfast, lunch and a snack.
  s.logRecipe(_today, Meal.breakfast, oats, 1);
  s.logFood(_today, Meal.breakfast, f('banana'), 118);
  s.logRecipe(_today, Meal.lunch, bowl, 1);
  s.logFood(_today, Meal.snack, f('greek_yogurt_0'), 170);
  s.logFood(_today, Meal.snack, f('almonds'), 28);
  for (var i = 0; i < 5; i++) {
    s.addWater(250, day: _today);
  }

  // This week: workouts and dinners on the calendar.
  // Weeks start on Sunday, as the app does unless changed.
  final sunday = -(_today.weekday % 7);
  for (final (k, offset) in const [(0, 1), (1, 2), (2, 4), (3, 5)]) {
    s.schedule(plan[k].id, _day(sunday + offset));
  }
  final dinners = [bowl, salmon, tacos, bowl, salmon, tacos, bowl];
  for (var i = 0; i < 7; i++) {
    final day = _day(sunday + i);
    s.planMeal(day, Meal.dinner, 'recipe', dinners[i].id, 1);
    s.planMeal(day, Meal.breakfast, 'recipe', oats.id, 1);
  }

  // A few things on the shopping list.
  s.addGroceryFood(f('eggs'), 600);
  s.addGroceryFood(f('spinach'), 300);
  s.addGroceryFood(f('strawberries'), 450);
  s.addGroceryText('Coffee beans');
  s.addGroceryText('Paper towels');
}

/// Today's Upper A, part way through: bench done, rows started, resting.
Session _liveWorkout(Workout upperA) {
  final now = DateTime.now();
  final sets = <SetEntry>[];
  for (final item in upperA.items) {
    for (var i = 0; i < item.sets; i++) {
      sets.add(SetEntry(exerciseId: item.exerciseId));
    }
  }
  void log(int index, double lb, int reps, {bool resting = false}) {
    sets[index] = sets[index].copyWith(
      weightKg: lbToKg(lb),
      reps: reps,
      done: true,
      restSec: resting ? null : 150,
      restStartedAt: resting ? now.subtract(const Duration(seconds: 38)) : null,
    );
  }

  log(0, 185, 8);
  log(1, 185, 8);
  log(2, 185, 7);
  log(3, 185, 7);
  log(4, 155, 8);
  log(5, 155, 8, resting: true);
  return Session(
    id: 'demo-live',
    date: _today,
    name: upperA.name,
    workoutId: upperA.id,
    startedAt: now.subtract(const Duration(minutes: 24)),
    sets: sets,
  );
}

// ------------------------------------------------------------ the test

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('iPhone Duo store screenshots', (tester) async {
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    final plan = starterPlan();
    final store = MemoryStore(_baseData(plan));

    Future<void> wait(Duration d) async {
      final end = DateTime.now().add(d);
      // The screen draws on its own (fully live), so this is real time.
      while (DateTime.now().isBefore(end)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await tester.pump();
    }

    var opened = 0;
    Future<void> open() async {
      await tester.pumpWidget(FitApp(key: ValueKey('app${opened++}'), store: store, reminders: NoopReminders()));
      await wait(const Duration(seconds: 2));
    }

    AppState state() =>
        tester.element(find.byType(Navigator).first).getInheritedWidgetOfExactType<AppScope>()!.notifier!;

    Future<void> tap(Finder f) async {
      await tester.tap(f.first);
      await wait(const Duration(milliseconds: 900));
    }

    Future<void> snap(String name) async {
      // Long enough for touch marks and animations to finish.
      await wait(const Duration(seconds: 2));
      // ignore: avoid_print
      print('SNAP $name');
      await wait(_hold);
    }

    Finder slice(String label) => find.descendant(of: find.byType(PieMenu), matching: find.text(label));

    Future<void> logger() async {
      state().restoreSession(_liveWorkout(plan[0]));
      await wait(const Duration(milliseconds: 300));
      tester.state<NavigatorState>(find.byType(Navigator).first).push(LoggerScreen.route('demo-live'));
      await wait(const Duration(seconds: 2));
    }

    // Demo data, added once.
    await open();
    _addDay(state(), plan);
    await wait(const Duration(seconds: 1));

    // ---------------------------------------------------- closed (outer screen)
    await open();
    await snap('outer-1-home');

    await open();
    await tap(slice('Log'));
    await snap('outer-2-log');

    await open();
    await tap(slice('Progress'));
    await snap('outer-3-progress');

    await open();
    await tap(slice('Food'));
    await snap('outer-4-groceries');

    await open();
    await logger();
    await snap('outer-5-workout');
    state().discardSession(state().sessions.firstWhere((x) => x.id == 'demo-live'));

    // ---------------------------------------------------- open (inner screen)
    // ignore: avoid_print
    print('FOLD open');
    final deadline = DateTime.now().add(const Duration(seconds: 90));
    while (true) {
      final size = tester.view.physicalSize / tester.view.devicePixelRatio;
      if (size.width >= 600 && size.height >= 480) break;
      if (DateTime.now().isAfter(deadline)) {
        fail('The simulator never unfolded (screen is $size)');
      }
      await wait(const Duration(milliseconds: 500));
    }
    await wait(const Duration(seconds: 3));

    await open();
    await snap('inner-1-progress-wheel');

    await open();
    await tap(slice('Plan'));
    await tester.longPress(slice('Food').first);
    await wait(const Duration(milliseconds: 900));
    await tap(find.text('Open Food on the right'));
    await snap('inner-2-plan-groceries');

    await open();
    await tap(slice('Log'));
    await tester.longPress(slice('Progress').first);
    await wait(const Duration(milliseconds: 900));
    await tap(find.text('Open Progress on the right'));
    await snap('inner-3-log-progress');

    await open();
    await tap(slice('Food'));
    await tap(find.text('Recipes'));
    await tester.longPress(slice('Plan').first);
    await wait(const Duration(milliseconds: 900));
    await tap(find.text('Open Plan on the right'));
    await tap(find.text('Workouts'));
    await snap('inner-4-recipes-workouts');

    await open();
    await logger();
    await snap('inner-5-workout');
    state().discardSession(state().sessions.firstWhere((x) => x.id == 'demo-live'));

    // ignore: avoid_print
    print('SHOTS done');
  });
}
