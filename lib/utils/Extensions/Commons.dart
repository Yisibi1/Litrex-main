import 'dart:io';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:html/parser.dart';
import 'package:mighty_ebook/utils/Extensions/Widget_extensions.dart';
import 'package:mighty_ebook/utils/Extensions/color_extensions.dart';
import 'package:mighty_ebook/utils/Extensions/text_styles.dart';
import 'package:mighty_ebook/utils/Extensions/string_extensions.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../main.dart';
import '../colors.dart';
import 'Colors.dart';
import 'Constants.dart';
import 'decorations.dart';
import 'device_extensions.dart';

bool hasMatch(String? s, String p) {
  return (s == null) ? false : RegExp(p).hasMatch(s);
}
BuildContext? get getContext => navigatorKey.currentState?.overlay?.context;
void finish(BuildContext context, [Object? result]) {
  if (Navigator.canPop(context)) Navigator.pop(context, result);
}
/// Hide soft keyboard
void hideKeyboard(context) => FocusScope.of(context).requestFocus(FocusNode());
/// Default AppBar
AppBar appBarWidget(
  String title, {
  @Deprecated('Use titleWidget instead') Widget? child,
  Widget? titleWidget,
  List<Widget>? actions,
  Color? color,
  bool center = false,
  Color? textColor,
  int textSize = 20,
  bool showBack = true,
  Color? shadowColor,
  double? elevation,
  double? titleSpacing,
  Widget? backWidget,
  Brightness? brightness,
  SystemUiOverlayStyle? systemUiOverlayStyle,
  TextStyle? titleTextStyle,
  PreferredSizeWidget? bottom,
  Widget? flexibleSpace,
}) {
  return AppBar(
    centerTitle: center,
    title: titleWidget ??
        Text(
          title,
          style: titleTextStyle ?? (boldTextStyle(color: textColor ?? textPrimaryColorGlobal, size: textSize)),
        ),
    actions: actions,titleSpacing: titleSpacing ?? 16,
    automaticallyImplyLeading: showBack,
    backgroundColor: color ?? appBarBackgroundColorGlobal,
    leading: showBack ? (backWidget ?? BackButton(color: textColor ?? textPrimaryColorGlobal)) : null,
    shadowColor: shadowColor,
    elevation: elevation ?? defaultAppBarElevation,
    systemOverlayStyle: systemUiOverlayStyle,
    bottom: bottom,
    flexibleSpace: flexibleSpace,
  );
}

/// Change status bar Color and Brightness
Future<void> setStatusBarColorWidget(
  Color statusBarColor, {
  Color? systemNavigationBarColor,
  Brightness? statusBarBrightness,
  Brightness? statusBarIconBrightness,
  int delayInMilliSeconds = 200,
}) async {
  await Future.delayed(Duration(milliseconds: delayInMilliSeconds));

  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle(
      statusBarColor: statusBarColor,
      systemNavigationBarColor: systemNavigationBarColor,
      statusBarBrightness: statusBarBrightness,
      statusBarIconBrightness: statusBarIconBrightness ?? (statusBarColor.isDark() ? Brightness.light : Brightness.dark),
    ),
  );
}

/// Custom scroll behaviour widget
class SBehavior extends ScrollBehavior {
  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) {
    return child;
  }
}

String parseHtmlStringWidget(String? htmlString) {
  return parseHtmlString(htmlString);
}

AppBar customAppBarWidget(
    String title, {
      @Deprecated('Use titleWidget instead') Widget? child,
      Widget? titleWidget,
      List<Widget>? actions,
      Color? color,
      bool center = false,
      Color? textColor,
      int textSize = 20,
      bool showBack = true,
      Color? shadowColor,
      double? elevation,
      Widget? backWidget,
      Brightness? brightness,
      SystemUiOverlayStyle? systemUiOverlayStyle,
      TextStyle? titleTextStyle,
      PreferredSizeWidget? bottom,
      Widget? flexibleSpace,
    }) {
  return AppBar(
    centerTitle: center,
    title: titleWidget ??
        Text(
          title,
          style: titleTextStyle ??
              (boldTextStyle(
                  color: textColor ?? textPrimaryColorGlobal, size: textSize)),
        ),
    actions: actions,
    automaticallyImplyLeading: showBack,
    backgroundColor: color ?? appBarBackgroundColorGlobal,
    leading: showBack
        ? (backWidget ?? BackButton(color: textColor ?? textPrimaryColorGlobal))
        : null,
    shadowColor: shadowColor,
    elevation: elevation ?? defaultAppBarElevation,
    systemOverlayStyle: systemUiOverlayStyle,
    bottom: bottom,
    flexibleSpace: flexibleSpace,
  );
}

