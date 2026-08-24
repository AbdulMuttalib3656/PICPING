/// ============================================================
/// CHANGE THIS after you deploy the backend to Render.
/// Local dev default assumes `uvicorn` running on the same machine.
/// Android emulator note: use http://10.0.2.2:8000 instead of localhost
/// to reach your host machine's backend from the emulator.
/// ============================================================
class ApiConfig {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://facelinkai-3tld.onrender.com',
  );

  // After deploying to Render, your URL will look like:
  // https://facelinkai-backend.onrender.com
  // You can either replace defaultValue above, or pass it at build time:
  //   flutter build web --dart-define=API_BASE_URL=https://facelinkai-backend.onrender.com
}
