import 'package:drift/drift.dart';

class CardDailyUsageTable extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get connectionId => integer()();
  TextColumn get cardName => text()();
  TextColumn get cardType => text()
      .withDefault(const Constant('usermanager'))();
  DateTimeColumn get date => dateTime()();
  IntColumn get downloadedBytes => integer().withDefault(const Constant(0))();
  IntColumn get uploadedBytes => integer().withDefault(const Constant(0))();
  IntColumn get uptimeSeconds => integer().withDefault(const Constant(0))();

  @override
  String get tableName => 'card_daily_usage';

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
        {connectionId, cardName, date},
      ];
}
