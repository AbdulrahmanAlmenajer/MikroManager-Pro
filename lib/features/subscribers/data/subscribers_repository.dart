import '../../../core/database/app_database.dart';
import '../../../core/network/routeros_adapter.dart';
import '../../../core/utils/audit_logger.dart';
import '../../../core/utils/mikrotik_date_parser.dart';

enum SubscriberType {
  hotspot,
  userMan,
  pppoe,
}

class SubscriberModel {
  final String id;
  final String username;
  final String? password;
  final String profile;
  final SubscriberType type;
  final bool isDisabled;
  final bool isActive;
  final String? ipAddress;
  final String? macAddress;
  final String? uptime;
  final int bytesIn;
  final int bytesOut;
  final String? limitUptime;
  final int limitBytesTotal;
  final String? comment;
  final DateTime? firstUsedAt;
  final DateTime? lastUsedAt;
  final int? apId;
  final String? apName;

  const SubscriberModel({
    required this.id,
    required this.username,
    this.password,
    required this.profile,
    required this.type,
    this.isDisabled = false,
    this.isActive = false,
    this.ipAddress,
    this.macAddress,
    this.uptime,
    this.bytesIn = 0,
    this.bytesOut = 0,
    this.limitUptime,
    this.limitBytesTotal = 0,
    this.comment,
    this.firstUsedAt,
    this.lastUsedAt,
    this.apId,
    this.apName,
  });

  int get totalBytes => bytesIn + bytesOut;

  bool get hasAnyUsage =>
      isActive ||
      totalBytes > 0 ||
      (uptime != null && uptime!.isNotEmpty && uptime != '0s') ||
      firstUsedAt != null;

  bool get isExpired {
    if (limitBytesTotal > 0 && (bytesIn + bytesOut) >= limitBytesTotal) {
      return true;
    }
    return false;
  }
}

class PppoeActiveSession {
  final String id;
  final String name;
  final String service;
  final String callerId; // Client MAC or phone
  final String address;
  final String uptime;

  const PppoeActiveSession({
    required this.id,
    required this.name,
    required this.service,
    required this.callerId,
    required this.address,
    required this.uptime,
  });

  factory PppoeActiveSession.fromMap(Map<String, dynamic> map) {
    return PppoeActiveSession(
      id: map['.id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      service: map['service']?.toString() ?? 'pppoe',
      callerId: map['caller-id']?.toString() ?? '-',
      address: map['address']?.toString() ?? '-',
      uptime: map['uptime']?.toString() ?? '-',
    );
  }
}

class CardDiagnosisResult {
  final String cardName;
  final bool exists;
  final SubscriberModel? subscriber;
  final List<String> rankedFailureReasons;
  final Map<String, dynamic> rawAttributes;
  final bool isCurrentlyActive;
  final String? activeIp;
  final String? activeMac;

  const CardDiagnosisResult({
    required this.cardName,
    required this.exists,
    this.subscriber,
    required this.rankedFailureReasons,
    this.rawAttributes = const {},
    this.isCurrentlyActive = false,
    this.activeIp,
    this.activeMac,
  });
}

class DailySessionBucket {
  final DateTime date; // normalized yyyy-MM-dd (00:00)
  final String cardName;
  final String cardType;
  final int downloadedBytes;
  final int uploadedBytes;
  final int uptimeSeconds;

  const DailySessionBucket({
    required this.date,
    required this.cardName,
    this.cardType = 'usermanager',
    required this.downloadedBytes,
    required this.uploadedBytes,
    required this.uptimeSeconds,
  });

  int get totalBytes => downloadedBytes + uploadedBytes;
}

class UserManSyncBundle {
  final List<SubscriberModel> subscribers;
  final List<DailySessionBucket> dailySessionBuckets;
  final int fetchedSessionsCount;
  final bool sessionsFallbackToActiveOnly;
  final String? sessionErrorMessage;

  const UserManSyncBundle({
    required this.subscribers,
    this.dailySessionBuckets = const [],
    this.fetchedSessionsCount = 0,
    this.sessionsFallbackToActiveOnly = false,
    this.sessionErrorMessage,
  });
}

class SubscribersRepository {
  final AuditLogger _auditLogger;

  SubscribersRepository(this._auditLogger);

