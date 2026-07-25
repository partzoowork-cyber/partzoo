import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../auth/login_screen.dart';
import '../../widgets/responsive_layout.dart';

class AdminDashboardScreen extends StatelessWidget {
  const AdminDashboardScreen({super.key});

  static const Color logoOrange = Color(0xFFFF914C);
  static const Color logoBlack = Colors.black;

  Future<void> _logout(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access_token');
    if (!context.mounted) return;
    Navigator.of(
      context,
    ).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  Widget _buildDrawerContent(BuildContext context) {
    return Container(
      color: const Color.fromARGB(255, 255, 255, 255),
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: const BoxDecoration(
              color: Color.fromARGB(255, 255, 255, 255),
              border: Border(
                bottom: BorderSide(
                  color: Color.fromARGB(255, 0, 0, 0),
                  width: 2,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Image.asset(
                  'assets/logo2.jpeg',
                  height: 70,
                  width: 70,
                  fit: BoxFit.contain,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Partzzo Admin',
                  style: TextStyle(
                    color: Color.fromARGB(255, 0, 0, 0),
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.dashboard, color: logoOrange),
            title: const Text(
              'Dashboard',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: Color.fromARGB(255, 0, 0, 0),
              ),
            ),
            onTap: () {
              if (Scaffold.maybeOf(context)?.hasDrawer ?? false) {
                Navigator.pop(context);
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.pending_actions, color: logoOrange),
            title: const Text(
              'Pending Users',
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: Color.fromARGB(255, 0, 0, 0),
              ),
            ),
            onTap: () {},
          ),
          ListTile(
            leading: const Icon(Icons.people_outline, color: logoOrange),
            title: const Text(
              'All Users',
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: Color.fromARGB(255, 0, 0, 0),
              ),
            ),
            onTap: () {},
          ),
          ListTile(
            leading: const Icon(Icons.build_circle_outlined, color: logoOrange),
            title: const Text(
              'Workshops',
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: Color.fromARGB(255, 0, 0, 0),
              ),
            ),
            onTap: () {},
          ),
          ListTile(
            leading: const Icon(Icons.storefront_outlined, color: logoOrange),
            title: const Text(
              'Dealers',
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: Color.fromARGB(255, 0, 0, 0),
              ),
            ),
            onTap: () {},
          ),
          const Divider(color: Color.fromARGB(60, 0, 0, 0), height: 32),
          ListTile(
            leading: const Icon(Icons.logout, color: logoOrange),
            title: const Text(
              'Logout',
              style: TextStyle(
                color: Color.fromARGB(255, 255, 0, 0),
                fontWeight: FontWeight.bold,
              ),
            ),
            onTap: () => _logout(context),
          ),
        ],
      ),
    );
  }

  Widget _buildMainContent(BuildContext context, int crossAxisCount) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Welcome, Admin',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: logoBlack,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Manage users, workshops, and dealers from here.',
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(color: Colors.black54),
            ),
            const SizedBox(height: 32),
            Expanded(
              child: GridView.count(
                crossAxisCount: crossAxisCount,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
                children: [
                  _buildDashboardCard(
                    context: context,
                    title: 'Pending Users',
                    icon: Icons.pending_actions,
                    color: Colors.orange,
                    onTap: () {},
                  ),
                  _buildDashboardCard(
                    context: context,
                    title: 'All Users',
                    icon: Icons.people_outline,
                    color: Colors.blue,
                    onTap: () {},
                  ),
                  _buildDashboardCard(
                    context: context,
                    title: 'Workshops',
                    icon: Icons.build_circle_outlined,
                    color: Colors.green,
                    onTap: () {},
                  ),
                  _buildDashboardCard(
                    context: context,
                    title: 'Dealers',
                    icon: Icons.storefront_outlined,
                    color: Colors.red,
                    onTap: () {},
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appBar = AppBar(
      title: Row(
        children: [
          Image.asset(
            'assets/logo2.jpeg',
            height: 42,
            width: 42,
            fit: BoxFit.contain,
          ),
          const SizedBox(width: 12),
          //const Text('Admin Dashboard', style: TextStyle(fontWeight: FontWeight.bold, color: logoOrange)),
        ],
      ),
      backgroundColor: const Color.fromARGB(255, 255, 255, 255),
      iconTheme: const IconThemeData(color: logoOrange),
      actions: [
        IconButton(
          icon: const Icon(Icons.logout, color: Color.fromARGB(255, 255, 0, 0)),
          onPressed: () => _logout(context),
          tooltip: 'Logout',
        ),
      ],
    );

    return Responsive(
      mobile: Scaffold(
        backgroundColor: Colors.grey[100],
        appBar: appBar,
        drawer: Drawer(child: _buildDrawerContent(context)),
        body: _buildMainContent(context, 2),
      ),
      tablet: Scaffold(
        backgroundColor: Colors.grey[100],
        appBar: appBar,
        drawer: Drawer(child: _buildDrawerContent(context)),
        body: _buildMainContent(context, 3),
      ),
      desktop: Scaffold(
        backgroundColor: Colors.grey[100],
        body: Row(
          children: [
            Container(
              width: 250,
              color: logoBlack,
              child: _buildDrawerContent(context),
            ),
            Expanded(
              child: Scaffold(
                appBar: appBar,
                backgroundColor: Colors.grey[100],
                body: _buildMainContent(context, 4),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDashboardCard({
    required BuildContext context,
    required String title,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 4,
      shadowColor: Colors.black12,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 36, color: color),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: logoBlack,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
