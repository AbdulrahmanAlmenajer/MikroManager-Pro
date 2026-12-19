import '../network/routeros_adapter.dart';
import '../network/routeros_command_scheduler.dart';

enum UserRole {
  admin,
  engineer,
  reseller,
  readOnly;

  String get displayNameArabic {
    switch (this) {
      case UserRole.admin:
        return 'مدير النظام (Admin)';
      case UserRole.engineer:
        return 'مهندس شبكة (Engineer)';
      case UserRole.reseller:
        return 'موزع كروت (Reseller)';
      case UserRole.readOnly:
        return 'قراءة فقط (Read-Only)';
    }
  }

  bool get isReadOnly => this == UserRole.readOnly;
  bool get canAccessDashboard =>
      this == UserRole.admin ||
      this == UserRole.engineer ||
      this == UserRole.readOnly;
  bool get canAccessHotspot =>
      this == UserRole.admin ||
      this == UserRole.engineer ||
      this == UserRole.readOnly;
  bool get canAccessUserman =>
      this == UserRole.admin ||
      this == UserRole.engineer ||
      this == UserRole.readOnly;
  bool get canAccessSettings =>
      this == UserRole.admin || this == UserRole.engineer;
  bool get canAccessTelegram => this == UserRole.admin;
  bool get canWrite => this != UserRole.readOnly;
  bool get canGenerateVouchers => canWrite;
  bool get canPrintVouchers => canWrite;
  bool get canAccessReports => true;
}

enum RouterActionPermission {
  printCards,
  addCards,
  modifyData,
  deleteData,
}

class RouterSession {
  final int connectionId;
  final String host;
  final int port;
  final String username;
  final bool useSsl;
  final int majorVersion; // 6 or 7
  final String versionString;
  final String boardName;
  final String cpu;
  final String userGroup;
  final UserRole role;
  final Set<String> grantedPolicies;
  final RouterOsAdapter adapter;
  final DateTime loginTime;
  late final RouterOsCommandScheduler scheduler;

  RouterSession({
    required this.connectionId,
    required this.host,
    required this.port,
    required this.username,
    required this.useSsl,
    required this.majorVersion,
    required this.versionString,
    required this.boardName,
    required this.cpu,
    required this.userGroup,
    required this.role,
    Set<String>? grantedPolicies,
    required this.adapter,
    DateTime? loginTime,
  })  : grantedPolicies = grantedPolicies ??
            (role == UserRole.readOnly
                ? const {'read'}
                : role == UserRole.admin
                    ? const {'read', 'write', 'policy'}
                    : const {'read', 'write'}),
        loginTime = loginTime ?? DateTime.now() {
    scheduler = RouterOsCommandScheduler(
      adapter: adapter,
      connectionId: connectionId,
    );
  }

  bool get isV7 => majorVersion >= 7;

  /// Strictly checks actual MikroTik RouterOS policies rather than assuming write access.
  bool get canWrite {
    if (role == UserRole.readOnly) return false;
    if (grantedPolicies.isNotEmpty) {
      return grantedPolicies.contains('write') ||
          grantedPolicies.contains('policy');
    }
    return role.canWrite;
  }

  bool get isReadOnly => !canWrite;
  bool get canPrintVouchers => canWrite;
  bool get canAddVouchers => canWrite;
  bool get canModifyData => canWrite;
  bool get canDeleteData => canWrite;

  bool hasPermission(RouterActionPermission action) {
    switch (action) {
      case RouterActionPermission.printCards:
        return canPrintVouchers;
      case RouterActionPermission.addCards:
        return canAddVouchers;
      case RouterActionPermission.modifyData:
        return canModifyData;
      case RouterActionPermission.deleteData:
        return canDeleteData;
    }
  }

  static String deniedMessageFor(RouterActionPermission action) {
    switch (action) {
      case RouterActionPermission.printCards:
        return 'عذراً، حساب MikroTik الحالي لا يمتلك صلاحية طباعة الكروت.';
      case RouterActionPermission.addCards:
        return 'عذراً، حساب MikroTik الحالي لا يمتلك صلاحية إضافة كروت.';
      case RouterActionPermission.modifyData:
        return 'عذراً، حساب MikroTik الحالي لا يمتلك صلاحية تعديل البيانات.';
      case RouterActionPermission.deleteData:
        return 'عذراً، حساب MikroTik الحالي لا يمتلك صلاحية حذف البيانات.';
    }
  }

  /// Parses RouterOS policy CSV (e.g. `local,read,!write,!policy`) into active positive tokens.
  static Set<String> parsePolicies(String rawPolicy) {
    final result = <String>{};
    for (final token in rawPolicy.split(',')) {
      final cleaned = token.trim().toLowerCase();
      if (cleaned.isEmpty || cleaned.startsWith('!')) continue;
      result.add(cleaned);
    }
    return result;
  }

  void dispose() {
    scheduler.dispose();
  }
}
