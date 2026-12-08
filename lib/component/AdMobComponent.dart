import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../main.dart';
import '../utils/Extensions/shared_pref.dart';
import '../utils/constant.dart';

InterstitialAd? interstitialAd;
bool _isInterstitialLoading = false;
int _interstitialRetryAttempt = 0;
DateTime? _lastInterstitialShownAt;

/// Minimum seconds between non-PDF interstitial ads to protect UX and AdMob policy health.
const int _interstitialCooldownSeconds = 45;

Future<void> adShow({bool bypassCooldown = false}) async {
  if (authStore.isPremiumUser) return;

  if (!bypassCooldown && _lastInterstitialShownAt != null) {
    final elapsed = DateTime.now().difference(_lastInterstitialShownAt!).inSeconds;
    if (elapsed < _interstitialCooldownSeconds) {
      if (interstitialAd == null) createInterstitialAd();
      return;
    }
  }

  final adToShow = interstitialAd;
  if (adToShow == null) {
    debugPrint('Interstitial ad not ready yet; preloading for next transition.');
    createInterstitialAd();
    return;
  }

  // Clear global reference immediately so a disposed/in-flight ad can never be shown twice.
  interstitialAd = null;
  _lastInterstitialShownAt = DateTime.now();

  adToShow.fullScreenContentCallback = FullScreenContentCallback(
    onAdShowedFullScreenContent: (InterstitialAd ad) {
      debugPrint('InterstitialAd showed full screen content.');
    },
    onAdDismissedFullScreenContent: (InterstitialAd ad) {
      debugPrint('InterstitialAd dismissed; preloading next ad.');
      ad.dispose();
      createInterstitialAd();
    },
    onAdFailedToShowFullScreenContent: (InterstitialAd ad, AdError error) {
      debugPrint('InterstitialAd failed to show: $error');
      ad.dispose();
      createInterstitialAd();
    },
  );

  try {
    await adToShow.show();
  } catch (e) {
    debugPrint('InterstitialAd.show exception: $e');
    adToShow.dispose();
    createInterstitialAd();
  }
}

void createInterstitialAd() {
  if (authStore.isPremiumUser) return;
  if (interstitialAd != null || _isInterstitialLoading) return;

  final adUnitId = getInterstitialAdUnitId();
  if (adUnitId == null || adUnitId.isEmpty) return;

  _isInterstitialLoading = true;
  InterstitialAd.load(
    adUnitId: adUnitId,
    request: const AdRequest(),
    adLoadCallback: InterstitialAdLoadCallback(
      onAdLoaded: (InterstitialAd ad) {
        debugPrint('InterstitialAd loaded.');
        _isInterstitialLoading = false;
        _interstitialRetryAttempt = 0;
        if (authStore.isPremiumUser) {
          ad.dispose();
          return;
        }
        interstitialAd?.dispose();
        interstitialAd = ad;
      },
      onAdFailedToLoad: (LoadAdError error) {
        debugPrint('InterstitialAd failed to load: $error');
        _isInterstitialLoading = false;
        interstitialAd = null;
        if (_interstitialRetryAttempt < 3) {
          _interstitialRetryAttempt++;
          final delaySeconds = _interstitialRetryAttempt * 10;
          Future.delayed(Duration(seconds: delaySeconds), () {
            createInterstitialAd();
          });
        }
      },
    ),
  );
}

String? getInterstitialAdUnitId() {
  if (kDebugMode) {
    if (Platform.isIOS) return adMobTestInterstitialIdIos;
    if (Platform.isAndroid) return adMobTestInterstitialId;
  }
  if (Platform.isIOS) {
    final saved = getStringAsync(ADMOB_INTERSTITIAL_ID_IOS).trim();
    return saved.isNotEmpty ? saved : adMobInterstitialIdIos;
  } else if (Platform.isAndroid) {
    final saved = getStringAsync(ADMOB_INTERSTITIAL_ID).trim();
    return saved.isNotEmpty ? saved : adMobInterstitialId;
  }
  return null;
}

