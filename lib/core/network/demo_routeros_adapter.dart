import 'routeros_adapter.dart';
import 'routeros_socket_client.dart';

/// In-memory RouterOS v7 Simulator for interactive UI/UX preview & browser testing.
class DemoRouterOsAdapter implements RouterOsAdapter {
  bool _connected = true;

  final List<Map<String, String>> _interfaces = [
    {
      '.id': '*1',
      'name': 'ether1-WAN',
      'type': 'ether',
      'running': 'true',
      'disabled': 'false',
      'mtu': '1500',
      'mac-address': '48:A9:8A:11:22:01',
      'rx-byte': '98450120400',
      'tx-byte': '18240500100',
      'comment': 'خط الإنترنت الرئيسي Fiber',
    },
    {
      '.id': '*2',
      'name': 'bridge-Hotspot',
      'type': 'bridge',
      'running': 'true',
      'disabled': 'false',
      'mtu': '1500',
      'mac-address': '48:A9:8A:11:22:02',
      'rx-byte': '74210300000',
      'tx-byte': '14120400000',
      'comment': 'شبكة المشتركين المحلية',
    },
    {
      '.id': '*3',
      'name': 'sfp-plus1-SectorNorth',
      'type': 'ether',
      'running': 'true',
      'disabled': 'false',
      'mtu': '1500',
      'mac-address': '48:A9:8A:11:22:03',
      'rx-byte': '42100800000',
      'tx-byte': '8520100000',
      'comment': 'برج القطاع الشمالي',
    },
    {
      '.id': '*4',
      'name': 'wlan1-Lobby',
      'type': 'wlan',
      'running': 'true',
      'disabled': 'false',
      'mtu': '1500',
      'mac-address': '48:A9:8A:11:22:04',
      'rx-byte': '12900400000',
      'tx-byte': '2410200000',
      'comment': 'بث الصالة الرئيسية',
    },
    {
      '.id': '*5',
      'name': 'ether5-BackupISP',
      'type': 'ether',
      'running': 'false',
      'disabled': 'true',
      'mtu': '1500',
      'mac-address': '48:A9:8A:11:22:05',
      'rx-byte': '540000000',
      'tx-byte': '110000000',
      'comment': 'خط احتياطي',
    },
  ];

  final List<Map<String, String>> _hotspotProfiles = [
    {
      '.id': '*HP1',
      'name': '1Hour-200',
      'shared-users': '1',
      'rate-limit': '4M/4M',
    },
    {
      '.id': '*HP2',
      'name': 'Daily-500',
      'shared-users': '1',
      'rate-limit': '6M/6M',
    },
    {
      '.id': '*HP3',
      'name': 'Weekly-1500',
      'shared-users': '1',
      'rate-limit': '8M/8M',
    },
  ];

  final List<Map<String, String>> _hotspotUsers = [
    {
      '.id': '*HU1',
      'name': '77100201',
      'password': '201',
      'profile': 'Daily-500',
      'uptime': '2h15m10s',
      'bytes-in': '145000000',
      'bytes-out': '920000000',
      'limit-uptime': '1d',
      'limit-bytes-total': '5368709120',
      'comment': 'Sector-North-LiteAP',
      'disabled': 'false',
    },
    {
      '.id': '*HU2',
      'name': '77100202',
      'password': '202',
      'profile': '1Hour-200',
      'uptime': '42m18s',
      'bytes-in': '52000000',
      'bytes-out': '380000000',
      'limit-uptime': '1h',
      'limit-bytes-total': '1073741824',
      'comment': 'Lobby-cAP-ax',
      'disabled': 'false',
    },
    {
      '.id': '*HU3',
      'name': '77100203',
      'password': '203',
      'profile': 'Weekly-1500',
      'uptime': '0s',
      'bytes-in': '0',
      'bytes-out': '0',
      'limit-uptime': '7d',
      'limit-bytes-total': '16106127360',
      'comment': 'دفعة تجريبية',
      'disabled': 'false',
    },
    {
      '.id': '*HU4',
      'name': '77100204',
      'password': '204',
      'profile': 'Daily-500',
      'uptime': '1d',
      'bytes-in': '220000000',
      'bytes-out': '2100000000',
      'limit-uptime': '1d',
      'limit-bytes-total': '2147483648',
      'comment': 'كرت منتهي الصلاحية',
      'disabled': 'true',
    },
  ];

