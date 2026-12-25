import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// Lets a screen that stays under login reload what belongs to the account,
/// such as its bookmarks, once it is in front again after a login finished.
mixin SignInRefresh<T extends StatefulWidget> on State<T> {
  bool? _signedIn;

  /// Reloads what the new account changes on this screen.
  void onSignedIn();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Also subscribes to the route coming back to the front.
    if (ModalRoute.isCurrentOf(context) == false) return;
    final signedIn = Get.find<AuthService>().isLoggined();
    final wasSignedIn = _signedIn;
    _signedIn = signedIn;
    if (wasSignedIn != false || !signedIn) return;
    // A reload sets state, which has to wait for the frame being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) onSignedIn();
    });
  }
}