  /// Fetch Hotspot users and match with active sessions
  Future<List<SubscriberModel>> getHotspotSubscribers(
    RouterOsAdapter adapter, {
    List<ApDevicesTableData> knownAps = const [],
    Map<String, String> macToInterface = const {},
    Map<String, ApDevicesTableData> cachedMacToAp = const {},
  }) async {
    final usersRes = await adapter.getHotspotUsers();
    final activeRes = await adapter.getHotspotActive();

    final activeMap = <String, Map<String, dynamic>>{};
    for (final a in activeRes) {
      final user = a['user']?.toString() ?? '';
      if (user.isNotEmpty) {
        activeMap[user] = a;
      }
    }

    return usersRes.map((u) {
      final name = u['name']?.toString() ?? '';
      final active = activeMap[name];
      final bIn = int.tryParse(u['bytes-in']?.toString() ?? '0') ?? 0;
      final bOut = int.tryParse(u['bytes-out']?.toString() ?? '0') ?? 0;
      final limitBytes =
          int.tryParse(u['limit-bytes-total']?.toString() ?? '0') ?? 0;
      final ip = active?['address']?.toString() ?? u['address']?.toString();
      final mac = active?['mac-address']?.toString() ?? u['mac-address']?.toString();
      final comment = u['comment']?.toString();
      final apMatch = _resolveApForClient(
        ip: ip,
        mac: mac,
        comment: comment,
        knownAps: knownAps,
        macToInterface: macToInterface,
        cachedMacToAp: cachedMacToAp,
      );

      final activeServer = active?['server']?.toString().trim();
      final resolvedApName = (apMatch?.name.isNotEmpty == true)
          ? apMatch!.name
          : (activeServer != null && activeServer.isNotEmpty
              ? activeServer
              : null);

      return SubscriberModel(
        id: u['.id']?.toString() ?? '',
        username: name,
        password: u['password']?.toString(),
        profile: u['profile']?.toString() ?? 'default',
        type: SubscriberType.hotspot,
        isDisabled: u['disabled']?.toString() == 'true' ||
            u['disabled']?.toString() == 'yes',
        isActive: active != null,
        ipAddress: ip,
        macAddress: mac,
        uptime: active?['uptime']?.toString() ?? u['uptime']?.toString(),
        bytesIn: bIn,
        bytesOut: bOut,
        limitUptime: u['limit-uptime']?.toString(),
        limitBytesTotal: limitBytes,
        comment: comment,
        apId: apMatch?.id,
        apName: resolvedApName,
      );
    }).toList();
  }

  /// Lightweight fetch of MAC->Interface mappings (bridge hosts, ARP, wireless)
  /// Safe even for read-restricted accounts (errors silently fall back to empty maps).
  Future<({Map<String, String> macToInterface, Map<String, String> ipToMac})>
      fetchNetworkTopologyMaps(RouterOsAdapter adapter) async {
    final Map<String, String> macToInterface = {};
    final Map<String, String> ipToMac = {};

    // 1. Hotspot hosts often preserve bridge-port & mac-address
    try {
      final hsHosts = await adapter.executeSentence(
        withProplist(['/ip/hotspot/host/print'], 'mac-address,address,to-address,bridge-port,server'),
        commandTimeout: const Duration(seconds: 10),
      );
      if (hsHosts.isSuccess) {
        for (final h in hsHosts.data) {
          final mac = (h['mac-address'] ?? '').toUpperCase();
          final ip = h['to-address'] ?? h['address'] ?? '';
          final port = h['bridge-port'] ?? '';
          final server = h['server'] ?? '';
          final effectiveVlan = server.isNotEmpty ? server : port;
          if (mac.isNotEmpty) {
            if (effectiveVlan.isNotEmpty) macToInterface[mac] = effectiveVlan;
            if (ip.isNotEmpty) ipToMac[ip] = mac;
          }
        }
      }
    } catch (_) {}

    // 2. Bridge host table (mac -> on-interface)
    try {
      final bridgeHosts = await adapter.executeSentence(
        withProplist(['/interface/bridge/host/print'], 'mac-address,on-interface,interface'),
        commandTimeout: const Duration(seconds: 10),
      );
      if (bridgeHosts.isSuccess) {
        for (final row in bridgeHosts.data) {
          final mac = (row['mac-address'] ?? '').toUpperCase();
          final iface = row['on-interface'] ?? row['interface'] ?? '';
          if (mac.isNotEmpty && iface.isNotEmpty) {
            macToInterface.putIfAbsent(mac, () => iface);
          }
        }
      }
    } catch (_) {}

    // 3. ARP table (ip -> mac & interface)
    try {
      final arp = await adapter.executeSentence(
        withProplist(['/ip/arp/print'], 'address,mac-address,interface'),
        commandTimeout: const Duration(seconds: 8),
      );
      if (arp.isSuccess) {
        for (final row in arp.data) {
          final mac = (row['mac-address'] ?? '').toUpperCase();
          final ip = row['address'] ?? '';
          final iface = row['interface'] ?? '';
          if (mac.isNotEmpty) {
            if (ip.isNotEmpty) ipToMac.putIfAbsent(ip, () => mac);
            if (iface.isNotEmpty) macToInterface.putIfAbsent(mac, () => iface);
          }
        }
      }
    } catch (_) {}

    // 4. Local wireless registration table
    try {
      final reg = await adapter.executeSentence(
        withProplist(['/interface/wireless/registration-table/print'], 'mac-address,interface'),
        commandTimeout: const Duration(seconds: 6),
      );
      if (reg.isSuccess) {
        for (final row in reg.data) {
          final mac = (row['mac-address'] ?? '').toUpperCase();
          final iface = row['interface'] ?? '';
          if (mac.isNotEmpty && iface.isNotEmpty) {
            macToInterface[mac] = iface;
          }
        }
      }
    } catch (_) {}

    return (macToInterface: macToInterface, ipToMac: ipToMac);
  }