  final List<Map<String, String>> _hotspotActive = [
    {
      '.id': '*HA1',
      'user': '77100201',
      'server': 'vlan10-north',
      'address': '192.168.88.21',
      'mac-address': 'A4:83:E7:44:12:01',
      'uptime': '1h12m05s',
      'bytes-in': '85000000',
      'bytes-out': '640000000',
      'session-time-left': '21h44m50s',
    },
    {
      '.id': '*HA2',
      'user': '77100202',
      'server': 'vlan20-lobby',
      'address': '192.168.88.34',
      'mac-address': 'B8:27:EB:91:33:02',
      'uptime': '42m18s',
      'bytes-in': '52000000',
      'bytes-out': '380000000',
      'session-time-left': '17m42s',
    },
    {
      '.id': '*HA3',
      'user': '550101',
      'server': 'vlan10-north',
      'address': '192.168.88.45',
      'mac-address': 'C0:25:E9:77:55:03',
      'uptime': '3h05m40s',
      'bytes-in': '210000000',
      'bytes-out': '1580000000',
      'session-time-left': '26d20h',
    },
    {
      '.id': '*HA4',
      'user': '550102',
      'server': 'vlan20-lobby',
      'address': '192.168.89.18',
      'mac-address': 'D4:6E:0E:19:88:04',
      'uptime': '54m12s',
      'bytes-in': '64000000',
      'bytes-out': '510000000',
      'session-time-left': '6d23h',
    },
  ];

  final List<Map<String, String>> _ipBindings = [
    {
      '.id': '*IB1',
      'mac-address': '00:11:32:AA:BB:01',
      'address': '192.168.88.10',
      'to-address': '192.168.88.10',
      'type': 'bypassed',
      'comment': 'سيرفر الكاش والطابعة الشبكية',
      'disabled': 'false',
    },
    {
      '.id': '*IB2',
      'mac-address': 'DE:AD:BE:EF:00:99',
      'address': '192.168.88.199',
      'to-address': '192.168.88.199',
      'type': 'blocked',
      'comment': 'جهاز محظور لمحاولة تخمين الكروت',
      'disabled': 'false',
    },
  ];

  final List<Map<String, String>> _umProfiles = [
    {
      '.id': '*UP1',
      'name': 'UM-2GB-300',
      'name-for-users': 'باقة 2 جيجا - 300 ريال',
      'price': '300',
      'validity': '3d',
      'starts-when': 'first-auth',
      'override-shared-users': '1',
    },
    {
      '.id': '*UP2',
      'name': 'UM-5GB-500',
      'name-for-users': 'باقة 5 جيجا - 500 ريال',
      'price': '500',
      'validity': '7d',
      'starts-when': 'first-auth',
      'override-shared-users': '1',
    },
    {
      '.id': '*UP3',
      'name': 'UM-15GB-1000',
      'name-for-users': 'باقة 15 جيجا - 1000 ريال',
      'price': '1000',
      'validity': '15d',
      'starts-when': 'first-auth',
      'override-shared-users': '1',
    },
    {
      '.id': '*UP4',
      'name': 'UM-Monthly-3000',
      'name-for-users': 'باقة شهرية 50 جيجا',
      'price': '3000',
      'validity': '30d',
      'starts-when': 'first-auth',
      'override-shared-users': '2',
    },
  ];

  final List<Map<String, String>> _umUsers = [
    {
      '.id': '*UU1',
      'name': '550101',
      'password': '101',
      'group': 'UM-Monthly-3000',
      'shared-users': '2',
      'caller-id': 'C0:25:E9:77:55:03',
      'disabled': 'false',
      'comment': 'Sector-North-LiteAP | دفعة الصباح',
    },
    {
      '.id': '*UU2',
      'name': '550102',
      'password': '102',
      'group': 'UM-5GB-500',
      'shared-users': '1',
      'caller-id': 'D4:6E:0E:19:88:04',
      'disabled': 'false',
      'comment': 'Tower-East-RocketM5 | نقطة مبيعات السوق',
    },
    {
      '.id': '*UU3',
      'name': '550103',
      'password': '103',
      'group': 'UM-2GB-300',
      'shared-users': '1',
      'caller-id': '',
      'disabled': 'false',
      'comment': 'كرت جديد غير مستخدم',
    },
    {
      '.id': '*UU4',
      'name': '550104',
      'password': '104',
      'group': 'UM-15GB-1000',
      'shared-users': '1',
      'caller-id': '',
      'disabled': 'false',
      'comment': 'كرت جديد جاهز للبيع',
    },
    {
      '.id': '*UU5',
      'name': '550105',
      'password': '105',
      'group': 'UM-5GB-500',
      'shared-users': '1',
      'caller-id': 'F0:9F:C2:11:22:33',
      'disabled': 'false',
      'comment': 'Sector-South-RB912',
    },
    {
      '.id': '*UU6',
      'name': '550106',
      'password': '106',
      'group': 'UM-15GB-1000',
      'shared-users': '1',
      'caller-id': 'E4:8D:8C:55:66:77',
      'disabled': 'false',
      'comment': 'Sector-North-LiteAP',
    },
  ];

