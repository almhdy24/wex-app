import 'package:dio/dio.dart';
import '../../core/network/api_client.dart';
import '../../features/checkout/domain/checkout_rules.dart';
import '../models/order.dart';

class OrderRepository {
  final ApiClient api;
  OrderRepository(this.api);

  /// POST /orders. [idempotencyKey] comes from the caller's attempt (see IdempotencyAttempt): the
  /// same key replays the first request on the server.
  Future<Map<String, dynamic>> create(OrderRequest r,
      {required String idempotencyKey}) async {
    final env = await api.post('/orders',
        body: r.toBody(),
        options: Options(headers: {'Idempotency-Key': idempotencyKey}));
    return Map<String, dynamic>.from(env.data as Map);
  }

  Future<List<OrderListItem>> list() async {
    final env = await api.get('/orders');
    return (env.data as List? ?? [])
        .map((e) => OrderListItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<OrderDetail> detail(String number) async {
    final env = await api.get('/orders/$number');
    return OrderDetail.fromJson(Map<String, dynamic>.from(env.data as Map));
  }

  Future<OrderDetail> cancel(String number, {String? reason}) async {
    final env = await api.post('/orders/$number/cancel',
        body: {if (reason != null) 'reason': reason, 'noop': true});
    return OrderDetail.fromJson(Map<String, dynamic>.from(env.data as Map));
  }

  /// POST /orders/{no}/reorder with its own idempotency key (the API accepts the header here too).
  Future<Map<String, dynamic>> reorder(String number,
      {String? idempotencyKey}) async {
    final env = await api.post('/orders/$number/reorder',
        body: {'noop': true},
        options: idempotencyKey == null
            ? null
            : Options(headers: {'Idempotency-Key': idempotencyKey}));
    return Map<String, dynamic>.from(env.data as Map);
  }

  /// Upload a receipt image (field name must be `proof_image`). The caller's [idempotencyKey]
  /// stays the same for every re-send of the same photo, so a retry after a lost answer can never
  /// attach a second receipt.
  Future<void> uploadProof(String number, String filePath,
      {required String idempotencyKey,
      String? senderName,
      String? reference,
      ProgressCallback? onProgress}) async {
    final form = FormData.fromMap({
      'proof_image':
          await MultipartFile.fromFile(filePath, filename: 'proof.jpg'),
      if (senderName != null && senderName.isNotEmpty)
        'sender_name': senderName,
      if (reference != null && reference.isNotEmpty)
        'reference_number': reference,
    });
    await api.post('/orders/$number/payment-proof',
        body: form,
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
        onSendProgress: onProgress);
  }

  /// Authenticated proof image bytes (private, no-store).
  Future<List<int>> proofImageBytes(String url) async {
    final resp = await api.dio.get<List<int>>(url,
        options: Options(responseType: ResponseType.bytes));
    return resp.data ?? const [];
  }
}