  /// Fetch User Manager users and aggregate ALL historical & active sessions
  /// so bytes used, exact session dates, MACs, IPs, and broadcast APs are accurate.
  Future<List<SubscriberModel>> getUserManSubscribers(
    RouterOsAdapter adapter, {
    List<ApDevicesTableData> knownAps = const [],
    Map<String, String> macToInterface = const {},
    Map<String, String> ipToMac = const {},
    Map<String, ApDevicesTableData> cachedMacToAp = const {},
    List<Map<String, dynamic>>? preloadedUsers,
    List<Map<String, dynamic>>? preloadedSessions,
  }) async {
    final bundle = await getUserManSubscribersWithSessions(
      adapter,
      knownAps: knownAps,
      macToInterface: macToInterface,
      ipToMac: ipToMac,
      cachedMacToAp: cachedMacToAp,
      preloadedUsers: preloadedUsers,
      preloadedSessions: preloadedSessions,
    );
    return bundle.subscribers;
  }

  /// Full User Manager sync returning both subscriber records and exact per-day
  /// session byte buckets (used to calculate real daily/yesterday/weekly/monthly GB).
  Future<UserManSyncBundle> getUserManSubscribersWithSessions(
    RouterOsAdapter adapter, {
    List<ApDevicesTableData> knownAps = const [],
    Map<String, String> macToInterface = const {},
    Map<String, String> ipToMac = const {},
    Map<String, ApDevicesTableData> cachedMacToAp = const {},
    List<Map<String, dynamic>>? preloadedUsers,
    List<Map<String, dynamic>>? preloadedSessions,
    bool fastSyncOnlyActiveSessions = false,
  }) async {
    final usersRes = preloadedUsers ?? await adapter.getUserManagerUsers();
    List<Map<String, dynamic>> sessionsRes = const [];
    bool sessionsFallbackToActiveOnly = false;
    String? sessionErrorMessage;
    try {
      if (fastSyncOnlyActiveSessions) {
        sessionsFallbackToActiveOnly = true;
        sessionsRes = preloadedSessions ??
            await adapter.getUserManagerSessions(activeOnly: true);
      } else {
        // Fetch full session table with lean proplist so Today, Yesterday,
        // Weekly, Monthly, and Yearly dates & GB totals are real. Fall back to activeOnly
        // ONLY if the router rejects or times out on the full table.
        sessionsRes = preloadedSessions ??
            await adapter.getUserManagerSessions(activeOnly: false);
      }
    } catch (e) {
      sessionsFallbackToActiveOnly = true;
      sessionErrorMessage = e.toString();
      // If the router session table is huge (e.g., 60,000+ rows on RouterOS v6),
      // even `?active=yes` linearly scans the entire table and times out; skip it
      // and rely on `/ip/hotspot/active/print` right below (< 0.1s).
      final isHugeTable = sessionErrorMessage.contains('سجل الجلسات ضخم');
      if (!isHugeTable) {
        try {
          sessionsRes = await adapter.getUserManagerSessions(activeOnly: true);
        } catch (e2) {
          sessionErrorMessage = '${e.toString()} | ${e2.toString()}';
          sessionsRes = const [];
        }
      }
    }

    // Active Hotspot map supplements real-time IP/MAC for UM RADIUS hotspot sessions
    final Map<String, Map<String, dynamic>> hotspotActiveMap = {};
    try {
      final hsActive = await adapter.getHotspotActive();
      for (final h in hsActive) {
        final uname = (h['user']?.toString() ?? '').trim();
        if (uname.isNotEmpty) hotspotActiveMap[uname] = h;
      }
    } catch (_) {}

    // Aggregate all sessions (active + historical) per username AND per-day buckets
    final Map<String, _UmSessionAggregate> sessionAggMap = {};
    final Map<String, _DailyBucketMut> dailyBucketsMap = {};
    for (final s in sessionsRes) {
      final uname =
          (s['user']?.toString() ?? s['username']?.toString() ?? '').trim();
      if (uname.isEmpty) continue;

      final agg = sessionAggMap.putIfAbsent(uname, () => _UmSessionAggregate());
      final dl = int.tryParse(s['download']?.toString() ?? '0') ?? 0;
      final ul = int.tryParse(s['upload']?.toString() ?? '0') ?? 0;
      agg.totalDownload += dl;
      agg.totalUpload += ul;
      agg.sessionCount++;

      final isActiveSession =
          s['active']?.toString() == 'true' || s['active']?.toString() == 'yes';
      if (isActiveSession) {
        agg.isActive = true;
      }

      final startDt = MikrotikDateParser.parseDateTime(
        s['from-time']?.toString() ??
            s['started']?.toString() ??
            s['start-time']?.toString(),
      );
      final endDt = MikrotikDateParser.parseDateTime(
        s['till-time']?.toString() ??
            s['ended']?.toString() ??
            s['end-time']?.toString(),
      );

      if (startDt != null) {
        if (agg.firstStarted == null || startDt.isBefore(agg.firstStarted!)) {
          agg.firstStarted = startDt;
        }
        if (agg.lastSeen == null || startDt.isAfter(agg.lastSeen!)) {
          agg.lastSeen = startDt;
        }
      }
      if (endDt != null) {
        if (agg.lastSeen == null || endDt.isAfter(agg.lastSeen!)) {
          agg.lastSeen = endDt;
        }
      }

      final uptimeStr = s['uptime']?.toString() ?? '';
      final sessionUptimeSec = MikrotikDateParser.parseUptimeSeconds(uptimeStr);
      if (uptimeStr.isNotEmpty) {
        agg.totalUptimeSeconds += sessionUptimeSec;
        agg.latestUptime = uptimeStr;
      }

      // Attribute this session's exact download/upload to its calendar day
      final sessionDayRef = endDt ?? startDt ?? (isActiveSession ? DateTime.now() : null);
      if (sessionDayRef != null && (dl > 0 || ul > 0 || sessionUptimeSec > 0)) {
        final dayOnly =
            DateTime(sessionDayRef.year, sessionDayRef.month, sessionDayRef.day);
        final key = '${dayOnly.millisecondsSinceEpoch}|$uname';
        final bucket = dailyBucketsMap.putIfAbsent(
          key,
          () => _DailyBucketMut(date: dayOnly, cardName: uname),
        );
        bucket.downloadedBytes += dl;
        bucket.uploadedBytes += ul;
        bucket.uptimeSeconds += sessionUptimeSec;
      }

      final sMac = (s['calling-station-id']?.toString() ?? '').trim();
      final sIp = (s['user-ip']?.toString() ??
              s['user-address']?.toString() ??
              s['host-ip']?.toString() ??
              '')
          .trim();
      final sNasPort = (s['nas-port-id']?.toString() ??
              s['server']?.toString() ??
              '')
          .trim();
      if (sMac.isNotEmpty) agg.latestMac = sMac;
      if (sIp.isNotEmpty && sIp != '0.0.0.0') agg.latestIp = sIp;
      if (sNasPort.isNotEmpty) agg.latestNasPortId = sNasPort;
    }

    // For v7, /user-manager/user/print doesn't always carry active-profile on user record
    final Map<String, String> v7UserProfileMap = {};
    if (adapter.isV7 && adapter is RouterOsBinaryAdapter) {
      try {
        final ups = await adapter.umV7.getUserProfiles();
        for (final up in ups) {
          final uname = up['user']?.toString() ?? '';
          final prof = up['profile']?.toString() ?? '';
          if (uname.isNotEmpty && prof.isNotEmpty) {
            v7UserProfileMap[uname] = prof;
          }
        }
      } catch (_) {}
    }

    final now = DateTime.now();
    final subscribers = usersRes.map((u) {
      final name =
          (u['username']?.toString() ?? u['name']?.toString() ?? '').trim();
      final agg = sessionAggMap[name];
      final hsActive = hotspotActiveMap[name];

      final userDl = int.tryParse(u['download-used']?.toString() ?? '0') ?? 0;
      final userUl = int.tryParse(u['upload-used']?.toString() ?? '0') ?? 0;
      final sessionDl = agg?.totalDownload ?? 0;
      final sessionUl = agg?.totalUpload ?? 0;

      // Prefer whichever byte count is fuller (v6 stores cumulative on user; v7 stores on sessions)
      final effectiveIn = userDl > sessionDl ? userDl : sessionDl;
      final effectiveOut = userUl > sessionUl ? userUl : sessionUl;

      final userUptime = u['uptime-used']?.toString();
      final effectiveUptime = (userUptime != null &&
              userUptime.isNotEmpty &&
              userUptime != '0s')
          ? userUptime
          : (agg?.formattedTotalUptime ?? hsActive?['uptime']?.toString());

      final effectiveIp = hsActive?['address']?.toString() ?? agg?.latestIp;
      var effectiveMac = hsActive?['mac-address']?.toString() ??
          agg?.latestMac ??
          u['caller-id']?.toString();
      if ((effectiveMac == null || effectiveMac.isEmpty) &&
          effectiveIp != null &&
          ipToMac.containsKey(effectiveIp)) {
        effectiveMac = ipToMac[effectiveIp];
      }

      final profile = u['actual-profile']?.toString() ??
          v7UserProfileMap[name] ??
          u['profile']?.toString() ??
          u['group']?.toString() ??
          'default';
      final comment = u['comment']?.toString();

      final apMatch = _resolveApForClient(
        ip: effectiveIp,
        mac: effectiveMac,
        comment: comment,
        knownAps: knownAps,
        macToInterface: macToInterface,
        cachedMacToAp: cachedMacToAp,
      );

      final isActive = (agg?.isActive ?? false) || (hsActive != null);
      final userLastSeen =
          MikrotikDateParser.parseDateTime(u['last-seen']?.toString());
      final effectiveLastUsed = agg?.lastSeen ?? userLastSeen;
      // Resolve first-use timestamp from RouterOS evidence in strict priority:
      // 1) Earliest session `from-time` / `started`
      // 2) RouterOS v6 `last-seen` (minus uptime)
      // 3) Currently active online card (`now - uptime`)
      DateTime? effectiveFirstUsed = agg?.firstStarted;
      if (effectiveFirstUsed == null && userLastSeen != null) {
        final upSec = MikrotikDateParser.parseUptimeSeconds(effectiveUptime);
        effectiveFirstUsed = upSec > 0
            ? userLastSeen.subtract(Duration(seconds: upSec))
            : userLastSeen;
      } else if (effectiveFirstUsed == null && isActive) {
        final upSec = MikrotikDateParser.parseUptimeSeconds(effectiveUptime);
        effectiveFirstUsed =
            upSec > 0 ? now.subtract(Duration(seconds: upSec)) : now;
      }

      final activeServer = (hsActive?['server']?.toString().trim() ?? '');
      final resolvedVlanOrAp = (apMatch?.name.isNotEmpty == true)
          ? apMatch!.name
          : (activeServer.isNotEmpty
              ? activeServer
              : (agg?.latestNasPortId?.isNotEmpty == true
                  ? agg!.latestNasPortId
                  : null));

      return SubscriberModel(
        id: u['.id']?.toString() ?? '',
        username: name,
        password: u['password']?.toString(),
        profile: profile,
        type: SubscriberType.userMan,
        isDisabled: u['disabled']?.toString() == 'true' ||
            u['disabled']?.toString() == 'yes',
        isActive: isActive,
        ipAddress: effectiveIp,
        macAddress: effectiveMac,
        uptime: effectiveUptime,
        bytesIn: effectiveIn,
        bytesOut: effectiveOut,
        limitUptime: hsActive?['session-time-left']?.toString() ??
            u['actual-profile-left']?.toString() ??
            u['limit-uptime']?.toString(),
        comment: comment,
        firstUsedAt: effectiveFirstUsed,
        lastUsedAt: effectiveLastUsed,
        apId: apMatch?.id,
        apName: resolvedVlanOrAp,
      );
    }).toList();

    final dailyBuckets = dailyBucketsMap.values
        .map((b) => DailySessionBucket(
              date: b.date,
              cardName: b.cardName,
              downloadedBytes: b.downloadedBytes,
              uploadedBytes: b.uploadedBytes,
              uptimeSeconds: b.uptimeSeconds,
            ))
        .toList();

    return UserManSyncBundle(
      subscribers: subscribers,
      dailySessionBuckets: dailyBuckets,
      fetchedSessionsCount: sessionsRes.length,
      sessionsFallbackToActiveOnly: sessionsFallbackToActiveOnly,
      sessionErrorMessage: sessionErrorMessage,
    );
  }