EdgeInsets dynamicAppButtonPadding(BuildContext context) {
    return EdgeInsets.symmetric(vertical: 14, horizontal: 16);
}
extension BooleanExtensions on bool? {
  /// Validate given bool is not null and returns given value if null.
  bool validate({bool value = false}) => this ?? value;
}

extension DoubleExtensions on double? {
  /// Validate given bool is not null and returns given value if null.
  double validate({double value = 0.0}) => this ?? value;
}

String parseHtmlString(String? htmlString) {
  if (htmlString == null || htmlString.isEmpty) return '';
  if (!htmlString.contains('<') && !htmlString.contains('&')) {
    return htmlString;
  }
  final first = parse(htmlString).body?.text ?? htmlString;
  if (!first.contains('<') && !first.contains('&')) {
    return first;
  }
  return parse(first).documentElement?.text ?? first;
}

Future<void> launch(String url, {bool forceWebView = false}) async {
  log(url);
  await launchUrl(Uri.parse(url),mode: LaunchMode.externalApplication).catchError((e) {
    log(e);
    log('Invalid URL: $url');
  });
}

/// Set orientation to portrait
void setOrientationPortrait() {
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitDown,
    DeviceOrientation.portraitUp,
  ]);
}

/// Redirect to given widget without context
Future<T?> push<T>(
    Widget widget, {
      bool isNewTask = false,
      PageRouteAnimation? pageRouteAnimation,
      Duration? duration,
    }) async {
  if (isNewTask) {
    return await Navigator.of(getContext!).pushAndRemoveUntil(
      buildPageRoute(widget, pageRouteAnimation, duration),
          (route) => false,
    );
  } else {
    return await Navigator.of(getContext!).push(
      buildPageRoute(widget, pageRouteAnimation, duration),
    );
  }
}

/// Dispose current screen or close current dialog
void pop([Object? object]) {
  if (Navigator.canPop(getContext!)) Navigator.pop(getContext!, object);
}

void toast(String? value, {ToastGravity? gravity, length = Toast.LENGTH_SHORT, Color? bgColor, Color? textColor}) {
  Fluttertoast.showToast(
    msg: value.validate(),
    toastLength: length,
    gravity: ToastGravity.BOTTOM,
    timeInSecForIosWeb: 1,
    backgroundColor: bgColor,
    textColor: textColor,
    fontSize: 16.0,
  );
}

String storeBaseURL() {
  return isAndroid ? playStoreBaseURL : appStoreBaseURL;
}

Widget dotIndicator(list, i, {bool isPersonal = false}) {
  return SizedBox(
    height: 16,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(
        list.length,
            (ind) {
          return Container(
            height: isPersonal == true ? 6 : 4,
            width: isPersonal == true ? 6 : 20,
            margin: EdgeInsets.all(4),
            decoration: BoxDecoration(
                color: i == ind
                    ? appStore.isDarkModeOn == true
                    ? Colors.white
                    : primaryColor
                    : Colors.grey.withOpacity(0.5),
                borderRadius: radiusWidget(4)),
          );
        },
      ),
    ),
  );
}
Future<String?> getDeviceId() async {
  var deviceInfo = DeviceInfoPlugin();
  if (Platform.isIOS) {
    var iosDeviceInfo = await deviceInfo.iosInfo;
    return iosDeviceInfo.identifierForVendor; // unique ID on iOS
  } else if (Platform.isAndroid) {
    var androidDeviceInfo = await deviceInfo.androidInfo;
    return androidDeviceInfo.id; // unique ID on Android
  }
  return null;
}
