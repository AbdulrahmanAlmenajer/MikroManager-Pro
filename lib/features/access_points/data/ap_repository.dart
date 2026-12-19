import 'dart:async';
import 'package:drift/drift.dart';
import '../../../core/database/app_database.dart';
import '../../../core/network/routeros_adapter.dart';
import '../../../core/network/socket_transport.dart';
import '../../../core/security/secure_storage_service.dart';

class DiscoveredNeighbor {
  final String identity;
  final String ip;
  final String macAddress;
  final String vendor;
  final String interface;
  final String? platform;

  const DiscoveredNeighbor({
    required this.identity,
    required this.ip,
    required this.macAddress,
    required this.vendor,
    required this.interface,
    this.platform,
  });
}

class ApRepository {
  final AppDatabase _db;

  ApRepository(this._db);

  // =========================================================================
  // Drift Database Operations
  // =========================================================================

  Future<List<ApDevicesTableData>> getAllAps(int connectionId) async {
    return await (_db.select(_db.apDevicesTable)
          ..where((t) => t.connectionId.equals(connectionId))
          ..orderBy([(t) => OrderingTerm(expression: t.name)]))
        .get();
  }

  Future<int> addAp({
    required int connectionId,
    required String name,
    required String ip,
    String vendor = 'MikroTik',
    String? macAddress,
    String? interfaceName,
    bool isAutoDiscovered = false,
    String? username,
    String? password,
  }) async {
    final id = await _db.into(_db.apDevicesTable).insert(
          ApDevicesTableCompanion.insert(
            connectionId: connectionId,
            name: name,
            ip: ip,
            macAddress: Value(macAddress),
            interfaceName: Value(interfaceName),
            vendor: Value(vendor),
            isAutoDiscovered: Value(isAutoDiscovered),
            accessState: const Value('unknown'),
          ),
        );

    // Save credentials in flutter_secure_storage
    if ((username != null && username.isNotEmpty) ||
        (password != null && password.isNotEmpty)) {
      try {
        await SecureStorageService.saveApCredentials(id,
            username: username, password: password);
      } catch (_) {}
    }

    return id;
  }

  Future<bool> updateAp({
    required int id,
    required String name,
    required String ip,
    required String vendor,
    String? username,
    String? password,
  }) async {
    final success = await (_db.update(_db.apDevicesTable)
          ..where((t) => t.id.equals(id)))
        .write(
      ApDevicesTableCompanion(
        name: Value(name),
        ip: Value(ip),
        vendor: Value(vendor),
      ),
    );

    if (username != null || password != null) {
      try {
        await SecureStorageService.saveApCredentials(id,
            username: username, password: password);
      } catch (_) {}
    }

    return success > 0;
  }

  Future<int> deleteAp(int id) async {
    try {
      await SecureStorageService.deleteApCredentials(id);
    } catch (_) {}
    return await (_db.delete(_db.apDevicesTable)..where((t) => t.id.equals(id)))
        .go();
  }

  Future<Map<String, String?>> getApCredentials(int id) async {
    try {
      return await SecureStorageService.getApCredentials(id);
    } catch (_) {
      return {'username': null, 'password': null};
    }
  }

  // =========================================================================
  // Discovery via RouterOS MNDP / CDP / LLDP (/ip/neighbor/print) & Auto-Save
  // =========================================================================