  ApDevicesTableData? _resolveApForClient({
    required String? ip,
    required String? mac,
    required String? comment,
    required List<ApDevicesTableData> knownAps,
    required Map<String, String> macToInterface,
    required Map<String, ApDevicesTableData> cachedMacToAp,
  }) {
    if (knownAps.isEmpty && cachedMacToAp.isEmpty) return null;

    // 1. Direct comment correlation
    final cLower = comment?.toLowerCase() ?? '';
    if (cLower.isNotEmpty) {
      for (final ap in knownAps) {
        if (cLower.contains(ap.name.toLowerCase()) ||
            (ap.ip.isNotEmpty && cLower.contains(ap.ip))) {
          return ap;
        }
      }
    }

    // 2. MAC -> Router interface correlation
    final macUpper = (mac ?? '').toUpperCase();
    if (macUpper.isNotEmpty) {
      final iface = macToInterface[macUpper];
      if (iface != null && iface.isNotEmpty) {
        final ifaceMatches = knownAps
            .where((a) => (a.interfaceName ?? '').toLowerCase() == iface.toLowerCase())
            .toList();
        if (ifaceMatches.length == 1) {
          return ifaceMatches.first;
        }
      }
      // 3. Cached MAC->AP match
      if (cachedMacToAp.containsKey(macUpper)) {
        return cachedMacToAp[macUpper];
      }
    }

    // 4. Subnet (/24) IP correlation
    if (ip != null && ip.isNotEmpty) {
      final ipParts = ip.split('.');
      if (ipParts.length == 4) {
        final prefix = '${ipParts[0]}.${ipParts[1]}.${ipParts[2]}';
        for (final ap in knownAps) {
          final apParts = ap.ip.split('.');
          if (apParts.length == 4 &&
              '${apParts[0]}.${apParts[1]}.${apParts[2]}' == prefix) {
            return ap;
          }
        }
      }
    }

    return null;
  }

