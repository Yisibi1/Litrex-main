import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import '../main.dart';
import '../network/RestApis.dart';
import 'Extensions/Commons.dart';
import 'Extensions/shared_pref.dart';
import 'Extensions/string_extensions.dart';

/// App-wide singleton that listens to consumable coin purchases so leaving
/// CoinPurchaseScreen during bank/3DS confirmation never loses a paid purchase.
///
/// On Android, purchases are started with `autoConsume: false` and are ONLY
/// consumed after `litresfer.com/api/coins/verify-purchase.php` confirms credit
/// (or idempotently confirms the same user's purchase was already credited).
class CoinPurchaseService {
  CoinPurchaseService._();
  static final CoinPurchaseService instance = CoinPurchaseService._();

  final InAppPurchase _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  bool _initialized = false;

  final Set<String> _knownCoinSkus = <String>{'coins_100', 'coin_100'};
  final Set<String> _inFlightTokens = <String>{};

  final ValueNotifier<String?> purchasingSku = ValueNotifier<String?>(null);
  final ValueNotifier<bool> isRestoring = ValueNotifier<bool>(false);

  void registerCoinSkus(Iterable<String> skus) {
    for (final s in skus) {
      final clean = s.trim();
      if (clean.isNotEmpty) _knownCoinSkus.add(clean);
    }
  }

  /// Strictly matches only consumable coin SKUs and never touches subscriptions.
  bool isCoinSku(String productId) {
    final lower = productId.toLowerCase().trim();
    if (lower.isEmpty) return false;
    if (lower.contains('premium') || lower.contains('monthly') || lower.contains('quarterly') || lower.contains('yearly')) {
      return false;
    }
    return _knownCoinSkus.contains(productId) || lower.contains('coin') || lower.contains('jeton');
  }

  Future<void> initialize() async {
    if (_initialized && _subscription != null) return;
    _initialized = true;

    try {
      final available = await _iap.isAvailable();
      if (!available) return;

      await _subscription?.cancel();
      _subscription = _iap.purchaseStream.listen(
        _onPurchaseUpdates,
        onError: (e) => debugPrint('[CoinPurchaseService] stream error: $e'),
      );

      // Silently recover any unconsumed Android coin purchases left over from a previous session
      if (Platform.isAndroid && authStore.isLoggedIn) {
        unawaited(restorePendingCoinPurchases(silent: true));
      }
    } catch (e) {
      debugPrint('[CoinPurchaseService] init error: $e');
    }
  }

  Future<bool> buyCoinProduct(ProductDetails product) async {
    if (!authStore.isLoggedIn || authStore.authToken.validate().isEmpty) {
      toast('Jeton satın almak için önce oturum açmanız gerekiyor.');
      return false;
    }
    if (purchasingSku.value != null) {
      toast('Lütfen mevcut işlemin bitmesini bekleyin.');
      return false;
    }

    await initialize();
    registerCoinSkus([product.id]);
    purchasingSku.value = product.id;

    try {
      // Android: autoConsume = false so Google Play keeps the purchase recoverable
      // until our server confirms coin credit. iOS requires autoConsume = true.
      final started = await _iap.buyConsumable(
        purchaseParam: PurchaseParam(productDetails: product),
        autoConsume: Platform.isIOS,
      );
      if (!started) {
        purchasingSku.value = null;
        toast('Satın alma başlatılamadı.');
      }
      return started;
    } catch (e) {
      purchasingSku.value = null;
      toast('Satın alma hatası: $e');
      return false;
    }
  }

  void _onPurchaseUpdates(List<PurchaseDetails> updates) {
    for (final details in updates) {
      if (!isCoinSku(details.productID)) continue;
      unawaited(_processCoinPurchase(details));
    }
  }

