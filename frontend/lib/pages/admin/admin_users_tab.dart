import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../services/admin_service.dart';

// Written by Vincent Nguyen 
// Differentiate customers and businesses
const Color _customerColor = Colors.blue;
const Color _businessColor = Color(0xFF2E7D32);

// Displays registered customers and businesses in the admin dashboard.
class AdminUsersTab extends StatefulWidget {
  const AdminUsersTab({super.key});

  @override
  State<AdminUsersTab> createState() => _AdminUsersTabState();
}

// Edited by Vincent Nguyen 
// Manages loading, searching, filtering, and sorting registered users.
class _AdminUsersTabState extends State<AdminUsersTab> {
  bool _loading = true;
  List<Map<String, dynamic>> _users = [];
  String _searchQuery = '';

  String _roleFilter = 'all';

  String _sortBy = 'name_az';

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  // Edited by Vincent Nguyen 
  // Loads customer and business records and identifies each user's role.
  Future<void> _loadUsers() async {
    setState(() => _loading = true);
    try{
      final customers = await AdminService.getAllCustomers();
      final businesses = await AdminService.getAllBusinesses();

      final List<Map<String, dynamic>> users = [];

      for(final c in customers){
        final user = Map<String, dynamic>.from(c);
        user['_role'] = 'customer';
        user['_name'] = '${c['first_name'] ?? ''} ${c['last_name'] ?? ''}'.trim();
        users.add(user);
      }

      for(final b in businesses){
        final user = Map<String, dynamic>.from(b);
        user['_role'] = 'business';
        String name = (b['business_name'] ?? '').toString().trim();
        if(name.isEmpty){
          name = '${b['first_name'] ?? ''} ${b['last_name'] ?? ''}'.trim();
        }
        user['_name'] = name;
        users.add(user);
      }

      _users = users;
    }catch(error){
      if(!mounted){
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading users: $error')),
      );
    }
    if(!mounted){
      return;
    }
    setState(() => _loading = false);
  }

  // Written by Vincent Nguyen 
  // Returns the account creation date for sorting users.
  DateTime _createdAt(Map<String, dynamic> user){
    final parsed = DateTime.tryParse((user['created_at'] ?? '').toString());
    if(parsed == null){
      return DateTime(2000);
    }
    return parsed;
  }

  // Edited by Vincent Nguyen 
  // Filters and sorts users based on the selected search and filter options.
  List<Map<String, dynamic>> get _filteredUsers {
    final q = _searchQuery.toLowerCase();
    final List<Map<String, dynamic>> list = [];

    for(final u in _users){
      if(_roleFilter != 'all' && u['_role'] != _roleFilter){
        continue;
      }
      if(q.isNotEmpty){
        final name = (u['_name'] ?? '').toString().toLowerCase();
        final email = (u['email'] ?? '').toString().toLowerCase();
        if (!name.contains(q) && !email.contains(q)) {
          continue;
        }
      }
      list.add(u);
    }

    list.sort((a, b){
      final nameA = (a['_name'] ?? '').toString().toLowerCase();
      final nameB = (b['_name'] ?? '').toString().toLowerCase();
      final emailA = (a['email'] ?? '').toString().toLowerCase();
      final emailB = (b['email'] ?? '').toString().toLowerCase();

      if(_sortBy == 'name_za'){
        return nameB.compareTo(nameA);
      }
      if(_sortBy == 'email_az'){
        return emailA.compareTo(emailB);
      }
      if(_sortBy == 'email_za'){
        return emailB.compareTo(emailA);
      }
      if(_sortBy == 'newest'){
        return _createdAt(b).compareTo(_createdAt(a));
      }
      if(_sortBy == 'oldest'){
        return _createdAt(a).compareTo(_createdAt(b));
      }
      return nameA.compareTo(nameB);
    });

    return list;
  }

  // Written by Vincent Nguyen 
  // Counts users by role for the filter chips.
  int _countFor(String role){
    if(role == 'all'){
      return _users.length;
    }
    int count = 0;
    for(final u in _users){
      if(u['_role'] == role){
        count++;
      }
    }
    return count;
  }

  // Written by Vincent Nguyen 
  // Builds a selectable role filter chip.
  Widget _roleChip(String role, String label, Color color){
    final selected = _roleFilter == role;
    Color textColor = AppTheme.bodyGrey;
    if(selected){
      textColor = color;
    }
    return ChoiceChip(
      label: Text('$label (${_countFor(role)})'),
      selected: selected,
      selectedColor: color.withValues(alpha: 0.15),
      labelStyle: TextStyle(color: textColor, fontWeight: FontWeight.w600, fontSize: 12),
      onSelected: (_) => setState(() => _roleFilter = role),
    );
  }

