import 'dart:convert';

import 'package:dio/dio.dart';

final canteenOccupancyService = CanteenOccupancyService(
  Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 10),
  )),
);

enum CanteenOccupancyCampus {
  beiyang(1, '北洋园'),
  weijin(2, '卫津路');

  const CanteenOccupancyCampus(this.areaId, this.label);

  final int areaId;
  final String label;
}

class CanteenOccupancySnapshot {
  const CanteenOccupancySnapshot.live(this.counts, this.serverTime)
      : closureNotice = null;

  const CanteenOccupancySnapshot.closed(String notice)
      : counts = const [],
        serverTime = null,
        closureNotice = notice;

  final List<CanteenOccupancyCount> counts;
  final String? serverTime;
  final String? closureNotice;
}

class CanteenOccupancyCount {
  const CanteenOccupancyCount({
    required this.name,
    required this.areaId,
    required this.paused,
    required this.people,
    required this.seats,
  });

  factory CanteenOccupancyCount.fromJson(Map<String, Object?> json) {
    final name = _readText(json['groupName']);
    final area = _readInt(json['areaId']);
    final flag = _readInt(json['useFlag']);
    if (name == null || area == null) {
      throw const FormatException('食堂人数记录缺少名称或校区');
    }
    final people = _readInt(json['holdValue']);
    final seats = _readInt(json['seatNum']);
    return CanteenOccupancyCount(
      name: name,
      areaId: area,
      paused: flag == 3,
      people: flag == 1 && people != null && people >= 0 ? people : null,
      seats: flag == 1 && seats != null && seats > 0 ? seats : null,
    );
  }

  final String name;
  final int areaId;
  final bool paused;
  final int? people;
  final int? seats;

  double? get occupancyRatio {
    final occupied = people;
    final capacity = seats;
    return occupied == null || capacity == null || capacity <= 0
        ? null
        : occupied / capacity;
  }
}

class CanteenOccupancyService {
  CanteenOccupancyService(this._dio);

  static const endpoint =
      'https://stjcxt.tju.edu.cn/STLHWeChatWeb/artemisGroup/getPostRealList.action';

  final Dio _dio;

  Future<CanteenOccupancySnapshot> fetch() async {
    // 该接口可能不返回 Content-Type，仍需解析 UTF-8 JSON 正文。
    final response = await _dio.get<String>(
      endpoint,
      options: Options(responseType: ResponseType.plain),
    );
    final json = jsonDecode(response.data ?? '');
    if (json is! Map<String, Object?>) {
      throw const FormatException('食堂人数接口响应不是对象');
    }
    final result = _readInt(json['result']);
    if (result == -2) {
      return CanteenOccupancySnapshot.closed(
        _readText(json['msg']) ?? '当前不在实时人数服务时段',
      );
    }
    if (result == -1) throw const CanteenOccupancyUnavailable();
    final rows = json['data'];
    if (result != 0 || rows is! List<Object?>) {
      throw const FormatException('食堂人数接口响应缺少有效状态或数据');
    }
    return CanteenOccupancySnapshot.live(
      [
        for (final row in rows)
          if (row is Map<String, Object?>)
            CanteenOccupancyCount.fromJson(row)
          else
            throw const FormatException('食堂人数记录不是对象'),
      ],
      _readText(json['nowTime']),
    );
  }
}

class CanteenOccupancyUnavailable implements Exception {
  const CanteenOccupancyUnavailable();
}

int? _readInt(Object? value) => switch (value) {
      int number => number,
      String text => int.tryParse(text.trim()),
      _ => null,
    };

String? _readText(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty ? null : text;
}
