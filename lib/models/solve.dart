import 'package:cloud_firestore/cloud_firestore.dart';

enum SolveStatus { normal, plusTwo, dnf }

extension SolveStatusLabel on SolveStatus {
  String get label {
    switch (this) {
      case SolveStatus.normal:
        return 'Normal';
      case SolveStatus.plusTwo:
        return '+2';
      case SolveStatus.dnf:
        return 'DNF';
    }
  }

  String get firestoreValue {
    switch (this) {
      case SolveStatus.normal:
        return 'normal';
      case SolveStatus.plusTwo:
        return '+2';
      case SolveStatus.dnf:
        return 'DNF';
    }
  }

  static SolveStatus fromFirestore(String? value) {
    switch (value) {
      case '+2':
        return SolveStatus.plusTwo;
      case 'DNF':
        return SolveStatus.dnf;
      case 'normal':
      default:
        return SolveStatus.normal;
    }
  }
}

class Solve {
  const Solve({
    required this.id,
    required this.time,
    required this.scramble,
    required this.date,
    required this.status,
    this.comment = '',
  });

  final String id;
  final double time;
  final String scramble;
  final DateTime date;
  final SolveStatus status;
  final String comment;

  double? get effectiveTime {
    if (status == SolveStatus.dnf) return null;
    if (status == SolveStatus.plusTwo) return time + 2;
    return time;
  }

  factory Solve.fromDocument(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    final rawDate = data['date'];

    return Solve(
      id: doc.id,
      time: (data['time'] as num?)?.toDouble() ?? 0,
      scramble: data['scramble'] as String? ?? '',
      date: rawDate is Timestamp ? rawDate.toDate() : DateTime.now(),
      comment: data['comment'] as String? ?? '',
      status: SolveStatusLabel.fromFirestore(data['status'] as String?),
    );
  }

  Map<String, dynamic> toCreateMap() {
    return {
      'time': time,
      'scramble': scramble,
      'date': Timestamp.fromDate(date),
      'comment': comment,
      'status': status.firestoreValue,
    };
  }
}
