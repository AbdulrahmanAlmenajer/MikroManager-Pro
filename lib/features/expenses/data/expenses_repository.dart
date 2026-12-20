import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/session/session_controller.dart';

class ExpenseItem {
  final int id;
  final int connectionId;
  final String title;
  final String category;
  final double amount;
  final String? note;
  final DateTime spentAt;

  const ExpenseItem({
    required this.id,
    required this.connectionId,
    required this.title,
    required this.category,
    required this.amount,
    this.note,
    required this.spentAt,
  });
}

class ExpensesRepository {
  final AppDatabase _db;
  ExpensesRepository(this._db);

  static const List<String> categories = [
    'خطوط الإنترنت',
    'صيانة وأبراج',
    'كهرباء ومولدات',
    'رواتب ومندوبين',
    'إيجارات',
    'أخرى',
  ];

  Future<List<ExpenseItem>> getExpenses(int connectionId) async {
    final rows = await _db.customSelect(
      'SELECT id, connection_id, title, category, amount, note, spent_at '
      'FROM network_expenses WHERE connection_id = ? ORDER BY spent_at DESC, id DESC',
      variables: [Variable.withInt(connectionId)],
    ).get();

    return rows.map((r) {
      return ExpenseItem(
        id: r.read<int>('id'),
        connectionId: r.read<int>('connection_id'),
        title: r.read<String>('title'),
        category: r.read<String>('category'),
        amount: r.read<double>('amount'),
        note: r.readNullable<String>('note'),
        spentAt:
            DateTime.fromMillisecondsSinceEpoch(r.read<int>('spent_at')),
      );
    }).toList();
  }

  Future<int> addExpense({
    required int connectionId,
    required String title,
    required String category,
    required double amount,
    String? note,
    DateTime? spentAt,
  }) async {
    final ts = (spentAt ?? DateTime.now()).millisecondsSinceEpoch;
    return await _db.customInsert(
      'INSERT INTO network_expenses (connection_id, title, category, amount, note, spent_at) '
      'VALUES (?, ?, ?, ?, ?, ?)',
      variables: [
        Variable.withInt(connectionId),
        Variable.withString(title.trim()),
        Variable.withString(category.trim()),
        Variable.withReal(amount),
        note == null || note.trim().isEmpty
            ? const Variable<String>(null)
            : Variable.withString(note.trim()),
        Variable.withInt(ts),
      ],
    );
  }

  Future<bool> deleteExpense(int id) async {
    final deleted = await _db.customUpdate(
      'DELETE FROM network_expenses WHERE id = ?',
      variables: [Variable.withInt(id)],
      updateKind: UpdateKind.delete,
    );
    return deleted > 0;
  }
}

final expensesRepositoryProvider = Provider<ExpensesRepository>((ref) {
  return ExpensesRepository(ref.watch(databaseProvider));
});

final expensesListProvider =
    FutureProvider.autoDispose<List<ExpenseItem>>((ref) async {
  final session = ref.watch(sessionControllerProvider).session;
  final connId = session?.connectionId ?? 1;
  return ref.watch(expensesRepositoryProvider).getExpenses(connId);
});