  Future<List<DiscoveredNeighbor>> discoverNeighbors(
      RouterOsAdapter adapter) async {
    final response = await adapter.executeSentence(
      withProplist(
        ['/ip/neighbor/print'],
        'address,address4,ipv4-address,identity,board,system-description,mac-address,interface,interface-name,platform',
      ),
      commandTimeout: const Duration(seconds: 12),
    );
    final List<DiscoveredNeighbor> results = [];

    if (response.isSuccess) {
      for (final row in response.data) {
        final ip =
            row['address'] ?? row['address4'] ?? row['ipv4-address'] ?? '';
        if (ip.isEmpty || ip == '0.0.0.0') continue;

        final identity = (row['identity']?.isNotEmpty == true)
            ? row['identity']!
            : (row['board']?.isNotEmpty == true
                ? row['board']!
                : (row['system-description']?.isNotEmpty == true
                    ? row['system-description']!
                    : 'AP-$ip'));
        final mac = (row['mac-address'] ?? '').toUpperCase();
        final iface = row['interface-name'] ?? row['interface'] ?? '';
        final platform = row['platform'] ?? row['board'] ?? '';

        // Infer vendor
        final vendor = _inferVendor(identity, platform, mac);

        results.add(
          DiscoveredNeighbor(
            identity: identity,
            ip: ip,
            macAddress: mac,
            vendor: vendor,
            interface: iface,
            platform: platform.isNotEmpty ? platform : null,
          ),
        );
      }
    }

    // Also inspect local MikroTik wireless AP-bridge interfaces if present
    try {
      final wlanRes = await adapter.executeSentence(
        withProplist(['/interface/wireless/print', '?mode=ap-bridge'],
            'name,ssid,mac-address,disabled'),
        commandTimeout: const Duration(seconds: 6),
      );
      if (wlanRes.isSuccess) {
        for (final row in wlanRes.data) {
          if (row['disabled'] == 'true' || row['disabled'] == 'yes') continue;
          final ifaceName = row['name'] ?? '';
          final ssid = row['ssid'] ?? '';
          if (ifaceName.isEmpty) continue;
          final mac = (row['mac-address'] ?? '').toUpperCase();
          final identity = ssid.isNotEmpty ? '$ssid ($ifaceName)' : ifaceName;
          if (!results.any((r) => r.macAddress == mac && mac.isNotEmpty)) {
            results.add(
              DiscoveredNeighbor(
                identity: identity,
                ip: 'local:$ifaceName',
                macAddress: mac,
                vendor: 'MikroTik',
                interface: ifaceName,
                platform: 'Wireless AP',
              ),
            );
          }
        }
      }
    } catch (_) {}

    return results;
  }

  /// Automatically discovers broadcast points from the router and persists new ones.
  Future<List<ApDevicesTableData>> autoDiscoverAndSaveAps(
    int connectionId,
    RouterOsAdapter adapter,
  ) async {
    final existing = await getAllAps(connectionId);
    if (connectionId <= 0) return existing;

    List<DiscoveredNeighbor> discovered = const [];
    try {
      discovered = await discoverNeighbors(adapter);
    } catch (_) {
      return existing;
    }

    final existingIps = existing.map((e) => e.ip).toSet();
    final existingMacs = existing
        .map((e) => (e.macAddress ?? '').toUpperCase())
        .where((m) => m.isNotEmpty)
        .toSet();
    final existingNames = existing.map((e) => e.name.toLowerCase()).toSet();

    for (final n in discovered) {
      final macUpper = n.macAddress.toUpperCase();
      final alreadySaved = existingIps.contains(n.ip) ||
          (macUpper.isNotEmpty && existingMacs.contains(macUpper)) ||
          existingNames.contains(n.identity.toLowerCase());

      if (!alreadySaved) {
        await addAp(
          connectionId: connectionId,
          name: n.identity,
          ip: n.ip,
          vendor: n.vendor,
          macAddress: macUpper.isNotEmpty ? macUpper : null,
          interfaceName: n.interface.isNotEmpty ? n.interface : null,
          isAutoDiscovered: true,
        );
        existingIps.add(n.ip);
        if (macUpper.isNotEmpty) existingMacs.add(macUpper);
        existingNames.add(n.identity.toLowerCase());
      } else {
        // Backfill missing MAC or interface name on existing AP records
        final match = existing.where((e) => e.ip == n.ip).firstOrNull;
        if (match != null &&
            ((match.macAddress == null && macUpper.isNotEmpty) ||
                (match.interfaceName == null && n.interface.isNotEmpty))) {
          await (_db.update(_db.apDevicesTable)
                ..where((t) => t.id.equals(match.id)))
              .write(
            ApDevicesTableCompanion(
              macAddress: Value(match.macAddress ?? (macUpper.isNotEmpty ? macUpper : null)),
              interfaceName: Value(
                  match.interfaceName ?? (n.interface.isNotEmpty ? n.interface : null)),
            ),
          );
        }
      }
    }

    return await getAllAps(connectionId);
  }