  Future<bool> _processCoinPurchase(PurchaseDetails details, {bool silent = false}) async {
    debugPrint('[CoinPurchaseService] status=${details.status} sku=${details.productID}');

    if (details.status == PurchaseStatus.pending) {
      purchasingSku.value = details.productID;
      if (!silent) toast('Ödeme işleniyor...');
      return false;
    }

    if (details.status == PurchaseStatus.error) {
      if (purchasingSku.value == details.productID) purchasingSku.value = null;
      if (!silent) toast('Ödeme hatası: ${details.error?.message ?? "Bilinmeyen"}');
      return false;
    }

    if (details.status == PurchaseStatus.canceled) {
      if (purchasingSku.value == details.productID) purchasingSku.value = null;
      if (!silent) toast('İşlem iptal edildi.');
      return false;
    }

    if (details.status != PurchaseStatus.purchased && details.status != PurchaseStatus.restored) {
      return false;
    }

    if (authStore.authToken.validate().isEmpty) {
      if (purchasingSku.value == details.productID) purchasingSku.value = null;
      if (!silent) toast('Oturum açmanız gerekiyor.');
      return false;
    }

    final token = details.verificationData.serverVerificationData;
    if (token.isEmptyOrNull) {
      if (purchasingSku.value == details.productID) purchasingSku.value = null;
      if (!silent) toast('Doğrulama verisi alınamadı.');
      return false;
    }

    if (_inFlightTokens.contains(token)) return false;
    _inFlightTokens.add(token);

    try {
      final res = await verifyCoinPurchase(
        purchaseToken: token,
        productId: details.productID,
        orderId: details.purchaseID ?? '',
        purchaseTime: details.transactionDate ?? '',
      );

      if (res['success'] == true) {
        if (res['new_balance'] != null) {
          final int newCoins = res['new_balance'] is int
              ? res['new_balance'] as int
              : int.tryParse(res['new_balance'].toString()) ?? authStore.coins;
          authStore.coins = newCoins;
          await setValue('COINS', newCoins);
          if (authStore.currentUser != null) {
            authStore.currentUser!.coins = newCoins;
          }
        }

        // Only consume/complete AFTER server has verified and credited the coins!
        await _finalizeStorePurchase(details);

        if (!silent || res['already_processed'] != true) {
          toast(res['message'] ?? 'Jetonlar hesabınıza eklendi.');
        }
        return true;
      } else {
        if (!silent) {
          toast(res['message'] ?? 'Doğrulama başarısız. Lütfen "Ödenen Jetonları Kontrol Et" ile tekrar deneyin.');
        }
        return false;
      }
    } catch (e) {
      debugPrint('[CoinPurchaseService] verify error: $e');
      if (!silent) {
        toast('Bağlantı hatası. Ödemeniz güvende — "Ödenen Jetonları Kontrol Et" ile tekrar deneyin.');
      }
      return false;
    } finally {
      _inFlightTokens.remove(token);
      if (purchasingSku.value == details.productID) {
        purchasingSku.value = null;
      }
    }
  }

  Future<void> _finalizeStorePurchase(PurchaseDetails details) async {
    try {
      if (Platform.isAndroid) {
        final androidAddition =
            _iap.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
        await androidAddition.consumePurchase(details);
      }
    } catch (e) {
      debugPrint('[CoinPurchaseService] Android consumePurchase error: $e');
    }

    try {
      if (details.pendingCompletePurchase) {
        await _iap.completePurchase(details);
      }
    } catch (e) {
      debugPrint('[CoinPurchaseService] completePurchase error: $e');
    }
  }

  /// Checks Google Play / App Store for any paid but uncredited coin purchases.
  Future<void> restorePendingCoinPurchases({bool silent = false}) async {
    if (!authStore.isLoggedIn || authStore.authToken.validate().isEmpty) {
      if (!silent) toast('Önce hesabınıza giriş yapın.');
      return;
    }
    if (isRestoring.value) return;

    isRestoring.value = true;
    try {
      final available = await _iap.isAvailable();
      if (!available) {
        if (!silent) toast('Mağaza bağlantısı yok.');
        return;
      }

      if (Platform.isAndroid) {
        final androidAddition =
            _iap.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
        final response = await androidAddition.queryPastPurchases();
        final pendingCoins = response.pastPurchases
            .where((p) =>
                isCoinSku(p.productID) &&
                (p.status == PurchaseStatus.purchased || p.status == PurchaseStatus.restored))
            .toList();

        if (pendingCoins.isEmpty) {
          if (!silent) toast('Bekleyen jeton satın alımı bulunamadı.');
          return;
        }

        int credited = 0;
        for (final p in pendingCoins) {
          final ok = await _processCoinPurchase(p, silent: silent);
          if (ok) credited++;
        }
        if (!silent && credited == 0) {
          toast('Bekleyen satın alım doğrulanamadı, lütfen destek ile iletişime geçin.');
        }
      } else {
        await _iap.restorePurchases();
        if (!silent) toast('Önceki jeton işlemleri kontrol ediliyor...');
      }
    } catch (e) {
      debugPrint('[CoinPurchaseService] restore error: $e');
      if (!silent) toast('Kontrol sırasında hata oluştu: $e');
    } finally {
      isRestoring.value = false;
    }
  }
}