String? getBannerAdUnitId() {
  if (kDebugMode) {
    if (Platform.isIOS) return adMobTestBannerIdIos;
    if (Platform.isAndroid) return adMobTestBannerId;
  }
  if (Platform.isIOS) {
    final saved = getStringAsync(ADMOB_BANNER_ID_IOS).trim();
    return saved.isNotEmpty ? saved : adMobBannerIdIos;
  } else if (Platform.isAndroid) {
    final saved = getStringAsync(ADMOB_BANNER_ID).trim();
    return saved.isNotEmpty ? saved : adMobBannerId;
  }
  return null;
}

String? getNativeAdUnitId() {
  if (kDebugMode) {
    if (Platform.isIOS) return adMobTestNativeIdIos;
    if (Platform.isAndroid) return adMobTestNativeId;
  }
  if (Platform.isIOS) {
    final saved = getStringAsync(ADMOB_NATIVE_ID_IOS).trim();
    return saved.isNotEmpty ? saved : adMobNativeIdIos;
  } else if (Platform.isAndroid) {
    final saved = getStringAsync(ADMOB_NATIVE_ID).trim();
    return saved.isNotEmpty ? saved : adMobNativeId;
  }
  return null;
}

RewardedAd? rewardedAd;
bool _isRewardedLoading = false;
int _rewardedRetryAttempt = 0;

String? getRewardedAdUnitId() {
  if (kDebugMode) {
    if (Platform.isIOS) return adMobTestRewardedIdIos;
    if (Platform.isAndroid) return adMobTestRewardedId;
  }
  if (Platform.isIOS) {
    final saved = getStringAsync(ADMOB_REWARDED_ID_IOS).trim();
    return saved.isNotEmpty ? saved : adMobRewardedIdIos;
  } else if (Platform.isAndroid) {
    final saved = getStringAsync(ADMOB_REWARDED_ID).trim();
    return saved.isNotEmpty ? saved : adMobRewardedId;
  }
  return null;
}

void createRewardedAd() {
  if (rewardedAd != null || _isRewardedLoading) return;

  final adUnitId = getRewardedAdUnitId();
  if (adUnitId == null || adUnitId.isEmpty) return;

  _isRewardedLoading = true;
  RewardedAd.load(
    adUnitId: adUnitId,
    request: const AdRequest(),
    rewardedAdLoadCallback: RewardedAdLoadCallback(
      onAdLoaded: (RewardedAd ad) {
        _isRewardedLoading = false;
        _rewardedRetryAttempt = 0;
        rewardedAd?.dispose();
        rewardedAd = ad;
      },
      onAdFailedToLoad: (LoadAdError error) {
        debugPrint('RewardedAd failed to load: $error');
        _isRewardedLoading = false;
        rewardedAd = null;
        if (_rewardedRetryAttempt < 3) {
          _rewardedRetryAttempt++;
          final delaySeconds = _rewardedRetryAttempt * 10;
          Future.delayed(Duration(seconds: delaySeconds), () {
            createRewardedAd();
          });
        }
      },
    ),
  );
}

bool showRewardedAd({required Function onUserEarnedReward}) {
  final adToShow = rewardedAd;
  if (adToShow == null) {
    _rewardedRetryAttempt = 0;
    createRewardedAd();
    return false;
  }

  rewardedAd = null;
  adToShow.fullScreenContentCallback = FullScreenContentCallback(
    onAdDismissedFullScreenContent: (RewardedAd ad) {
      ad.dispose();
      createRewardedAd();
    },
    onAdFailedToShowFullScreenContent: (RewardedAd ad, AdError error) {
      debugPrint('RewardedAd failed to show: $error');
      ad.dispose();
      createRewardedAd();
    },
  );

  adToShow.show(onUserEarnedReward: (AdWithoutView ad, RewardItem reward) {
    onUserEarnedReward();
  });
  return true;
}
