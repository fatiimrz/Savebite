# SaveBite

SaveBite is a mobile marketplace that connects food businesses with customers looking for discounted food. Businesses post food left at the end of the day, and customers reserve nearby items and pick them up in person using a QR code.

The goal is to reduce food waste and offer affordable food options for students and other budget-conscious customers.

## Team

| Name | Role | Sub-team |
| --- | --- | --- |
| Fatima Raza | Team Lead, Presentation Lead | Business side |
| Nahyun Kim | Frontend Lead, Testing and Integration | Customer side |
| Jennifer Lopez | Documentation Lead, AI Lead, Notes Taker | Customer side |
| Vincent Nguyen | Backend Lead, Notes Taker | Business side |

### Responsibilities

- **Team Lead — Fatima Raza:** Manages the schedule, assigns weekly tasks, communicates with the GTA and professor, and writes meeting minutes.
- **Presentation Lead — Fatima Raza:** Reviews presentation materials and helps the team prepare for presentations.
- **Documentation Lead — Jennifer Lopez:** Reviews, formats, and submits project documents.
- **Frontend Lead — Nahyun Kim:** Builds the Flutter app and customer, business, and admin screens. Reviews frontend pull requests.
- **Backend Lead — Vincent Nguyen:** Manages data flow between businesses and customers, notifications, and support for new categories.
- **Notes Takers — Jennifer Lopez and Vincent Nguyen:** Upload class and presentation notes to the team OneDrive within 24 hours.
- **Testing and Integration — Nahyun Kim:** Tests and merges team members’ pull requests and checks that their changes work together.

We track tasks through GitHub Issues. Each member works on their own branch, and changes are merged into `main` through pull requests approved by at least two team members.

## Features

### Customers

- Browse nearby food listings and filter by distance, budget, diet, and allergies.
- Reserve food and receive a QR code for pickup.
- Track orders, view final receipts, and leave a review within five days of order completion.
- Save favorite listings and stores.
- Set food preferences in the profile and apply them to listing results.

### Businesses

- Register a business profile and receive admin approval before posting listings.
- Create listing drafts from food photos. Gemini suggests a title, description, ingredients, and allergens for the business to review before posting.
- Set the original price, discounted price, quantity, and pickup time.
- Scan customer QR codes to confirm pickup.
- View orders, reviews, and basic sales statistics.

### Admins

- Approve or reject new business accounts.
- Manage listings, categories, and Hot Deal settings.
- View customer, business, listing, revenue, and customer tier statistics.
- Set the completed-order requirements for Returning and Frequent customers.

## Tech Stack

| Area | Technology | Purpose |
| --- | --- | --- |
| Mobile app | Flutter, Dart | iOS and Android screens for customers, businesses, and admins |
| Authentication | Firebase Authentication | Sign-up, email verification, sign-in, and password reset |
| Database | Supabase PostgreSQL | Profiles, businesses, listings, orders, reviews, and settings |
| File storage | Supabase Storage | Listing images |
| Server logic | Supabase Edge Functions, Deno | Reservations, account deletion, and push notifications |
| AI | Gemini API | Listing drafts generated from food photos |
| Maps | Google Maps and Places API, flutter_map | Address search and map display |

## Project Structure

```text
frontend/
  lib/
    main.dart       App startup and initial setup
    pages/          Customer and business screens
      admin/        Admin screens and dashboard
    services/       Database and external API connections
    theme/          Colors, fonts, and app theme
    widgets/        Reusable UI components
    utils/          Helper functions
  assets/           Images and static files

supabase/
  migrations/       SQL migration files
  functions/        Server functions
```

This shows the main folders only. Screen files handle the UI and user input. Database and API calls are mainly handled in `services/`.

## Environment Setup

### Development Environment

- Flutter 3.47.5 (stable)
- Dart 3.13.4, bundled with Flutter
- Dart SDK requirement in `pubspec.yaml`: `^3.13.4`

### Required Tools

| Tool | When it is needed |
| --- | --- |
| Flutter SDK and Dart | Building and running the app |
| Xcode | Running the iOS app on macOS |
| CocoaPods | Installing the project's CocoaPods dependencies |
| Android Studio and Android SDK | Running the Android app |
| iOS Simulator, Android Emulator, or a physical device | Running and testing the app |
| Git | Downloading the project and managing changes |

### Packages and Libraries

The following dependencies are listed in `frontend/pubspec.yaml`. Version constraints are shown below. Resolved versions are recorded in `frontend/pubspec.lock`.

| Package | Version Constraint | Purpose |
| --- | --- | --- |
| `cupertino_icons` | `^1.0.8` | iOS-style icons |
| `google_fonts` | `^8.2.1` | App fonts |
| `go_router` | `^18.0.1` | Screen navigation |
| `supabase_flutter` | `^2.17.2` | Supabase connection |
| `google_places_flutter` | `2.1.1` | Address search |
| `image_picker` | `^1.2.4` | Camera and gallery image selection |
| `http` | `^1.6.0` | HTTP requests |
| `firebase_core` | `^4.15.0` | Firebase initialization |
| `firebase_auth` | `^6.7.0` | Authentication |
| `mobile_scanner` | `^7.4.2` | QR code scanning |
| `flutter_map` | `^8.3.2` | Map display |
| `latlong2` | `^0.10.1` | Coordinates and distance calculations |
| `qr_flutter` | `^4.1.0` | QR code display |
| `url_launcher` | `^6.3.3` | Open external links |
| `firebase_messaging` | `^16.7.1` | Push notifications |

