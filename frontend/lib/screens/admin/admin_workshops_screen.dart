import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/api_service.dart';
import '../auth/login_screen.dart';
import 'admin_dashboard_screen.dart';
import 'admin_users_screen.dart';

class AdminWorkshopsScreen extends StatefulWidget {
  const AdminWorkshopsScreen({super.key});

  @override
  State<AdminWorkshopsScreen> createState() => _AdminWorkshopsScreenState();
}

class _AdminWorkshopsScreenState extends State<AdminWorkshopsScreen> {
  static const Color logoOrange = Color(0xFFFF914C);
  static const Color logoBlack = Colors.black;

  List<dynamic> _workshops = [];
  bool _isLoading = true;
  String _errorMessage = '';
  String _selectedFilter = 'All';
  final TextEditingController _searchController = TextEditingController();
  final Set<int> _actionLoadingIds = {};

  final List<String> _filters = [
    'All',
    'pending_admin',
    'active',
    'rejected',
    'deactivated',
  ];

  @override
  void initState() {
    super.initState();
    _fetchWorkshops();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _logout() async {
    final navigator = Navigator.of(context);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access_token');
    if (!mounted) return;
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  Future<void> _fetchWorkshops() async {
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final response = await ApiService.getUsers(
        role: 'Workshop',
        status: _selectedFilter == 'All' ? null : _selectedFilter,
        search: _searchController.text.trim().isEmpty
            ? null
            : _searchController.text.trim(),
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          _workshops = data;
          _isLoading = false;
        });
      } else {
        setState(() {
          _errorMessage = 'Failed to load workshops (${response.statusCode})';
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Error connecting to server: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _handleUserAction(
    int userId,
    String action,
    String workshopName,
  ) async {
    setState(() {
      _actionLoadingIds.add(userId);
    });

    try {
      final response = await ApiService.updateUserAction(userId, action);
      if (response.statusCode == 200) {
        if (!mounted) return;
        String actionText = action;
        if (action == 'approve') actionText = 'approved';
        if (action == 'reject') actionText = 'rejected';
        if (action == 'deactivate') actionText = 'temporarily deactivated';
        if (action == 'activate') actionText = 'activated';

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$workshopName $actionText successfully!'),
            backgroundColor: action == 'approve' || action == 'activate'
                ? Colors.green
                : action == 'reject'
                ? Colors.red
                : Colors.orange,
          ),
        );
        _fetchWorkshops();
      } else {
        final errorData = json.decode(response.body);
        final detail = errorData['detail'] ?? 'Action failed';
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed: $detail'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) {
        setState(() {
          _actionLoadingIds.remove(userId);
        });
      }
    }
  }

  Future<void> _confirmDeleteUser(int userId, String workshopName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: const [
            Icon(Icons.warning_amber_rounded, color: Colors.red, size: 28),
            SizedBox(width: 8),
            Text(
              'Delete Workshop',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Text(
          'Are you sure you want to permanently delete "$workshopName"?\n\nThis action cannot be undone.',
          style: const TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete Permanently'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() {
        _actionLoadingIds.add(userId);
      });

      try {
        final response = await ApiService.deleteUser(userId);
        if (response.statusCode == 200) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('$workshopName deleted successfully!'),
              backgroundColor: Colors.redAccent,
            ),
          );
          _fetchWorkshops();
        } else {
          final errorData = json.decode(response.body);
          final detail = errorData['detail'] ?? 'Delete failed';
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error: $detail'),
              backgroundColor: Colors.red,
            ),
          );
        }
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      } finally {
        if (mounted) {
          setState(() {
            _actionLoadingIds.remove(userId);
          });
        }
      }
    }
  }

  Widget _buildDrawerContent(BuildContext context) {
    return Container(
      color: Colors.white,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: Colors.black, width: 2)),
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
                    color: Colors.black,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.dashboard_outlined, color: logoOrange),
            title: const Text(
              'Dashboard',
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: Colors.black,
              ),
            ),
            onTap: () {
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => const AdminDashboardScreen()),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.people_outline, color: logoOrange),
            title: const Text(
              'All Users',
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: Colors.black,
              ),
            ),
            onTap: () {
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => const AdminUsersScreen()),
              );
            },
          ),
          ListTile(
            tileColor: logoOrange.withOpacity(0.12),
            leading: const Icon(Icons.build_circle, color: logoOrange),
            title: const Text(
              'Workshops',
              style: TextStyle(fontWeight: FontWeight.bold, color: logoOrange),
            ),
            onTap: () {
              if (Scaffold.maybeOf(context)?.hasDrawer ?? false) {
                Navigator.pop(context);
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.storefront_outlined, color: logoOrange),
            title: const Text(
              'Dealers',
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: Colors.black,
              ),
            ),
            onTap: () {},
          ),
          const Divider(color: Color.fromARGB(60, 0, 0, 0), height: 32),
          ListTile(
            leading: const Icon(Icons.logout, color: logoOrange),
            title: const Text(
              'Logout',
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
            ),
            onTap: _logout,
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    Color bg;
    Color fg;
    String label;
    IconData icon;

    switch (status) {
      case 'active':
        bg = const Color(0xFFE8F5E9);
        fg = const Color(0xFF2E7D32);
        label = 'Approved / Active';
        icon = Icons.check_circle_outline;
        break;
      case 'pending_admin':
        bg = const Color(0xFFFFF3E0);
        fg = const Color(0xFFE65100);
        label = 'Pending Admin Approval';
        icon = Icons.hourglass_empty;
        break;
      case 'pending_otp':
        bg = const Color(0xFFFFF8E1);
        fg = const Color(0xFFF57F17);
        label = 'Pending OTP';
        icon = Icons.mark_email_unread_outlined;
        break;
      case 'rejected':
        bg = const Color(0xFFFFEBEE);
        fg = const Color(0xFFC62828);
        label = 'Rejected';
        icon = Icons.cancel_outlined;
        break;
      case 'deactivated':
        bg = const Color(0xFFECEFF1);
        fg = const Color(0xFF455A64);
        label = 'Deactivated';
        icon = Icons.pause_circle_outline;
        break;
      default:
        bg = Colors.grey.shade200;
        fg = Colors.black87;
        label = status.toUpperCase();
        icon = Icons.info_outline;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: fg.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  String _formatFilterName(String filter) {
    switch (filter) {
      case 'All':
        return 'All';
      case 'pending_admin':
        return 'Pending Approval';
      case 'active':
        return 'Active';
      case 'rejected':
        return 'Rejected';
      case 'deactivated':
        return 'Deactivated';
      default:
        return filter;
    }
  }

  Widget _buildFilterChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: _filters.map((filter) {
          final isSelected = _selectedFilter == filter;
          return Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: ChoiceChip(
              label: Text(_formatFilterName(filter)),
              selected: isSelected,   
              selectedColor: logoOrange,
              labelStyle: TextStyle(
                color: isSelected ? Colors.white : Colors.black87,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                fontSize: 13,
              ),
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: isSelected ? logoOrange : Colors.grey.shade300,
                ),
              ),
              onSelected: (selected) {
                if (selected) {
                  setState(() {
                    _selectedFilter = filter;
                  });
                  _fetchWorkshops();
                }
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildWorkshopCard(dynamic workshop) {
    final int userId = workshop['id'];
    final String name = workshop['name'] ?? 'N/A';
    final String email = workshop['email'] ?? 'N/A';
    final String phone = workshop['phone_number'] ?? 'N/A';
    final String businessName = workshop['business_name'] ?? 'N/A';
    final String status = workshop['status'] ?? 'pending_admin';
    final String createdAt = workshop['created_at'] != null
        ? workshop['created_at'].toString().split('T').first
        : 'N/A';

    final bool isActionLoading = _actionLoadingIds.contains(userId);

    return Card(
      elevation: 3,
      shadowColor: Colors.black12,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top row: Business Name + Status badge
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: logoOrange.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.build_circle_outlined,
                    color: logoOrange,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        businessName.isNotEmpty && businessName != 'N/A'
                            ? businessName
                            : name,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: logoBlack,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Owner: $name',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey.shade700,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                _buildStatusBadge(status),
              ],
            ),
            const Divider(height: 24),
            // Middle section: details grid
            Wrap(
              spacing: 24,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.email_outlined,
                      size: 16,
                      color: Colors.grey,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      email,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.phone_outlined,
                      size: 16,
                      color: Colors.grey,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      phone,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.calendar_today_outlined,
                      size: 16,
                      color: Colors.grey,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Registered: $createdAt',
                      style: const TextStyle(fontSize: 13, color: Colors.grey),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            // Bottom Action buttons row
            if (isActionLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(8.0),
                  child: SizedBox(
                    height: 24,
                    width: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: logoOrange,
                    ),
                  ),
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // 1. Approve Button
                  if (status != 'active')
                    ElevatedButton.icon(
                      icon: const Icon(Icons.check_circle, size: 16),
                      label: const Text('Approve'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2E7D32),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () => _handleUserAction(
                        userId,
                        'approve',
                        businessName.isNotEmpty ? businessName : name,
                      ),
                    ),

                  // 2. Reject Button
                  if (status != 'rejected')
                    OutlinedButton.icon(
                      icon: const Icon(Icons.cancel_outlined, size: 16),
                      label: const Text('Reject'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red.shade700,
                        side: BorderSide(color: Colors.red.shade400),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () => _handleUserAction(
                        userId,
                        'reject',
                        businessName.isNotEmpty ? businessName : name,
                      ),
                    ),

                  // 3. Temporarily Deactivate / Activate Button
                  if (status == 'deactivated')
                    ElevatedButton.icon(
                      icon: const Icon(Icons.play_arrow, size: 16),
                      label: const Text('Re-Activate'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue.shade700,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () => _handleUserAction(
                        userId,
                        'activate',
                        businessName.isNotEmpty ? businessName : name,
                      ),
                    )
                  else
                    OutlinedButton.icon(
                      icon: const Icon(Icons.pause_circle_outline, size: 16),
                      label: const Text('Deactivate'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.orange.shade800,
                        side: BorderSide(color: Colors.orange.shade400),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () => _handleUserAction(
                        userId,
                        'deactivate',
                        businessName.isNotEmpty ? businessName : name,
                      ),
                    ),

                  // 4. Delete Button
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    tooltip: 'Delete Workshop',
                    onPressed: () => _confirmDeleteUser(
                      userId,
                      businessName.isNotEmpty ? businessName : name,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMainBody() {
    return RefreshIndicator(
      onRefresh: _fetchWorkshops,
      color: logoOrange,
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title and summary
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Workshop Management',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: logoBlack,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, color: logoOrange),
                  tooltip: 'Refresh List',
                  onPressed: _fetchWorkshops,
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Search Bar
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search by workshop name, owner, email, or phone...',
                prefixIcon: const Icon(Icons.search, color: logoOrange),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          _fetchWorkshops();
                        },
                      )
                    : null,
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: logoOrange, width: 2),
                ),
              ),
              onSubmitted: (_) => _fetchWorkshops(),
              onChanged: (val) {
                if (val.isEmpty) _fetchWorkshops();
              },
            ),
            const SizedBox(height: 16),

            // Filter Tabs
            _buildFilterChips(),
            const SizedBox(height: 16),

            // Main List Area
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: logoOrange),
                    )
                  : _errorMessage.isNotEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.error_outline,
                            color: Colors.red,
                            size: 48,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _errorMessage,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.red,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            icon: const Icon(Icons.refresh),
                            label: const Text('Try Again'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: logoOrange,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: _fetchWorkshops,
                          ),
                        ],
                      ),
                    )
                  : _workshops.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.build_circle_outlined,
                            size: 64,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No registered workshops found',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey.shade700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _selectedFilter != 'All'
                                ? 'Try switching the filter to "All"'
                                : 'Registered workshops will appear here.',
                            style: TextStyle(color: Colors.grey.shade500),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      itemCount: _workshops.length,
                      itemBuilder: (context, index) {
                        return _buildWorkshopCard(_workshops[index]);
                      },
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
            height: 40,
            width: 40,
            fit: BoxFit.contain,
          ),
          const SizedBox(width: 12),
          const Text(
            'Workshops',
            style: TextStyle(fontWeight: FontWeight.bold, color: logoBlack),
          ),
        ],
      ),
      backgroundColor: Colors.white,
      iconTheme: const IconThemeData(color: logoOrange),
      actions: [
        IconButton(
          icon: const Icon(Icons.logout, color: Colors.red),
          onPressed: _logout,
          tooltip: 'Logout',
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 1100;
        if (isDesktop) {
          return Scaffold(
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
                    backgroundColor: Colors.grey[100],
                    appBar: appBar,
                    body: _buildMainBody(),
                  ),
                ),
              ],
            ),
          );
        } else {
          return Scaffold(
            backgroundColor: Colors.grey[100],
            appBar: appBar,
            drawer: Drawer(child: _buildDrawerContent(context)),
            body: _buildMainBody(),
          );
        }
      },
    );
  }
}
