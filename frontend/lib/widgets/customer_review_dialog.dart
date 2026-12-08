import 'package:flutter/material.dart';
import 'close_form.dart';
import '../services/business_profile_service.dart';
import '../services/customer_reviews_service.dart';
import '../theme/app_theme.dart';

//Written by Vincent Nguyen 
//Returns customer rating saved sucessfully if it returns true
Future<bool> showCustomerReviewDialog(BuildContext context, Map<String, dynamic> order) async {
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => CustomerReviewDialog(order: order),
  );

  if(saved != true){
    return false;
  }

  order['reviewed'] = true;

  if(context.mounted){
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Customer rating saved successfully!'),
        backgroundColor: AppTheme.accent,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
  BusinessProfileService().loadOrders();
  return true;
}

class CustomerReviewDialog extends StatefulWidget {
  final Map<String, dynamic> order;

  const CustomerReviewDialog({super.key, required this.order});

  @override
  State<CustomerReviewDialog> createState() => _CustomerReviewDialogState();
}

class _CustomerReviewDialogState extends State<CustomerReviewDialog>{
  bool _isSaving = false;
  String? _errMsg;

  bool get _isNoShow => widget.order['status'] == 'no_show';

  static const _issueTags = [
    "Didn't pay",
    "Didn't pick up on time",
    "No-show",
    "Rude",
    "Unresponsive",
    "Wrong item claimed",
  ];

  static const _positiveTags = [
    'On time',
    'Friendly',
    'Great communication',
    'Respectful',
    'Repeat customer',
  ];

  // Opposing tag pairs: selecting one deselects the other
  static const Map<String, String> _opposingTags = {
    'Rude': 'Friendly',
    'Friendly': 'Rude',
    'Unresponsive': 'Great communication',
    'Great communication': 'Unresponsive',
    "Didn't pick up on time": 'On time',
    'On time': "Didn't pick up on time",
    'No-show': 'On time',
  };

  final Set<String> _selectedIssues = {};
  final Set<String> _selectedPositive = {};
  int _manualRating = 3;

  @override
  void initState(){
    super.initState();
    if(_isNoShow){
      _selectedIssues.add("No-show");
    }
  }

  //Written by Vincent Nguyen 
  //Saves the business review to customer in the database using supabase function
  Future<void> _submit() async {
    final business_id = BusinessProfileService().profile['business_id']?.toString() ?? '';
    final order_id = widget.order['id']?.toString() ?? '';

    if(business_id.isEmpty || order_id.isEmpty){
      setState(() {
        _errMsg = 'Missing order or business information.';
      });
      return;
    }

    setState((){
      _isSaving = true;
      _errMsg = null;
    });

    try{
      await submitCustomerReview(
        business_id: business_id,
        order_id: order_id,
        rating: _manualRating,
        comment: '',
        tags: [..._selectedPositive, ..._selectedIssues],
      );
      if(!mounted){
        return;
      }
      Navigator.pop(context, true);
    }
    catch(error){
      print('Error $error');
      if(!mounted){
        return;
      }
      setState((){
        _isSaving = false;
        _errMsg = 'Failed to save review. Please try again.';
      });
    }
  }


  Widget _starRating(){
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(5, (i) => GestureDetector(
        onTap: () => setState(() => _manualRating = i + 1),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Icon(
            i < _manualRating ? Icons.star_rounded : Icons.star_outline_rounded,
            size: 32,
            color: i < _manualRating ? Colors.amber : AppTheme.bodyGrey.withOpacity(0.4),
          ),
        ),
      )),
    );
  }

  Widget _tagChips(){
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Issues', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.bodyGrey)),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6, runSpacing: 4, alignment: WrapAlignment.center,
          children: _issueTags.map((tag) {
            final sel = _selectedIssues.contains(tag);
            return FilterChip(
              label: Text(tag, style: TextStyle(fontSize: 12, color: sel ? Colors.white : AppTheme.headingDark)),
              selected: sel,
              selectedColor: Colors.red.shade400,
              checkmarkColor: Colors.white,
              backgroundColor: Colors.grey.shade100,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              onSelected: (on) => setState(() {
                if (on) {
                  _selectedIssues.add(tag);
                  final opp = _opposingTags[tag];
                  if (opp != null) _selectedPositive.remove(opp);
                } else {
                  _selectedIssues.remove(tag);
                }
              }),
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        const Text('Positive', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.bodyGrey)),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6, runSpacing: 4, alignment: WrapAlignment.center,
          children: _positiveTags.map((tag) {
            final sel = _selectedPositive.contains(tag);
            return FilterChip(
              label: Text(tag, style: TextStyle(fontSize: 12, color: sel ? Colors.white : AppTheme.headingDark)),
              selected: sel,
              selectedColor: AppTheme.seed,
              checkmarkColor: Colors.white,
              backgroundColor: Colors.grey.shade100,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              onSelected: (on) => setState(() {
                if (on) {
                  _selectedPositive.add(tag);
                  final opp = _opposingTags[tag];
                  if (opp != null) _selectedIssues.remove(opp);
                } else {
                  _selectedPositive.remove(tag);
                }
              }),
            );
          }).toList(),
        ),
      ],
    );
  }

  //Edited by Vincent Nguyen
  //Removed message option
  @override
  Widget build(BuildContext context){
    final name = widget.order['customer_name']?.toString() ?? 'Customer';

    String question = 'How was this pickup?';
    if(_isNoShow){
      question = 'This customer did not pick up their order.';
    }

    VoidCallback? submitAction;
    if(!_isSaving){
      submitAction = _submit;
    }

    Widget submitChild = const Text('Submit');
    if(_isSaving){
      submitChild = const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
      );
    }

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: CloseForm(
        title: 'Rate $name',
        onClose: () {
          if(!_isSaving){
            Navigator.pop(context, false);
          }
        },
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              question,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.bodyGrey, fontSize: 14),
            ),
            const SizedBox(height: 12),
            _starRating(),
            const SizedBox(height: 12),
            _tagChips(),
            if(_errMsg != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_errMsg!, style: const TextStyle(color: Colors.red, fontSize: 13)),
              ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: submitAction,
          style: FilledButton.styleFrom(backgroundColor: AppTheme.seed),
          child: submitChild,
        ),
      ],
    );
  }
}