  static String _fmtTs(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $h:$min:00';
  }

  late final List<Map<String, String>> _umSessions = () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 10, 30);
    final yesterday = today.subtract(const Duration(days: 1));
    final threeDaysAgo = today.subtract(const Duration(days: 3));
    final lastMonth = DateTime(now.year, now.month - 1, 15, 14, 20);
    return <Map<String, String>>[
      {
        '.id': '*US1',
        'user': '550101',
        'started': _fmtTs(today),
        'active': 'true',
        'uptime': '3h05m40s',
        'download': '1580000000',
        'upload': '210000000',
        'status': 'start,interim',
        'calling-station-id': 'C0:25:E9:77:55:03',
        'user-address': '192.168.88.45',
        'nas-ip-address': '127.0.0.1',
      },
      {
        '.id': '*US2',
        'user': '550102',
        'started': _fmtTs(yesterday),
        'ended': _fmtTs(yesterday.add(const Duration(hours: 2))),
        'active': 'false',
        'uptime': '2h00m00s',
        'download': '510000000',
        'upload': '64000000',
        'status': 'stop',
        'calling-station-id': 'D4:6E:0E:19:88:04',
        'user-address': '192.168.89.18',
        'nas-ip-address': '127.0.0.1',
      },
      {
        '.id': '*US2B',
        'user': '550102',
        'started': _fmtTs(today.add(const Duration(hours: 1))),
        'active': 'true',
        'uptime': '54m12s',
        'download': '400000000',
        'upload': '50000000',
        'status': 'start,interim',
        'calling-station-id': 'D4:6E:0E:19:88:04',
        'user-address': '192.168.89.18',
        'nas-ip-address': '127.0.0.1',
      },
      {
        '.id': '*US3',
        'user': '550105',
        'started': _fmtTs(threeDaysAgo),
        'ended': _fmtTs(threeDaysAgo.add(const Duration(hours: 3))),
        'active': 'false',
        'uptime': '3h35m00s',
        'download': '940000000',
        'upload': '120000000',
        'status': 'stop',
        'terminate-cause': 'user-request',
        'calling-station-id': 'F0:9F:C2:11:22:33',
        'user-address': '192.168.88.62',
        'nas-ip-address': '127.0.0.1',
      },
      {
        '.id': '*US4',
        'user': '550106',
        'started': _fmtTs(lastMonth),
        'ended': _fmtTs(lastMonth.add(const Duration(hours: 4))),
        'active': 'false',
        'uptime': '4h10m00s',
        'download': '2100000000',
        'upload': '300000000',
        'status': 'stop',
        'terminate-cause': 'user-request',
        'calling-station-id': 'E4:8D:8C:55:66:77',
        'user-address': '192.168.88.70',
        'nas-ip-address': '127.0.0.1',
      },
    ];
  }();

  final List<Map<String, String>> _pppSecrets = [
    {
      '.id': '*PS1',
      'name': 'home_ahmed',
      'service': 'pppoe',
      'profile': 'PPPoE-8Mbps',
      'remote-address': '10.10.10.11',
      'disabled': 'false',
      'comment': 'منزل أحمد - اشتراك شهري',
    },
    {
      '.id': '*PS2',
      'name': 'cafe_alwadi',
      'service': 'pppoe',
      'profile': 'PPPoE-20Mbps',
      'remote-address': '10.10.10.12',
      'disabled': 'false',
      'comment': 'كافيه الوادي التجاري',
    },
  ];

  final List<Map<String, String>> _pppActive = [
    {
      '.id': '*PA1',
      'name': 'home_ahmed',
      'service': 'pppoe',
      'caller-id': '74:4D:28:AA:11:01',
      'address': '10.10.10.11',
      'uptime': '4d11h20m',
    },
    {
      '.id': '*PA2',
      'name': 'cafe_alwadi',
      'service': 'pppoe',
      'caller-id': '74:4D:28:AA:11:02',
      'address': '10.10.10.12',
      'uptime': '1d06h45m',
    },
  ];

  @override
  Future<bool> connect() async {
    _connected = true;
    return true;
  }

  @override
  Future<bool> testConnection() async => true;

  @override
  void disconnect() {
    _connected = false;
  }

  @override
  bool get isConnected => _connected;

  @override
  bool get isV7 => true;

  @override
  String? get certificateSha256 => null;

  @override
  Future<Map<String, dynamic>> getSystemResource() async {
    return {
      'version': '7.18.1 (stable)',
      'board-name': 'CCR2004-1G-12S+2XS',
      'cpu': 'ARM 64bit',
      'cpu-load': '14',
      'uptime': '18d14h32m',
      'free-memory': '3481272320',
      'total-memory': '4294967296',
      'free-hdd-space': '98566144',
      'total-hdd-space': '134217728',
    };
  }

  @override
  Future<List<Map<String, dynamic>>> getInterfaces() async =>
      List<Map<String, dynamic>>.from(_interfaces);

  @override
  Future<Map<String, int>> getInterfaceTraffic(String interfaceName) async {
    switch (interfaceName) {
      case 'ether1-WAN':
        return {'rx': 54200000, 'tx': 12800000};
      case 'bridge-Hotspot':
        return {'rx': 11400000, 'tx': 49800000};
      case 'sfp-plus1-SectorNorth':
        return {'rx': 6200000, 'tx': 28500000};
      case 'wlan1-Lobby':
        return {'rx': 2400000, 'tx': 9600000};
      default:
        return {'rx': 0, 'tx': 0};
    }
  }

  @override
  Future<List<Map<String, dynamic>>> getHotspotUsers() async =>
      List<Map<String, dynamic>>.from(_hotspotUsers);

  @override
  Future<List<Map<String, dynamic>>> getHotspotActive() async =>
      List<Map<String, dynamic>>.from(_hotspotActive);

  @override
  Future<List<Map<String, dynamic>>> getHotspotProfiles() async =>
      List<Map<String, dynamic>>.from(_hotspotProfiles);

  @override
  Future<bool> addHotspotUser({
    required String name,
    required String password,
    required String profile,
    String? limitUptime,
    String? limitBytesTotal,
    String? comment,
  }) async {
    _hotspotUsers.add({
      '.id': '*HU${_hotspotUsers.length + 1}',
      'name': name,
      'password': password,
      'profile': profile,
      'uptime': '0s',
      'bytes-in': '0',
      'bytes-out': '0',
      if (limitUptime != null) 'limit-uptime': limitUptime,
      if (limitBytesTotal != null) 'limit-bytes-total': limitBytesTotal,
      'comment': comment ?? '',
      'disabled': 'false',
    });
    return true;
  }

  @override
  Future<bool> removeHotspotUser(String id) async {
    _hotspotUsers.removeWhere((u) => u['.id'] == id || u['name'] == id);
    return true;
  }

  @override
  Future<bool> kickHotspotActive(String id) async {
    _hotspotActive.removeWhere((a) => a['.id'] == id || a['user'] == id);
    return true;
  }

  @override
  Future<List<Map<String, dynamic>>> getHotspotIpBindings() async =>
      List<Map<String, dynamic>>.from(_ipBindings);

  @override
  Future<bool> addHotspotIpBinding({
    required String macAddress,
    required String type,
    String? toAddress,
    String? comment,
  }) async {
    _ipBindings.add({
      '.id': '*IB${_ipBindings.length + 1}',
      'mac-address': macAddress,
      'address': toAddress ?? '',
      'to-address': toAddress ?? '',
      'type': type,
      'comment': comment ?? '',
      'disabled': 'false',
    });
    return true;
  }

  @override
  Future<bool> removeHotspotIpBinding(String id) async {
    _ipBindings.removeWhere((b) => b['.id'] == id);
    return true;
  }

  @override
  Future<List<Map<String, dynamic>>> getUserManagerUsers() async =>
      List<Map<String, dynamic>>.from(_umUsers);

  @override
  Future<List<Map<String, dynamic>>> getUserManagerProfiles() async =>
      List<Map<String, dynamic>>.from(_umProfiles);

  @override
  Future<List<Map<String, dynamic>>> getUserManagerSessions({
    bool activeOnly = false,
  }) async {
    if (activeOnly) {
      return _umSessions
          .where((s) => s['active'] == 'true')
          .map(Map<String, dynamic>.from)
          .toList();
    }
    return List<Map<String, dynamic>>.from(_umSessions);
  }

  @override
  Future<List<String>> getUserManagerCustomers() async => const ['admin'];

  @override
  Future<bool> addUserManagerUser({
    required String username,
    required String password,
    String? profile,
    String? customer,
    String? comment,
  }) async {
    _umUsers.add({
      '.id': '*UU${_umUsers.length + 1}',
      'name': username,
      'password': password,
      'group': profile ?? 'UM-5GB-500',
      'shared-users': '1',
      'caller-id': '',
      'disabled': 'false',
      'comment': comment ?? '',
    });
    return true;
  }

  @override
  Future<bool> removeUserManagerUser(String id) async {
    _umUsers.removeWhere((u) => u['.id'] == id || u['name'] == id);
    return true;
  }

  @override
  Future<bool> kickUserManagerSession(String id) async {
    _umSessions.removeWhere((s) => s['.id'] == id);
    return true;
  }

  @override
  Future<RouterOsResponse> executeSentence(
    List<String> words, {
    Duration? commandTimeout,
  }) async {
    if (words.isEmpty) {
      return RouterOsResponse(isSuccess: true, data: const []);
    }
    final cmd = words.first;

    String? queryValue(String key) {
      for (final w in words.skip(1)) {
        if (w.startsWith('?$key=')) return w.substring(key.length + 2);
        if (w.startsWith('=$key=')) return w.substring(key.length + 2);
      }
      return null;
    }

    switch (cmd) {
      case '/system/resource/print':
        final res = await getSystemResource();
        return RouterOsResponse(
          isSuccess: true,
          data: [res.map((k, v) => MapEntry(k, v.toString()))],
        );

      case '/interface/print':
        return RouterOsResponse(
          isSuccess: true,
          data: List<Map<String, String>>.from(_interfaces),
        );

      case '/interface/set':
        final id = queryValue('.id');
        final disabled = queryValue('disabled');
        for (final iface in _interfaces) {
          if (iface['.id'] == id) {
            final isDis = disabled == 'yes' || disabled == 'true';
            iface['disabled'] = isDis ? 'true' : 'false';
            iface['running'] = isDis ? 'false' : 'true';
          }
        }
        return RouterOsResponse(isSuccess: true, data: const []);

      case '/ip/neighbor/print':
        return RouterOsResponse(
          isSuccess: true,
          data: const [
            {
              'identity': 'Sector-North-LiteAP',
              'address': '192.168.88.2',
              'mac-address': '78:8A:20:41:10:01',
              'interface': 'sfp-plus1-SectorNorth',
              'platform': 'Ubiquiti LiteAP AC',
            },
            {
              'identity': 'Sector-South-RB912',
              'address': '192.168.88.3',
              'mac-address': '48:A9:8A:52:20:02',
              'interface': 'bridge-Hotspot',
              'platform': 'MikroTik RB912UAG-5HPnD',
            },
            {
              'identity': 'Tower-East-RocketM5',
              'address': '192.168.89.2',
              'mac-address': '78:8A:20:63:30:03',
              'interface': 'sfp-plus1-SectorNorth',
              'platform': 'Ubiquiti Rocket M5',
            },
            {
              'identity': 'Lobby-cAP-ax',
              'address': '192.168.88.4',
              'mac-address': '48:A9:8A:74:40:04',
              'interface': 'bridge-Hotspot',
              'platform': 'MikroTik cAPGi-5HaxD2HaxD',
            },
          ],
        );

      case '/interface/wireless/print':
        return RouterOsResponse(
          isSuccess: true,
          data: const [
            {
              'name': 'wlan1-Lobby',
              'ssid': 'MikroManager-VIP',
              'mac-address': '48:A9:8A:11:22:04',
              'disabled': 'false',
            },
          ],
        );

      case '/ppp/secret/print':
        return RouterOsResponse(
          isSuccess: true,
          data: List<Map<String, String>>.from(_pppSecrets),
        );

      case '/ppp/active/print':
        final name = queryValue('name');
        final data = name != null
            ? _pppActive.where((p) => p['name'] == name).toList()
            : List<Map<String, String>>.from(_pppActive);
        return RouterOsResponse(isSuccess: true, data: data);

      case '/ppp/active/remove':
        final id = queryValue('.id');
        _pppActive.removeWhere((p) => p['.id'] == id);
        return RouterOsResponse(isSuccess: true, data: const []);

      case '/ip/hotspot/user/print':
        final name = queryValue('name');
        final data = name != null
            ? _hotspotUsers.where((u) => u['name'] == name).toList()
            : List<Map<String, String>>.from(_hotspotUsers);
        return RouterOsResponse(isSuccess: true, data: data);

      case '/ip/hotspot/active/print':
        final user = queryValue('user');
        final data = user != null
            ? _hotspotActive.where((a) => a['user'] == user).toList()
            : List<Map<String, String>>.from(_hotspotActive);
        return RouterOsResponse(isSuccess: true, data: data);

      case '/user-manager/user/print':
      case '/tool/user-manager/user/print':
        final name = queryValue('name') ?? queryValue('username');
        final data = name != null
            ? _umUsers.where((u) => u['name'] == name).toList()
            : List<Map<String, String>>.from(_umUsers);
        return RouterOsResponse(isSuccess: true, data: data);

      case '/user-manager/user-profile/print':
        return RouterOsResponse(
          isSuccess: true,
          data: _umUsers
              .map((u) => {
                    'user': u['name'] ?? '',
                    'profile': u['group'] ?? 'UM-5GB-500',
                    'state': 'running-active',
                  })
              .toList(),
        );

      case '/user-manager/print':
        return RouterOsResponse(
          isSuccess: true,
          data: const [
            {'enabled': 'true', 'use-profiles': 'true', 'certificate': '*0'}
          ],
        );

      case '/system/package/print':
        return RouterOsResponse(
          isSuccess: true,
          data: const [
            {
              'name': 'user-manager',
              'version': '7.18.1',
              'disabled': 'false',
            }
          ],
        );

      case '/radius/print':
        return RouterOsResponse(
          isSuccess: true,
          data: const [
            {
              '.id': '*R1',
              'service': 'hotspot,ppp',
              'address': '127.0.0.1',
              'authentication-port': '1812',
              'accounting-port': '1813',
              'disabled': 'false',
            }
          ],
        );

      case '/radius/incoming/print':
        return RouterOsResponse(
          isSuccess: true,
          data: const [
            {'accept': 'true', 'port': '3799'}
          ],
        );

      case '/ip/dhcp-server/alert/print':
        return RouterOsResponse(
          isSuccess: true,
          data: const [
            {
              '.id': '*DA1',
              'interface': 'bridge-Hotspot',
              'valid-server': '48:A9:8A:11:22:02',
              'unknown-server': '',
              'disabled': 'false',
            }
          ],
        );

      case '/ip/hotspot/host/print':
        return RouterOsResponse(
          isSuccess: true,
          data: _hotspotActive
              .map((a) => {
                    'mac-address': a['mac-address'] ?? '',
                    'address': a['address'] ?? '',
                    'to-address': a['address'] ?? '',
                    'server': 'hotspot1',
                  })
              .toList(),
        );

      case '/interface/bridge/host/print':
        return RouterOsResponse(
          isSuccess: true,
          data: const [
            {
              'mac-address': 'A4:83:E7:44:12:01',
              'on-interface': 'sfp-plus1-SectorNorth',
              'bridge': 'bridge-Hotspot',
            },
            {
              'mac-address': 'B8:27:EB:91:33:02',
              'on-interface': 'wlan1-Lobby',
              'bridge': 'bridge-Hotspot',
            },
            {
              'mac-address': 'C0:25:E9:77:55:03',
              'on-interface': 'sfp-plus1-SectorNorth',
              'bridge': 'bridge-Hotspot',
            },
          ],
        );

      case '/ip/arp/print':
        return RouterOsResponse(
          isSuccess: true,
          data: _hotspotActive
              .map((a) => {
                    'address': a['address'] ?? '',
                    'mac-address': a['mac-address'] ?? '',
                    'interface': 'bridge-Hotspot',
                  })
              .toList(),
        );

      case '/interface/wireless/registration-table/print':
        return RouterOsResponse(
          isSuccess: true,
          data: const [
            {
              'interface': 'wlan1-Lobby',
              'mac-address': 'B8:27:EB:91:33:02',
              'signal-strength': '-58dBm',
            }
          ],
        );

      case '/export':
      case '/system/backup/save':
      default:
        return RouterOsResponse(isSuccess: true, data: const []);
    }
  }
}