  /// Fetch PPPoE secrets and active sessions
  Future<List<SubscriberModel>> getPppoeSubscribers(
      RouterOsAdapter adapter) async {
    final secrets = await adapter.executeSentence(['/ppp/secret/print']);
    final active = await adapter.executeSentence(['/ppp/active/print']);

    final activeMap = <String, Map<String, dynamic>>{};
    if (active.isSuccess) {
      for (final a in active.data) {
        final name = a['name']?.toString() ?? '';
        if (name.isNotEmpty) activeMap[name] = a;
      }
    }

    if (!secrets.isSuccess) return [];

    return secrets.data.map((s) {
      final name = s['name']?.toString() ?? '';
      final currentActive = activeMap[name];

      return SubscriberModel(
        id: s['.id']?.toString() ?? '',
        username: name,
        password: s['password']?.toString(),
        profile: s['profile']?.toString() ?? 'default',
        type: SubscriberType.pppoe,
        isDisabled: s['disabled']?.toString() == 'true' ||
            s['disabled']?.toString() == 'yes',
        isActive: currentActive != null,
        ipAddress: currentActive?['address']?.toString() ??
            s['remote-address']?.toString(),
        macAddress: currentActive?['caller-id']?.toString(),
        uptime: currentActive?['uptime']?.toString(),
        comment: s['comment']?.toString(),
      );
    }).toList();
  }

