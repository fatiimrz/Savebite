import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../services/admin_service.dart';
import '../../services/category_service.dart';
import '../../widgets/close_form.dart';

// Allows admins to manage food categories.
class AdminCategoriesPage extends StatefulWidget {
  const AdminCategoriesPage({super.key});

  @override
  State<AdminCategoriesPage> createState() => _AdminCategoriesPageState();
}

class _AdminCategoriesPageState extends State<AdminCategoriesPage> {
  bool _loading = true;
  List<Map<String, dynamic>> _categories = [];

  // Maps category names to their corresponding icons.
  static const _iconOptions = <String, IconData>{
    'restaurant': Icons.restaurant,
    'bakery': Icons.bakery_dining,
    'cafe': Icons.coffee,
    'grocery': Icons.local_grocery_store,
    'produce': Icons.eco,
    'dairy': Icons.egg,
    'meat': Icons.lunch_dining,
    'seafood': Icons.set_meal,
    'dessert': Icons.cake,
    'drinks': Icons.local_drink,
    'snacks': Icons.cookie,
    'frozen': Icons.ac_unit,
    'organic': Icons.grass,
    'vegan': Icons.spa,
    'category': Icons.category,
  };

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  // Loads the available categories from the admin service.
  Future<void> _loadCategories() async {
    setState(() => _loading = true);
    try {
      _categories = await AdminService.getCategories();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
    if (mounted) setState(() => _loading = false);
  }

  // Opens a dialog for creating a new category and selecting its icon.
  void _showAddDialog() {
    final nameController = TextEditingController();
    String selectedIcon = 'category';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setDialogState) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: CloseForm(
            title: 'Add Category',
            onClose: () => Navigator.pop(ctx),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  hintText: 'Category name',
                  contentPadding: EdgeInsets.all(12),
                ),
              ),
              const SizedBox(height: 14),
              const Text('Choose an icon:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _iconOptions.entries.map((e) {
                  final isSelected = selectedIcon == e.key;
                  return GestureDetector(
                    onTap: () => setDialogState(() => selectedIcon = e.key),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: isSelected ? AppTheme.seed.withValues(alpha: 0.15) : Colors.grey.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: isSelected ? Border.all(color: AppTheme.seed, width: 2) : null,
                      ),
                      child: Icon(e.value, size: 20, color: isSelected ? AppTheme.seed : AppTheme.iconGrey),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () async {
                final name = nameController.text.trim();
                if (name.isEmpty) return;
                Navigator.pop(ctx);
                try {
                  await AdminService.addCategory(name, selectedIcon);
                  CategoryService.invalidate();
                  await _loadCategories();
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Category "$name" added'), backgroundColor: AppTheme.seed));
                } catch (e) {
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
                }
              },
              style: FilledButton.styleFrom(backgroundColor: AppTheme.seed),
              child: const Text('Add'),
            ),
          ],
        );
      }),
    );
  }

  // Confirms and handles the deletion of a selected category.
  void _confirmDelete(Map<String, dynamic> cat) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: CloseForm(
          title: 'Delete Category',
          onClose: () => Navigator.pop(ctx),
        ),
        content: Text('Are you sure you want to delete "${cat['name']}"?', style: const TextStyle(fontSize: 14)),
        actions: [
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await AdminService.deleteCategory(cat['id'].toString());
                CategoryService.invalidate();
                await _loadCategories();
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Category deleted'), backgroundColor: Colors.red));
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
              }
            },
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  // Builds the category management page and category list.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage Categories', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: AppTheme.headingDark)),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => Navigator.pop(context)),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_outline, color: AppTheme.seed),
            onPressed: _showAddDialog,
            tooltip: 'Add Category',
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _categories.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.category, size: 48, color: AppTheme.bodyGrey.withValues(alpha: 0.5)),
                      const SizedBox(height: 12),
                      Text('No categories yet', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.bodyGrey)),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _showAddDialog,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add your first category'),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadCategories,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _categories.length,
                    itemBuilder: (ctx, i) {
                      final cat = _categories[i];
                      final iconKey = cat['icon']?.toString() ?? 'category';
                      final iconData = _iconOptions[iconKey] ?? Icons.category;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2))],
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                          leading: CircleAvatar(
                            radius: 20,
                            backgroundColor: AppTheme.seed.withValues(alpha: 0.1),
                            child: Icon(iconData, size: 20, color: AppTheme.seed),
                          ),
                          title: Text(cat['name'] ?? 'Unknown', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, size: 20, color: Colors.red),
                            onPressed: () => _confirmDelete(cat),
                          ),
                        ),
                      );
                    },
                  ),
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddDialog,
        backgroundColor: AppTheme.seed,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }
}
