import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/solve.dart';

class SolveRepository {
  SolveRepository({required this.userId, FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final String userId;
  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _solves =>
      _firestore.collection('users').doc(userId).collection('solves');

  Stream<List<Solve>> watchSolves() {
    return _solves
        .orderBy('date', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(Solve.fromDocument).toList());
  }

  Future<void> createSolve({
    required double time,
    required String scramble,
    required SolveStatus status,
    String comment = '',
  }) {
    return _solves.add(
      Solve(
        id: '',
        time: time,
        scramble: scramble,
        date: DateTime.now(),
        status: status,
        comment: comment,
      ).toCreateMap(),
    );
  }

  Future<void> updateSolve({
    required String id,
    required String comment,
    required SolveStatus status,
  }) {
    return _solves.doc(id).update({
      'comment': comment,
      'status': status.firestoreValue,
    });
  }

  Future<void> deleteSolve(String id) {
    return _solves.doc(id).delete();
  }

  Future<void> clearAll(List<Solve> solves) async {
    final batch = _firestore.batch();
    for (final solve in solves) {
      batch.delete(_solves.doc(solve.id));
    }
    await batch.commit();
  }
}
