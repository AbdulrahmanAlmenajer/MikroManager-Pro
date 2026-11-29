import 'package:drift/drift.dart';

class UsageObservationsTable extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get connectionId => integer()();
  TextColumn get cardName => text()();
  TextColumn get profile => text()();
  TextColumn get cardType => text()
      .withDefault(const Constant('hotspot'))(); // 'hotspot' or 'usermanager'
  DateTimeColumn get firstSeenAt =>
      dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get lastSeenAt => dateTime().nullable()();
  BoolColumn get dateIsApproximate =>
      boolean().withDefault(const Constant(false))();
  IntColumn get bytesIn => integer().withDefault(const Constant(0))();
  IntColumn get bytesOut => integer().withDefault(const Constant(0))();
  TextColumn get uptimeText => text().nullable()();
  IntColumn get apId => integer().nullable()();
  TextColumn get apName => text().nullable()();
  TextColumn get userMac => text().nullable()();
  TextColumn get userIp => text().nullable()();
  RealColumn get unitPrice => real().withDefault(const Constant(0.0))();

  @override
  String get tableName => 'usage_observations';
}
