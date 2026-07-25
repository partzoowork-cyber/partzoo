import 'package:http/http.dart' as http;
import 'dart:convert';

class ApiService {
  // Use 10.0.2.2 for Android emulator to connect to localhost backend.
  // We're using port 9000 because your Uvicorn AI Engine is hijacking port 8000.
  static const String baseUrl = 'http://10.0.2.2:9000/api';

  // Common headers for API requests
  static final Map<String, String> _headers = {
    'Content-Type': 'application/json',
  };

  /// Sign up a new user
  static Future<http.Response> signup(Map<String, dynamic> data) async {
    final url = Uri.parse('$baseUrl/auth/signup');
    return await http.post(url, headers: _headers, body: json.encode(data));
  }

  /// Log in an existing user
  static Future<http.Response> login(String email, String password) async {
    final url = Uri.parse('$baseUrl/auth/login');
    return await http.post(
      url,
      headers: _headers,
      body: json.encode({'email': email, 'password': password}),
    );
  }

  /// Verify OTP
  static Future<http.Response> verifyOTP(String email, String otp) async {
    final url = Uri.parse('$baseUrl/auth/verify-otp');
    return await http.post(
      url,
      headers: _headers,
      body: json.encode({'email': email, 'otp': otp}),
    );
  }
}
