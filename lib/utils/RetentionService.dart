import 'dart:async';
import 'package:flutter/material.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../main.dart';
import '../model/DashboardResponse.dart';
import '../network/AuthApis.dart';
import '../screen/BookDetailScreen.dart';
import '../screen/HelpSupportScreen.dart';
import '../screen/StreakDetailScreen.dart';
import '../store/LibraryStore.dart';
import 'Extensions/context_extensions.dart';
import 'Extensions/device_extensions.dart';
import 'Extensions/int_extensions.dart';
import 'Extensions/shared_pref.dart';
import 'Extensions/text_styles.dart';
import 'colors.dart';

class RetentionService {
  RetentionService._();
  static final RetentionService instance = RetentionService._();

  static const Duration _heartbeatThrottle = Duration(minutes: 30);
  static const Duration _progressDebounce = Duration(seconds: 10);
  static const int _maxPushPromptCount = 2;
  static const int _pushPromptCooldownDays = 14;

  DateTime? _lastHeartbeatSentAt;
  int? _identifiedUserId;
  bool _isSendingHeartbeat = false;
  bool _hasRestoredProgress = false;
  bool _isShowingPushDialog = false;

  Timer? _syncTimer;
  final Map<int, Map<String, dynamic>> _pendingProgress = {};
  Map<String, dynamic>? _pendingPushData;

  final ValueNotifier<int> streakFreezesNotifier = ValueNotifier<int>(0);
  int freezePrice = 100;
  int freezeMax = 2;

  void _initCachedFreezePrefs() {
    final cached = getIntAsync('STREAK_FREEZES', defaultValue: 0);
    if (streakFreezesNotifier.value != cached) {
      streakFreezesNotifier.value = cached;
    }
    freezePrice = getIntAsync('STREAK_FREEZE_PRICE', defaultValue: 100);
    freezeMax = getIntAsync('STREAK_FREEZE_MAX', defaultValue: 2);
  }

  Future<void> updateFreezeState({
    int? freezes,
    int? price,
    int? maxLimit,
  }) async {
    if (freezes != null) {
      streakFreezesNotifier.value = freezes;
      await setValue('STREAK_FREEZES', freezes);
    }
    if (price != null && price > 0) {
      freezePrice = price;
      await setValue('STREAK_FREEZE_PRICE', price);
    }
    if (maxLimit != null && maxLimit > 0) {
      freezeMax = maxLimit;
      await setValue('STREAK_FREEZE_MAX', maxLimit);
    }
  }

  /// Identify the signed-in user in OneSignal via external_id
  void identifyUser(int userId) {
    if (userId <= 0) return;
    if (_identifiedUserId == userId) return;
    _identifiedUserId = userId;
    if (isMobile) {
      try {
        OneSignal.login('$userId');
      } catch (e) {
        debugPrint('RetentionService OneSignal.login error: $e');
      }
    }
  }

  /// Clear OneSignal user alias and pending state on logout
  void resetUser() {
    _identifiedUserId = null;
    _lastHeartbeatSentAt = null;
    _hasRestoredProgress = false;
    _syncTimer?.cancel();
    _syncTimer = null;
    _pendingProgress.clear();
    streakFreezesNotifier.value = 0;
    if (isMobile) {
      try {
        OneSignal.logout();
      } catch (e) {
        debugPrint('RetentionService OneSignal.logout error: $e');
      }
    }
  }

  /// Called right after user signs in / registers
  Future<void> onUserAuthenticated(int userId) async {
    _initCachedFreezePrefs();
    identifyUser(userId);
    _hasRestoredProgress = false;
    await onAppResumed(force: true);
    await restoreProgress();
  }

  /// Called once on app launch when an existing session is loaded
  Future<void> onAppOpen() async {
    _initCachedFreezePrefs();
    if (!authStore.isLoggedIn) return;
    final uid = authStore.currentUser?.id ?? getIntAsync('USER_ID', defaultValue: 0);
    if (uid > 0) {
      identifyUser(uid);
    }
    await onAppResumed(force: false);
    if (!_hasRestoredProgress) {
      unawaited(restoreProgress());
    }
  }

