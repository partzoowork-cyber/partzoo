import 'package:flutter/material.dart';
import '../seller/seller_dashboard_screen.dart';

class DealerDashboardScreen extends StatelessWidget {
  const DealerDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SellerDashboardScreen(sellerType: 'dealer');
  }
}
