import 'package:flutter/material.dart';

/// Responsive breakpoints & adaptive layout helpers for all mobile phones,
/// tablets (iPad / Android tablets), foldables, and desktop viewports.
class Responsive extends StatelessWidget {
  final Widget mobile;
  final Widget? tablet;
  final Widget desktop;

  const Responsive({
    super.key,
    required this.mobile,
    this.tablet,
    required this.desktop,
  });

  static double width(BuildContext context) => MediaQuery.sizeOf(context).width;

  /// Compact phones such as iPhone SE (320-359dp)
  static bool isCompactPhone(BuildContext context) => width(context) < 360;

  /// Standard phones (iPhone / Android portrait < 600dp)
  static bool isMobile(BuildContext context) => width(context) < 600;

  /// Tablets & landscape phones (600dp - 1023dp)
  static bool isTablet(BuildContext context) => width(context) >= 600 && width(context) < 1024;

  /// Large tablets (iPad Pro landscape) & desktops (>= 1024dp)
  static bool isDesktop(BuildContext context) => width(context) >= 1024;

  /// Use side NavigationRail on tablets/desktops (>= 720dp)
  static bool useNavigationRail(BuildContext context) => width(context) >= 720;

  static int kpiColumns(BuildContext context) {
    final w = width(context);
    if (w >= 900) return 4;
    if (w >= 600) return 3;
    return 2;
  }

  static int productGridColumns(BuildContext context) {
    final w = width(context);
    if (w >= 1100) return 3;
    if (w >= 680) return 2;
    return 1;
  }

  static double horizontalPadding(BuildContext context) {
    final w = width(context);
    if (w < 360) return 10;
    if (w < 600) return 14;
    if (w < 1024) return 22;
    return 28;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 1024) return desktop;
        if (constraints.maxWidth >= 600 && tablet != null) return tablet!;
        return mobile;
      },
    );
  }
}

/// Centers content with a clean maximum width on tablets & desktops while
/// remaining full-width on mobile phones.
class ResponsiveBody extends StatelessWidget {
  final Widget child;
  final double maxWidth;

  const ResponsiveBody({super.key, required this.child, this.maxWidth = 1120});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

class NavItem {
  final IconData icon;
  final IconData? selectedIcon;
  final String label;

  const NavItem({required this.icon, this.selectedIcon, required this.label});
}

/// Adaptive navigation shell:
/// - Phones (< 720dp): Bottom NavigationBar
/// - Tablets (720-1099dp): Compact NavigationRail
/// - Large Tablets / Desktop (>= 1100dp): Extended NavigationRail
class ResponsiveShell extends StatelessWidget {
  final String title;
  final List<Widget>? actions;
  final List<NavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Widget body;
  final Widget? floatingActionButton;

  const ResponsiveShell({
    super.key,
    required this.title,
    this.actions,
    required this.items,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.body,
    this.floatingActionButton,
  });

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final useRail = w >= 720;
    final extendedRail = w >= 1100;
    final compact = w < 360;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: compact ? 17 : 20),
        ),
        actions: actions,
      ),
      floatingActionButton: floatingActionButton,
      body: SafeArea(
        child: useRail
            ? Row(
                children: [
                  NavigationRail(
                    selectedIndex: selectedIndex,
                    onDestinationSelected: onDestinationSelected,
                    extended: extendedRail,
                    labelType: extendedRail ? NavigationRailLabelType.none : NavigationRailLabelType.all,
                    destinations: items
                        .map(
                          (it) => NavigationRailDestination(
                            icon: Icon(it.icon),
                            selectedIcon: Icon(it.selectedIcon ?? it.icon),
                            label: Text(it.label),
                          ),
                        )
                        .toList(),
                  ),
                  const VerticalDivider(width: 1, thickness: 1),
                  Expanded(child: ResponsiveBody(child: body)),
                ],
              )
            : body,
      ),
      bottomNavigationBar: useRail
          ? null
          : NavigationBar(
              selectedIndex: selectedIndex,
              labelBehavior: compact ? NavigationDestinationLabelBehavior.onlyShowSelected : NavigationDestinationLabelBehavior.alwaysShow,
              onDestinationSelected: onDestinationSelected,
              destinations: items
                  .map(
                    (it) => NavigationDestination(
                      icon: Icon(it.icon),
                      selectedIcon: Icon(it.selectedIcon ?? it.icon),
                      label: it.label,
                    ),
                  )
                  .toList(),
            ),
    );
  }
}
