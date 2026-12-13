import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../main.dart';
import '../utils/Extensions/shared_pref.dart';
import '../utils/constant.dart';

bool _mobileAdsInitialized = false;
bool _umpConsentStarted = false;
bool _isFullScreenAdShowing = false;
DateTime? _lastFullScreenAdDismissedAt;

/// Runs Google UMP (GDPR/EEA) consent check and initializes MobileAds SDK once.
/// Safe to call at app startup: non-blocking with a timeout fallback so startup never hangs.
Future<void> initializeAdsWithConsent() async {
  if (_umpConsentStarted) return;
  _umpConsentStarted = true;

  // Fallback timer ensures MobileAds initializes even if UMP network request stalls.
  final fallbackTimer = Timer(const Duration(seconds: 5), () {
    _initializeMobileAdsOnce();
  });

  try {
    final params = ConsentRequestParameters();
    ConsentInformation.instance.requestConsentInfoUpdate(
      params,
      () async {
        try {
          ConsentForm.loadAndShowConsentFormIfRequired((FormError? formError) {
            if (formError != null) {
              debugPrint('[UMP] ConsentForm error: ${formError.errorCode} ${formError.message}');
            }
            fallbackTimer.cancel();
            _initializeMobileAdsOnce();
          });
        } catch (e) {
          debugPrint('[UMP] loadAndShowConsentFormIfRequired exception: $e');
          fallbackTimer.cancel();
          _initializeMobileAdsOnce();
        }
      },
      (FormError error) {
        debugPrint('[UMP] ConsentInfoUpdate error: ${error.errorCode} ${error.message}');
        fallbackTimer.cancel();
        _initializeMobileAdsOnce();
      },
    );
  } catch (e) {
    debugPrint('[UMP] requestConsentInfoUpdate exception: $e');
    fallbackTimer.cancel();
    _initializeMobileAdsOnce();
  }
}

