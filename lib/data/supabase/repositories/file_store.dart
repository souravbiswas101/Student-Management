import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'base_repository.dart';

/// Private storage buckets created by the migration. Object paths start with
/// the department id; storage RLS lets only that department's lab admin (or
/// the central admin) write there.
enum FileBucket {
  syllabus('syllabus'),
  notices('notices');

  const FileBucket(this.id);

  final String id;
}

class FileStore {
  FileStore(this.client);

  final SupabaseClient client;

  /// Uploads (or replaces) a file and returns its path in the bucket.
  Future<String> upload(
    FileBucket bucket,
    String path,
    Uint8List bytes, {
    required String contentType,
  }) => SupabaseTable.guard(() async {
    await client.storage
        .from(bucket.id)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: true),
        );
    return path;
  });

  /// Temporary link for viewing/downloading a private file.
  Future<String> signedUrl(
    FileBucket bucket,
    String path, {
    Duration validFor = const Duration(hours: 1),
  }) => SupabaseTable.guard(
    () => client.storage
        .from(bucket.id)
        .createSignedUrl(path, validFor.inSeconds),
  );

  Future<void> remove(FileBucket bucket, String path) =>
      SupabaseTable.guard(() => client.storage.from(bucket.id).remove([path]));

  /// "Lecture Notes (v2).pdf" → "lecture-notes-v2.pdf"
  static String safeFileName(String name) {
    final dot = name.lastIndexOf('.');
    final base = dot > 0 ? name.substring(0, dot) : name;
    final ext = dot > 0 ? name.substring(dot).toLowerCase() : '';
    final slug = base
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return '${slug.isEmpty ? 'file' : slug}$ext';
  }
}
