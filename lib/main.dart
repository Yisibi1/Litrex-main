import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:app_links/app_links.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import '../store/AppStore.dart';
import '../store/AuthStore.dart';
import '../store/WishListStore/WishListStore.dart';
import '../utils/Extensions/Commons.dart';
import '../utils/Extensions/Constants.dart';
import '../utils/Extensions/Widget_extensions.dart';
import '../utils/Extensions/device_extensions.dart';
import '../utils/Extensions/shared_pref.dart';
import '../utils/Extensions/string_extensions.dart';
import '../utils/Extensions/text_styles.dart';
import '../utils/Extensions/int_extensions.dart';
import '../utils/appWidget.dart';
import '../utils/colors.dart';
import '../utils/constant.dart';
import '../utils/RetentionService.dart';
import 'package:flutter/material.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'AppTheme.dart';
import 'component/AdMobComponent.dart';
import 'language/AppLocalizations.dart';
import 'screen/DashboardScreen.dart';
import 'language/BaseLanguage.dart';
import 'model/DashboardResponse.dart';
import 'model/LanguageDataModel.dart';
import 'screen/SplashScreen.dart';

AppStore appStore = AppStore();
AuthStore authStore = AuthStore();
WishListStore wishListStore = WishListStore();
late SharedPreferences sharedPreferences;
bool isCurrentlyOnNoInternet = false;

Color defaultLoaderBgColorGlobal = Colors.white;
Color? defaultLoaderAccentColorGlobal = primaryColor;

int passwordLengthGlobal = 6;
int mAdShowBookListCount = 0;
int mAdShowAuthorListCount = 0;
int mAdShowCategoryListCount = 0;
int mAdShowBookDetailCount = 0;
int mAdShowAuthorDetailCount = 0;
final navigatorKey = GlobalKey<NavigatorState>();

late BaseLanguage language;
List<LanguageDataModel> localeLanguageList = [];
LanguageDataModel? selectedLanguageDataModel;

Future<void> initialize({
  List<LanguageDataModel>? aLocaleLanguageList,
  String? defaultLanguage,
}) async {
  localeLanguageList = aLocaleLanguageList ?? [];
  selectedLanguageDataModel = getSelectedLanguageModel(defaultLanguage: defaultLanguage);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  sharedPreferences = await SharedPreferences.getInstance();

  try {
    PackageInfo packageInfo = await PackageInfo.fromPlatform();
    await setValue('CURRENT_APP_VERSION_CODE', packageInfo.buildNumber);
  } catch (e) {
    print("PackageInfo error: $e");
  }

  try {
    String wishListString = getStringAsync(WISHLIST_ITEM_LIST);
    if (wishListString.isNotEmpty) {
      wishListStore.addAllWishListItem(
        jsonDecode(wishListString).map<Book>((e) => Book.fromJson(e)).toList(),
      );
    }
  } catch (e) {
    print("Wishlist decode error: $e");
  }

  if (isMobile) {
    // ANR qarşısını almaq üçün Firebase arxaplanda işə salınır
    Firebase.initializeApp().then((value) {
      FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterError;
    }).catchError((e) {
      print("Firebase init error: $e");
    });
    try {
      oneSignalData();
    } catch (e) {
      print("OneSignal init error: $e");
    }
  }

  // Sync notification state AFTER OneSignal.initialize() (avoid calling optOut on fresh install before init)
  appStore.isNotificationOn = getBoolAsync(IS_NOTIFICATION_ON, defaultValue: true);

  if (!isWeb) {
    int themeModeIndex = getIntAsync(THEME_MODE_INDEX);
    if (themeModeIndex == appThemeMode.themeModeLight) {
      appStore.setDarkMode(false);
    } else if (themeModeIndex == appThemeMode.themeModeDark) {
      appStore.setDarkMode(true);
    }
  }

  await initialize(aLocaleLanguageList: languageList());
  appStore.setLanguage(DEFAULT_LANGUAGE);

  runApp(const MyApp());
}