  String _inferVendor(String identity, String platform, String mac) {
    final text = '$identity $platform'.toLowerCase();
    if (text.contains('ubiquiti') ||
        text.contains('nanostation') ||
        text.contains('litebeam') ||
        text.contains('powerbeam') ||
        text.contains('rocket') ||
        text.contains('airmax') ||
        text.contains('unifi')) {
      return 'Ubiquiti';
    }
    if (text.contains('tp-link') ||
        text.contains('pharos') ||
        text.contains('cpe')) {
      return 'TP-Link';
    }
    if (text.contains('cambium') || text.contains('epmp')) {
      return 'Cambium';
    }
    if (text.contains('mikrotik') ||
        text.contains('routerboard') ||
        text.contains('rb')) {
      return 'MikroTik';
    }
    return 'MikroTik';
  }

  // =========================================================================
  // Health & Reachability Check (TCP Port Probing)
  // =========================================================================

  Future<String> probeAccessState(String ip) async {
    const probeTimeout = Duration(milliseconds: 1500);
    if (await RawSocketTransport.probeTcpPort(ip, 80, probeTimeout)) {
      return 'ok';
    }
    if (await RawSocketTransport.probeTcpPort(ip, 443, probeTimeout)) {
      return 'ok';
    }
    if (await RawSocketTransport.probeTcpPort(ip, 8728, probeTimeout)) {
      return 'ok';
    }
    return 'unreachable';
  }

  Future<void> refreshApState(int apId, String ip) async {
    final state = await probeAccessState(ip);
    await (_db.update(_db.apDevicesTable)..where((t) => t.id.equals(apId)))
        .write(
      ApDevicesTableCompanion(
        accessState: Value(state),
        lastCheckAt: Value(DateTime.now()),
      ),
    );
  }

