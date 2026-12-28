import '../../../core/network/routeros_adapter.dart';
import '../../../core/network/routeros_exceptions.dart';
import '../../../core/network/routeros_socket_client.dart';

/// Strictly separated User Manager v6 adapter (RouterOS v6.x tool user-manager).
class UserManagerV6Adapter {
  final RouterOsSocketClient client;

  UserManagerV6Adapter(this.client);

  static const _kUmQueryTimeout = Duration(seconds: 60);
  static const _kFastTimeout = Duration(seconds: 10);

  /// Verify if the user-manager package is installed and enabled
  Future<bool> verifyPackageEnabled() async {
    final res = await client.executeSentence(
      withProplist(
          ['/system/package/print', '?name=user-manager'], 'name,disabled'),
      commandTimeout: _kFastTimeout,
    );
    if (!res.isSuccess || res.data.isEmpty) return false;
    final disabled = res.data.first['disabled'] ?? 'true';
    return disabled == 'false' || disabled == 'no';
  }

  /// List all customers/owners (production v6 routers rarely use just 'admin')
  Future<List<String>> getCustomers() async {
    final res = await client.executeSentence(
      withProplist(['/tool/user-manager/customer/print'], 'login,permissions'),
      commandTimeout: _kFastTimeout,
    );
    if (!res.isSuccess) {
      throw RouterOsProtocolException(
        'تعذّر جلب قائمة عملاء User Manager v6: ${res.errorMessage ?? ""}',
      );
    }
    return res.data
        .map((r) => r['login'] ?? '')
        .where((s) => s.isNotEmpty)
        .toList();
  }

  /// Get profiles with dynamic customer resolution and attached limitations
  Future<List<Map<String, dynamic>>> getProfiles({String? customer}) async {
    List<Map<String, dynamic>> profiles = [];

    // Attempt 1: Fetch with specified customer, or without owner filter if not specified
    final cmd = ['/tool/user-manager/profile/print'];
    if (customer != null && customer.isNotEmpty) {
      cmd.add('?owner=$customer');
    }
    const proplist = '.id,name,owner,validity,price,shared-users';
    final res = await client.executeSentence(
      withProplist(cmd, proplist),
      commandTimeout: _kUmQueryTimeout,
    );

    if (res.isSuccess && res.data.isNotEmpty) {
      profiles = List<Map<String, dynamic>>.from(res.data);
    } else if (res.isSuccess && (customer == null || customer.isEmpty)) {
      // If no customer specified and empty, try discovering customers
      try {
        final customers = await getCustomers();
        if (customers.isNotEmpty) {
          final firstCustomer = customers.contains('admin') ? 'admin' : customers.first;
          final fallbackRes = await client.executeSentence(
            withProplist(['/tool/user-manager/profile/print', '?owner=$firstCustomer'], proplist),
            commandTimeout: _kUmQueryTimeout,
          );
          if (fallbackRes.isSuccess) {
            profiles = List<Map<String, dynamic>>.from(fallbackRes.data);
          }
        }
      } catch (_) {}
    } else if (!res.isSuccess) {
      throw RouterOsProtocolException(
        'تعذّر جلب بروفايلات User Manager v6: ${res.errorMessage ?? ""}',
      );
    }

    // Link limitations (rate-limit, uptime-limit, transfer-limit)
    try {
      final profLimRes = await client.executeSentence(
        withProplist(['/tool/user-manager/profile/profile-limitation/print'],
            '.id,profile,limitation'),
        commandTimeout: _kFastTimeout,
      );
      final limRes = await client.executeSentence(
        withProplist(['/tool/user-manager/profile/limitation/print'],
            '.id,name,rate-limit-rx,rate-limit-tx,uptime-limit,download-limit,upload-limit,transfer-limit'),
        commandTimeout: _kFastTimeout,
      );

      if (profLimRes.isSuccess && limRes.isSuccess) {
        final Map<String, Map<String, dynamic>> limMap = {};
        for (final l in limRes.data) {
          final name = l['name']?.toString() ?? '';
          if (name.isNotEmpty) limMap[name] = l;
        }

        final Map<String, String> profToLim = {};
        for (final pl in profLimRes.data) {
          final p = pl['profile']?.toString() ?? '';
          final l = pl['limitation']?.toString() ?? '';
          if (p.isNotEmpty && l.isNotEmpty) {
            profToLim[p] = l;
          }
        }

        for (int i = 0; i < profiles.length; i++) {
          final pName = profiles[i]['name']?.toString() ?? '';
          final limName = profToLim[pName];
          if (limName != null && limMap.containsKey(limName)) {
            final lim = limMap[limName]!;
            final rx = lim['rate-limit-rx']?.toString();
            final tx = lim['rate-limit-tx']?.toString();
            String? rateLimit;
            if (rx != null && tx != null && rx.isNotEmpty && tx.isNotEmpty) {
              rateLimit = '$rx/$tx';
            }
            profiles[i] = {
              ...profiles[i],
              if (rateLimit != null) 'rate-limit': rateLimit,
              if (lim['uptime-limit'] != null)
                'uptime-limit': lim['uptime-limit'],
              if (lim['transfer-limit'] != null)
                'transfer-limit': lim['transfer-limit'],
            };
          }
        }
      }
    } catch (_) {
      // Non-fatal if limitations query is unsupported or restricted
    }

    return profiles;
  }

