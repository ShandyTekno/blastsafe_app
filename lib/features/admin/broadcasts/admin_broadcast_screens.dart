// lib/features/admin/broadcasts/admin_broadcast_screens.dart
// Pusat Pengelolaan Broadcast & Notifikasi Admin (b6_pusat_pengelolaan_notifikasi s/d b6_detail_notifikasi_admin).

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../app/configuration/app_config.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/models/blast_models.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/status_badges.dart';
import '../../auth/auth_controller.dart';
import '../../notifications/notification_controller.dart';
import '../../notifications/notification_models.dart';
import '../../public_data/public_data_controller.dart';

class AdminBroadcastHubScreen extends StatefulWidget {
  const AdminBroadcastHubScreen({super.key});

  @override
  State<AdminBroadcastHubScreen> createState() =>
      _AdminBroadcastHubScreenState();
}

class _AdminBroadcastHubScreenState extends State<AdminBroadcastHubScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<NotificationController>().loadBroadcastHistory();
    });
  }

  @override
  Widget build(BuildContext context) {
    final notifCtrl = context.watch<NotificationController>();
    final history = notifCtrl.broadcastHistory;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const Text('Pusat Pengumuman & Broadcast')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminBroadcastFormScreen(),
          ),
        ),
        icon: const Icon(Icons.campaign_rounded),
        label: const Text('Buat Pengumuman'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppConfig.pushFcmEnabled
                  ? AppColors.amanSoft
                  : AppColors.infoSoft,
              borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
            ),
            child: Row(
              children: [
                Icon(
                  AppConfig.pushFcmEnabled
                      ? Icons.notifications_active_outlined
                      : Icons.info_outline_rounded,
                  color: AppConfig.pushFcmEnabled
                      ? AppColors.amanText
                      : AppColors.infoText,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    AppConfig.pushFcmEnabled
                        ? 'FCM Push aktif. Broadcast akan dikirim ke inbox aplikasi dan push notification.'
                        : 'FCM Push belum dikonfigurasi (FEATURE_PUSH_FCM_ENABLED=false). Broadcast tetap tersimpan ke inbox aplikasi tanpa memalsukan status push.',
                    style: AppTypography.bodyS.copyWith(
                      color: AppConfig.pushFcmEnabled
                          ? AppColors.amanText
                          : AppColors.infoText,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Riwayat Pengiriman (${history.length})',
            style: AppTypography.titleL,
          ),
          const SizedBox(height: 10),
          if (history.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
                border: Border.all(color: AppColors.outline),
              ),
              child: Text(
                'Belum ada riwayat broadcast yang dikirim.',
                style: AppTypography.bodyS.copyWith(
                  color: AppColors.onSurfaceSecondary,
                ),
              ),
            )
          else
            ...history.map(
              (c) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: InkWell(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          AdminBroadcastDetailScreen(campaign: c),
                    ),
                  ),
                  borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceCard,
                      borderRadius: BorderRadius.circular(
                        BlastSafeTheme.radiusMd,
                      ),
                      border: Border.all(color: AppColors.outline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                c.title,
                                style: AppTypography.bodyL.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            BlastBadge(
                              label: c.priority.toUpperCase(),
                              backgroundColor: c.priority == 'darurat'
                                  ? AppColors.bahayaSoft
                                  : AppColors.waspadaSoft,
                              foregroundColor: c.priority == 'darurat'
                                  ? AppColors.bahayaText
                                  : AppColors.waspadaText,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          c.message,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodyS.copyWith(
                            color: AppColors.onSurfaceSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${c.targetAllUsers ? "Semua Pengguna" : "${c.targetDistrictIds.length} Kecamatan"} · ${c.deliveryStatus.label}',
                          style: AppTypography.bodyS.copyWith(
                            fontSize: 11.5,
                            color: AppColors.onSurfaceMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class AdminBroadcastFormScreen extends StatefulWidget {
  const AdminBroadcastFormScreen({super.key});

  @override
  State<AdminBroadcastFormScreen> createState() =>
      _AdminBroadcastFormScreenState();
}

class _AdminBroadcastFormScreenState extends State<AdminBroadcastFormScreen> {
  final _titleCtrl = TextEditingController();
  final _messageCtrl = TextEditingController();
  NotificationCategory _category = NotificationCategory.peringatan;
  String _priority = 'penting';
  bool _targetAllUsers = true;
  List<String> _selectedDistrictIds = [];
  late final String _idempotencyKey;

  @override
  void initState() {
    super.initState();
    _idempotencyKey = 'bc_key_${DateTime.now().microsecondsSinceEpoch}';
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  Future<void> _selectDistricts() async {
    final districts = context.read<PublicDataController>().districts;
    final picked = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _DistrictMultiSelectSheet(
        districts: districts,
        initialSelected: _selectedDistrictIds,
      ),
    );
    if (picked != null) {
      setState(() => _selectedDistrictIds = picked);
    }
  }

  void _openPreview() {
    if (_titleCtrl.text.trim().isEmpty || _messageCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Judul dan isi pengumuman wajib diisi.'),
        ),
      );
      return;
    }
    if (!_targetAllUsers && _selectedDistrictIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih minimal satu kecamatan target.'),
        ),
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdminBroadcastPreviewScreen(
          idempotencyKey: _idempotencyKey,
          title: _titleCtrl.text.trim(),
          message: _messageCtrl.text.trim(),
          category: _category,
          priority: _priority,
          targetAllUsers: _targetAllUsers,
          targetDistrictIds: List.from(_selectedDistrictIds),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const Text('Buat Pengumuman')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: _titleCtrl,
            decoration: const InputDecoration(labelText: 'Judul Pengumuman'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _messageCtrl,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'Isi Pesan'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<NotificationCategory>(
            value: _category,
            decoration: const InputDecoration(labelText: 'Kategori'),
            items: const [
              DropdownMenuItem(
                value: NotificationCategory.peringatan,
                child: Text('Peringatan Resmi'),
              ),
              DropdownMenuItem(
                value: NotificationCategory.kejadianSekitar,
                child: Text('Informasi Kejadian Wilayah'),
              ),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _category = v);
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _priority,
            decoration: const InputDecoration(labelText: 'Prioritas'),
            items: const [
              DropdownMenuItem(value: 'normal', child: Text('Normal (Info)')),
              DropdownMenuItem(value: 'penting', child: Text('Penting')),
              DropdownMenuItem(value: 'darurat', child: Text('Darurat')),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _priority = v);
            },
          ),
          const SizedBox(height: 16),
          Text('Target Audiens', style: AppTypography.titleL),
          RadioListTile<bool>(
            value: true,
            groupValue: _targetAllUsers,
            onChanged: (v) => setState(() => _targetAllUsers = true),
            title: const Text('Seluruh Pengguna Bandar Lampung'),
            contentPadding: EdgeInsets.zero,
          ),
          RadioListTile<bool>(
            value: false,
            groupValue: _targetAllUsers,
            onChanged: (v) => setState(() => _targetAllUsers = false),
            title: const Text('Kecamatan Tertentu'),
            contentPadding: EdgeInsets.zero,
          ),
          if (!_targetAllUsers) ...[
            OutlinedButton.icon(
              onPressed: _selectDistricts,
              icon: const Icon(Icons.location_city_outlined),
              label: Text(
                _selectedDistrictIds.isEmpty
                    ? 'Pilih Kecamatan Target'
                    : '${_selectedDistrictIds.length} Kecamatan Dipilih',
              ),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 20),
          BlastPrimaryButton(
            label: 'Pratinjau Notifikasi',
            icon: Icons.visibility_outlined,
            onPressed: _openPreview,
          ),
        ],
      ),
    );
  }
}

class AdminBroadcastPreviewScreen extends StatefulWidget {
  final String idempotencyKey;
  final String title;
  final String message;
  final NotificationCategory category;
  final String priority;
  final bool targetAllUsers;
  final List<String> targetDistrictIds;

  const AdminBroadcastPreviewScreen({
    super.key,
    required this.idempotencyKey,
    required this.title,
    required this.message,
    required this.category,
    required this.priority,
    required this.targetAllUsers,
    required this.targetDistrictIds,
  });

  @override
  State<AdminBroadcastPreviewScreen> createState() =>
      _AdminBroadcastPreviewScreenState();
}

class _AdminBroadcastPreviewScreenState
    extends State<AdminBroadcastPreviewScreen> {
  bool _sending = false;

  Future<void> _confirmAndSend() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Konfirmasi Pengiriman Broadcast'),
        content: Text(
          'Pengumuman "${widget.title}" akan dikirim ke '
          '${widget.targetAllUsers ? "seluruh pengguna" : "${widget.targetDistrictIds.length} kecamatan terpilih"}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Kirim Sekarang'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _sending = true);
    final admin = context.read<AuthController>().session;
    final sent = await context.read<NotificationController>().sendAdminBroadcast(
          idempotencyKey: widget.idempotencyKey,
          title: widget.title,
          message: widget.message,
          category: widget.category,
          priority: widget.priority,
          targetAllUsers: widget.targetAllUsers,
          targetDistrictIds: widget.targetDistrictIds,
          admin: admin,
        );
    if (!mounted) return;
    setState(() => _sending = false);

    if (sent != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Broadcast disimpan: ${sent.deliveryStatus.label}')),
      );
      Navigator.of(context).pop();
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal mengirim broadcast.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const Text('Pratinjau Notifikasi')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.infoSoft,
              borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
            ),
            child: Text(
              'Mode pratinjau tidak mengirimkan notifikasi ke pengguna. Tekan Kirim Broadcast untuk melanjutkan.',
              style: AppTypography.bodyS.copyWith(color: AppColors.infoText),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
              border: Border.all(color: AppColors.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BlastBadge(
                  label: '${widget.category.label} · ${widget.priority.toUpperCase()}',
                  backgroundColor: AppColors.waspadaSoft,
                  foregroundColor: AppColors.waspadaText,
                ),
                const SizedBox(height: 10),
                Text(widget.title, style: AppTypography.headlineM),
                const SizedBox(height: 8),
                Text(widget.message, style: AppTypography.bodyL),
                const Divider(height: 22),
                Text(
                  'Target: ${widget.targetAllUsers ? "Semua Pengguna" : "${widget.targetDistrictIds.length} Kecamatan Terpilih"}',
                  style: AppTypography.bodyS.copyWith(
                    color: AppColors.onSurfaceSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          BlastPrimaryButton(
            label: 'Kirim Broadcast',
            icon: Icons.send_rounded,
            isLoading: _sending,
            onPressed: _confirmAndSend,
          ),
        ],
      ),
    );
  }
}

class AdminBroadcastDetailScreen extends StatelessWidget {
  final BroadcastCampaign campaign;
  const AdminBroadcastDetailScreen({super.key, required this.campaign});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const Text('Detail Pengiriman')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
              border: Border.all(color: AppColors.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(campaign.title, style: AppTypography.headlineM),
                const SizedBox(height: 8),
                Text(campaign.message, style: AppTypography.bodyL),
                const Divider(height: 22),
                Text('Pengirim: ${campaign.createdByName}'),
                Text(
                  'Waktu: ${DateFormat('dd MMM yyyy HH:mm', 'id_ID').format(campaign.createdAt)}',
                ),
                Text(
                  'Target: ${campaign.targetAllUsers ? "Seluruh Pengguna" : campaign.targetDistrictIds.join(", ")}',
                ),
                const SizedBox(height: 8),
                BlastBadge(
                  label: campaign.deliveryStatus.label,
                  backgroundColor: AppColors.infoSoft,
                  foregroundColor: AppColors.infoText,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DistrictMultiSelectSheet extends StatefulWidget {
  final List<DistrictInfo> districts;
  final List<String> initialSelected;

  const _DistrictMultiSelectSheet({
    required this.districts,
    required this.initialSelected,
  });

  @override
  State<_DistrictMultiSelectSheet> createState() =>
      _DistrictMultiSelectSheetState();
}

class _DistrictMultiSelectSheetState extends State<_DistrictMultiSelectSheet> {
  late final Set<String> _selected;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _selected = widget.initialSelected.toSet();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = widget.districts.where((d) {
      if (_query.trim().isEmpty) return true;
      return d.name.toLowerCase().contains(_query.trim().toLowerCase());
    }).toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: SizedBox(
          height: 440,
          child: Column(
            children: [
              Text('Pilih Kecamatan Target', style: AppTypography.titleL),
              const SizedBox(height: 10),
              TextField(
                decoration: const InputDecoration(
                  hintText: 'Cari kecamatan...',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (_, idx) {
                    final d = filtered[idx];
                    final checked = _selected.contains(d.id);
                    return CheckboxListTile(
                      value: checked,
                      title: Text(d.name),
                      onChanged: (v) {
                        setState(() {
                          if (v == true) {
                            _selected.add(d.id);
                          } else {
                            _selected.remove(d.id);
                          }
                        });
                      },
                    );
                  },
                ),
              ),
              BlastPrimaryButton(
                label: 'Terapkan (${_selected.length} Kecamatan)',
                onPressed: () => Navigator.of(context).pop(_selected.toList()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
