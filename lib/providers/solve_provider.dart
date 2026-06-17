import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/solve.dart';
import '../services/solve_repository.dart';

enum SolveFilter { all, today, thisWeek, best }

class SolveProvider extends ChangeNotifier {
  SolveProvider({required String userId, SolveRepository? repository})
    : _repository = repository ?? SolveRepository(userId: userId) {
    _subscription = _repository.watchSolves().listen(
      (items) {
        _solves = items;
        notifyListeners();
      },
      onError: (error) {
        debugPrint('SolveProvider stream error: $error');
      },
    );
  }

  final SolveRepository _repository;
  late final StreamSubscription<List<Solve>> _subscription;

  String get userId => _repository.userId;

  List<Solve> _solves = [];
  SolveFilter _filter = SolveFilter.all;

  List<Solve> get solves => List.unmodifiable(_solves);
  SolveFilter get filter => _filter;

  List<Solve> get filteredSolves {
    final now = DateTime.now();

    switch (_filter) {
      case SolveFilter.today:
        return _solves.where((solve) {
          return solve.date.year == now.year &&
              solve.date.month == now.month &&
              solve.date.day == now.day;
        }).toList();
      case SolveFilter.thisWeek:
        final start = DateTime(
          now.year,
          now.month,
          now.day,
        ).subtract(Duration(days: now.weekday - 1));
        final end = start.add(const Duration(days: 7));
        return _solves.where((solve) {
          return !solve.date.isBefore(start) && solve.date.isBefore(end);
        }).toList();
      case SolveFilter.best:
        final best = bestSolve;
        return best == null ? [] : [best];
      case SolveFilter.all:
        return List.unmodifiable(_solves);
    }
  }

  int get totalSolves => _solves.length;

  Solve? get bestSolve {
    final valid = _solves
        .where((solve) => solve.effectiveTime != null)
        .toList();
    if (valid.isEmpty) return null;
    valid.sort((a, b) => a.effectiveTime!.compareTo(b.effectiveTime!));
    return valid.first;
  }

  double? get averageOf5 => _averageOf(5);
  double? get averageOf12 => _averageOf(12);
  double? get averageOf50 => _averageOf(50);

  double? get averageTime {
    final validTimes = _solves
        .map((solve) => solve.effectiveTime)
        .whereType<double>()
        .toList();
    if (validTimes.isEmpty) return null;
    return validTimes.reduce((a, b) => a + b) / validTimes.length;
  }

  List<double> get trendPoints {
    return _solves.reversed
        .map((solve) => solve.effectiveTime)
        .whereType<double>()
        .toList();
  }

  void setFilter(SolveFilter filter) {
    _filter = filter;
    notifyListeners();
  }

  Future<void> createSolve({
    required double time,
    required String scramble,
    required SolveStatus status,
    required String comment,
  }) {
    return _repository.createSolve(
      time: time,
      scramble: scramble,
      status: status,
      comment: comment,
    );
  }

  Future<void> updateSolve({
    required String id,
    required String comment,
    required SolveStatus status,
  }) {
    return _repository.updateSolve(id: id, comment: comment, status: status);
  }

  Future<void> deleteSolve(String id) {
    return _repository.deleteSolve(id);
  }

  Future<void> clearAll() {
    return _repository.clearAll(_solves);
  }

  double? _averageOf(int count) {
    if (_solves.length < count) return null;

    final latest = _solves.take(count).toList();
    if (latest.where((solve) => solve.status == SolveStatus.dnf).length > 1) {
      return null;
    }

    final values =
        latest.map((solve) => solve.effectiveTime ?? double.infinity).toList()
          ..sort();

    final trimmed = values.sublist(1, values.length - 1);
    if (trimmed.contains(double.infinity)) return null;

    return trimmed.reduce((a, b) => a + b) / trimmed.length;
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
