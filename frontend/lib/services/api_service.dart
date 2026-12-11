import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import '../core/token_storage.dart';

class ApiService {
  static VoidCallback? onSessionExpired;

  static String get hostUrl {
    const envBase = String.fromEnvironment('API_BASE_URL');
    if (envBase.isNotEmpty) return envBase;
    if (kIsWeb) return 'http://127.0.0.1:8000';
    try {
      if (Platform.isAndroid) return 'http://10.0.2.2:8000';
    } catch (_) {}
    return 'http://127.0.0.1:8000';
  }

  static String get baseUrl => '$hostUrl/api/v1';

  static Future<Map<String, String>> _headers({bool jsonBody = true, bool auth = true}) async {
    final headers = <String, String>{};
    if (jsonBody) headers['Content-Type'] = 'application/json';
    if (auth) {
      final token = await TokenStorage.getAccessToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  static Future<bool> _tryRefreshToken() async {
    final refresh = await TokenStorage.getRefreshToken();
    if (refresh == null || refresh.isEmpty) return false;
    try {
      final resp = await http.post(
        Uri.parse('$baseUrl/auth/token/refresh'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'refresh': refresh}),
      );
      if (resp.statusCode == 200) {
        final data = json.decode(resp.body) as Map<String, dynamic>;
        final role = await TokenStorage.getRole() ?? 'user';
        await TokenStorage.saveSession(
          accessToken: data['access'] as String,
          refreshToken: data['refresh'] as String? ?? refresh,
          role: role,
        );
        return true;
      }
    } catch (_) {}
    await TokenStorage.clear();
    onSessionExpired?.call();
    return false;
  }

  static Future<http.Response> _send(
    Future<http.Response> Function(Map<String, String> headers) requestFn, {
    bool auth = true,
  }) async {
    var headers = await _headers(auth: auth);
    var resp = await requestFn(headers);
    if (resp.statusCode == 401 && auth) {
      final refreshed = await _tryRefreshToken();
      if (refreshed) {
        headers = await _headers(auth: true);
        resp = await requestFn(headers);
      }
    }
    return resp;
  }

  static Future<http.Response> get(String path, {Map<String, String>? query, bool auth = true}) {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: (query != null && query.isNotEmpty) ? query : null);
    return _send((h) => http.get(uri, headers: h), auth: auth);
  }

  static Future<http.Response> post(String path, Map<String, dynamic> body, {bool auth = true}) {
    final uri = Uri.parse('$baseUrl$path');
    return _send((h) => http.post(uri, headers: h, body: json.encode(body)), auth: auth);
  }

  static Future<http.Response> patch(String path, Map<String, dynamic> body, {bool auth = true}) {
    final uri = Uri.parse('$baseUrl$path');
    return _send((h) => http.patch(uri, headers: h, body: json.encode(body)), auth: auth);
  }

  static Future<http.Response> delete(String path, {bool auth = true}) {
    final uri = Uri.parse('$baseUrl$path');
    return _send((h) => http.delete(uri, headers: h), auth: auth);
  }

