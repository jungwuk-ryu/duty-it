import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';

/// The logo, just where the phone itself has shown it since the app was
/// opened: see LaunchScreen.storyboard and launch_background.xml.
class SplashView extends StatelessWidget {
  static const String heroKey = "app_logo";

  const SplashView({super.key});

  static final ImageProvider logo = Assets.icons.logo.provider();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Hero(
        tag: heroKey,
        child: Image(image: logo, width: 84, height: 80),
      ),
    ),
  );
}
