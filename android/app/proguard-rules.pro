# Litrex R8 Full Mode Keep Rules

# Preserve Flutter embedding & app classes
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class com.litrex.ebook.** { *; }

# Keep stack trace line numbers & source files for Crashlytics / Play Vitals
-keepattributes SourceFile,LineNumberTable,Signature,InnerClasses,EnclosingMethod,*Annotation*

# Google Play Billing Library 8.x
-keep class com.android.billingclient.** { *; }
-keep class com.android.vending.billing.** { *; }

# OneSignal SDK 5.x
-keep class com.onesignal.** { *; }
-dontwarn com.onesignal.**

# Google Mobile Ads (AdMob) & Mediation Adapters (Unity Ads, ironSource)
-keep class com.google.android.gms.ads.** { *; }
-keep class com.google.ads.** { *; }
-keep class io.flutter.plugins.googlemobileads.** { *; }
-keep class com.unity3d.** { *; }
-dontwarn com.unity3d.**
-keep class com.ironsource.** { *; }
-keepclassmembers class * implements com.ironsource.sdk.controller.OpenUrlActivity { *; }
-dontwarn com.ironsource.**

# Facebook Audience Network
-keep class com.facebook.ads.** { *; }
-dontwarn com.facebook.infer.annotation.Nullsafe$Mode
-dontwarn com.facebook.infer.annotation.Nullsafe
-dontwarn com.facebook.ads.**

# Syncfusion PDF Viewer & Pdfx / Pdfium JNI
-keep class com.syncfusion.** { *; }
-keep class io.scer.pdfx.** { *; }
-keep class com.shockwave.pdfium.** { *; }
-dontwarn com.shockwave.pdfium.**

# Flutter InAppWebView & Secure Storage & Screen Protector
-keep class com.pichillilorenzo.flutter_inappwebview_android.** { *; }
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-keep class com.prongbang.screen_protector.** { *; }

# Flutter optional Play Core deferred-components classes (not bundled unless deferred components are used)
-dontwarn com.google.android.play.core.**

# Gson / JSON reflection & Kotlin Coroutines / Metadata (required in R8 fullMode)
-keep class com.google.gson.** { *; }
-keep class kotlin.Metadata { *; }
-dontwarn kotlinx.coroutines.**
-dontwarn javax.annotation.**
-dontwarn org.codehaus.mojo.animal_sniffer.**