  /// Called when app launches or returns to foreground (throttled to every 30 minutes)
  Future<void> onAppResumed({bool force = false}) async {
    if (!authStore.isLoggedIn) return;
    if (_isSendingHeartbeat) return;

    final uid = authStore.currentUser?.id ?? getIntAsync('USER_ID', defaultValue: 0);
    if (uid > 0) {
      identifyUser(uid);
    }

    final now = DateTime.now();
    if (!force &&
        _lastHeartbeatSentAt != null &&
        now.difference(_lastHeartbeatSentAt!) < _heartbeatThrottle) {
      return;
    }

    _isSendingHeartbeat = true;
    try {
      final meta = await getDeviceMetadata();
      String appVersion = '';
      try {
        final pkg = await PackageInfo.fromPlatform();
        appVersion = pkg.version;
      } catch (_) {}

      bool? pushEnabled;
      if (isMobile) {
        try {
          pushEnabled = OneSignal.Notifications.permission;
        } catch (_) {}
      }

      // Anonymous count of configured external sources only (no URLs sent)
      final configuredSources = <String>{
        ...(getStringListAsync('addon_urls') ?? []).where((e) => e.trim().isNotEmpty),
      };
      final legacySource = getStringAsync('addon_url').trim();
      if (legacySource.isNotEmpty) configuredSources.add(legacySource);

      final res = await sendHeartbeat(
        devicePlatform: meta['device_platform'] ?? '',
        deviceModel: meta['device_model'] ?? '',
        appVersion: appVersion,
        pushEnabled: pushEnabled,
        sourcesCount: configuredSources.length,
      );

      if (res['success'] == true) {
        _lastHeartbeatSentAt = DateTime.now();
        await updateFreezeState(
          freezes: res['streak_freezes'] is int
              ? res['streak_freezes'] as int
              : int.tryParse('${res['streak_freezes']}'),
          price: res['freeze_price'] is int
              ? res['freeze_price'] as int
              : int.tryParse('${res['freeze_price']}'),
          maxLimit: res['freeze_max'] is int
              ? res['freeze_max'] as int
              : int.tryParse('${res['freeze_max']}'),
        );
      }
    } catch (e) {
      debugPrint('RetentionService heartbeat error: $e');
    } finally {
      _isSendingHeartbeat = false;
    }
  }

