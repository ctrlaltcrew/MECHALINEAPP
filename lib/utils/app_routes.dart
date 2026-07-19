class AppRoutes {
  // Common
  static const String splash = '/';
  static const String onboarding = '/onboarding';
  static const String login = '/login';
  static const String register = '/register';

  // Client
  static const String clientDashboard = '/client_dashboard';
  static const String clientActiveRequest = '/client_active_request';
  static const String clientChat = '/client_chat';
  static const String clientRequestService = '/client_request_service';
  static const String clientProfile = '/client_profile';
  static const String clientServiceHistory = '/client_service_history';

  // Mechanic
  static const String mechanicDashboard = '/mechanic_dashboard';
  static const String mechanicActiveJob = '/mechanic_active_job';
  static const String mechanicChat = '/mechanic_chat';
  static const String mechanicProfile = '/mechanic_profile';
  static const String mechanicServiceHistory = '/mechanic_service_history';

  // Optional: all routes list
  static const Set<String> all = {
    splash,
    onboarding,
    login,
    register,
    clientDashboard,
    clientActiveRequest,
    clientChat,
    clientRequestService,
    clientProfile,
    clientServiceHistory,
    mechanicDashboard,
    mechanicActiveJob,
    mechanicChat,
    mechanicProfile,
    mechanicServiceHistory,
  };
}