  static Future<http.Response> uploadMultipart(
    String path, {
    required Map<String, String> fields,
    XFile? file,
    String fileField = 'image',
    String method = 'POST',
    bool auth = true,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final req = http.MultipartRequest(method, uri);
    req.fields.addAll(fields);
    if (auth) {
      final token = await TokenStorage.getAccessToken();
      if (token != null && token.isNotEmpty) {
        req.headers['Authorization'] = 'Bearer $token';
      }
    }
    if (file != null) {
      final bytes = await file.readAsBytes();
      req.files.add(http.MultipartFile.fromBytes(fileField, bytes, filename: file.name));
    }
    final streamed = await req.send();
    return http.Response.fromStream(streamed);
  }

  static String extractError(http.Response resp, {String fallback = 'Something went wrong.'}) {
    try {
      final decoded = json.decode(resp.body);
      if (decoded is Map<String, dynamic>) {
        if (decoded['detail'] != null) return decoded['detail'].toString();
        if (decoded.values.isNotEmpty) return decoded.values.first.toString();
      }
    } catch (_) {}
    return '$fallback (${resp.statusCode})';
  }

  // ---- Auth ----
  static Future<http.Response> login(String email, String password) =>
      post('/auth/login', {'email': email, 'password': password}, auth: false);

  static Future<http.Response> adminLogin(String email, String password) =>
      post('/auth/admin/login', {'email': email, 'password': password}, auth: false);

  static Future<http.Response> signup(Map<String, String> fields, {XFile? docFile}) =>
      uploadMultipart('/auth/signup', fields: fields, file: docFile, fileField: 'verification_document', auth: false);

  static Future<http.Response> verifyOTP(String email, String otp) =>
      post('/auth/verify-otp', {'email': email, 'otp': otp}, auth: false);

  static Future<http.Response> resendOTP(String email) =>
      post('/auth/resend-otp', {'email': email}, auth: false);

  static Future<http.Response> requestPasswordReset(String email) =>
      post('/auth/password-reset/request', {'email': email}, auth: false);

  static Future<http.Response> confirmPasswordReset(String email, String otp, String newPassword) =>
      post('/auth/password-reset/confirm', {'email': email, 'otp': otp, 'new_password': newPassword}, auth: false);

  static Future<void> logout() async {
    final refresh = await TokenStorage.getRefreshToken();
    try {
      await post('/auth/logout', {'refresh_token': refresh ?? ''});
    } catch (_) {}
    await TokenStorage.clear();
  }

  static Future<http.Response> getMe() => get('/auth/me');
  static Future<http.Response> updateMe(Map<String, dynamic> data) => patch('/auth/me', data);

  // ---- Addresses ----
  static Future<http.Response> getAddresses() => get('/auth/addresses/');
  static Future<http.Response> createAddress(Map<String, dynamic> data) => post('/auth/addresses/', data);
  static Future<http.Response> deleteAddress(int id) => delete('/auth/addresses/$id/');

  // ---- Public Catalog, Vehicles & CMS ----
  static Future<http.Response> getHomeFeed() => get('/cms/home');
  static Future<http.Response> getCompanyPolicies() => get('/cms/policies');
  static Future<http.Response> getCmsPage(String slug) => get('/cms/pages/$slug', auth: false);
  static Future<http.Response> getFaqs() => get('/cms/faqs', auth: false);
  static Future<http.Response> getCategories() => get('/catalog/categories', auth: false);
  static Future<http.Response> getBrands() => get('/catalog/brands', auth: false);
  static Future<http.Response> getVehicleMakes() => get('/vehicles/makes', auth: false);
  static Future<http.Response> getVehicleModels({int? makeId}) =>
      get('/vehicles/models', query: makeId != null ? {'make': '$makeId'} : null, auth: false);

  static Future<http.Response> getProducts({Map<String, String>? query}) =>
      get('/catalog/products', query: query);
  static Future<http.Response> getProductDetail(int id) => get('/catalog/products/$id');
  static Future<http.Response> compareProduct(int id) => get('/catalog/products/$id/compare');
  static Future<http.Response> getProductReviews(int id) => get('/catalog/products/$id/reviews', auth: false);

  // ---- AI ----
  static Future<http.Response> aiSearch(String query) => post('/ai/search', {'query': query});
  static Future<http.Response> aiCompatibility(String make, String model, {int? year, String partQuery = ''}) =>
      post('/ai/compatibility', {'make': make, 'model': model, 'year': year, 'part_query': partQuery});
  static Future<http.Response> aiSimilarProducts(int productId) => get('/ai/recommendations/$productId');
  static Future<http.Response> aiDraftListing(Map<String, dynamic> specs) => post('/ai/seller/draft-listing', specs);
  static Future<http.Response> aiAdminInsights() => get('/ai/admin/insights');

  // ---- Cart, Orders, Reviews, Wishlist, Notifications ----
  static Future<http.Response> getCart({String? couponCode}) =>
      get('/cart', query: (couponCode != null && couponCode.isNotEmpty) ? {'coupon_code': couponCode} : null);
  static Future<http.Response> addToCart(int productId, {int quantity = 1}) =>
      post('/cart/items', {'product_id': productId, 'quantity': quantity});
  static Future<http.Response> updateCartItem(int itemId, int quantity) =>
      patch('/cart/items/$itemId', {'quantity': quantity});
  static Future<http.Response> removeCartItem(int itemId) => delete('/cart/items/$itemId');
  static Future<http.Response> checkout(Map<String, dynamic> body) => post('/orders/checkout', body);

  static Future<http.Response> getMyOrders() => get('/orders');
  static Future<http.Response> cancelOrder(int orderId, {String reason = ''}) =>
      post('/orders/$orderId/cancel', {'reason': reason});
  static Future<http.Response> createDispute(int orderId, String subject, String description) =>
      post('/orders/$orderId/disputes', {'subject': subject, 'description': description});

  static Future<http.Response> submitReview(int productId, int rating, String title, String comment) =>
      post('/reviews', {'product': productId, 'rating': rating, 'title': title, 'comment': comment});
  static Future<http.Response> getSellerPublicReviews(int sellerId) => get('/sellers/$sellerId/reviews');
  static Future<http.Response> submitSellerReview(int sellerId, int rating, String title, String comment) =>
      post('/seller-reviews', {'seller': sellerId, 'rating': rating, 'title': title, 'comment': comment});
  static Future<http.Response> getSellerOwnReviews() => get('/seller/reviews');
  static Future<http.Response> replyToReview(String reviewType, int reviewId, String reply) =>
      post('/seller/reviews/$reviewType/$reviewId/reply', {'reply': reply});
  static Future<http.Response> getWishlist() => get('/wishlist');
  static Future<http.Response> addWishlist(int productId) => post('/wishlist', {'product': productId});
  static Future<http.Response> removeWishlist(int productId) => delete('/wishlist/$productId');
  static Future<http.Response> getSupportTickets() => get('/support-tickets');
  static Future<http.Response> createSupportTicket(String subject, String category, String message) =>
      post('/support-tickets', {'subject': subject, 'category': category, 'message': message});

  static Future<http.Response> getNotifications() => get('/notifications');
  static Future<http.Response> markAllNotificationsRead() => post('/notifications/read-all', {});

  // ---- Workshop Appointments & Slot Management ----
  static Future<http.Response> getWorkshopSlots(int workshopId, String dateIso) =>
      get('/workshops/$workshopId/slots', query: {'date': dateIso});
  static Future<http.Response> bookAppointment(Map<String, dynamic> data) => post('/appointments', data);
  static Future<http.Response> getMyAppointments() => get('/appointments');
  static Future<http.Response> cancelAppointment(int id, {String reason = ''}) =>
      post('/appointments/$id/cancel', {'reason': reason});
  static Future<http.Response> getWorkshopBookingSettings() => get('/workshop/booking-settings');
  static Future<http.Response> updateWorkshopBookingSettings(Map<String, dynamic> data) =>
      patch('/workshop/booking-settings', data);
  static Future<http.Response> getWorkshopAppointments({String? status, String? date}) {
    final q = <String, String>{};
    if (status != null && status != 'all') q['status'] = status;
    if (date != null && date.isNotEmpty) q['date'] = date;
    return get('/workshop/appointments', query: q);
  }
  static Future<http.Response> updateWorkshopAppointmentStatus(int id, Map<String, dynamic> data) =>
      patch('/workshop/appointments/$id/status', data);

  // ---- Seller (Dealer & Workshop) ----
  static Future<http.Response> getSellerDashboard() => get('/seller/dashboard');
  static Future<http.Response> getSellerProfile() => get('/seller/profile');
  static Future<http.Response> updateSellerProfile(Map<String, dynamic> data) => patch('/seller/profile', data);
  static Future<http.Response> getSellerDocuments() => get('/seller/documents');
  static Future<http.Response> uploadSellerDocument(XFile file, String docType, String title) =>
      uploadMultipart('/seller/documents', fields: {'document_type': docType, 'title': title}, file: file, fileField: 'file');
  static Future<http.Response> getSellerProducts() => get('/seller/products/');
  static Future<http.Response> createSellerProduct(Map<String, dynamic> data) => post('/seller/products/', data);
  static Future<http.Response> updateSellerProduct(int id, Map<String, dynamic> data) => patch('/seller/products/$id/', data);
  static Future<http.Response> deleteSellerProduct(int id) => delete('/seller/products/$id/');
  static Future<http.Response> uploadProductImage(int productId, XFile file, {bool isPrimary = false}) =>
      uploadMultipart('/seller/products/$productId/images', fields: {'is_primary': isPrimary.toString()}, file: file, fileField: 'image');
  static Future<http.Response> quickUpdateStock(int productId, Map<String, dynamic> data) =>
      patch('/seller/products/$productId/stock', data);
  static Future<http.Response> getSellerOrders({String? status}) =>
      get('/seller/orders', query: (status != null && status != 'all') ? {'status': status} : null);
  static Future<http.Response> updateSellerOrderStatus(int sellerOrderId, Map<String, dynamic> data) =>
      patch('/seller/orders/$sellerOrderId/status', data);

  // ---- Admin ----
  static Future<http.Response> getAdminDashboard() => get('/admin/dashboard');
  static Future<http.Response> getUsers({String? role, String? status, String? search}) {
    final q = <String, String>{};
    if (role != null && role.isNotEmpty && role != 'all') q['role'] = role;
    if (status != null && status.isNotEmpty && status != 'all') q['status'] = status;
    if (search != null && search.isNotEmpty) q['search'] = search;
    return get('/admin/users', query: q);
  }
  static Future<http.Response> adminCreateUser(Map<String, dynamic> data) => post('/admin/users', data);
  static Future<http.Response> updateUserAction(int userId, String action, {String reason = ''}) =>
      post('/admin/users/$userId/action', {'action': action, 'reason': reason});
  static Future<http.Response> deleteUser(int userId) => delete('/admin/users/$userId');

  static Future<http.Response> getAdminSellers({String? verificationStatus, String? sellerType}) {
    final q = <String, String>{};
    if (verificationStatus != null && verificationStatus != 'all') q['verification_status'] = verificationStatus;
    if (sellerType != null && sellerType != 'all') q['seller_type'] = sellerType;
    return get('/admin/sellers', query: q);
  }
  static Future<http.Response> adminVerifySeller(int sellerId, String action, {String reason = ''}) =>
      post('/admin/sellers/$sellerId/verify', {'action': action, 'reason': reason});

  static Future<http.Response> getAdminProducts({String? approvalStatus, String? search}) {
    final q = <String, String>{};
    if (approvalStatus != null && approvalStatus != 'all') q['approval_status'] = approvalStatus;
    if (search != null && search.isNotEmpty) q['search'] = search;
    return get('/admin/products/', query: q);
  }
  static Future<http.Response> adminModerateProduct(int productId, String action, {String note = ''}) =>
      post('/admin/products/$productId/moderate', {'action': action, 'note': note});

  static Future<http.Response> getAdminOrders({String? status}) =>
      get('/admin/orders', query: (status != null && status != 'all') ? {'status': status} : null);
  static Future<http.Response> adminUpdateSellerOrderStatus(int sellerOrderId, Map<String, dynamic> data) =>
      patch('/admin/seller-orders/$sellerOrderId/status', data);
  static Future<http.Response> adminRefundOrder(int orderId, Map<String, dynamic> data) =>
      post('/admin/orders/$orderId/refund', data);
  static Future<http.Response> getAdminDisputes() => get('/admin/disputes/');
  static Future<http.Response> updateAdminDispute(int id, Map<String, dynamic> data) => patch('/admin/disputes/$id/', data);

  static Future<http.Response> getAdminCoupons() => get('/admin/coupons/');
  static Future<http.Response> createAdminCoupon(Map<String, dynamic> data) => post('/admin/coupons/', data);
  static Future<http.Response> deleteAdminCoupon(int id) => delete('/admin/coupons/$id/');

  static Future<http.Response> getAdminSettings() => get('/admin/settings');
  static Future<http.Response> updateAdminSettings(Map<String, dynamic> data) => patch('/admin/settings', data);

  static Future<http.Response> getAdminBanners() => get('/admin/cms/banners/');
  static Future<http.Response> createAdminBanner(Map<String, String> fields, {XFile? image}) =>
      uploadMultipart('/admin/cms/banners/', fields: fields, file: image, fileField: 'image');
  static Future<http.Response> deleteAdminBanner(int id) => delete('/admin/cms/banners/$id/');
  static Future<http.Response> getAdminPages() => get('/admin/cms/pages/');
  static Future<http.Response> updateAdminPage(int id, Map<String, dynamic> data) => patch('/admin/cms/pages/$id/', data);
  static Future<http.Response> getAdminFaqs() => get('/admin/cms/faqs/');
  static Future<http.Response> createAdminFaq(Map<String, dynamic> data) => post('/admin/cms/faqs/', data);
  static Future<http.Response> getAdminAnnouncements() => get('/admin/cms/announcements/');
  static Future<http.Response> createAdminAnnouncement(Map<String, dynamic> data) => post('/admin/cms/announcements/', data);

  static Future<http.Response> getAdminAuditLogs() => get('/admin/audit-logs');
  static Future<http.Response> exportAdminReport(String type) => get('/admin/reports/export', query: {'type': type});
  static Future<http.Response> createAdminCategory(String name) => post('/admin/categories/', {'name': name, 'is_featured': true});
  static Future<http.Response> createAdminBrand(String name) => post('/admin/brands/', {'name': name});
  static Future<http.Response> createAdminVehicleMake(String name) => post('/admin/vehicle-makes/', {'name': name});
  static Future<http.Response> createAdminVehicleModel(int makeId, String name, int yFrom, int yTo) =>
      post('/admin/vehicle-models/', {'make': makeId, 'name': name, 'year_from': yFrom, 'year_to': yTo});
}
