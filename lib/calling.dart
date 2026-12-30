import 'package:flutter/services.dart';

/// Pluggable mobile calling contract.
/// Supports both Sandbox (TestCall) and Android SIM calling (SimCall).
abstract class CallMethod {
  String get label;
  bool get isSim;
  Future<String> place(String phone);
  Future<bool> hangup();
}

/// Places no real call: lets the operator simulate call outcomes and verify hard hangup.
class TestCall implements CallMethod {
  String? activePhone;

  @override
  String get label => 'Sandbox';

  @override
  bool get isSim => false;

  @override
  Future<String> place(String phone) async {
    activePhone = phone;
    return 'sandbox';
  }

  @override
  Future<bool> hangup() async {
    activePhone = null;
    return true;
  }
}

/// Places real outbound calls using the Android device's SIM card via MethodChannel.
class SimCall implements CallMethod {
  static const MethodChannel _channel = MethodChannel('com.universaldialer/sim');
  static const EventChannel _events = EventChannel('com.universaldialer/sim_events');

  String? activePhone;

  @override
  String get label => 'Real SIM';

  @override
  bool get isSim => true;

  Future<Map<String, bool>> checkPermissions() async {
    final res = await _channel.invokeMapMethod<String, dynamic>('checkPermissions');
    return {
      'callPhone': res?['callPhone'] == true,
      'readPhoneState': res?['readPhoneState'] == true,
      'readCallLog': res?['readCallLog'] == true,
      'answerPhoneCalls': res?['answerPhoneCalls'] == true,
    };
  }

  Future<Map<String, bool>> requestPermissions() async {
    final res = await _channel.invokeMapMethod<String, dynamic>('requestPermissions');
    return {
      'callPhone': res?['callPhone'] == true,
      'readPhoneState': res?['readPhoneState'] == true,
      'readCallLog': res?['readCallLog'] == true,
      'answerPhoneCalls': res?['answerPhoneCalls'] == true,
    };
  }

  Stream<String> get callStates {
    return _events.receiveBroadcastStream().map((event) {
      if (event is Map && event['state'] is String) {
        return event['state'] as String;
      }
      return 'idle';
    });
  }

  @override
  Future<String> place(String phone) async {
    activePhone = phone;
    final res = await _channel.invokeMapMethod<String, dynamic>('placeCall', {'phone': phone});
    return (res?['mode'] as String?) ?? 'direct';
  }

  @override
  Future<bool> hangup() async {
    activePhone = null;
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('endCall');
      return res?['ended'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> setKeepAlive(bool active) async {
    try {
      await _channel.invokeMethod(active ? 'startKeepAlive' : 'stopKeepAlive');
    } catch (_) {}
  }

  Future<void> bringToFront() async {
    try {
      await _channel.invokeMethod('bringToFront');
    } catch (_) {}
  }

  Future<Map<String, String>?> pickRecordingsFolder() async {
    final res = await _channel.invokeMapMethod<String, dynamic>('pickRecordingsFolder');
    if (res == null || res['uri'] == null) return null;
    return {
      'uri': res['uri'].toString(),
      'name': res['name']?.toString() ?? 'Recordings',
      'canDelete': res['canDelete']?.toString() ?? 'false',
    };
  }

  Future<Map<String, String>?> getSavedRecordingsFolder() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('getSavedRecordingsFolder');
      if (res == null || res['uri'] == null) return null;
      return {
        'uri': res['uri'].toString(),
        'name': res['name']?.toString() ?? 'Recordings',
        'canDelete': res['canDelete']?.toString() ?? 'false',
      };
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> findLatestRecording(
    int sinceEpochMs, {
    int maxEpochMs = 0,
    String targetPhone = '',
    String contactName = '',
  }) async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'findLatestRecording',
        {
          'sinceEpochMs': sinceEpochMs,
          'maxEpochMs': maxEpochMs,
          'targetPhone': targetPhone,
          'contactName': contactName,
        },
      );
      if (res == null || res['bytes'] == null || res['name'] == null) return null;
      return res;
    } catch (_) {
      return null;
    }
  }

  Future<bool> deleteRecording(String docUri) async {
    try {
      final res = await _channel.invokeMethod<bool>('deleteRecording', {'docUri': docUri});
      return res == true;
    } catch (_) {
      return false;
    }
  }

  Future<List<int>?> readRecordingBytes(String docUri) async {
    try {
      final res = await _channel.invokeMethod<dynamic>('readRecordingBytes', {'docUri': docUri});
      if (res is List<int> && res.isNotEmpty) return res;
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> savePendingUploads(String json) async {
    try {
      await _channel.invokeMethod('savePendingUploads', {'json': json});
    } catch (_) {}
  }

  Future<String> getPendingUploads() async {
    try {
      final res = await _channel.invokeMethod<String>('getPendingUploads');
      return (res != null && res.isNotEmpty) ? res : '[]';
    } catch (_) {
      return '[]';
    }
  }

  /// Queries Android CallLog for the outgoing call to [phone] started after [sinceEpochMs].
  /// Returns `durationSeconds == 0` when unanswered/rejected/ringing-only, and `> 0` only when answered.
  Future<Map<String, dynamic>?> getLatestCallResult(String phone, int sinceEpochMs) async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'getLatestCallResult',
        {'phone': phone, 'sinceEpochMs': sinceEpochMs},
      );
      return res;
    } catch (_) {
      return null;
    }
  }
}
