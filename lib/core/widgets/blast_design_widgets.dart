// lib/core/widgets/blast_design_widgets.dart
// Komponen reusable Design System BlastSafe 2.0 (Fase 10B.1):
// BlastHairlineDivider, BlastAvatar, BlastStatStrip, BlastSettingsGroup,
// BlastSettingsTile, dan BlastHeroWeatherBanner (Light & Dark Mode).

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../models/blast_models.dart';
import 'status_badges.dart';

class BlastHairlineDivider extends StatelessWidget {
  final double indent;
  final double endIndent;

  const BlastHairlineDivider({
    super.key,
    this.indent = 0,
    this.endIndent = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 0.75,
      indent: indent,
      endIndent: endIndent,
      color: AppColors.hairlineOf(context),
    );
  }
}

class BlastAvatar extends StatelessWidget {
  final String name;
  final String? imageUrl;
  final double radius;
  final bool showRing;
  final Color? ringColor;
  final VoidCallback? onTap;

  const BlastAvatar({
    super.key,
    required this.name,
    this.imageUrl,
    this.radius = 20,
    this.showRing = false,
    this.ringColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final initial = trimmed.isNotEmpty ? trimmed[0].toUpperCase() : 'W';
    final hasHttp = imageUrl != null && imageUrl!.trim().startsWith('http');
    final isDark = AppColors.isDark(context);

    final decodePx = (radius * 2 * 3).round().clamp(96, 360);

    Widget avatar = CircleAvatar(
      radius: radius,
      backgroundColor: isDark
          ? AppColors.primaryDarkMode.withOpacity(0.22)
          : AppColors.primaryContainer,
      backgroundImage: hasHttp
          ? CachedNetworkImageProvider(
              imageUrl!,
              maxWidth: decodePx,
              maxHeight: decodePx,
            )
          : null,
      child: !hasHttp
          ? Text(
              initial,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: radius * 0.78,
                fontWeight: FontWeight.w700,
                color: AppColors.primaryOf(context),
              ),
            )
          : null,
    );

    if (showRing) {
      avatar = Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: ringColor ?? AppColors.primaryOf(context),
            width: 1.8,
          ),
        ),
        child: avatar,
      );
    }

    if (onTap == null) return avatar;
    return Semantics(
      button: true,
      label: 'Avatar $name',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: avatar,
        ),
      ),
    );
  }
}

class BlastStatItem {
  final String label;
  final String value;
  final Color? valueColor;

  const BlastStatItem({
    required this.label,
    required this.value,
    this.valueColor,
  });
}

class BlastStatStrip extends StatelessWidget {
  final List<BlastStatItem> items;

  const BlastStatStrip({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtleOf(context),
        border: Border.symmetric(
          horizontal: BorderSide(
            color: AppColors.hairlineOf(context),
            width: 0.75,
          ),
        ),
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Container(
                width: 0.75,
                height: 28,
                color: AppColors.hairlineOf(context),
              ),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    items[i].value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.titleL.copyWith(
                      color: items[i].valueColor ??
                          AppColors.textPrimaryOf(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    items[i].label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class BlastSettingsGroup extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const BlastSettingsGroup({
    super.key,
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
          child: Text(
            title.toUpperCase(),
            style: AppTypography.labelS.copyWith(
              letterSpacing: 0.7,
              color: AppColors.textMutedOf(context),
            ),
          ),
        ),
        for (var i = 0; i < children.length; i++) ...[
          children[i],
          if (i < children.length - 1) const BlastHairlineDivider(indent: 56),
        ],
        const BlastHairlineDivider(),
      ],
    );
  }
}

class BlastSettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Color? iconColor;
  final Color? titleColor;
  final VoidCallback? onTap;

  const BlastSettingsTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.iconColor,
    this.titleColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Icon(
                icon,
                size: 22,
                color: iconColor ?? AppColors.textPrimaryOf(context),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: AppTypography.titleS.copyWith(
                        color: titleColor ?? AppColors.textPrimaryOf(context),
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: AppTypography.bodyS.copyWith(
                          color: AppColors.textSecondaryOf(context),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null)
                trailing!
              else if (onTap != null)
                Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textMutedOf(context),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Banner ringkas Beranda yang memisahkan secara jelas:
/// 1) Data Cuaca Resmi BMKG
/// 2) Status Banjir Resmi Kecamatan (Admin)
class BlastHeroWeatherBanner extends StatelessWidget {
  final String districtName;
  final DistrictFloodLevel floodLevel;
  final String? temperatureText;
  final String weatherDescription;
  final String? updatedAtText;
  final bool weatherUnavailable;
  final VoidCallback? onTapWeather;
  final VoidCallback? onTapDistrict;

  const BlastHeroWeatherBanner({
    super.key,
    required this.districtName,
    required this.floodLevel,
    this.temperatureText,
    required this.weatherDescription,
    this.updatedAtText,
    this.weatherUnavailable = false,
    this.onTapWeather,
    this.onTapDistrict,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceSubtleDark : AppColors.primaryDark,
        borderRadius: BorderRadius.circular(20),
        border: isDark
            ? Border.all(color: AppColors.hairlineDark, width: 0.75)
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: onTapDistrict,
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 16,
                          color: Colors.white70,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Kec. $districtName',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.titleS.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: Colors.white70,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FloodStatusBadge(level: floodLevel),
            ],
          ),
          const SizedBox(height: 10),
          InkWell(
            onTap: onTapWeather,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    weatherUnavailable ? '--°' : (temperatureText ?? '--°'),
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 38,
                      height: 1.05,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1.0,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          weatherDescription,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.titleS.copyWith(
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Prakiraan BMKG Resmi${updatedAtText != null ? ' · $updatedAtText' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodyS.copyWith(
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.white70,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