  /// Kick PPPoE active session
  Future<bool> kickPppoeActive(RouterOsAdapter adapter, String username) async {
    final active =
        await adapter.executeSentence(['/ppp/active/print', '?name=$username']);
    if (active.isSuccess && active.data.isNotEmpty) {
      final id = active.data.first['.id'];
      if (id != null) {
        final res =
            await adapter.executeSentence(['/ppp/active/remove', '=.id=$id']);
        if (res.isSuccess) {
          await _auditLogger.log(
            action: 'kick',
            entityType: 'pppoe_active',
            entityId: username,
            description: 'قطع اتصال PPPoE للمشترك: $username',
          );
          return true;
        }
      }
    }
    return false;
  }

  /// Kick Hotspot active user
  Future<bool> kickHotspotActive(
      RouterOsAdapter adapter, String username) async {
    final active = await adapter
        .executeSentence(['/ip/hotspot/active/print', '?user=$username']);
    if (active.isSuccess && active.data.isNotEmpty) {
      final id = active.data.first['.id'];
      if (id != null) {
        final res = await adapter.kickHotspotActive(id);
        if (res) {
          await _auditLogger.log(
            action: 'kick',
            entityType: 'hotspot_active',
            entityId: username,
            description: 'قطع اتصال الهوتسبوت للمشترك: $username',
          );
          return true;
        }
      }
    }
    return false;
  }

