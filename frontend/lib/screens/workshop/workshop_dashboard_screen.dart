import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../auth/login_screen.dart';
import '../../widgets/responsive_layout.dart';

class WorkshopDashboardScreen extends StatelessWidget {
  const WorkshopDashboardScreen({super.key});

  Future<void> _logout(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access_token');
    if (!context.mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  Widget _buildDrawerContent(BuildContext context) {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        DrawerHeader(
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.onPrimary,
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.all(4),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.asset(
                    'assets/logo2.jpeg',
                    height: 50,
                    width: 50,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Workshop Panel',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        ListTile(
          leading: Icon(Icons.dashboard, color: Theme.of(context).colorScheme.onSurface),
          title: const Text('Dashboard', style: TextStyle(fontWeight: FontWeight.w600)),
          onTap: () {
            if (Scaffold.maybeOf(context)?.hasDrawer ?? false) {
              Navigator.pop(context);
            }
          },
        ),
        const Divider(height: 32),
        ListTile(
          leading: const Icon(Icons.logout, color: Colors.redAccent),
          title: const Text('Logout', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
          onTap: () => _logout(context),
        ),
      ],
    );
  }

  Widget _buildMainContent(BuildContext context) {
    return Center(
      child: Text(
        'Welcome, Workshop!',
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurface,
          fontSize: 24,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appBar = AppBar(
      title: const Text('Workshop Dashboard'),
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      foregroundColor: Theme.of(context).colorScheme.onSurface,
      actions: [
        IconButton(
          icon: const Icon(Icons.logout),
          onPressed: () => _logout(context),
        )
      ],
    );

    return Responsive(
      mobile: Scaffold(
        appBar: appBar,
        drawer: Drawer(child: _buildDrawerContent(context)),
        body: _buildMainContent(context),
      ),
      tablet: Scaffold(
        appBar: appBar,
        drawer: Drawer(child: _buildDrawerContent(context)),
        body: _buildMainContent(context),
      ),
      desktop: Scaffold(
        body: Row(
          children: [
            Container(
              width: 250,
              color: Theme.of(context).colorScheme.surface,
              child: _buildDrawerContent(context),
            ),
            const VerticalDivider(width: 1, thickness: 1),
            Expanded(
              child: Scaffold(
                appBar: appBar,
                body: _buildMainContent(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
