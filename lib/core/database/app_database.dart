import 'package:drift/drift.dart';
import 'connection/database_connection.dart';
import 'tables/routers_table.dart';
import 'tables/voucher_batches_table.dart';
import 'tables/voucher_templates_table.dart';
import 'tables/sales_reports_table.dart';
import 'tables/audit_logs_table.dart';
import 'tables/profile_prices_table.dart';
import 'tables/usage_observations_table.dart';
import 'tables/card_events_table.dart';
import 'tables/payments_table.dart';
import 'tables/pdf_archive_table.dart';
import 'tables/ap_devices_table.dart';
import 'tables/user_ap_matches_table.dart';
import 'tables/topology_snapshots_table.dart';
import 'tables/alert_rules_table.dart';
import 'tables/alert_events_table.dart';
import 'tables/quiet_hours_table.dart';
import 'tables/trusted_dhcp_servers_table.dart';
import 'tables/interface_daily_table.dart';
import 'tables/backup_log_table.dart';
// v4.0 new tables
import 'tables/task_checkpoints_table.dart';
import 'tables/um_profiles_cache_table.dart';
import 'tables/um_diagnostics_log_table.dart';
import 'tables/resellers_table.dart';
import 'tables/reseller_allocations_table.dart';
import 'tables/reseller_settlements_table.dart';
import 'tables/card_sales_table.dart';
import 'tables/card_daily_usage_table.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    RoutersTable,
    VoucherBatchesTable,
    VoucherTemplatesTable,
    SalesReportsTable,
    AuditLogsTable,
    ProfilePricesTable,
    UsageObservationsTable,
    CardEventsTable,
    PaymentsTable,
    PdfArchiveTable,
    ApDevicesTable,
    UserApMatchesTable,
    TopologySnapshotsTable,
    AlertRulesTable,
    AlertEventsTable,
    QuietHoursTable,
    TrustedDhcpServersTable,
    InterfaceDailyTable,
    BackupLogTable,
    // v4.0 new tables
    TaskCheckpointsTable,
    UmProfilesCacheTable,
    UmDiagnosticsLogTable,
    ResellersTable,
    ResellerAllocationsTable,
    ResellerSettlementsTable,
    CardSalesTable,
    CardDailyUsageTable,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(openAppDatabaseConnection());
  AppDatabase.forTesting(super.connection);

  @override
  int get schemaVersion => 7;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON;');
        await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_card_sales_conn_user ON card_sales(connection_id, username);');
        await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_usage_obs_conn_card ON usage_observations(connection_id, card_name);');
        await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_usage_obs_first_seen ON usage_observations(connection_id, first_seen_at);');
        await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_voucher_batches_router ON voucher_batches(router_id);');
        await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_checkpoints_status ON task_checkpoints_table(status);');
        await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_card_daily_usage_conn_date ON card_daily_usage(connection_id, date);');
        await customStatement('''
          CREATE TABLE IF NOT EXISTS network_expenses (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            connection_id INTEGER NOT NULL,
            title TEXT NOT NULL,
            category TEXT NOT NULL DEFAULT 'أخرى',
            amount REAL NOT NULL,
            note TEXT,
            spent_at INTEGER NOT NULL
          );
        ''');
        await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_network_expenses_conn_date ON network_expenses(connection_id, spent_at);');
      },
      onCreate: (Migrator m) async {
        await m.createAll();
        // Insert default voucher template
        await into(voucherTemplatesTable).insert(
          VoucherTemplatesTableCompanion.insert(
            name: 'القالب الافتراضي A4',
            paperSize: const Value('A4'),
            cardsPerRow: const Value(3),
            cardsPerPage: const Value(12),
            showQrCode: const Value(true),
            isDefault: const Value(true),
          ),
        );
      },
      onUpgrade: (Migrator m, int from, int to) async {
        if (from < 2) {
          // 1. Safe backup of existing database before upgrading
          await backupDatabaseBeforeUpgrade(from);

          // 2. Create the 14 new tables introduced in v3.1
          await m.createTable(profilePricesTable);
          await m.createTable(usageObservationsTable);
          await m.createTable(cardEventsTable);
          await m.createTable(paymentsTable);
          await m.createTable(pdfArchiveTable);
          await m.createTable(apDevicesTable);
          await m.createTable(userApMatchesTable);
          await m.createTable(topologySnapshotsTable);
          await m.createTable(alertRulesTable);
          await m.createTable(alertEventsTable);
          await m.createTable(quietHoursTable);
          await m.createTable(trustedDhcpServersTable);
          await m.createTable(interfaceDailyTable);
          await m.createTable(backupLogTable);
        }
        if (from < 3) {
          // v4.0 -- 6 new tables for TaskRunner, UM cache, Resellers ledger
          await m.createTable(taskCheckpointsTable);
          await m.createTable(umProfilesCacheTable);
          await m.createTable(umDiagnosticsLogTable);
          await m.createTable(resellersTable);
          await m.createTable(resellerAllocationsTable);
          await m.createTable(resellerSettlementsTable);
        }
        if (from < 4) {
          // v4.1 -- card_sales table, usage_observations cardType, and rich template styling
          await m.createTable(cardSalesTable);
          await m.addColumn(
              usageObservationsTable, usageObservationsTable.cardType);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.cardWidthMm);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.cardHeightMm);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.marginMm);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.fontSize);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.titleFontSize);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.backgroundColorHex);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.textColorHex);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.titleColorHex);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.borderColorHex);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.borderWidth);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.borderRadius);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.showBarcode);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.showProfile);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.showPrice);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.showValidity);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.showUsername);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.showPassword);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.showInstructions);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.instructionsText);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.contactPhone);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.customText);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.targetCardType);
          await m.addColumn(
              voucherTemplatesTable, voucherTemplatesTable.configJson);
        }
        if (from < 5) {
          // v5.0 -- Strict system isolation & serial number support in voucher batches
          await m.addColumn(
              voucherBatchesTable, voucherBatchesTable.systemType);
          await m.addColumn(
              voucherBatchesTable, voucherBatchesTable.serialPrefix);
          await m.addColumn(
              voucherBatchesTable, voucherBatchesTable.serialStart);
          await m.addColumn(
              voucherBatchesTable, voucherBatchesTable.serialPadding);
          await m.addColumn(
              voucherBatchesTable, voucherBatchesTable.serialEnd);
        }
        if (from < 6) {
          // v6.0 -- AP auto-discovery metadata & UM usage/GB/AP tracking
          await m.addColumn(apDevicesTable, apDevicesTable.macAddress);
          await m.addColumn(apDevicesTable, apDevicesTable.interfaceName);
          await m.addColumn(apDevicesTable, apDevicesTable.isAutoDiscovered);
          await m.addColumn(usageObservationsTable, usageObservationsTable.lastSeenAt);
          await m.addColumn(usageObservationsTable, usageObservationsTable.bytesIn);
          await m.addColumn(usageObservationsTable, usageObservationsTable.bytesOut);
          await m.addColumn(usageObservationsTable, usageObservationsTable.uptimeText);
          await m.addColumn(usageObservationsTable, usageObservationsTable.apId);
          await m.addColumn(usageObservationsTable, usageObservationsTable.apName);
          await m.addColumn(usageObservationsTable, usageObservationsTable.userMac);
          await m.addColumn(usageObservationsTable, usageObservationsTable.userIp);
          await m.addColumn(usageObservationsTable, usageObservationsTable.unitPrice);
        }
        if (from < 7) {
          await m.createTable(cardDailyUsageTable);
        }
      },
    );
  }

  /// Prepares the local database upon router login by purging stale/ephemeral
  /// synced rows (old observations, stale daily usage snapshots, profile cache,
  /// topology snapshots, and orphaned running checkpoints) for [connectionId],
  /// while strictly preserving user-owned data (saved routers, templates,
  /// voucher batches, PDF archive, profile prices, payments, and recorded sales).
  Future<void> prepareAndCleanSyncTablesForLogin(int connectionId) async {
    await transaction(() async {
      await (delete(usageObservationsTable)
            ..where((t) => t.connectionId.equals(connectionId)))
          .go();
      await (delete(cardDailyUsageTable)
            ..where((t) => t.connectionId.equals(connectionId)))
          .go();
      await (delete(umProfilesCacheTable)
            ..where((t) => t.connectionId.equals(connectionId)))
          .go();
      await (delete(topologySnapshotsTable)
            ..where((t) => t.connectionId.equals(connectionId)))
          .go();
      await (delete(taskCheckpointsTable)
            ..where((t) =>
                t.connectionId.equals(connectionId) &
                t.status.equals('running')))
          .go();
    });
  }
}


