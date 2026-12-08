// lib/component/NativeAdWidget.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../main.dart';
import '../utils/Extensions/context_extensions.dart';
import '../utils/Extensions/shared_pref.dart';
import '../utils/constant.dart';
import 'AdMobComponent.dart';

class NativeAdWidget extends StatefulWidget {
  const NativeAdWidget({super.key});

  @override
  _NativeAdWidgetState createState() => _NativeAdWidgetState();
}

class _NativeAdWidgetState extends State<NativeAdWidget> {
  NativeAd? _nativeAd;
  bool _isLoaded = false;

  @override
  void initState() {
    super.initState();
    if (!authStore.isPremiumUser && getStringAsync(ADD_TYPE) != NONE) {
      _loadNativeAd();
    }
  }

  void _loadNativeAd() {
    final adUnitId = getNativeAdUnitId();
    if (adUnitId == null || adUnitId.isEmpty) return;

    final listener = NativeAdListener(
      onAdLoaded: (_) {
        if (mounted) setState(() => _isLoaded = true);
      },
      onAdFailedToLoad: (ad, err) {
        debugPrint('Native Ad failed to load: $err');
        ad.dispose();
        _nativeAd = null;
      },
    );

    if (Platform.isIOS) {
      // iOS uses Google Mobile Ads built-in NativeTemplateStyle (no custom Swift factory needed).
      _nativeAd = NativeAd(
        adUnitId: adUnitId,
        request: const AdRequest(),
        listener: listener,
        nativeTemplateStyle: NativeTemplateStyle(
          templateType: TemplateType.small,
          cornerRadius: 12.0,
        ),
      )..load();
    } else {
      // Android uses the custom XML factory registered in MainActivity.kt.
      _nativeAd = NativeAd(
        adUnitId: adUnitId,
        factoryId: 'listTileFactory',
        request: const AdRequest(),
        listener: listener,
      )..load();
    }
  }

  @override
  void dispose() {
    _nativeAd?.dispose();
    _nativeAd = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (authStore.isPremiumUser) return const SizedBox.shrink();
    if (!_isLoaded || _nativeAd == null) return const SizedBox.shrink();

    return Container(
      height: Platform.isIOS ? 120 : 160,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: context.cardColor,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4, spreadRadius: 0),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: AdWidget(ad: _nativeAd!),
      ),
    );
  }
}