  /// Soft pre-permission dialog shown when user opens a book (instead of harsh launch prompt)
  Future<void> maybeAskPushPermission(BuildContext context) async {
    if (!isMobile || _isShowingPushDialog || !context.mounted) return;

    try {
      if (OneSignal.Notifications.permission) {
        return;
      }
    } catch (_) {
      return;
    }

    final int promptCount = getIntAsync('PUSH_PROMPT_COUNT', defaultValue: 0);
    if (promptCount >= _maxPushPromptCount) return;

    final int lastPromptMs = getIntAsync('PUSH_PROMPT_LAST_MS', defaultValue: 0);
    if (lastPromptMs > 0) {
      final lastDate = DateTime.fromMillisecondsSinceEpoch(lastPromptMs);
      if (DateTime.now().difference(lastDate).inDays < _pushPromptCooldownDays) {
        return;
      }
    }

    _isShowingPushDialog = true;
    try {
      await setValue('PUSH_PROMPT_COUNT', promptCount + 1);
      await setValue('PUSH_PROMPT_LAST_MS', DateTime.now().millisecondsSinceEpoch);

      if (!context.mounted) return;
      final bool? accepted = await showDialog<bool>(
        context: context,
        barrierDismissible: true,
        builder: (dialogCtx) {
          return Dialog(
            backgroundColor: Colors.transparent,
            elevation: 0,
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: dialogCtx.cardColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: primaryColor.withValues(alpha: 0.16)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.notifications_active_rounded,
                      size: 30,
                      color: primaryColor,
                    ),
                  ),
                  16.height,
                  Text(
                    language.lblPushSoftTitle,
                    style: boldTextStyle(size: 19),
                    textAlign: TextAlign.center,
                  ),
                  10.height,
                  Text(
                    language.lblPushSoftDesc,
                    style: secondaryTextStyle(size: 14),
                    textAlign: TextAlign.center,
                  ),
                  22.height,
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            side: BorderSide(
                              color: dialogCtx.dividerColor.withValues(alpha: 0.5),
                            ),
                          ),
                          onPressed: () => Navigator.pop(dialogCtx, false),
                          child: Text(
                            language.lblPushSoftLater,
                            style: boldTextStyle(size: 14),
                          ),
                        ),
                      ),
                      12.width,
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryColor,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () => Navigator.pop(dialogCtx, true),
                          child: Text(
                            language.lblPushSoftAllow,
                            style: boldTextStyle(size: 14, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );

      if (accepted == true) {
        await OneSignal.Notifications.requestPermission(true);
        // Immediately report updated push_enabled to backend
        unawaited(onAppResumed(force: true));
      }
    } catch (e) {
      debugPrint('RetentionService push prompt error: $e');
    } finally {
      _isShowingPushDialog = false;
    }
  }

  /// Debounced reading progress sync (STRICTLY built-in catalog books only: addonSource == null)
  void scheduleProgressSync(Book book, int currentPage, int totalPages) {
    if (!authStore.isLoggedIn) return;
    // STRICT DMCA / Privacy Boundary: never sync external addon books
    if (book.addonSource != null && book.addonSource!.isNotEmpty) return;

    final int? bookId = int.tryParse(book.id ?? '');
    if (bookId == null || bookId <= 0) return;

    _pendingProgress[bookId] = {
      'book_id': bookId,
      'current_page': currentPage,
      'total_pages': totalPages,
      'last_read_at': DateTime.now().toIso8601String(),
    };

    _syncTimer?.cancel();
    _syncTimer = Timer(_progressDebounce, flushPendingProgress);
  }

  Future<void> flushPendingProgress() async {
    if (!authStore.isLoggedIn || _pendingProgress.isEmpty) return;

    final batch = _pendingProgress.values.take(20).toList();
    final syncedKeys = batch.map((e) => e['book_id'] as int).toList();
    for (final k in syncedKeys) {
      _pendingProgress.remove(k);
    }

    try {
      await syncReadingProgress(batch);
    } catch (e) {
      debugPrint('RetentionService progress sync error: $e');
    }
  }

  /// Restore built-in catalog reading progress from server and merge with local LibraryStore
  Future<void> restoreProgress() async {
    if (!authStore.isLoggedIn) return;
    _hasRestoredProgress = true;
    try {
      final res = await getReadingProgress();
      if (res['success'] == true && res['items'] is List) {
        final rawItems = (res['items'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        await libraryStore.mergeServerProgress(rawItems);
      }
    } catch (e) {
      debugPrint('RetentionService restoreProgress error: $e');
    }
  }

  /// Called by OneSignal.Notifications.addClickListener
  void handlePushClick(Map<String, dynamic>? additionalData) {
    if (additionalData == null || additionalData.isEmpty) return;
    final data = Map<String, dynamic>.from(additionalData);

    // If navigator isn't mounted yet (cold start), defer until HomeScreen mounts
    if (navigatorKey.currentState == null) {
      _pendingPushData = data;
      return;
    }
    unawaited(_processPushData(data));
  }

  /// Drains any push click received during cold startup
  void consumePendingPush() {
    if (_pendingPushData == null) return;
    final data = _pendingPushData!;
    _pendingPushData = null;
    unawaited(_processPushData(data));
  }

  Future<void> _processPushData(Map<String, dynamic> data) async {
    final String pushType = (data['type'] ?? '').toString().trim();
    final int? pushLogId = int.tryParse('${data['push_log_id'] ?? ''}');
    final int? bookId = int.tryParse('${data['book_id'] ?? data['id'] ?? ''}');

    // 1. Report open attribution to backend (best-effort)
    if (authStore.isLoggedIn && (pushLogId != null || pushType.isNotEmpty)) {
      unawaited(
        reportPushOpened(
          pushLogId: pushLogId,
          pushType: pushType.isNotEmpty ? pushType : null,
          bookId: bookId,
        ).catchError((_) => <String, dynamic>{}),
      );
    }

    final nav = navigatorKey.currentState;
    if (nav == null) return;

    // 2. Route to target screen
    if (pushType == 'support_reply') {
      nav.push(MaterialPageRoute(builder: (_) => const HelpSupportScreen()));
      return;
    }

    if (pushType == 'streak_risk') {
      nav.push(MaterialPageRoute(builder: (_) => StreakDetailScreen()));
      return;
    }

    if (bookId != null && bookId > 0) {
      // Check local LibraryStore first
      Book? targetBook;
      for (final item in libraryStore.books) {
        if (item.book.id == '$bookId' && (item.book.addonSource == null || item.book.addonSource!.isEmpty)) {
          targetBook = item.book;
          break;
        }
      }

      // Otherwise fetch single built-in catalog book from backend
      if (targetBook == null && authStore.isLoggedIn) {
        try {
          final res = await getBookForPush(bookId);
          if (res['success'] == true && res['book'] is Map) {
            targetBook = Book.fromJson(Map<String, dynamic>.from(res['book'] as Map));
          }
        } catch (e) {
          debugPrint('RetentionService fetch book for push error: $e');
        }
      }

      if (targetBook != null && navigatorKey.currentState != null) {
        navigatorKey.currentState!.push(
          MaterialPageRoute(builder: (_) => BookDetailScreen(data: targetBook!)),
        );
      }
    }
  }
}