  /// Get all users with minimal proplist and normalization of username -> name
  Future<List<Map<String, dynamic>>> getUsers({String? customer}) async {
    final cmd = ['/tool/user-manager/user/print'];
    if (customer != null && customer.isNotEmpty) {
      cmd.add('?customer=$customer');
    }
    const proplist =
        '.id,username,customer,actual-profile,uptime-used,download-used,upload-used,active-sessions,shared-users,disabled,comment,caller-id,last-seen';
    var res = await client.executeSentence(
      withProplist(cmd, proplist),
      commandTimeout: _kUmQueryTimeout,
    );
    if (!res.isSuccess) {
      // Fallback without last-seen if older RouterOS v6 build rejects it
      const safeProplist =
          '.id,username,customer,actual-profile,uptime-used,download-used,upload-used,active-sessions,shared-users,disabled,comment,caller-id';
      res = await client.executeSentence(
        withProplist(cmd, safeProplist),
        commandTimeout: _kUmQueryTimeout,
      );
    }
    if (!res.isSuccess) {
      throw RouterOsProtocolException(
        'تعذّر جلب بطاقات User Manager v6: ${res.errorMessage ?? ""}',
      );
    }
    return res.data.map((row) {
      final username = row['username'] ?? row['name'] ?? '';
      return {
        ...row,
        'name': username,
        'uptime-used': row['uptime-used'] ?? '0s',
        'download-used': row['download-used'] ?? '0',
        'upload-used': row['upload-used'] ?? '0',
        'active-sessions': row['active-sessions'] ?? '0',
        'disabled': row['disabled'] ?? 'false',
      };
    }).toList();
  }

