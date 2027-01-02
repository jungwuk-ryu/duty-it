import 'package:duty_it/app/modules/main/widgets/drawer/drawer_category_section.dart';
import 'package:duty_it/app/modules/main/widgets/drawer/drawer_profile.dart';
import 'package:duty_it/app/widgets/duit_sidebar.dart';
import 'package:flutter/material.dart';

/// The main menu, over the main view and below the button that opened it: who
/// is using the app, the places without a tab of their own, and what else
/// there is.
class EndDrawer extends StatelessWidget {
  const EndDrawer({super.key});

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Align(
      alignment: AlignmentDirectional.topEnd,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: const SingleChildScrollView(
          // As the bar with the menu button.
          padding: EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DrawerProfile(),
              SizedBox(height: 20),
              SidebarPart(child: DrawerCategorySection()),
            ],
          ),
        ),
      ),
    ),
  );
}
