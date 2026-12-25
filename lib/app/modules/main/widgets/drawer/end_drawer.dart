import 'package:flutter/material.dart';

import 'package:duty_it/app/modules/main/widgets/drawer/drawer_accout_section.dart';
import 'package:duty_it/app/modules/main/widgets/drawer/drawer_category_section.dart';

/// The main menu's items, shown full-screen over the main view.
class EndDrawer extends StatelessWidget {
  const EndDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: const SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(24, 32, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DrawerCategorySection(),
                SizedBox(height: 36),
                DrawerAccoutSection(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
