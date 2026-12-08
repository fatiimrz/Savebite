// Defines the information stored for a business account.
// Passwords are not stored here because Firebase handles authentication.

class BusinessUser {
  final String title;
  final String location;
  final String phone;
  final String email;

  BusinessUser({
    required this.title,
    required this.location,
    required this.phone,
    required this.email,
  });
}

// Defines the information stored for a customer account.
// Basic information is collected during sign-up. Optional profile
// information can be completed later through the profile screen.
class CustomerUser {
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String address;
  final String zipCode;
  final String distance;
  final List<String> allergies;
  final String diet;

  CustomerUser({
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    this.address = '',
    this.zipCode = '',
    this.distance = '',
    this.allergies = const [],
    this.diet = '',
  });
}
