import 'package:flutter/material.dart';
import '../seller/seller_dashboard_screen.dart';

class WorkshopDashboardScreen extends StatelessWidget {
  const WorkshopDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SellerDashboardScreen(sellerType: 'workshop');
  }
}
