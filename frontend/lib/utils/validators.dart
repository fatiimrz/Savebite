// Reusable validation with friendly, full-sentence error messages.

// One password condition: a label to show + a test that returns true when met.
class PasswordRule {
  final String label;
  final bool Function(String) test;
  const PasswordRule(this.label, this.test);
}

// The conditions shown live under the password field.
final List<PasswordRule> kPasswordRules = [
  PasswordRule('At least 8 characters', (s) => s.length >= 8),
  PasswordRule('One uppercase letter', (s) => s.contains(RegExp(r'[A-Z]'))),
  PasswordRule('One lowercase letter', (s) => s.contains(RegExp(r'[a-z]'))),
  PasswordRule('One number', (s) => s.contains(RegExp(r'[0-9]'))),
  PasswordRule(
    'One special character',
    (s) => s.contains(RegExp(r'[!@#$%^&*(),.?":{}|<>_\-]')),
  ),
];

// True only when EVERY rule passes.
bool passwordMeetsAll(String value) =>
    kPasswordRules.every((rule) => rule.test(value));

class Validators {
  static String? required(String? value, {String field = 'this field'}) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your ${field.toLowerCase()}.';
    }
    return null;
  }

  static String? email(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your email address.';
    }
    final regex = RegExp(r'^[\w.\-]+@[\w\-]+\.[\w.\-]+$');
    if (!regex.hasMatch(value.trim())) {
      return 'That doesn\'t look like a valid email — try name@example.com.';
    }
    return null;
  }

  static String? phone(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your phone number.';
    }
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 10) {
      return 'Please enter a valid 10-digit phone number.';
    }
    // Reject fake/sequential/repeated patterns
    final sequential = ['0123456789', '1234567890', '9876543210', '0987654321'];
    if (sequential.contains(digits)) {
      return 'Please enter a real phone number.';
    }
    if (RegExp(r'^(\d)\1{9}\$').hasMatch(digits)) {
      return 'Please enter a real phone number.';
    }
    // US area codes can't start with 0 or 1
    if (digits[0] == '0' || digits[0] == '1') {
      return 'Please enter a valid US phone number (area code can\'t start with 0 or 1).';
    }
    // Exchange code (digits 3-5) can't start with 0 or 1
    if (digits[3] == '0' || digits[3] == '1') {
      return 'Please enter a valid US phone number.';
    }
    return null;
  }

  static String? zip(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your ZIP code.';
    }
    if (!RegExp(r'^\d{5}$').hasMatch(value.trim())) {
      return 'Please enter a valid 5-digit ZIP code.';
    }
    return null;
  }

  static String? password(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please create a password.';
    }
    if (!passwordMeetsAll(value)) {
      return 'Your password needs to meet all the requirements listed below.';
    }
    return null;
  }

  // For a second "confirm password" field.
  static String? confirmPassword(String? value, String original) {
    if (value == null || value.isEmpty) {
      return 'Please re-enter your password to confirm it.';
    }
    if (value != original) {
      return 'These passwords don\'t match.';
    }
    return null;
  }
}