  /// Toggle subscriber disabled state
  Future<bool> toggleSubscriberStatus(
      RouterOsAdapter adapter, SubscriberModel sub, bool enable) async {
    String cmd = '/ip/hotspot/user/set';
    if (sub.type == SubscriberType.userMan) {
      cmd = adapter.isV7
          ? '/user-manager/user/set'
          : '/tool/user-manager/user/set';
    } else if (sub.type == SubscriberType.pppoe) {
      cmd = '/ppp/secret/set';
    }

    final res = await adapter.executeSentence(
        [cmd, '=.id=${sub.id}', '=disabled=${enable ? 'no' : 'yes'}']);
    if (res.isSuccess) {
      await _auditLogger.log(
        action: enable ? 'enable_user' : 'disable_user',
        entityType: sub.type.name,
        entityId: sub.username,
        description: '${enable ? 'تفعيل' : 'تعطيل'} المشترك: ${sub.username}',
      );
      return true;
    }
    return false;
  }

  /// Reset MAC binding for a hotspot card
  Future<bool> resetMacBinding(RouterOsAdapter adapter, String username) async {
    final userRes = await adapter
        .executeSentence(['/ip/hotspot/user/print', '?name=$username']);
    if (userRes.isSuccess && userRes.data.isNotEmpty) {
      final id = userRes.data.first['.id'];
      if (id != null) {
        final res = await adapter.executeSentence([
          '/ip/hotspot/user/set',
          '=.id=$id',
          '=mac-address=',
        ]);
        if (res.isSuccess) {
          await _auditLogger.log(
            action: 'reset_mac',
            entityType: 'hotspot_user',
            entityId: username,
            description: 'فك ربط عنوان MAC للمشترك: $username',
          );
          return true;
        }
      }
    }
    return false;
  }

