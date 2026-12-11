import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/api_service.dart';
import '../auth/login_screen.dart';
import 'admin_dashboard_screen.dart';
import 'admin_workshops_screen.dart';
import '../../widgets/responsive_layout.dart';

class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  static const Color logoOrange = Color(0xFFFF914C);
  static const Color logoBlack = Colors.black;

  List<dynamic> _users = [];
  bool _isLoading = true;
  String _errorMessage = '';

  String _selectedRoleFilter = 'All';
  String _selectedStatusFilter = 'All';
  final TextEditingController _searchController = TextEditingController();
  final Set<int> _actionLoadingIds = {};

  final List<String> _roleFilters = [
    'All',
    'User',
    'Workshop',
    'Vendor',
    'Dealer',
    'Admin',
  ];
  //187.127.139.27
  final List<String> _statusFilters = [
    'All',
    'active',
    'pending_admin',
    'pending_otp',
    'rejected',
    'deactivated',
  ];

  @override
  void initState() {
    super.initState();
    _fetchUsers();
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

  Future<void> _fetchUsers() async {
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final response = await ApiService.getUsers(
        role: _selectedRoleFilter == 'All' ? null : _selectedRoleFilter,
        status: _selectedStatusFilter == 'All' ? null : _selectedStatusFilter,
        search: _searchController.text.trim().isEmpty
            ? null
            : _searchController.text.trim(),
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          _users = data;
          _isLoading = false;
        });
      } else {
        setState(() {
          _errorMessage = 'Failed to load users (${response.statusCode})';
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
    String userName, {
    VoidCallback? onSuccess,
  }) async {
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
        if (action == 'deactivate') actionText = 'deactivated';
        if (action == 'activate') actionText = 'activated';

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$userName was $actionText successfully!'),
            backgroundColor: action == 'approve' || action == 'activate'
                ? Colors.green
                : action == 'reject'
                ? Colors.red
                : Colors.orange,
          ),
        );
        _fetchUsers();
        onSuccess?.call();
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

  Future<void> _confirmDeleteUser(
    int userId,
    String userName, {
    VoidCallback? onSuccess,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: const [
            Icon(Icons.warning_amber_rounded, color: Colors.red, size: 28),
            SizedBox(width: 8),
            Text('Delete User', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          'Are you sure you want to permanently delete "$userName"?\n\nThis action cannot be undone.',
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
              content: Text('$userName deleted successfully!'),
              backgroundColor: Colors.redAccent,
            ),
          );
          _fetchUsers();
          onSuccess?.call();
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

  // --- UI Components ---

  Widget _buildRoleBadge(String role) {
    Color bg;
    Color fg;
    IconData icon;

    switch (role.toLowerCase()) {
      case 'workshop':
        bg = const Color(0xFFE8F5E9);
        fg = const Color(0xFF2E7D32);
        icon = Icons.build_circle_outlined;
        break;
      case 'vendor':
        bg = const Color(0xFFFFF3E0);
        fg = const Color(0xFFE65100);
        icon = Icons.store_mall_directory_outlined;
        break;
      case 'dealer':
        bg = const Color(0xFFEDE7F6);
        fg = const Color(0xFF512DA8);
        icon = Icons.storefront_outlined;
        break;
      case 'admin':
        bg = const Color(0xFFFFEBEE);
        fg = const Color(0xFFC62828);
        icon = Icons.admin_panel_settings_outlined;
        break;
      case 'user':
      default:
        bg = const Color(0xFFE3F2FD);
        fg = const Color(0xFF1565C0);
        icon = Icons.person_outline;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: fg.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 5),
          Text(
            role,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.2,
            ),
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

    switch (status.toLowerCase()) {
      case 'active':
        bg = const Color(0xFFE8F5E9);
        fg = const Color(0xFF2E7D32);
        label = 'Active';
        icon = Icons.check_circle;
        break;
      case 'pending_admin':
        bg = const Color(0xFFFFF3E0);
        fg = const Color(0xFFE65100);
        label = 'Pending Admin';
        icon = Icons.hourglass_top_rounded;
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  String _formatStatusName(String status) {
    switch (status) {
      case 'All':
        return 'All Statuses';
      case 'active':
        return 'Active';
      case 'pending_admin':
        return 'Pending Admin';
      case 'pending_otp':
        return 'Pending OTP';
      case 'rejected':
        return 'Rejected';
      case 'deactivated':
        return 'Deactivated';
      default:
        return status;
    }
  }

  Widget _buildRoleFilterChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: _roleFilters.map((role) {
          final isSelected = _selectedRoleFilter == role;
          return Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: ChoiceChip(
              label: Text(role == 'All' ? 'All Roles' : role),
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
                    _selectedRoleFilter = role;
                  });
                  _fetchUsers();
                }
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildStatusFilterChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: _statusFilters.map((status) {
          final isSelected = _selectedStatusFilter == status;
          return Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: FilterChip(
              label: Text(_formatStatusName(status)),
              selected: isSelected,
              selectedColor: logoOrange.withOpacity(0.2),
              checkmarkColor: logoOrange,
              labelStyle: TextStyle(
                color: isSelected ? const Color(0xFFD35400) : Colors.black87,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                fontSize: 12,
              ),
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: isSelected ? logoOrange : Colors.grey.shade300,
                ),
              ),
              onSelected: (selected) {
                setState(() {
                  _selectedStatusFilter = selected ? status : 'All';
                });
                _fetchUsers();
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  /// Displays the interactive Modal with full details of the specified user
  void _showUserDetailsModal(Map<String, dynamic> user) {
    final int userId = user['id'] ?? 0;
    final String name = user['name'] ?? 'N/A';
    final String email = user['email'] ?? 'N/A';
    final String phone = user['phone_number'] ?? 'N/A';
    final String role = user['role'] ?? 'User';
    final String businessName = user['business_name'] ?? '';
    final String status = user['status'] ?? 'active';
    final bool isActive = user['is_active'] ?? false;
    final String fcmToken = user['fcm_token'] ?? '';
    final String createdAt = user['created_at'] != null
        ? user['created_at'].toString().replaceAll('T', ' ').split('.').first
        : 'N/A';

    final bool isWorkshopOrVendor =
        role.toLowerCase() == 'workshop' ||
        role.toLowerCase() == 'vendor' ||
        role.toLowerCase() == 'dealer';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final bool isActionLoading = _actionLoadingIds.contains(userId);

            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.88,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(24),
                  topRight: Radius.circular(24),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 20,
                    offset: Offset(0, -2),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Handle bar
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(top: 12, bottom: 8),
                      width: 44,
                      height: 5,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),

                  // Header with user summary
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: logoOrange.withOpacity(0.15),
                          child: Text(
                            name.isNotEmpty ? name[0].toUpperCase() : 'U',
                            style: const TextStyle(
                              color: logoOrange,
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: logoBlack,
                                ),
                              ),
                              if (businessName.isNotEmpty &&
                                  businessName != 'N/A') ...[
                                const SizedBox(height: 2),
                                Text(
                                  businessName,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Colors.grey.shade700,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  _buildRoleBadge(role),
                                  const SizedBox(width: 8),
                                  _buildStatusBadge(status),
                                ],
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.grey),
                          onPressed: () => Navigator.pop(modalContext),
                        ),
                      ],
                    ),
                  ),

                  const Divider(height: 1),

                  // Scrollable user details
                  Flexible(
                    child: ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        const Text(
                          'ACCOUNT INFORMATION',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 12),

                        _buildDetailTile(
                          icon: Icons.tag,
                          title: 'User ID',
                          value: '#$userId',
                          trailing: null,
                        ),
                        _buildDetailTile(
                          icon: Icons.person_outline,
                          title: 'Full Name',
                          value: name,
                        ),
                        if (businessName.isNotEmpty && businessName != 'N/A')
                          _buildDetailTile(
                            icon: Icons.business_outlined,
                            title: 'Business / Workshop Name',
                            value: businessName,
                          ),
                        _buildDetailTile(
                          icon: Icons.email_outlined,
                          title: 'Email Address',
                          value: email,
                          onCopy: () {
                            Clipboard.setData(ClipboardData(text: email));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Email copied to clipboard'),
                              ),
                            );
                          },
                        ),
                        _buildDetailTile(
                          icon: Icons.phone_outlined,
                          title: 'Phone Number',
                          value: phone.isNotEmpty ? phone : 'Not provided',
                          onCopy: phone.isNotEmpty
                              ? () {
                                  Clipboard.setData(ClipboardData(text: phone));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Phone copied to clipboard',
                                      ),
                                    ),
                                  );
                                }
                              : null,
                        ),
                        _buildDetailTile(
                          icon: Icons.verified_user_outlined,
                          title: 'Account Status',
                          value: _formatStatusName(status),
                        ),
                        _buildDetailTile(
                          icon: Icons.toggle_on_outlined,
                          title: 'Active in System',
                          value: isActive
                              ? 'Yes (Can log in)'
                              : 'No (Access blocked)',
                        ),
                        _buildDetailTile(
                          icon: Icons.calendar_today_outlined,
                          title: 'Registration Date',
                          value: createdAt,
                        ),
                        _buildDetailTile(
                          icon: Icons.notifications_active_outlined,
                          title: 'Mobile Push Notifications',
                          value: fcmToken.isNotEmpty
                              ? 'Device Registered (Ready for push)'
                              : 'No device token registered yet',
                        ),

                        const SizedBox(height: 24),
                        const Text(
                          'ADMINISTRATIVE ACTIONS',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 14),

                        if (isActionLoading)
                          const Center(
                            child: Padding(
                              padding: EdgeInsets.all(16.0),
                              child: CircularProgressIndicator(
                                color: logoOrange,
                              ),
                            ),
                          )
                        else
                          Column(
                            children: [
                              // Approve Button (if pending or rejected or deactivated)
                              if (status != 'active' || !isActive) ...[
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF2E7D32),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 14,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.check_circle_outline,
                                    ),
                                    label: Text(
                                      isWorkshopOrVendor
                                          ? 'Approve & Send Notification'
                                          : 'Activate Account',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                    onPressed: () {
                                      Navigator.pop(modalContext);
                                      _handleUserAction(
                                        userId,
                                        'approve',
                                        name,
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(height: 10),
                              ],

                              // Reject Button (if pending)
                              if (status == 'pending_admin') ...[
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.red.shade700,
                                      side: BorderSide(
                                        color: Colors.red.shade300,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 14,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    icon: const Icon(Icons.cancel_outlined),
                                    label: const Text(
                                      'Reject Application',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                    onPressed: () {
                                      Navigator.pop(modalContext);
                                      _handleUserAction(userId, 'reject', name);
                                    },
                                  ),
                                ),
                                const SizedBox(height: 10),
                              ],

                              // Deactivate Button (if active and not Admin)
                              if (status == 'active' &&
                                  role.toLowerCase() != 'admin') ...[
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.orange.shade800,
                                      side: BorderSide(
                                        color: Colors.orange.shade300,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 14,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.pause_circle_outline,
                                    ),
                                    label: const Text(
                                      'Temporarily Deactivate',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                    onPressed: () {
                                      Navigator.pop(modalContext);
                                      _handleUserAction(
                                        userId,
                                        'deactivate',
                                        name,
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(height: 10),
                              ],

                              // Delete Button (if not Admin)
                              if (role.toLowerCase() != 'admin') ...[
                                SizedBox(
                                  width: double.infinity,
                                  child: TextButton.icon(
                                    style: TextButton.styleFrom(
                                      foregroundColor: Colors.red.shade700,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.delete_forever_outlined,
                                    ),
                                    label: const Text(
                                      'Delete User Permanently',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    onPressed: () {
                                      Navigator.pop(modalContext);
                                      _confirmDeleteUser(userId, name);
                                    },
                                  ),
                                ),
                              ],
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDetailTile({
    required IconData icon,
    required String title,
    required String value,
    VoidCallback? onCopy,
    Widget? trailing,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: logoOrange),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    color: Colors.black87,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (onCopy != null)
            IconButton(
              icon: const Icon(Icons.copy, size: 16, color: Colors.grey),
              onPressed: onCopy,
              tooltip: 'Copy',
            )
          else if (trailing != null)
            trailing,
        ],
      ),
    );
  }

  Widget _buildUserCard(dynamic user) {
    final String name = user['name'] ?? 'N/A';
    final String email = user['email'] ?? 'N/A';
    final String role = user['role'] ?? 'User';
    final String businessName = user['business_name'] ?? '';
    final String status = user['status'] ?? 'active';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _showUserDetailsModal(user),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Avatar with initial
                CircleAvatar(
                  radius: 24,
                  backgroundColor: logoOrange.withOpacity(0.12),
                  child: Text(
                    name.isNotEmpty ? name[0].toUpperCase() : 'U',
                    style: const TextStyle(
                      color: logoOrange,
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 14),

                // Left Side: User Name & Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: logoBlack,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      if (businessName.isNotEmpty && businessName != 'N/A') ...[
                        Row(
                          children: [
                            const Icon(
                              Icons.business_outlined,
                              size: 13,
                              color: Colors.grey,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                businessName,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade700,
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                      ],
                      Text(
                        email,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 10),

                // Right Side: Role Badge + Status + Chevron indicator
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildRoleBadge(role),
                    const SizedBox(height: 6),
                    _buildStatusBadge(status),
                  ],
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.grey,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
            tileColor: logoOrange.withOpacity(0.12),
            leading: const Icon(Icons.people, color: logoOrange),
            title: const Text(
              'All Users',
              style: TextStyle(fontWeight: FontWeight.bold, color: logoOrange),
            ),
            onTap: () {
              if (Scaffold.maybeOf(context)?.hasDrawer ?? false) {
                Navigator.pop(context);
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.build_circle_outlined, color: logoOrange),
            title: const Text(
              'Workshops',
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: Colors.black,
              ),
            ),
            onTap: () {
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => const AdminWorkshopsScreen()),
              );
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

  Widget _buildSummaryCard(
    String title,
    int count,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                count.toString(),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
              Text(
                title,
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.grey.shade600,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMainContent(BuildContext context) {
    final int totalCount = _users.length;
    final int customerCount = _users
        .where((u) => (u['role'] ?? '').toString().toLowerCase() == 'user')
        .length;
    final int workshopCount = _users
        .where((u) => (u['role'] ?? '').toString().toLowerCase() == 'workshop')
        .length;
    final int vendorCount = _users
        .where(
          (u) =>
              (u['role'] ?? '').toString().toLowerCase() == 'vendor' ||
              (u['role'] ?? '').toString().toLowerCase() == 'dealer',
        )
        .length;

    return SafeArea(
      child: RefreshIndicator(
        color: logoOrange,
        onRefresh: _fetchUsers,
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Title Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'All Users Directory',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: logoBlack,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Browse, inspect details, and manage system users',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh, color: logoOrange),
                    onPressed: _fetchUsers,
                    tooltip: 'Refresh',
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Summary Stats Horizontally Scrollable Row
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  children: [
                    _buildSummaryCard(
                      'Total Users',
                      totalCount,
                      Icons.people_alt_rounded,
                      Colors.blue,
                    ),
                    const SizedBox(width: 10),
                    _buildSummaryCard(
                      'Customers',
                      customerCount,
                      Icons.person_rounded,
                      Colors.teal,
                    ),
                    const SizedBox(width: 10),
                    _buildSummaryCard(
                      'Workshops',
                      workshopCount,
                      Icons.build_circle_rounded,
                      Colors.green,
                    ),
                    const SizedBox(width: 10),
                    _buildSummaryCard(
                      'Vendors & Dealers',
                      vendorCount,
                      Icons.storefront_rounded,
                      Colors.orange,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Search Bar
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Search by name, email, phone, or business...',
                  hintStyle: TextStyle(
                    color: Colors.grey.shade400,
                    fontSize: 14,
                  ),
                  prefixIcon: const Icon(Icons.search, color: logoOrange),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            _fetchUsers();
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 0,
                    horizontal: 16,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: logoOrange, width: 2),
                  ),
                ),
                onSubmitted: (_) => _fetchUsers(),
                onChanged: (val) {
                  if (val.isEmpty) {
                    _fetchUsers();
                  }
                },
              ),
              const SizedBox(height: 12),

              // Role Filter Chips
              _buildRoleFilterChips(),
              const SizedBox(height: 8),

              // Status Filter Chips
              _buildStatusFilterChips(),
              const SizedBox(height: 12),

              // User List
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
                              size: 48,
                              color: Colors.red,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _errorMessage,
                              style: const TextStyle(color: Colors.red),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: logoOrange,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: _fetchUsers,
                              child: const Text('Try Again'),
                            ),
                          ],
                        ),
                      )
                    : _users.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.people_outline,
                              size: 56,
                              color: Colors.grey.shade400,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No users found',
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.grey.shade600,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Try adjusting your search or filters',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey.shade500,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        itemCount: _users.length,
                        itemBuilder: (ctx, index) {
                          return _buildUserCard(_users[index]);
                        },
                      ),
              ),
            ],
          ),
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
          const Text(
            'All Users',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: logoBlack,
              fontSize: 18,
            ),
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

    return Responsive(
      mobile: Scaffold(
        backgroundColor: Colors.grey[100],
        appBar: appBar,
        drawer: Drawer(child: _buildDrawerContent(context)),
        body: _buildMainContent(context),
      ),
      tablet: Scaffold(
        backgroundColor: Colors.grey[100],
        appBar: appBar,
        drawer: Drawer(child: _buildDrawerContent(context)),
        body: _buildMainContent(context),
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
                body: _buildMainContent(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
