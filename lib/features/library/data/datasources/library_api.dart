import 'package:uuid/uuid.dart';

typedef Json = Map<String, dynamic>;
typedef AccountRequest = Future<Object?> Function(
  String method,
  String path, {
  required String owner,
  Json? data,
  String? operationId,
  int? revision,
});

class LibraryApi {
  const LibraryApi(this.request, this.owner);

  final AccountRequest request;
  final String owner;

  Future<Json> get(String path) async {
    final result = await request('GET', '/api/v1/$path', owner: owner);
    return result as Json;
  }

  Future<void> command(
    String method,
    String path, {
    Json? body,
    int? revision,
    String? key,
  }) async {
    await request(
      method,
      '/api/v1/library/$path',
      owner: owner,
      data: body,
      operationId: key ?? const Uuid().v4(),
      revision: revision,
    );
  }

  Future<List<Json>> pages(String path, {String? status}) async {
    final items = <Json>[];
    final seen = <String>{};
    String? cursor;
    do {
      final query = Uri(queryParameters: {
        'status': ?status,
        'cursor': ?cursor,
        'limit': '30',
      }).query;
      final page = await get('$path?$query');
      items.addAll((page['items'] as List).cast<Json>());
      cursor = page['nextCursor'] as String?;
    } while (cursor != null && cursor.isNotEmpty && seen.add(cursor));
    return items;
  }
}