Future<void> _initializeMobileAdsOnce() async {
  if (_mobileAdsInitialized) return;
  _mobileAdsInitialized = true;
  try {
    final status = await MobileAds.instance.initialize();
    status.adapterStatuses.forEach((key, value) {
      debugPrint('[AdMob] Adapter $key: ${value.state} (${value.description})');
    });
    // Preload App Open ad once SDK is initialized for non-premium users
    if (!authStore.isPremiumUser) {
      loadAppOpenAd();
    }
  } catch (e) {
    debugPrint('[AdMob] MobileAds.initialize error: $e');
  }
}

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
  _isFullScreenAdShowing = true;

  adToShow.fullScreenContentCallback = FullScreenContentCallback(
    onAdShowedFullScreenContent: (InterstitialAd ad) {
      debugPrint('InterstitialAd showed full screen content.');
    },
    onAdDismissedFullScreenContent: (InterstitialAd ad) {
      debugPrint('InterstitialAd dismissed; preloading next ad.');
      _isFullScreenAdShowing = false;
      _lastFullScreenAdDismissedAt = DateTime.now();
      ad.dispose();
      createInterstitialAd();
    },
    onAdFailedToShowFullScreenContent: (InterstitialAd ad, AdError error) {
      debugPrint('InterstitialAd failed to show: $error');
      _isFullScreenAdShowing = false;
      ad.dispose();
      createInterstitialAd();
    },
  );

  try {
    await adToShow.show();
  } catch (e) {
    debugPrint('InterstitialAd.show exception: $e');
    _isFullScreenAdShowing = false;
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

/// Loads a RewardedAd on demand if not already cached and shows it immediately.
/// Avoids wasteful startup preloading so AdMob Rewarded show rate stays high.
Future<bool> loadAndShowRewardedAd({required Function onUserEarnedReward}) async {
  if (rewardedAd != null) {
    return showRewardedAd(onUserEarnedReward: onUserEarnedReward);
  }

  final adUnitId = getRewardedAdUnitId();
  if (adUnitId == null || adUnitId.isEmpty) return false;

  final completer = Completer<RewardedAd?>();
  _isRewardedLoading = true;
  RewardedAd.load(
    adUnitId: adUnitId,
    request: const AdRequest(),
    rewardedAdLoadCallback: RewardedAdLoadCallback(
      onAdLoaded: (RewardedAd ad) {
        _isRewardedLoading = false;
        _rewardedRetryAttempt = 0;
        if (!completer.isCompleted) {
          completer.complete(ad);
        } else {
          ad.dispose();
        }
      },
      onAdFailedToLoad: (LoadAdError error) {
        debugPrint('RewardedAd on-demand load failed: $error');
        _isRewardedLoading = false;
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      },
    ),
  );

  final loadedAd = await completer.future.timeout(
    const Duration(seconds: 8),
    onTimeout: () {
      _isRewardedLoading = false;
      return null;
    },
  );
  if (loadedAd == null) return false;

  rewardedAd?.dispose();
  rewardedAd = loadedAd;
  return showRewardedAd(onUserEarnedReward: onUserEarnedReward);
}

bool showRewardedAd({required Function onUserEarnedReward}) {
  final adToShow = rewardedAd;
  if (adToShow == null) {
    _rewardedRetryAttempt = 0;
    createRewardedAd();
    return false;
  }

  rewardedAd = null;
  _isFullScreenAdShowing = true;
  adToShow.fullScreenContentCallback = FullScreenContentCallback(
    onAdDismissedFullScreenContent: (RewardedAd ad) {
      _isFullScreenAdShowing = false;
      _lastFullScreenAdDismissedAt = DateTime.now();
      ad.dispose();
    },
    onAdFailedToShowFullScreenContent: (RewardedAd ad, AdError error) {
      debugPrint('RewardedAd failed to show: $error');
      _isFullScreenAdShowing = false;
      ad.dispose();
    },
  );

  adToShow.show(onUserEarnedReward: (AdWithoutView ad, RewardItem reward) {
    onUserEarnedReward();
  });
  return true;
}

// =============================================================================
// App Open Ads (foreground resume with strict UX & AdMob policy safeguards)
// =============================================================================
AppOpenAd? _appOpenAd;
bool _isAppOpenLoading = false;
DateTime? _appOpenLoadedAt;
DateTime? _lastAppOpenShownAt;
DateTime? _appBackgroundedAt;

const Duration _appOpenMaxCacheDuration = Duration(hours: 4);
const int _appOpenMinBackgroundSeconds = 15;
const int _appOpenCooldownSeconds = 300; // 5 minutes (matches AdMob frequency cap)

String? getAppOpenAdUnitId() {
  if (kDebugMode) {
    if (Platform.isIOS) return adMobTestAppOpenIdIos;
    if (Platform.isAndroid) return adMobTestAppOpenId;
  }
  if (Platform.isIOS) return adMobAppOpenIdIos;
  if (Platform.isAndroid) return adMobAppOpenId;
  return null;
}

void onAppBackgrounded() {
  if (_isFullScreenAdShowing) return;
  _appBackgroundedAt = DateTime.now();
}

void loadAppOpenAd() {
  if (authStore.isPremiumUser) return;
  if (_appOpenAd != null || _isAppOpenLoading) return;

  final adUnitId = getAppOpenAdUnitId();
  if (adUnitId == null || adUnitId.isEmpty) return;

  _isAppOpenLoading = true;
  AppOpenAd.load(
    adUnitId: adUnitId,
    request: const AdRequest(),
    adLoadCallback: AppOpenAdLoadCallback(
      onAdLoaded: (AppOpenAd ad) {
        debugPrint('[AdMob] AppOpenAd loaded.');
        _isAppOpenLoading = false;
        if (authStore.isPremiumUser) {
          ad.dispose();
          return;
        }
        _appOpenAd?.dispose();
        _appOpenAd = ad;
        _appOpenLoadedAt = DateTime.now();
      },
      onAdFailedToLoad: (LoadAdError error) {
        debugPrint('[AdMob] AppOpenAd failed to load: $error');
        _isAppOpenLoading = false;
        _appOpenAd = null;
        _appOpenLoadedAt = null;
      },
    ),
  );
}

void showAppOpenAdIfAvailable() {
  if (authStore.isPremiumUser || !authStore.isLoggedIn) return;
  if (!_mobileAdsInitialized || _isFullScreenAdShowing) return;

  // Never trigger right after closing an Interstitial / Rewarded / App Open ad
  if (_lastFullScreenAdDismissedAt != null &&
      DateTime.now().difference(_lastFullScreenAdDismissedAt!).inSeconds < 5) {
    return;
  }

  // Only show after a genuine background return (>= 15s), not quick system overlays/IAP sheets
  final bgAt = _appBackgroundedAt;
  _appBackgroundedAt = null;
  if (bgAt == null ||
      DateTime.now().difference(bgAt).inSeconds < _appOpenMinBackgroundSeconds) {
    if (_appOpenAd == null) loadAppOpenAd();
    return;
  }

  // Respect 5-minute cooldown
  if (_lastAppOpenShownAt != null &&
      DateTime.now().difference(_lastAppOpenShownAt!).inSeconds < _appOpenCooldownSeconds) {
    return;
  }

  final adToShow = _appOpenAd;
  if (adToShow == null) {
    loadAppOpenAd();
    return;
  }

  // Enforce AdMob's 4-hour App Open cache expiration rule
  if (_appOpenLoadedAt != null &&
      DateTime.now().difference(_appOpenLoadedAt!) >= _appOpenMaxCacheDuration) {
    _appOpenAd = null;
    _appOpenLoadedAt = null;
    adToShow.dispose();
    loadAppOpenAd();
    return;
  }

  _appOpenAd = null;
  _appOpenLoadedAt = null;
  _lastAppOpenShownAt = DateTime.now();
  _isFullScreenAdShowing = true;

  adToShow.fullScreenContentCallback = FullScreenContentCallback(
    onAdShowedFullScreenContent: (AppOpenAd ad) {
      debugPrint('[AdMob] AppOpenAd showed full screen content.');
    },
    onAdDismissedFullScreenContent: (AppOpenAd ad) {
      debugPrint('[AdMob] AppOpenAd dismissed.');
      _isFullScreenAdShowing = false;
      _lastFullScreenAdDismissedAt = DateTime.now();
      ad.dispose();
      loadAppOpenAd();
    },
    onAdFailedToShowFullScreenContent: (AppOpenAd ad, AdError error) {
      debugPrint('[AdMob] AppOpenAd failed to show: $error');
      _isFullScreenAdShowing = false;
      ad.dispose();
      loadAppOpenAd();
    },
  );

  try {
    adToShow.show();
  } catch (e) {
    debugPrint('[AdMob] AppOpenAd.show exception: $e');
    _isFullScreenAdShowing = false;
    adToShow.dispose();
    loadAppOpenAd();
  }
}
