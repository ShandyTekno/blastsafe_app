// lib/features/auth/username_availability_field.dart
// Widget input username dengan normalisasi, validasi format, dan pengecekan
// ketersediaan real-time (debounce 500 ms) via Supabase RPC.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_form_field.dart';
import 'auth_controller.dart';

enum UsernameCheckState {
  idle,
  invalidFormat,
  checking,
  available,
  taken,
}

class UsernameAvailabilityField extends StatefulWidget {
  final TextEditingController controller;
  final String? currentUsername;
  final ValueChanged<bool> onValidityChanged;
  final bool enabled;

  const UsernameAvailabilityField({
    super.key,
    required this.controller,
    this.currentUsername,
    required this.onValidityChanged,
    this.enabled = true,
  });

  @override
  State<UsernameAvailabilityField> createState() =>
      _UsernameAvailabilityFieldState();
}

class _UsernameAvailabilityFieldState extends State<UsernameAvailabilityField> {
  static final RegExp _validRegex = RegExp(r'^[a-z0-9._]{3,30}$');

  Timer? _debounce;
  UsernameCheckState _state = UsernameCheckState.idle;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    final initial = widget.controller.text.trim().toLowerCase();
    if (initial.isNotEmpty) {
      _evaluateImmediate(initial);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _evaluateImmediate(String normalized) {
    if (!_validRegex.hasMatch(normalized)) {
      _state = normalized.isEmpty
          ? UsernameCheckState.idle
          : UsernameCheckState.invalidFormat;
      widget.onValidityChanged(false);
      return;
    }
    final own = widget.currentUsername?.trim().toLowerCase();
    if (own != null && own.isNotEmpty && normalized == own) {
      _state = UsernameCheckState.available;
      widget.onValidityChanged(true);
      return;
    }
    _state = UsernameCheckState.checking;
    widget.onValidityChanged(false);
  }

  void _onChanged(String raw) {
    _debounce?.cancel();
    final normalized = raw.trim().toLowerCase();
    setState(() => _evaluateImmediate(normalized));

    if (_state != UsernameCheckState.checking) return;

    final reqId = ++_seq;
    _debounce = Timer(const Duration(milliseconds: 500), () async {
      if (!mounted) return;
      final available =
          await context.read<AuthController>().checkUsernameAvailability(
                normalized,
              );
      if (!mounted || reqId != _seq) return;
      setState(() {
        _state = available
            ? UsernameCheckState.available
            : UsernameCheckState.taken;
      });
      widget.onValidityChanged(available);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IgnorePointer(
          ignoring: !widget.enabled,
          child: BlastTextField(
            label: 'Username',
            hint: 'tanpa spasi, mis. andipratama',
            controller: widget.controller,
            requiredField: true,
            prefixIcon: const Icon(Icons.alternate_email_rounded),
            onChanged: _onChanged,
            validator: (v) {
              final val = (v ?? '').trim().toLowerCase();
              if (val.length < 3) return 'Username minimal 3 karakter';
              if (!_validRegex.hasMatch(val)) {
                return 'Hanya huruf, angka, titik, dan garis bawah (maks. 30)';
              }
              if (_state == UsernameCheckState.taken) {
                return 'Username sudah digunakan pengguna lain';
              }
              return null;
            },
          ),
        ),
        if (_state != UsernameCheckState.idle) ...[
          const SizedBox(height: 6),
          _buildStatusRow(),
        ],
      ],
    );
  }

  Widget _buildStatusRow() {
    final isDark = AppColors.isDark(context);
    switch (_state) {
      case UsernameCheckState.idle:
        return const SizedBox.shrink();
      case UsernameCheckState.checking:
        return Row(
          children: [
            const SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 6),
            Text(
              'Memeriksa ketersediaan username...',
              style: AppTypography.bodyS.copyWith(
                color: AppColors.textSecondaryOf(context),
              ),
            ),
          ],
        );
      case UsernameCheckState.available:
        return Row(
          children: [
            Icon(
              Icons.check_circle_outline_rounded,
              size: 15,
              color: isDark ? const Color(0xFF4ADE80) : AppColors.statusAman,
            ),
            const SizedBox(width: 6),
            Text(
              'Username tersedia',
              style: AppTypography.bodyS.copyWith(
                color: isDark ? const Color(0xFF4ADE80) : AppColors.amanText,
              ),
            ),
          ],
        );
      case UsernameCheckState.taken:
        return Row(
          children: [
            Icon(
              Icons.cancel_outlined,
              size: 15,
              color: isDark ? const Color(0xFFF87171) : AppColors.statusBahaya,
            ),
            const SizedBox(width: 6),
            Text(
              'Username sudah digunakan',
              style: AppTypography.bodyS.copyWith(
                color: isDark ? const Color(0xFFF87171) : AppColors.bahayaText,
              ),
            ),
          ],
        );
      case UsernameCheckState.invalidFormat:
        return Row(
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 15,
              color: isDark ? const Color(0xFFFBBF24) : AppColors.statusWaspada,
            ),
            const SizedBox(width: 6),
            Text(
              'Format username tidak valid (3–30 huruf/angka/titik/_)',
              style: AppTypography.bodyS.copyWith(
                color: isDark ? const Color(0xFFFBBF24) : AppColors.waspadaText,
              ),
            ),
          ],
        );
    }
  }
}