  /// Counts currently connected users per Access Point by correlating live
  /// Hotspot active clients, bridge/hotspot host interfaces, wireless
  /// registration tables, saved MAC->AP links, and /24 subnet matching.
  Future<({Map<int, int> usersByApId, int totalActiveUsers})>
      computeConnectedUsersPerAp({
    required int connectionId,
    required RouterOsAdapter adapter,
    required List<ApDevicesTableData> devices,
  }) async {
    final Map<int, int> counts = {for (final d in devices) d.id: 0};
    final activeClients = <({String id, String? ip, String? mac})>[];
    final seenClientKeys = <String>{};

    // 1. Live Hotspot active users
    try {
      final hsActive = await adapter.getHotspotActive();
      for (final h in hsActive) {
        final user = (h['user']?.toString() ?? '').trim();
        final mac = (h['mac-address']?.toString() ?? '').trim().toUpperCase();
        final ip = (h['address']?.toString() ?? '').trim();
        final key = mac.isNotEmpty ? mac : (ip.isNotEmpty ? ip : user);
        if (key.isEmpty || !seenClientKeys.add(key)) continue;
        activeClients.add((id: key, ip: ip, mac: mac));
      }
    } catch (_) {}

    // 2. Supplement with active User Manager sessions if not already in Hotspot active
    try {
      final umActive = await adapter.getUserManagerSessions(activeOnly: true);
      for (final s in umActive) {
        final user = (s['user']?.toString() ?? '').trim();
        final mac =
            (s['calling-station-id']?.toString() ?? '').trim().toUpperCase();
        final ip = (s['user-ip']?.toString() ??
                s['user-address']?.toString() ??
                '')
            .trim();
        final key = mac.isNotEmpty ? mac : (ip.isNotEmpty ? ip : user);
        if (key.isEmpty || !seenClientKeys.add(key)) continue;
        activeClients.add((id: key, ip: ip, mac: mac));
      }
    } catch (_) {}

    if (devices.isEmpty || activeClients.isEmpty) {
      return (usersByApId: counts, totalActiveUsers: activeClients.length);
    }

    // 3. Build MAC -> router interface map from lightweight tables
    final Map<String, String> macToIface = {};
    try {
      final hsHosts = await adapter.executeSentence(
        withProplist(
            ['/ip/hotspot/host/print'], 'mac-address,bridge-port,server'),
        commandTimeout: const Duration(seconds: 8),
      );
      if (hsHosts.isSuccess) {
        for (final r in hsHosts.data) {
          final m = (r['mac-address'] ?? '').toUpperCase();
          final p = r['bridge-port'] ?? '';
          if (m.isNotEmpty && p.isNotEmpty) macToIface[m] = p;
        }
      }
    } catch (_) {}

    try {
      final bridgeHosts = await adapter.executeSentence(
        withProplist(['/interface/bridge/host/print'],
            'mac-address,on-interface,interface'),
        commandTimeout: const Duration(seconds: 8),
      );
      if (bridgeHosts.isSuccess) {
        for (final r in bridgeHosts.data) {
          final m = (r['mac-address'] ?? '').toUpperCase();
          final p = r['on-interface'] ?? r['interface'] ?? '';
          if (m.isNotEmpty && p.isNotEmpty) macToIface.putIfAbsent(m, () => p);
        }
      }
    } catch (_) {}

    try {
      final wireless = await adapter.executeSentence(
        withProplist(['/interface/wireless/registration-table/print'],
            'mac-address,interface'),
        commandTimeout: const Duration(seconds: 6),
      );
      if (wireless.isSuccess) {
        for (final r in wireless.data) {
          final m = (r['mac-address'] ?? '').toUpperCase();
          final p = r['interface'] ?? '';
          if (m.isNotEmpty && p.isNotEmpty) macToIface[m] = p;
        }
      }
    } catch (_) {}

    // 4. Saved MAC -> AP matches from local DB
    final Map<String, int> savedMacToApId = {};
    try {
      final matches = await (_db.select(_db.userApMatchesTable)
            ..where((t) => t.connectionId.equals(connectionId)))
          .get();
      for (final m in matches) {
        if (m.apId != null && counts.containsKey(m.apId)) {
          savedMacToApId[m.userMac.toUpperCase()] = m.apId!;
        }
      }
    } catch (_) {}

    // 5. Match each active client to its AP
    for (final client in activeClients) {
      int? matchedApId;
      final mac = client.mac ?? '';
      if (mac.isNotEmpty) {
        final iface = macToIface[mac];
        if (iface != null && iface.isNotEmpty) {
          final ifaceAps = devices
              .where((d) =>
                  (d.interfaceName ?? '').toLowerCase() == iface.toLowerCase())
              .toList();
          if (ifaceAps.isNotEmpty) {
            matchedApId = ifaceAps.first.id;
          }
        }
        matchedApId ??= savedMacToApId[mac];
      }

      if (matchedApId == null &&
          client.ip != null &&
          client.ip!.isNotEmpty) {
        final parts = client.ip!.split('.');
        if (parts.length == 4) {
          final prefix = '${parts[0]}.${parts[1]}.${parts[2]}';
          for (final d in devices) {
            final apParts = d.ip.split('.');
            if (apParts.length == 4 &&
                '${apParts[0]}.${apParts[1]}.${apParts[2]}' == prefix) {
              matchedApId = d.id;
              break;
            }
          }
        }
      }

      if (matchedApId != null && counts.containsKey(matchedApId)) {
        counts[matchedApId] = (counts[matchedApId] ?? 0) + 1;
      }
    }

    return (usersByApId: counts, totalActiveUsers: activeClients.length);
  }
}
