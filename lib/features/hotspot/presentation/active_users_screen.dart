import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/theme_provider.dart';
import '../../../core/session/router_session.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/widgets/shimmer_loading.dart';
import '../domain/hotspot_notifier.dart';

/// Single dedicated screen for live Active Users (المتصلون النشطون - Active)
/// showing card number, connected Hotspot/VLAN device (`server`), IP, MAC,
/// used/remaining time, download/upload, and safe Kick action.
/// Never duplicated in Hotspot, UserMan, or Reports screens.
class ActiveUsersScreen extends ConsumerStatefulWidget {
  const ActiveUsersScreen({super.key});

  @override
  ConsumerState<ActiveUsersScreen> createState() => _ActiveUsersScreenState();
}

class _ActiveUsersScreenState extends ConsumerState<ActiveUsersScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String? _selectedDeviceFilter;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _formatBytes(dynamic raw) {
    final bytes = int.tryParse(raw?.toString() ?? '0') ?? 0;
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(hotspotControllerProvider);
    final brandPreset = ref.watch(brandPresetProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Group unique connected Hotspot/VLAN server names
    final Map<String, int> deviceCounts = {};
    for (final u in state.activeUsers) {
      final srv = (u['server']?.toString().trim().isNotEmpty == true)
          ? u['server'].toString().trim()
          : 'hotspot';
      deviceCounts[srv] = (deviceCounts[srv] ?? 0) + 1;
    }
    final sortedDevices = deviceCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final filtered = state.activeUsers.where((u) {
      final user = u['user']?.toString().toLowerCase() ?? '';
      final address = u['address']?.toString().toLowerCase() ?? '';
      final mac = u['mac-address']?.toString().toLowerCase() ?? '';
      final server = (u['server']?.toString().trim().isNotEmpty == true)
          ? u['server'].toString().trim()
          : 'hotspot';
      if (_selectedDeviceFilter != null && server != _selectedDeviceFilter) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        return user.contains(_searchQuery) ||
            address.contains(_searchQuery) ||
            mac.contains(_searchQuery) ||
            server.toLowerCase().contains(_searchQuery);
      }
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text('المتصلون النشطون (${state.activeUsers.length})'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث المتصلين الآن',
            onPressed: () =>
                ref.read(hotspotControllerProvider.notifier).refreshAll(),
          ),
        ],
      ),
      body: state.isLoading && state.activeUsers.isEmpty
          ? const ShimmerCardList(itemCount: 6, itemHeight: 96)
          : Column(
              children: [
                // Summary Banner
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: brandPreset.gradientColors,
                        begin: Alignment.centerRight,
                        end: Alignment.centerLeft,
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.wifi_tethering_rounded,
                              color: Colors.white, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'المتصلون الآن: ${state.activeUsers.length} مستخدم',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'الأجهزة / الفيلانات النشطة: ${sortedDevices.length}',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Search & Device/VLAN Filter Row
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _searchCtrl,
                          decoration: InputDecoration(
                            hintText: 'بحث: كرت، فيلان، IP، ماك...',
                            prefixIcon: const Icon(Icons.search, size: 19),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 17),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  )
                                : null,
                            isDense: true,
                          ),
                          onChanged: (v) =>
                              setState(() => _searchQuery = v.trim().toLowerCase()),
                        ),
                      ),
                      if (sortedDevices.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<String?>(
                            initialValue: (_selectedDeviceFilter != null &&
                                    deviceCounts
                                        .containsKey(_selectedDeviceFilter))
                                ? _selectedDeviceFilter
                                : null,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'الجهاز / الفيلان',
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 9),
                            ),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('الكل',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 12)),
                              ),
                              ...sortedDevices.map(
                                (e) => DropdownMenuItem<String?>(
                                  value: e.key,
                                  child: Text(
                                    '${e.key} (${e.value})',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (v) =>
                                setState(() => _selectedDeviceFilter = v),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // Active Users List
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.people_outline,
                                  size: 60,
                                  color: AppColors.textSecondary
                                      .withValues(alpha: 0.5)),
                              const SizedBox(height: 12),
                              Text(
                                state.activeUsers.isEmpty
                                    ? 'لا يوجد متصلون نشطون حالياً'
                                    : 'لا يوجد متصلون مطابقون للبحث أو الفيلان المحدد',
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: () => ref
                              .read(hotspotControllerProvider.notifier)
                              .refreshAll(),
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                            itemCount: filtered.length,
                            itemBuilder: (context, index) {
                              final item = filtered[index];
                              final id = item['.id']?.toString() ?? '';
                              final username =
                                  item['user']?.toString() ?? 'غير معروف';
                              final server = (item['server']
                                          ?.toString()
                                          .trim()
                                          .isNotEmpty ==
                                      true)
                                  ? item['server'].toString().trim()
                                  : 'hotspot';
                              final ip = item['address']?.toString() ?? '-';
                              final mac =
                                  item['mac-address']?.toString() ?? '-';
                              final uptime = item['uptime']?.toString() ?? '-';
                              final timeLeft =
                                  item['session-time-left']?.toString();
                              final bytesIn = _formatBytes(item['bytes-in']);
                              final bytesOut = _formatBytes(item['bytes-out']);

                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  side: BorderSide(
                                    color: isDark
                                        ? const Color(0xFF334155)
                                        : const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          const CircleAvatar(
                                            backgroundColor: AppColors.success,
                                            radius: 18,
                                            child: Icon(Icons.person,
                                                color: Colors.white, size: 20),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Wrap(
                                                  spacing: 6,
                                                  runSpacing: 4,
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment.center,
                                                  children: [
                                                    Text(
                                                      username,
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 15.5,
                                                        fontFamily: 'monospace',
                                                      ),
                                                    ),
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          horizontal: 8,
                                                          vertical: 2),
                                                      decoration: BoxDecoration(
                                                        color: brandPreset
                                                            .primary
                                                            .withValues(
                                                                alpha: 0.14),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(8),
                                                        border: Border.all(
                                                          color: brandPreset
                                                              .primary
                                                              .withValues(
                                                                  alpha: 0.35),
                                                        ),
                                                      ),
                                                      child: Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          Icon(
                                                            Icons.lan_outlined,
                                                            size: 12,
                                                            color: isDark
                                                                ? brandPreset
                                                                    .secondary
                                                                : brandPreset
                                                                    .primary,
                                                          ),
                                                          const SizedBox(
                                                              width: 4),
                                                          Text(
                                                            server,
                                                            style: TextStyle(
                                                              fontSize: 11,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .bold,
                                                              color: isDark
                                                                  ? brandPreset
                                                                      .secondary
                                                                  : brandPreset
                                                                      .primary,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                Wrap(
                                                  spacing: 10,
                                                  runSpacing: 2,
                                                  children: [
                                                    Text(
                                                      'IP: $ip',
                                                      style: const TextStyle(
                                                        fontSize: 11.5,
                                                        fontFamily: 'monospace',
                                                        color: AppColors
                                                            .textSecondary,
                                                      ),
                                                    ),
                                                    Text(
                                                      'MAC: $mac',
                                                      style: const TextStyle(
                                                        fontSize: 11.5,
                                                        fontFamily: 'monospace',
                                                        color: AppColors
                                                            .textSecondary,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          ElevatedButton.icon(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: AppColors.danger,
                                              foregroundColor: Colors.white,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 7),
                                              minimumSize: const Size(0, 34),
                                              shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(8)),
                                            ),
                                            onPressed: () => _confirmKick(
                                                context, id, username),
                                            icon: const Icon(
                                                Icons.power_settings_new,
                                                size: 15),
                                            label: const Text('فصل',
                                                style: TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight:
                                                        FontWeight.bold)),
                                          ),
                                        ],
                                      ),
                                      const Divider(height: 16),
                                      Wrap(
                                        spacing: 12,
                                        runSpacing: 6,
                                        alignment: WrapAlignment.spaceBetween,
                                        children: [
                                          _miniMetric(Icons.timer_outlined,
                                              'المستخدم', uptime),
                                          if (timeLeft != null &&
                                              timeLeft.isNotEmpty)
                                            _miniMetric(
                                                Icons.hourglass_bottom_rounded,
                                                'المتبقي',
                                                timeLeft),
                                          _miniMetric(Icons.arrow_downward,
                                              'تنزيل', bytesOut),
                                          _miniMetric(Icons.arrow_upward, 'رفع',
                                              bytesIn),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                ),
              ],
            ),
    );
  }

  Widget _miniMetric(IconData icon, String label, String value) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: AppColors.textSecondary),
        const SizedBox(width: 3),
        Text(
          '$label: ',
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.bold,
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }

  Future<void> _confirmKick(
      BuildContext context, String id, String username) async {
    final session = ref.read(sessionControllerProvider).session;
    if (session != null && !session.canModifyData) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            RouterSession.deniedMessageFor(RouterActionPermission.modifyData),
          ),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('فصل المشترك المتصل'),
        content: Text('هل تريد فصل المشترك ($username) من الشبكة الآن؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('فصل الآن'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await ref
          .read(hotspotControllerProvider.notifier)
          .kickUser(id, username);
    }
  }
}
