import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../models/json.dart';

/// Sort key for [SupabaseTable.select].
class ColumnOrder {
  const ColumnOrder(this.column, {this.ascending = true});

  final String column;
  final bool ascending;
}

typedef Filter = PostgrestFilterBuilder<PostgrestList> Function(
  PostgrestFilterBuilder<PostgrestList> q,
);

/// Shared plumbing for one table: typed reads/writes and turning Supabase
/// errors into [AppException]s the UI can show as-is.
///
/// Row-level security decides what each user may see or change. A write
/// that RLS silently filters (0 rows) is reported as [NotFoundException].
abstract class SupabaseTable<T> {
  SupabaseTable(this.client);

  final SupabaseClient client;

  String get table;
  List<ColumnOrder> get defaultSort;
  T fromJson(Json json);

  PostgrestQueryBuilder<void> get rows => client.from(table);

  /// Rows matching [filter], in [sort] order (default: [defaultSort]).
  Future<List<T>> select({
    Filter? filter,
    List<ColumnOrder>? sort,
    String columns = '*',
    int? limit,
  }) => guard(() async {
    final base = rows.select(columns);
    PostgrestTransformBuilder<PostgrestList> q = filter == null
        ? base
        : filter(base);
    for (final s in sort ?? defaultSort) {
      q = q.order(s.column, ascending: s.ascending);
    }
    if (limit != null) q = q.limit(limit);
    final data = await q;
    return data.map(fromJson).toList();
  });

  Future<T?> selectOne(Filter filter) => guard(() async {
    final row = await filter(rows.select()).maybeSingle();
    return row == null ? null : fromJson(row);
  });

  Future<T> insertRow(Json values) =>
      guard(() async => fromJson(await rows.insert(values).select().single()));

  Future<List<T>> insertRows(List<Json> values) => guard(() async {
    if (values.isEmpty) return <T>[];
    final data = await rows.insert(values).select();
    return data.map(fromJson).toList();
  });

  Future<T> upsertRow(Json values, {required String onConflict}) =>
      guard(() async {
        final row = await rows
            .upsert(values, onConflict: onConflict)
            .select()
            .single();
        return fromJson(row);
      });

  /// Updates rows whose columns equal [match]; returns the first.
  Future<T> updateRows(Json values, Map<String, Object> match) =>
      guard(() async {
        final data = await rows.update(values).match(match).select();
        if (data.isEmpty) throw _notFound;
        return fromJson(data.first);
      });

  Future<void> deleteRows(Map<String, Object> match) => guard(() async {
    final data = await rows.delete().match(match).select();
    if (data.isEmpty) throw _notFound;
  });

  static const _notFound = NotFoundException(
    'Not found, or you don\'t have permission to change it.',
  );

  /// Runs [action] and maps Supabase/network errors to [AppException].
  static Future<R> guard<R>(Future<R> Function() action) async {
    try {
      return await action();
    } on AppException {
      rethrow;
    } on PostgrestException catch (e) {
      throw mapPostgrestError(e);
    } on StorageException catch (e) {
      throw ApiException(
        int.tryParse(e.statusCode ?? '') ?? 400,
        e.statusCode == '403'
            ? 'You don\'t have permission to change this file.'
            : e.message,
      );
    } on AuthException catch (e) {
      throw ApiException(401, e.message);
    } on SocketException {
      throw const NetworkException(_offline);
    } on TimeoutException {
      throw const NetworkException(_offline);
    } on ClientException {
      throw const NetworkException(_offline);
    }
  }

  static const _offline =
      'Can\'t reach the server. Check your internet connection.';

  static AppException mapPostgrestError(PostgrestException e) {
    final message = e.message;
    return switch (e.code) {
      '23505' => const DuplicateException('This already exists.'),
      '23503' => const ValidationException(
        'This is still in use, or refers to something that was removed.',
      ),
      '23514' when message.contains('violates check constraint') =>
        const ValidationException('Some of these values are not allowed.'),
      // Routine clashes and other rule messages from the database's triggers.
      '23514' ||
      '23P01' ||
      '22P02' ||
      '22007' ||
      '22008' => ValidationException(message),
      '42501'
          when message.contains('row-level security') ||
              message.contains('permission denied') =>
        const ApiException(403, 'You don\'t have permission to do this.'),
      '42501' => ApiException(403, message),
      'PGRST116' => _notFound,
      'PGRST301' || 'PGRST303' => const ApiException(
        401,
        'Your login has expired. Please log in again.',
      ),
      _ => ApiException(400, message),
    };
  }
}

/// Tables with a single uuid `id` primary key and full CRUD.
abstract class CrudRepository<T> extends SupabaseTable<T> {
  CrudRepository(super.client);

  Json toJson(T item);
  String? idOf(T item);

  Future<List<T>> all() => select();

  Future<T?> byId(String id) => selectOne((q) => q.eq('id', id));

  Future<T> insert(T item) => insertRow(toJson(item));

  Future<T> update(T item) {
    final id = idOf(item);
    if (id == null) throw ArgumentError('Cannot update an unsaved $T');
    return updateRows(toJson(item)..remove('id'), {'id': id});
  }

  Future<void> delete(String id) => deleteRows({'id': id});
}

/// Makes free text safe inside a PostgREST `or=(...)` / `ilike` filter.
String searchTerm(String text) =>
    text.trim().replaceAll(RegExp(r'[,()%*\\:"]'), ' ').trim();