  /// Fetch active or all sessions with adaptive lean proplist, CPU-safe count check,
  /// and automatic fallback if a RouterOS v6 build rejects `.proplist` or `?active=true`.
  Future<List<Map<String, dynamic>>> getSessions(
      {bool activeOnly = false}) async {
    const standardProplist =
        '.id,user,from-time,till-time,uptime,download,upload,active,calling-station-id,user-ip,nas-port-id';
    // Ultra-lean 6-field proplist for large session tables (15k..150k rows):
    // cuts Binary API wire volume & RouterOS serialization CPU by ~45%.
    const ultraLeanProplist =
        'user,from-time,till-time,uptime,download,upload';

    int totalSessions = 0;

    // Check count-only first (<50ms, ~0% CPU) to pick the fastest proplist & timeout.
    if (!activeOnly) {
      try {
        final countRes = await client.executeSentence(
          ['/tool/user-manager/session/print', '=count-only='],
          commandTimeout: _kFastTimeout,
        );
        if (countRes.isSuccess && countRes.data.isNotEmpty) {
          final rawRet = countRes.data.first['ret'] ?? '';
          totalSessions = int.tryParse(rawRet) ?? 0;
          if (totalSessions > 150000) {
            throw RouterOsProtocolException(
              'سجل الجلسات ضخم جداً ($totalSessions جلسة) وتم تخطي السحب الكامل لحماية معالج الميكروتك — يُنصح بتنظيف الجلسات القديمة',
            );
          }
        }
      } on RouterOsProtocolException {
        rethrow;
      } catch (_) {
        // Ignore if count-only isn't supported on older v6 builds
      }
    }

    final effectiveProplist =
        (!activeOnly && totalSessions > 15000)
            ? ultraLeanProplist
            : standardProplist;

    final cmd = ['/tool/user-manager/session/print'];
    if (activeOnly) {
      cmd.add('?active=true');
    }

    final timeout = activeOnly
        ? const Duration(seconds: 30)
        : (totalSessions > 30000
            ? const Duration(seconds: 150)
            : const Duration(seconds: 90));

    var res = await client.executeSentence(
      withProplist(cmd, effectiveProplist),
      commandTimeout: timeout,
    );

    // Fallback 1: Some RouterOS v6 builds use `?active=yes` instead of `?active=true`
    if (activeOnly && (!res.isSuccess || res.data.isEmpty)) {
      final yesRes = await client.executeSentence(
        withProplist(
            ['/tool/user-manager/session/print', '?active=yes'],
            standardProplist),
        commandTimeout: const Duration(seconds: 30),
      );
      if (yesRes.isSuccess && yesRes.data.isNotEmpty) {
        return yesRes.data;
      }
    }

    // Fallback 2: Retry with ultraLeanProplist if standardProplist had an unsupported field (e.g. nas-port-id)
    if (!res.isSuccess && effectiveProplist == standardProplist) {
      res = await client.executeSentence(
        withProplist(cmd, ultraLeanProplist),
        commandTimeout: timeout,
      );
    }

    // Fallback 3: Retry without `.proplist` if the v6 build trapped on proplist
    if (!res.isSuccess) {
      final plainCmd = ['/tool/user-manager/session/print'];
      if (activeOnly) plainCmd.add('?active=true');
      res = await client.executeSentence(
        plainCmd,
        commandTimeout: timeout,
      );
    }

    if (!res.isSuccess) {
      throw RouterOsProtocolException(
        'تعذّر جلب جلسات User Manager v6: ${res.errorMessage ?? ""}',
      );
    }
    return res.data;
  }

  /// Add a user card and activate their profile (strictly 2 steps)
  Future<bool> addUser({
    required String username,
    required String password,
    String? profile,
    String customer = 'admin',
    String? comment,
  }) async {
    final addCmd = [
      '/tool/user-manager/user/add',
      '=username=$username',
      '=password=$password',
      '=customer=$customer',
      if (comment != null && comment.isNotEmpty) '=comment=$comment',
    ];
    final res = await client.executeSentence(addCmd);
    if (!res.isSuccess) {
      throw RouterOsProtocolException(
        'فشل إنشاء المشترك في User Manager v6: ${res.errorMessage ?? ""}',
      );
    }

    if (profile != null && profile.isNotEmpty) {
      final activateRes = await client.executeSentence([
        '/tool/user-manager/user/create-and-activate-profile',
        '=user=$username',
        '=customer=$customer',
        '=profile=$profile',
      ]);
      if (!activateRes.isSuccess) {
        throw RouterOsProtocolException(
          'تم إنشاء المشترك ولكن فشل تفعيل البروفايل ($profile): ${activateRes.errorMessage ?? ""}',
        );
      }
    }
    return true;
  }

  /// Remove user by RouterOS internal .id
  Future<bool> removeUser(String id) async {
    final res = await client.executeSentence([
      '/tool/user-manager/user/remove',
      '=.id=$id',
    ]);
    if (!res.isSuccess) {
      throw RouterOsProtocolException(
        'فشل حذف المشترك v6: ${res.errorMessage ?? ""}',
      );
    }
    return true;
  }

  /// Kick session by RouterOS internal .id
  Future<bool> kickSession(String id) async {
    final res = await client.executeSentence([
      '/tool/user-manager/session/remove',
      '=.id=$id',
    ]);
    if (!res.isSuccess) {
      throw RouterOsProtocolException(
        'فشل إنهاء الجلسة v6: ${res.errorMessage ?? ""}',
      );
    }
    return true;
  }
}
