# MechaLine - Flutter Mobile App

A mobile application that connects vehicle owners with mechanics for roadside assistance and vehicle repair services.

## Features

- **Dual User Interfaces**: Separate interfaces for clients (vehicle owners) and mechanics
- **Real-time Location Tracking**: Track mechanics and clients in real-time
- **Service Request System**: Create, manage, and track service requests
- **In-app Chat**: Real-time communication between clients and mechanics
- **Review and Rating System**: Rate and review mechanics after service completion
- **Dark/Light Mode**: Toggle between dark and light themes
- **Responsive Design**: Works on various screen sizes

## Project Structure

```
lib/
├── main.dart                  # Application entry point
├── models/                    # Data models
│   ├── chat_message.dart      # Chat message model
│   ├── service_request.dart   # Service request model
│   └── user.dart              # User model
├── providers/                 # State management
│   ├── auth_provider.dart     # Authentication state
│   ├── chat_provider.dart     # Chat state
│   ├── location_provider.dart # Location state
│   ├── service_provider.dart  # Service request state
│   ├── socket_provider.dart   # WebSocket state
│   └── theme_provider.dart    # Theme state
├── screens/                   # UI screens
│   ├── auth/                  # Authentication screens
│   │   ├── login_screen.dart
│   │   ├── onboarding_screen.dart
│   │   └── register_screen.dart
│   ├── client/                # Client screens
│   │   ├── client_active_request_screen.dart
│   │   ├── client_chat_screen.dart
│   │   ├── client_dashboard_screen.dart
│   │   └── client_request_service_screen.dart
│   ├── common/                # Common screens
│   │   └── splash_screen.dart
│   └── mechanic/              # Mechanic screens
│       └── mechanic_dashboard_screen.dart
├── services/                  # API and service integrations
│   ├── api_service.dart       # HTTP API service
│   ├── auth_service.dart      # Authentication service
│   ├── chat_service.dart      # Chat service
│   ├── location_service.dart  # Location service
│   ├── service_request_service.dart # Service request service
│   └── socket_service.dart    # WebSocket service
├── utils/                     # Utilities
│   └── constants.dart         # App constants
└── widgets/                   # Reusable UI components
    ├── client_bottom_nav.dart # Client bottom navigation
    └── custom_text_field.dart # Custom text field
```

## Getting Started

### Prerequisites

- Flutter SDK (latest stable version)
- Dart SDK (latest stable version)
- Android Studio or VS Code with Flutter extensions
- Firebase account (for authentication)

### Installation

1. Clone the repository
2. Navigate to the project directory
3. Run `flutter pub get` to install dependencies
4. Update the API URLs in `lib/utils/constants.dart` to point to your backend server
5. Configure Firebase (follow the Firebase Flutter integration guide)
6. Run the app with `flutter run`

### Backend Integration

This Flutter app is designed to work with the MechaLine Flask backend API. Make sure the backend server is running and accessible.

## Firebase Integration

To integrate Firebase Authentication:

1. Create a Firebase project in the Firebase Console
2. Add your Android and iOS apps to the Firebase project
3. Download the configuration files (`google-services.json` for Android, `GoogleService-Info.plist` for iOS)
4. Place the configuration files in the appropriate directories
5. Update the `pubspec.yaml` file to include Firebase dependencies
6. Initialize Firebase in the `main.dart` file

## Dependencies

- `flutter_bloc`: State management
- `http`: API requests
- `socket_io_client`: WebSocket communication
- `google_maps_flutter`: Maps integration
- `location`: Location services
- `shared_preferences`: Local storage
- `image_picker`: Image selection
- `provider`: State management
- `intl`: Internationalization and formatting

## License

This project is licensed under the MIT License.

