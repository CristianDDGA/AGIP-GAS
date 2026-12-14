/// Configuración de la app. La dirección de la API se puede cambiar sin tocar el código:
///   flutter run -d chrome --web-port=8080 --dart-define=API_BASE_URL=http://127.0.0.1:5000/api
const String apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://agip-gas-api.onrender.com/api',
);

/// Tiempo máximo de espera. El plan gratuito de Render tarda hasta 60 s en despertar.
const Duration tiempoEsperaApi = Duration(seconds: 60);