  // Written by Vincent Nguyen 
  // Builds the role filters and user sorting dropdown.
  Widget _buildFilterBar(){
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            children: [
              _roleChip('all', 'All', Colors.black87),
              _roleChip('customer', 'Customers', _customerColor),
              _roleChip('business', 'Businesses', _businessColor),
            ],
          ),
          Row(
            children: [
              Text(
                '${_filteredUsers.length} shown',
                style: TextStyle(color: AppTheme.bodyGrey, fontWeight: FontWeight.w500),
              ),
              const Spacer(),
              Icon(Icons.sort, size: 18, color: AppTheme.bodyGrey),
              const SizedBox(width: 6),
              DropdownButton<String>(
                value: _sortBy,
                underline: const SizedBox(),
                style: TextStyle(fontSize: 13, color: AppTheme.headingDark, fontWeight: FontWeight.w600),
                items: const [
                  DropdownMenuItem(value: 'name_az', child: Text('Name A-Z')),
                  DropdownMenuItem(value: 'name_za', child: Text('Name Z-A')),
                  DropdownMenuItem(value: 'email_az', child: Text('Email A-Z')),
                  DropdownMenuItem(value: 'email_za', child: Text('Email Z-A')),
                  DropdownMenuItem(value: 'newest', child: Text('Newest first')),
                  DropdownMenuItem(value: 'oldest', child: Text('Oldest first')),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _sortBy = value);
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Builds the search bar, filters, and registered user list.
  @override
  Widget build(BuildContext context){
    if(_loading){
      return const Center(child: CircularProgressIndicator());
    }

    final users = _filteredUsers;

    Widget list;
    if(users.isEmpty){
      String emptyText = 'No users found';
      if(_searchQuery.isNotEmpty){
        emptyText = 'No matching users';
      }
      list = Center(
        child: Text(emptyText, style: TextStyle(color: AppTheme.bodyGrey)),
      );
    } 
    else{
      list = RefreshIndicator(
        onRefresh: _loadUsers,
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: users.length,
          itemBuilder: (context, i) {
            final user = users[i];
            return _UserCard(
              user: user,
              onTap: () => _showDetails(user),
            );
          },
        ),
      );
    }

    return Column(
      children: [
        // ── Search Bar ──
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Search users by name or email...',
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            onChanged: (val) => setState(() => _searchQuery = val),
          ),
        ),

        // ── Role filter and sort ──
        _buildFilterBar(),

        // ── User List ──
        Expanded(child: list),
      ],
    );
  }

  // Edited by Vincent Nguyen 
  // Displays detailed information for the selected customer or business.
  void _showDetails(Map<String, dynamic> user) {
    final isBusiness = user['_role'] == 'business';

    Color color = _customerColor;
    String roleLabel = 'Customer';
    String id = (user['customer_id'] ?? 'N/A').toString();
    if(isBusiness){
      color = _businessColor;
      roleLabel = 'Business';
      id = (user['business_id'] ?? 'N/A').toString();
    }

    String name = (user['_name'] ?? '').toString();
    if(name.isEmpty){
      name = 'Unknown User';
    }

    final List<Widget> rows = [
      _DetailRow(label: 'Role', value: roleLabel),
      _DetailRow(label: 'ID', value: id),
    ];
    if(isBusiness){
      final owner = '${user['first_name'] ?? ''} ${user['last_name'] ?? ''}'.trim();
      if(owner.isNotEmpty){
        rows.add(_DetailRow(label: 'Owner', value: owner));
      }
    }
    rows.add(_DetailRow(label: 'Email', value: _orNotAvailable(user['email'])));
    rows.add(_DetailRow(label: 'Phone', value: _orNotAvailable(user['phone_number'])));
    rows.add(_DetailRow(label: 'Address', value: _orNotAvailable(user['location'])));
    rows.add(_DetailRow(label: 'Joined', value: _formatDate(user['created_at'])));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.5,
          maxChildSize: 0.85,
          minChildSize: 0.3,
          expand: false,
          builder: (ctx, scrollController) {
            return SingleChildScrollView(
              controller: scrollController,
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: CircleAvatar(
                      radius: 36,
                      backgroundColor: color.withValues(alpha: 0.15),
                      child: Text(
                        _getInitials(name),
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: color,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Text(
                      name,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.headingDark,
                          ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Center(child: _RoleBadge(role: user['_role'].toString())),
                  const SizedBox(height: 20),
                  ...rows,
                  const SizedBox(height: 16),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // Returns N/A when a user information field is empty.
  String _orNotAvailable(dynamic value){
    final text = (value ?? '').toString().trim();
    if(text.isEmpty){
      return 'N/A';
    }
    return text;
  }

  // Formats an account creation date for display.
  String _formatDate(dynamic date){
    if(date == null){
      return 'N/A';
    }
    final dt = DateTime.tryParse(date.toString());
    if(dt == null){
      return 'N/A';
    }
    final local = dt.toLocal();
    return '${local.month}/${local.day}/${local.year}';
  }
}

// Written by Vincent Nguyen 
// First letters of the first two words, or ? if there's no name
String _getInitials(String name){
  final trimmed = name.trim();
  if(trimmed.isEmpty){
    return '?';
  }
  final parts = trimmed.split(' ');
  if(parts.length >= 2 && parts[1].isNotEmpty){
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }
  return parts[0][0].toUpperCase();
}

// Written by Vincent Nguyen 
// Small colored label that says Customer or Business
class _RoleBadge extends StatelessWidget {
  final String role;

  const _RoleBadge({required this.role});

  @override
  Widget build(BuildContext context) {
    Color color = _customerColor;
    String label = 'Customer';
    if(role == 'business'){
      color = _businessColor;
      label = 'Business';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }
}

// Edited by Vincent Nguyen 
// Avatar color and badge depend on the role
class _UserCard extends StatelessWidget {
  final Map<String, dynamic> user;
  final VoidCallback onTap;

  const _UserCard({required this.user, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final name = (user['_name'] ?? '').toString();
    final email = (user['email'] ?? '').toString();
    final role = user['_role'].toString();

    Color color = _customerColor;
    if(role == 'business'){
      color = _businessColor;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border(left: BorderSide(color: color, width: 4)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          child: Text(
            _getInitials(name),
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
              ),
            ),
            const SizedBox(width: 8),
            _RoleBadge(role: role),
          ],
        ),
        subtitle: Text(
          email,
          style: TextStyle(color: AppTheme.bodyGrey, fontSize: 13),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: AppTheme.bodyGrey,
                fontSize: 14,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }
}