  /// Detailed diagnosis of card login failures
  Future<CardDiagnosisResult> diagnoseCard(
      RouterOsAdapter adapter, String cardName) async {
    final trimmed = cardName.trim();
    final List<String> reasons = [];

    // 1. Search in Hotspot users
    final isSerial = trimmed.toUpperCase().startsWith('SN-') ||
        trimmed.toUpperCase().startsWith('SN:');
    final queryParam = isSerial ? '?comment=*$trimmed*' : '?name=$trimmed';

    var res = await adapter
        .executeSentence(['/ip/hotspot/user/print', queryParam]);

    if (!res.isSuccess || res.data.isEmpty) {
      // Check User Manager
      final umPath = adapter.isV7
          ? '/user-manager/user/print'
          : '/tool/user-manager/user/print';
      final umRes = await adapter.executeSentence([umPath, queryParam]);

      if (!umRes.isSuccess || umRes.data.isEmpty) {
        return CardDiagnosisResult(
          cardName: trimmed,
          exists: false,
          rankedFailureReasons: [
            'الكرت غير موجود في قاعدة بيانات الراوتر (تحقق من الاسم أو أحرف الكرت).',
          ],
        );
      }
      res = umRes;
    }

    final data = res.data.first;
    final isDisabled = data['disabled'] == 'true';
    final limitUptime = data['limit-uptime']?.toString();
    final uptime = data['uptime']?.toString();
    final limitBytes =
        int.tryParse(data['limit-bytes-total']?.toString() ?? '0') ?? 0;
    final bIn = int.tryParse(data['bytes-in']?.toString() ?? '0') ?? 0;
    final bOut = int.tryParse(data['bytes-out']?.toString() ?? '0') ?? 0;
    final totalUsed = bIn + bOut;
    final boundMac = data['mac-address']?.toString() ?? '';
    final profile = data['profile']?.toString() ?? 'default';

    // 2. Check active session
    final activeRes = await adapter
        .executeSentence(['/ip/hotspot/active/print', '?user=$trimmed']);
    final isActive = activeRes.isSuccess && activeRes.data.isNotEmpty;
    final activeIp = isActive ? activeRes.data.first['address'] : null;
    final activeMac = isActive ? activeRes.data.first['mac-address'] : null;

    // Check Ranked Reasons:
    if (isDisabled) {
      reasons
          .add('الكرت معطل حالياً (Disabled). اضغط زر التفعيل لإعادة تشغيله.');
    }

    if (limitBytes > 0 && totalUsed >= limitBytes) {
      reasons.add(
          'استُهلك رصيد البيانات بالكامل (${_formatBytes(totalUsed)} من أصل ${_formatBytes(limitBytes)}).');
    }

    if (limitUptime != null && uptime != null && limitUptime.isNotEmpty) {
      if (uptime == limitUptime) {
        reasons.add(
            'انتهت المدة الزمنية المحددة للكرت بالكامل (Uptime limit reached: $limitUptime).');
      }
    }

    if (boundMac.isNotEmpty && boundMac != '00:00:00:00:00:00') {
      reasons.add(
          'الكرت مقيّد بعنوان MAC محدد ($boundMac). إذا حاول جهاز آخر الدخول سيتم رفضه (اضغط فك الربط).');
    }

    if (isActive) {
      reasons.add(
          'الكرت متصل حالياً بالفعل من جهاز آخر ($activeIp / $activeMac). إذا كانت الجلسات المشتركة 1 فلن يستطيع جهاز ثانٍ الدخول.');
    }

    if (reasons.isEmpty) {
      reasons.add(
          'الكرت سليم ومفعل داخل الراوتر. تأكد من إدخال كلمة المرور بدقة أو اتصال الجهاز بالشبكة الصحيحة.');
    }

    return CardDiagnosisResult(
      cardName: trimmed,
      exists: true,
      rankedFailureReasons: reasons,
      rawAttributes: data,
      isCurrentlyActive: isActive,
      activeIp: activeIp,
      activeMac: activeMac,
      subscriber: SubscriberModel(
        id: data['.id']?.toString() ?? '',
        username: trimmed,
        profile: profile,
        type: SubscriberType.hotspot,
        isDisabled: isDisabled,
        isActive: isActive,
        macAddress: boundMac.isNotEmpty ? boundMac : activeMac,
        ipAddress: activeIp,
        uptime: uptime,
        bytesIn: bIn,
        bytesOut: bOut,
        limitUptime: limitUptime,
        limitBytesTotal: limitBytes,
      ),
    );
  }

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    final mb = bytes / (1024 * 1024);
    if (mb >= 1024) {
      return '${(mb / 1024).toStringAsFixed(2)} GB';
    }
    return '${mb.toStringAsFixed(1)} MB';
  }
}

class _UmSessionAggregate {
  int totalDownload = 0;
  int totalUpload = 0;
  int sessionCount = 0;
  bool isActive = false;
  DateTime? firstStarted;
  DateTime? lastSeen;
  String? latestMac;
  String? latestIp;
  String? latestNasPortId;
  String? latestUptime;
  int totalUptimeSeconds = 0;

  String? get formattedTotalUptime {
    if (totalUptimeSeconds <= 0) return latestUptime;
    final h = totalUptimeSeconds ~/ 3600;
    final m = (totalUptimeSeconds % 3600) ~/ 60;
    final s = totalUptimeSeconds % 60;
    if (h > 0) return '${h}h${m}m';
    if (m > 0) return '${m}m${s}s';
    return '${s}s';
  }
}

class _DailyBucketMut {
  final DateTime date;
  final String cardName;
  int downloadedBytes = 0;
  int uploadedBytes = 0;
  int uptimeSeconds = 0;

  _DailyBucketMut({required this.date, required this.cardName});
}
