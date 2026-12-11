import 'dart:convert';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../widgets/responsive_layout.dart';
import '../auth/login_screen.dart';
import 'user_appointments_screen.dart';
import 'user_cart_tab.dart';
import 'user_home_tab.dart';
import 'user_orders_tab.dart';
import 'user_profile_tab.dart';
import 'user_search_tab.dart';
import 'user_wishlist_screen.dart';

class UserDashboardScreen extends StatefulWidget {
  const UserDashboardScreen({super.key});

  @override
  State<UserDashboardScreen> createState() => _UserDashboardScreenState();
}

class _UserDashboardScreenState extends State<UserDashboardScreen> {
  int _index = 0;
  String? _searchQuery;
  int? _searchCategoryId;
  int _wishlistCount = 0;

  @override
  void initState() {
    super.initState();
    _refreshWishlistCount();
  }

  Future<void> _refreshWishlistCount() async {
    try {
      final resp = await ApiService.getWishlist();
      if (resp.statusCode == 200 && mounted) {
        final decoded = json.decode(resp.body);
        final list = decoded is Map ? ((decoded['results'] as List?) ?? []) : (decoded as List);
        setState(() => _wishlistCount = list.length);
      }
    } catch (_) {}
  }

  Future<void> _openWishlist() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const UserWishlistScreen()));
    _refreshWishlistCount();
  }

  void _openSearch(String? q, int? catId) {
    setState(() {
      _searchQuery = q;
      _searchCategoryId = catId;
      _index = 1;
    });
  }

  Future<void> _logout() async {
    await ApiService.logout();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final titles = ['Partzzo', 'Search Parts', 'My Cart', 'My Orders', 'Profile'];
    final tabs = [
      UserHomeTab(onOpenSearch: _openSearch),
      UserSearchTab(key: ValueKey('$_searchQuery-$_searchCategoryId'), initialQuery: _searchQuery, initialCategoryId: _searchCategoryId),
      UserCartTab(onOrderPlaced: () => setState(() => _index = 3)),
      const UserOrdersTab(),
      const UserProfileTab(),
    ];

    return ResponsiveShell(
      title: titles[_index],
      actions: [
        IconButton(
          tooltip: 'Workshop Appointments',
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const UserAppointmentsScreen())),
          icon: const Icon(Icons.calendar_month_outlined),
        ),
        IconButton(
          tooltip: 'Wishlist',
          onPressed: _openWishlist,
          icon: Badge(
            isLabelVisible: _wishlistCount > 0,
            label: Text('$_wishlistCount'),
            child: const Icon(Icons.favorite_outline),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.logout),
          tooltip: 'Logout',
          onPressed: _logout,
        ),
      ],
      selectedIndex: _index,
      onDestinationSelected: (i) {
        setState(() => _index = i);
        _refreshWishlistCount();
      },
      body: tabs[_index],
      items: const [
        NavItem(icon: Icons.home_outlined, selectedIcon: Icons.home, label: 'Home'),
        NavItem(icon: Icons.search, label: 'Search'),
        NavItem(icon: Icons.shopping_cart_outlined, selectedIcon: Icons.shopping_cart, label: 'Cart'),
        NavItem(icon: Icons.receipt_long_outlined, selectedIcon: Icons.receipt_long, label: 'Orders'),
        NavItem(icon: Icons.person_outline, selectedIcon: Icons.person, label: 'Profile'),
      ],
    );
  }
}
