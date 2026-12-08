import '../models/app_user.dart';

//Stores business and customer accounts temporarily while the app is running.
//
//Data is held in memory and is not retained after the app closes.
class UserStore {
  static final List<BusinessUser> businesses = [];
  static final List<CustomerUser> customers = [];
  
  //Adds a business user to the in-memory list.
  static void addBusiness(BusinessUser user) => businesses.add(user);
  //Adds a customer user to the in-memory list.
  static void addCustomer(CustomerUser user) => customers.add(user);
}
