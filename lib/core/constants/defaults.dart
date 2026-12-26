import '../utilities/day.dart';

abstract final class AppInfo {
  static const name = 'IRONLOG';
  static const tagline = 'Personal Weight Gain & Fitness Tracker';
  static const version = '1.1.1';
}

/// Starting values offered during onboarding. All can be changed in Settings.
abstract final class Defaults {
  static const startKg = 60.0;
  static const targetKg = 70.0;
  static final startDate = makeDay(2026, 12, 27);
  static const totalDays = 90;
  static const toleranceKg = 0.5;
  static const calorieTarget = 2800;
  static const proteinTarget = 120;
  static const waterTargetMl = 3000;
  static const backupReminderDays = 14;
}

/// Limits used by every form and by backup validation.
abstract final class Limits {
  static const minKg = 25.0;
  static const maxKg = 350.0;
  static const minDays = 7;
  static const maxDays = 730;
  static const maxCalories = 20000;
  static const maxGrams = 2000;
  static const maxWaterMl = 20000;
}

abstract final class Breakpoints {
  /// At or above this width the persistent sidebar replaces bottom navigation.
  static const sidebar = 840.0;

  /// At or above this width the calendar shows the day record beside the grid.
  static const wide = 1180.0;
}
