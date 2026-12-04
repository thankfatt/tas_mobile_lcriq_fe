import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';

class CommandHistoryStore {
  static const String _storageKey = 'lcr.command_history.v1';

  Future<List<CommandHistoryEntry>> readAll() async {
    final preferences = await SharedPreferences.getInstance();
    final encoded = preferences.getString(_storageKey);
    if (encoded == null || encoded.isEmpty) return <CommandHistoryEntry>[];

    final decoded = jsonDecode(encoded);
    if (decoded is! List) {
      throw const FormatException('Lịch sử lệnh lưu trên app không hợp lệ');
    }

    return decoded.map((entry) {
      if (entry is! Map<String, dynamic>) {
        throw const FormatException('Một bản ghi lịch sử lệnh không hợp lệ');
      }
      return CommandHistoryEntry.fromJson(entry);
    }).toList();
  }

  Future<List<CommandHistoryEntry>> add(
    CommandHistoryEntry entry,
  ) async {
    final entries = await readAll();
    final updated = <CommandHistoryEntry>[entry, ...entries];
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _storageKey,
      jsonEncode(updated.map((item) => item.toJson()).toList()),
    );
    return updated;
  }

  Future<List<CommandHistoryEntry>> update(
    String attemptId, {
    required String status,
    required String detail,
  }) async {
    final entries = await readAll();
    final index = entries.indexWhere((entry) => entry.attemptId == attemptId);
    if (index < 0) {
      throw StateError('Không tìm thấy lần gửi lệnh $attemptId trong lịch sử');
    }

    entries[index] = entries[index].copyWith(status: status, detail: detail);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _storageKey,
      jsonEncode(entries.map((item) => item.toJson()).toList()),
    );
    return entries;
  }
}