void oneSignalData() {
  OneSignal.Debug.setLogLevel(OSLogLevel.verbose);
  OneSignal.Debug.setAlertLevel(OSLogLevel.none);
  OneSignal.consentRequired(false);

  OneSignal.initialize(mOneSignalID);
  // Bildirim izni ilk kitap açıldığında yumuşak ön-diyalog ile istenir (RetentionService)
  OneSignal.Notifications.addClickListener((event) {
    RetentionService.instance.handlePushClick(event.notification.additionalData);
  });

  OneSignal.Notifications.addForegroundWillDisplayListener((event) {
    print('NOTIFICATION WILL DISPLAY LISTENER CALLED WITH: ${event.notification.jsonRepresentation()}');
    event.preventDefault();
    event.notification.display();
  });
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late StreamSubscription<ConnectivityResult> connectivitySubscription;
  late AppLinks _appLinks;
  StreamSubscription<Uri>? _linkSubscription;
  AppLifecycleListener? _lifecycleListener;

  @override
  void initState() {
    super.initState();
    init();
    initDeepLinks();
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        RetentionService.instance.onAppResumed();
        showAppOpenAdIfAvailable();
      },
      onPause: () {
        onAppBackgrounded();
      },
      onInactive: () {
        RetentionService.instance.flushPendingProgress();
      },
    );
  }

  void initDeepLinks() async {
    _appLinks = AppLinks();

    // Cold start deep link
    try {
      final Uri? initialUri = await _appLinks.getInitialLink();
      if (initialUri != null) {
        _handleDeepLink(initialUri);
      }
    } catch (e) {
      log("DeepLink Error: $e");
    }

    // Warm/hot start deep links
    _linkSubscription = _appLinks.uriLinkStream.listen((Uri uri) {
      _handleDeepLink(uri);
    }, onError: (err) {
      log("DeepLink Stream Error: $err");
    });
  }

  void _handleDeepLink(Uri uri) {
    log("Received Deep Link: $uri");
    tryHandleAddonDeepLink(uri.toString());
  }

  void init() async {
    connectivitySubscription = Connectivity().onConnectivityChanged.listen((e) {
      wishListStore.setConnectionState(e);
      if (e == ConnectivityResult.none) {
        log('not connected');
        isCurrentlyOnNoInternet = true;
        // Do not block the user with NoInternetScreen
        toast(language.lblOfflineReadToast);
      } else {
        if (isCurrentlyOnNoInternet) {
          isCurrentlyOnNoInternet = false;
          toast('Internet is connected.');
        }
        log('connected');
      }
    });
  }

  @override
  void dispose() {
    connectivitySubscription.cancel();
    _linkSubscription?.cancel();
    _lifecycleListener?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Observer(builder: (context) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: SplashScreen(),
        title: AppName,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: appStore.isDarkModeOn ? ThemeMode.dark : ThemeMode.light,
        scrollBehavior: SBehavior(),
        navigatorKey: navigatorKey,
        supportedLocales: LanguageDataModel.languageLocales(),
        localizationsDelegates: [
          AppLocalizations(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        localeResolutionCallback: (locale, supportedLocales) => locale,
        locale: Locale(appStore.selectedLanguage.validate(value: DEFAULT_LANGUAGE)),
      );
    });
  }
}

/// Parses `olib://addon?url=...` and Android `intent://addon?url=...#Intent;scheme=olib;...` links
/// from OS deep links, OneSignal push notifications, and in-app WebViews.
bool tryHandleAddonDeepLink(String rawUrl) {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) return false;

  final lower = trimmed.toLowerCase();
  Uri? uri;
  if (lower.startsWith('olib://addon')) {
    uri = Uri.tryParse(trimmed);
  } else if (lower.startsWith('intent://addon') && lower.contains('scheme=olib')) {
    final hashIdx = trimmed.indexOf('#Intent');
    final beforeIntent = hashIdx > 0 ? trimmed.substring(0, hashIdx) : trimmed;
    uri = Uri.tryParse('olib://' + beforeIntent.substring('intent://'.length));
  }

  if (uri == null || uri.scheme != 'olib' || uri.host != 'addon') return false;

  final String? addonUrl = uri.queryParameters['url']?.trim();
  if (addonUrl == null || addonUrl.isEmpty) return false;

  final parsedTarget = Uri.tryParse(addonUrl);
  if (parsedTarget == null ||
      (parsedTarget.scheme != 'http' && parsedTarget.scheme != 'https') ||
      parsedTarget.host.isEmpty) {
    return false;
  }

  WidgetsBinding.instance.addPostFrameCallback((_) {
    showAddonPromptDialog(addonUrl);
  });
  return true;
}

void showAddonPromptDialog(String addonUrl, {int retryCount = 0}) {
  final context = navigatorKey.currentContext;
  if (context == null) {
    if (retryCount < 6) {
      Future.delayed(const Duration(milliseconds: 400), () {
        showAddonPromptDialog(addonUrl, retryCount: retryCount + 1);
      });
    }
    return;
  }

  final parsed = Uri.tryParse(addonUrl);
  final displayHost = (parsed != null && parsed.host.isNotEmpty) ? parsed.host : addonUrl;

  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(language.lblAddNewAddon, style: boldTextStyle(size: 18)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(language.lblEnterManifestUrl, style: secondaryTextStyle()),
          12.height,
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(displayHost, style: boldTextStyle(size: 14)),
                4.height,
                Text(
                  addonUrl,
                  style: secondaryTextStyle(size: 11, fontFamily: 'monospace'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(language.lblCancel, style: primaryTextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          onPressed: () async {
            Navigator.pop(dialogContext);
            List<String> urls = getStringListAsync('addon_urls') ?? [];

            String legacyUrl = getStringAsync('addon_url');
            if (legacyUrl.isNotEmpty && !urls.contains(legacyUrl)) {
              urls.add(legacyUrl);
              await setValue('addon_urls', urls);
              await setValue('addon_url', '');
            }

            if (urls.contains(addonUrl)) {
              toast(language.lblUrlAlreadyExists);
              return;
            }

            if (urls.length >= 5) {
              toast(language.lblMaxAddonsLimit);
              return;
            }

            urls.add(addonUrl);
            await setValue('addon_urls', urls);
            toast(language.lblAddonAddedSuccess);

            RetentionService.instance.onAppResumed(force: true).ignore();

            final nav = navigatorKey.currentState;
            if (nav != null) {
              nav.pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => DashboardScreen()),
                (route) => false,
              );
            }
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: primaryColor,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: Text(language.lblYes, style: boldTextStyle(color: Colors.white, size: 14)),
        ),
      ],
    ),
  );
}