Install the project dependencies with:

```bash
cd frontend
flutter pub get
```

This installs the packages declared by the project. They do not need to be installed individually.

### Service Configuration

- **Firebase:** Use the team’s existing Firebase configuration. If configuration files are missing or sign-in does not work, check with the team member responsible for Firebase. You do not need to create a new Firebase project when using the existing setup.
- **Supabase:** The project URL and publishable key are configured in `frontend/lib/main.dart`.
- **Google APIs:** AI listing creation and address search require valid API keys with Gemini and Maps/Places enabled.
- **Internet access:** Sign-in, listings, reservations, AI features, and other online services require an internet connection.

If the app already runs with the team’s configuration, you do not need to set up Firebase or Supabase again.

The Supabase CLI is not required to run the app with the existing hosted backend. It is used for backend development tasks such as deploying Edge Functions.

## Running the App

From the project root:

```bash
cd frontend
flutter pub get
flutter run
```

If more than one device is available, select the device you want to use.

## Testing

The app has been tested on:

- iOS Simulator (iPhone 17 Pro)
- Android Emulator


## Test Accounts

Use these accounts to test each role.

| Role | Email | Password |
| --- | --- | --- |
| Business | frzflicks@gmail.com | A123b12345- |
| Customer | ic2966@wayne.edu | L0Litit! |
| Admin | hl0734@wayne.edu | L0Litit! |

These are app login accounts, not Firebase or Supabase console accounts. The business account must be approved to test features that require approval.

For a public repository, remove the passwords and provide them in the private submission materials.

## Database

### Main Tables

| Table | Purpose |
| --- | --- |
| `customers` | Customer profiles, locations, and preferences stored as JSON |
| `businesses` | Business profiles, locations, and approval status |
| `business_listings` | Food listings, prices, quantities, and availability |
| `listing_categories` | Categories available for listings |
| `listing_images` | Listing image references |
| `orders` | Reservations, order status, and QR tokens |
| `order_items` | Order items and their prices at the time of purchase |
| `customer_saved_listings` | Saved listings |
| `store_reviews`, `customer_reviews` | Reviews submitted after pickup |
| `notifications`, `device_tokens` | Notification records and device tokens |
| `approval_history` | Business approval and rejection history |
| `admins` | Admin accounts identified by email |
| `hot_deal_settings` | Hot Deal discounts and weekly limits |
| `customer_tier_settings` | Shared Returning and Frequent thresholds stored in one row |

### User Accounts and Database Records

Firebase handles sign-in. Customer and business records store the Firebase user ID in a `firebase_uid` column. The app uses this ID to find the matching profile in Supabase.

### Database Functions

Some operations use functions stored in Supabase. The app calls these through RPC, which means Remote Procedure Call.

| Function | Purpose |
| --- | --- |
| `listings_near` | Find listings within a selected location and distance |
| `create_reservation` | Create food reservations and orders |
| `hot_deal_settings_now`, `set_hot_deal_settings` | Read and update Hot Deal settings |
| `hot_deals_used_this_week` | Get a business’s weekly Hot Deal usage |
| `customer_rating`, `customer_ratings` | Get customer ratings |
| `submit_customer_review` | Save a business’s review of a customer |
| `delete_business_account`, `delete_customer_account` | Delete business or customer account data |
| `get_order_distribution_by_area` | Get a business’s order distribution by area |

Other functions support allergy searches, Hot Deal calculations, sign-up events, and notifications. Functions that return `trigger` are used for automatic database actions rather than regular RPC calls.

### Access Control

App tables use Row Level Security (RLS). Policies control who can read or change each row.

## Edge Functions

Edge Functions run server-side logic on Supabase. The app sends requests to these functions when server processing is needed.

The following three functions are currently deployed:

| Function | Purpose |
| --- | --- |
| `create-reservation` | Process reservation requests |
| `delete-account` | Process account deletion requests |
| `send-push` | Send push notifications |

The deployed function list is available in the Supabase dashboard under **Edge Functions**.

## Notes

### API Keys

- Gemini and Google Maps/Places keys should be kept in separate configuration, such as `.env`, rather than written directly in the code. Files containing keys should be excluded from Git.
- Using `.env` does not fully hide keys included in a mobile app. Before release, consider moving Gemini requests to the server and adding application restrictions to Google API keys.
- Replace exposed secret keys and revoke the old ones when needed.
- Firebase API keys and the Supabase publishable key are intended for client use. Firebase rules and Supabase access policies still need to be configured correctly.
- Never include the Supabase service role key or Firebase admin credentials in the app or a public repository.

### App Behavior

- **AI listing drafts:** Businesses should check AI-generated text before posting, especially ingredients and allergens.
- **Pickup notifications:** Customers should wait for a pickup notification before going to the business.
- **Reviews:** Customers can submit a review within five days of order completion.
- **Customer tiers:** Tiers use completed order counts across SaveBite, not item quantities. Orders from different businesses are combined. Cancelled orders, no-shows, and orders still in progress do not count.
- **Tier settings:** Returning and Frequent thresholds are shared by all admins and stored in `customer_tier_settings`.
- **Budget preferences:** Selecting Any removes the price limit. Other preferences, such as location and diet, still apply.
- **Device permissions:** Location, camera, photo, and notification features may require permission on the device.

## Project Documents

The Development Plan and Design Document cover the schedule, team workflow, architecture, use cases, and database design in more detail. These documents are kept in the team’s shared document space.
