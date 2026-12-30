import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:wakelock_plus/wakelock_plus.dart';
import 'api_client.dart';
import 'calling.dart';
import 'theme.dart';

const _defaultServer = String.fromEnvironment('SERVER', defaultValue: 'https://appcaller.vidyaloans.in');
const _defaultToken = String.fromEnvironment('TOKEN', defaultValue: '');

void main() => runApp(const DialerApp());

class DialerApp extends StatefulWidget {
  const DialerApp({super.key});

  @override
  State<DialerApp> createState() => _DialerAppState();
}

class _DialerAppState extends State<DialerApp> {
  ThemeMode _themeMode = ThemeMode.system;

  void _toggleTheme() {
    setState(() {
      if (_themeMode == ThemeMode.system) {
        final systemDark =
            WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
        _themeMode = systemDark ? ThemeMode.light : ThemeMode.dark;
      } else {
        _themeMode = _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Universal Dialer',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: _defaultToken.isNotEmpty
          ? ControlHome(
              api: DialerApiClient(serverUrl: _defaultServer, accessToken: _defaultToken),
              userLabel: 'Debug Session',
              companyLabel: 'Sandbox',
              onToggleTheme: _toggleTheme,
            )
          : LoginScreen(onToggleTheme: _toggleTheme),
    );
  }
}

class _ThemeToggleButton extends StatelessWidget {
  final VoidCallback onPressed;
  const _ThemeToggleButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      tooltip: isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
      onPressed: onPressed,
      icon: Icon(
        isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
        size: 20,
      ),
    );
  }
}

class LoginScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  const LoginScreen({super.key, required this.onToggleTheme});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _pairCodeCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _pairCodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _pairWithWebsite() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = DialerApiClient(serverUrl: _defaultServer);
      final data = await api.claimPairing(code: _pairCodeCtrl.text);
      if (!mounted) return;
      final user = data['user'] as Map<String, dynamic>? ?? {};
      final company = data['company'] as Map<String, dynamic>? ?? {};
      final partnerSite =
          data['partnerSite']?.toString() ?? company['name']?.toString() ?? 'Partner Website';
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ControlHome(
            api: api,
            userLabel: user['name']?.toString() ?? user['email']?.toString() ?? 'Agent',
            companyLabel: partnerSite,
            onToggleTheme: widget.onToggleTheme,
          ),
        ),
      );
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Positioned(
              top: 8,
              right: 12,
              child: _ThemeToggleButton(onPressed: widget.onToggleTheme),
            ),
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Brand emblem
                      Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              scheme.primary,
                              const Color(0xFF7C3AED),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: scheme.primary.withValues(alpha: 0.28),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.phone_in_talk_rounded,
                          size: 32,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Universal Dialer',
                        style: textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Pair securely with any website using our SDK',
                        style: textTheme.bodySmall?.copyWith(fontSize: 13.5),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),

                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextField(
                                controller: _pairCodeCtrl,
                                keyboardType: TextInputType.number,
                                maxLength: 6,
                                textAlign: TextAlign.center,
                                style: textTheme.headlineSmall?.copyWith(
                                  letterSpacing: 10,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                                decoration: const InputDecoration(
                                  labelText: '6-Digit Pairing Code',
                                  hintText: '••••••',
                                  counterText: '',
                                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.info_outline_rounded, size: 16, color: scheme.onSurfaceVariant),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Find this code under Settings → Connect to Dialer App on your website.',
                                        style: textTheme.bodySmall?.copyWith(fontSize: 12),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (_error != null) ...[
                                const SizedBox(height: 14),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: AppColors.danger.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: AppColors.danger.withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.error_outline_rounded,
                                          size: 18, color: AppColors.danger),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _error!,
                                          style: const TextStyle(
                                            color: AppColors.danger,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              const SizedBox(height: 20),
                              FilledButton.icon(
                                onPressed: _loading ? null : _pairWithWebsite,
                                icon: _loading
                                    ? const SizedBox(
                                        height: 18,
                                        width: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(Icons.link_rounded, size: 19),
                                label: const Text('Connect to Website'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ActiveCall {
  final String campaignId;
  final String contactId;
  final String attemptId;
  final String phone;
  final String phoneMasked;
  final String? contactName;
  final String callCategory;
  final bool simulated;
  final DateTime startedAt;

  ActiveCall({
    required this.campaignId,
    required this.contactId,
    required this.attemptId,
    required this.phone,
    required this.phoneMasked,
    this.contactName,
    required this.callCategory,
    required this.simulated,
  }) : startedAt = DateTime.now();
}

class ControlHome extends StatefulWidget {
  final DialerApiClient api;
  final String userLabel;
  final String companyLabel;
  final VoidCallback onToggleTheme;

  const ControlHome({
    super.key,
    required this.api,
    required this.userLabel,
    required this.companyLabel,
    required this.onToggleTheme,
  });

  @override
  State<ControlHome> createState() => _ControlHomeState();
}

class _ControlHomeState extends State<ControlHome> with WidgetsBindingObserver {
  final SimCall _simCall = SimCall();
  bool _autoAdvanceSim = true;
  bool _simSawOffhook = false;
  bool _simCallEnded = false;
  bool _simReady = false;
  bool _hasCallLogPerm = false;
  int _autoNextSeconds = 0;
  String? _detectedOutcome;
  int? _detectedDurationSeconds;
  Timer? _autoNextTimer;
  String? _simPermNote;
  String? _recordingsFolderName;
  bool _recordingsCanDelete = false;
  bool _uploadingRecording = false;
  String? _lastRecordingStatus;
  bool _lastRecordingOk = false;
  bool _drainingUploads = false;
  Timer? _uploadRetryTimer;
  List<Map<String, dynamic>> _pendingUploads = [];
  final Set<String> _uploadedRecordingKeys = <String>{};
  final Set<String> _recordingScannedAttempts = <String>{};
  StreamSubscription<String>? _simStateSub;

  CallMethod get _calls => _simCall;

  io.Socket? _socket;
  Timer? _heartbeatTimer;
  Timer? _callClock;

  int _tabIndex = 0;
  bool _socketConnected = false;
  bool _webConnected = false;
  String _banner = 'Connecting to control server...';
  String? _lastStopReason;
  String? _activeCampaignId;
  String? _activeCampaignStatus;

  ActiveCall? _activeCall;
  ActiveCall? _wrapUpCall;
  int _elapsedSeconds = 0;
  List<dynamic> _campaigns = [];
  bool _loadingCampaigns = false;

  final _notesCtrl = TextEditingController();
  bool _optOutChecked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WakelockPlus.enable();
    _initSimMode();
    _connectSocket();
    _loadCampaigns();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final socket = _socket;
      if (socket != null) {
        if (socket.connected) {
          socket.emit('heartbeat');
        } else {
          socket.connect();
        }
      }
      if (_pendingUploads.isNotEmpty) {
        unawaited(_drainPendingUploads(forceDue: true));
      }
    }
  }

  void _cancelAutoNext() {
    _autoNextTimer?.cancel();
    _autoNextTimer = null;
    if (_autoNextSeconds != 0 && mounted) {
      setState(() => _autoNextSeconds = 0);
    }
  }

  void _startAutoNextCountdown({String? detectedOutcome, int? durationSeconds}) {
    _autoNextTimer?.cancel();
    if (!_autoAdvanceSim || _activeCall == null) return;
    if (detectedOutcome == null) {
      // Never blindly mark a call as "answered" without CallLog confirmation.
      return;
    }
    setState(() {
      _detectedOutcome = detectedOutcome;
      _detectedDurationSeconds = durationSeconds;
      _autoNextSeconds = 4;
    });
    _autoNextTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _activeCall == null) {
        t.cancel();
        return;
      }
      if (_autoNextSeconds <= 1) {
        t.cancel();
        _autoNextTimer = null;
        _reportMockOutcome(
          _detectedOutcome ?? 'no_answer',
          durationSeconds: _detectedDurationSeconds,
        );
      } else {
        setState(() => _autoNextSeconds--);
      }
    });
  }

  Future<void> _handleSimCallEnded(ActiveCall endedCall) async {
    String? detectedOutcome;
    int? talkSeconds;

    // Android CallLog stores exact talk duration: 0s = unanswered/ringing/rejected, >0s = truly answered.
    if (_hasCallLogPerm) {
      for (final delayMs in const [700, 900, 1200, 1500]) {
        await Future<void>.delayed(Duration(milliseconds: delayMs));
        if (!mounted) return;
        final log = await _simCall.getLatestCallResult(
          endedCall.phone,
          endedCall.startedAt.millisecondsSinceEpoch,
        );
        if (log != null && log['found'] == true) {
          talkSeconds = (log['durationSeconds'] as num?)?.toInt() ?? 0;
          detectedOutcome = talkSeconds > 0 ? 'answered' : 'no_answer';
          break;
        }
      }
    }

    if (!mounted) return;
    if (_activeCall?.attemptId != endedCall.attemptId) return;

    if (detectedOutcome == null) {
      setState(() {
        _detectedOutcome = null;
        _detectedDurationSeconds = null;
        _banner = _hasCallLogPerm
            ? 'SIM call ended — confirm Answered or Not Answered'
            : 'Allow Call Log permission for auto-detection — confirm outcome';
      });
      return;
    }

    final label = detectedOutcome == 'answered'
        ? 'Answered (${talkSeconds ?? 0}s)'
        : 'Not Answered';
    setState(() {
      _banner = _autoAdvanceSim
          ? 'Detected: $label — dialing next in 4s...'
          : 'Detected: $label — confirm outcome';
    });

    if (detectedOutcome == 'answered') {
      unawaited(_tryAutoUploadRecording(endedCall));
    }
    _startAutoNextCountdown(
      detectedOutcome: detectedOutcome,
      durationSeconds: talkSeconds,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoNextTimer?.cancel();
    _uploadRetryTimer?.cancel();
    _simStateSub?.cancel();
    _simCall.setKeepAlive(false);
    _heartbeatTimer?.cancel();
    _callClock?.cancel();
    _socket?.dispose();
    _notesCtrl.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  Future<void> _initSimMode() async {
    try {
      final perms = await _simCall.requestPermissions();
      await _simCall.setKeepAlive(true);
      final savedFolder = await _simCall.getSavedRecordingsFolder();
      await _loadPendingUploads();
      _simStateSub?.cancel();
      _simStateSub = _simCall.callStates.listen((state) {
        if (!mounted || _activeCall == null) return;
        if (state == 'offhook') {
          _cancelAutoNext();
          setState(() {
            _simSawOffhook = true;
            _simCallEnded = false;
            _banner = 'SIM call in progress (session kept alive)...';
          });
        } else if (state == 'idle' && _simSawOffhook) {
          _callClock?.cancel();
          final endedCall = _activeCall!;
          setState(() {
            _simSawOffhook = false;
            _simCallEnded = true;
            _detectedOutcome = null;
            _detectedDurationSeconds = null;
            _banner = 'SIM call ended — checking real answer status...';
          });
          unawaited(_handleSimCallEnded(endedCall));
        }
      }, onError: (_) {});

      final direct = perms['callPhone'] == true;
      final hangupOk = perms['answerPhoneCalls'] == true;
      final callLogOk = perms['readCallLog'] == true;
      if (!mounted) return;
      setState(() {
        _simReady = direct;
        _hasCallLogPerm = callLogOk;
        _recordingsFolderName = savedFolder?['name'];
        _recordingsCanDelete = savedFolder?['canDelete'] == 'true';
        _simPermNote = direct
            ? (hangupOk && callLogOk
                ? 'Permissions & Call Log check active — detects real Answered vs Not Answered.'
                : (!callLogOk
                    ? 'Call Log permission missing — tap Allow to detect real Answered vs Not Answered.'
                    : 'Direct call active (hangup permission denied — end calls manually).'))
            : 'Call permission needed — tap Allow to dial directly from SIM.';
      });
      if (_pendingUploads.isNotEmpty) {
        _ensureUploadRetryTimer();
        unawaited(_drainPendingUploads(forceDue: true));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _simReady = false;
          _simPermNote = 'Phone permissions not granted yet.';
        });
      }
    }
  }

  Future<void> _pickRecordingsFolder() async {
    try {
      final picked = await _simCall.pickRecordingsFolder();
      if (!mounted || picked == null) return;
      setState(() {
        _recordingsFolderName = picked['name'];
        _recordingsCanDelete = picked['canDelete'] == 'true';
        _banner = _recordingsCanDelete
            ? 'Auto-upload & delete enabled for ${picked['name']}'
            : 'Auto-upload enabled for ${picked['name']} (delete permission not granted)';
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not select folder: $e')),
      );
    }
  }

  Future<void> _loadPendingUploads() async {
    try {
      final raw = await _simCall.getPendingUploads();
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final loaded = decoded
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .where((m) =>
                (m['docUri']?.toString().isNotEmpty ?? false) &&
                (m['campaignId']?.toString().isNotEmpty ?? false) &&
                (m['attemptId']?.toString().isNotEmpty ?? false))
            .toList();
        for (final item in loaded) {
          final key = item['key']?.toString();
          if (key != null && key.isNotEmpty) {
            _uploadedRecordingKeys.add(key);
          }
        }
        if (mounted) {
          setState(() => _pendingUploads = loaded);
        } else {
          _pendingUploads = loaded;
        }
      }
    } catch (_) {}
  }

  Future<void> _persistPendingUploads() async {
    try {
      await _simCall.savePendingUploads(jsonEncode(_pendingUploads));
    } catch (_) {}
  }

  void _ensureUploadRetryTimer() {
    if (_uploadRetryTimer != null) return;
    _uploadRetryTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!mounted) {
        _uploadRetryTimer?.cancel();
        _uploadRetryTimer = null;
        return;
      }
      if (_pendingUploads.isEmpty) {
        _uploadRetryTimer?.cancel();
        _uploadRetryTimer = null;
        return;
      }
      unawaited(_drainPendingUploads());
    });
  }

  int _retryDelaySeconds(int retries) {
    const schedule = [15, 30, 60, 120, 300];
    final idx = retries.clamp(0, schedule.length - 1);
    return schedule[idx];
  }

  Future<void> _tryAutoUploadRecording(ActiveCall call) async {
    if (_recordingsFolderName == null || _recordingsFolderName!.isEmpty) {
      if (mounted) {
        setState(() {
          _lastRecordingOk = false;
          _lastRecordingStatus = 'Not checked — tap Select Folder first';
        });
      }
      return;
    }
    if (call.campaignId.isEmpty || call.attemptId.isEmpty) return;
    if (!_recordingScannedAttempts.add(call.attemptId)) return;

    if (mounted) {
      setState(() {
        _lastRecordingOk = false;
        _lastRecordingStatus = 'Checking $_recordingsFolderName for recording...';
      });
    }

    final sinceMs = call.startedAt.millisecondsSinceEpoch - 2000;
    final endedMs = DateTime.now().millisecondsSinceEpoch;
    final maxMs = endedMs + 15000;
    Map<String, dynamic>? found;

    // Wait briefly for the Phone app to finish flushing the recording file to disk.
    // Matches ONLY recordings created during this app-placed call and rejects any other phone number.
    for (final waitSeconds in const [2, 3, 4]) {
      await Future<void>.delayed(Duration(seconds: waitSeconds));
      if (!mounted) return;
      final candidate = await _simCall.findLatestRecording(
        sinceMs,
        maxEpochMs: maxMs,
        targetPhone: call.phone,
        contactName: call.contactName ?? '',
      );
      if (candidate != null) {
        final key = '${candidate['name']}:${candidate['lastModifiedMs']}';
        if (!_uploadedRecordingKeys.contains(key)) {
          found = candidate;
          _uploadedRecordingKeys.add(key);
          break;
        }
      }
    }

    if (found == null) {
      if (mounted) {
        setState(() {
          _lastRecordingOk = false;
          _lastRecordingStatus =
              'No recording found in $_recordingsFolderName — check Phone app recording folder';
          _banner = 'No new call recording found in $_recordingsFolderName';
        });
      }
      return;
    }

    final docUri = found['docUri']?.toString() ?? '';
    final key = '${found['name']}:${found['lastModifiedMs']}';
    final rawBytes = found['bytes'];
    final initialBytes = rawBytes is List<int> ? rawBytes : null;

    if (docUri.isEmpty || initialBytes == null || initialBytes.isEmpty) return;

    final item = <String, dynamic>{
      'campaignId': call.campaignId,
      'attemptId': call.attemptId,
      'docUri': docUri,
      'filename': found['name'].toString(),
      'mimeType': found['mimeType']?.toString() ?? 'application/octet-stream',
      'key': key,
      'retries': 0,
      'nextRetryMs': 0,
    };

    if (mounted) {
      setState(() => _pendingUploads.add(item));
    } else {
      _pendingUploads.add(item);
    }
    await _persistPendingUploads();
    _ensureUploadRetryTimer();
    await _drainPendingUploads(forceDue: true, prefetchedBytes: {docUri: initialBytes});
  }

  Future<void> _drainPendingUploads({
    bool forceDue = false,
    Map<String, List<int>>? prefetchedBytes,
  }) async {
    if (_drainingUploads || _pendingUploads.isEmpty) return;
    _drainingUploads = true;
    try {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final snapshot = List<Map<String, dynamic>>.from(_pendingUploads);

      for (final item in snapshot) {
        if (!mounted) break;
        final nextRetryMs = (item['nextRetryMs'] as num?)?.toInt() ?? 0;
        if (!forceDue && nowMs < nextRetryMs) continue;

        final docUri = item['docUri']?.toString() ?? '';
        final campaignId = item['campaignId']?.toString() ?? '';
        final attemptId = item['attemptId']?.toString() ?? '';
        final filename = item['filename']?.toString() ?? 'recording';
        final mimeType = item['mimeType']?.toString() ?? 'application/octet-stream';

        final bytes = prefetchedBytes?[docUri] ?? await _simCall.readRecordingBytes(docUri);
        if (bytes == null || bytes.isEmpty) {
          // Local file no longer exists on phone — remove stale queue entry.
          _pendingUploads.removeWhere((p) => p['docUri'] == docUri && p['attemptId'] == attemptId);
          await _persistPendingUploads();
          if (mounted) setState(() {});
          continue;
        }

        if (mounted) {
          setState(() {
            _uploadingRecording = true;
            _lastRecordingOk = false;
            _lastRecordingStatus = 'Uploading $filename to S3...';
            _banner = 'Uploading call recording to S3...';
          });
        }

        try {
          final res = await widget.api.uploadRecordingFile(
            campaignId: campaignId,
            attemptId: attemptId,
            filename: filename,
            mimeType: mimeType,
            bytes: bytes,
          );
          final verified = res['verified'] == true;
          if (verified) {
            final deletedLocal = await _simCall.deleteRecording(docUri);
            _pendingUploads.removeWhere((p) => p['docUri'] == docUri && p['attemptId'] == attemptId);
            await _persistPendingUploads();
            if (mounted) {
              setState(() {
                _uploadingRecording = false;
                _lastRecordingOk = true;
                _lastRecordingStatus = deletedLocal
                    ? 'Recorded → S3 ✓ (deleted from phone)'
                    : 'Recorded → S3 ✓ (kept on phone)';
                _banner = deletedLocal
                    ? 'Recording uploaded to S3 & removed from phone ✓'
                    : 'Recording uploaded to S3 ✓ (local copy kept)';
              });
            }
          } else {
            final retries = ((item['retries'] as num?)?.toInt() ?? 0) + 1;
            final delaySec = _retryDelaySeconds(retries - 1);
            item['retries'] = retries;
            item['nextRetryMs'] = DateTime.now().millisecondsSinceEpoch + delaySec * 1000;
            await _persistPendingUploads();
            _ensureUploadRetryTimer();
            if (mounted) {
              setState(() {
                _uploadingRecording = false;
                _lastRecordingOk = false;
                _lastRecordingStatus = 'Awaiting S3 verify — retrying in ${delaySec}s';
                _banner = 'Recording awaiting verification — retrying in ${delaySec}s';
              });
            }
          }
        } catch (e) {
          final retries = ((item['retries'] as num?)?.toInt() ?? 0) + 1;
          final delaySec = _retryDelaySeconds(retries - 1);
          final rawErr = e.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
          final shortErr = rawErr.length > 70 ? '${rawErr.substring(0, 70)}...' : rawErr;
          item['retries'] = retries;
          item['nextRetryMs'] = DateTime.now().millisecondsSinceEpoch + delaySec * 1000;
          await _persistPendingUploads();
          _ensureUploadRetryTimer();
          if (mounted) {
            setState(() {
              _uploadingRecording = false;
              _lastRecordingOk = false;
              _lastRecordingStatus = 'Upload failed ($shortErr) — retrying in ${delaySec}s';
              _banner = 'Upload failed — retrying automatically in ${delaySec}s';
            });
          }
        }
      }
    } finally {
      _drainingUploads = false;
      if (mounted) setState(() => _uploadingRecording = false);
    }
  }

  String? _lastAuthError;

  void _connectSocket() {
    final token = widget.api.accessToken ?? '';
    final socket = io.io(
      widget.api.baseUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'token': token})
          .setExtraHeaders({'Authorization': 'Bearer $token'})
          .setQuery({'token': token})
          .enableForceNew()
          .enableReconnection()
          .setReconnectionAttempts(999)
          .setReconnectionDelay(1500)
          .build(),
    );
    _socket = socket;

    socket.onConnect((_) {
      if (!mounted) return;
      setState(() {
        _lastAuthError = null;
        _socketConnected = true;
        _banner = 'Mobile session connected. Waiting for website...';
      });
      if (_pendingUploads.isNotEmpty) {
        unawaited(_drainPendingUploads(forceDue: true));
      }
      _heartbeatTimer?.cancel();
      _heartbeatTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (socket.connected) socket.emit('heartbeat');
      });
    });

    socket.on('auth_error', (data) {
      if (!mounted) return;
      final msg = data is Map ? data['message']?.toString() : data?.toString();
      setState(() {
        _lastAuthError = msg;
        _socketConnected = false;
        _banner = 'Auth rejected: ${msg ?? 'unknown'}';
      });
    });

    socket.onConnectError((err) {
      if (!mounted) return;
      setState(() {
        _socketConnected = false;
        _banner = 'Connection error: $err';
      });
    });

    socket.on('connected', (data) {
      if (!mounted || data is! Map) return;
      _applySessions(data['sessions']);
    });

    socket.on('session_status', (data) {
      if (!mounted) return;
      _applySessions(data);
    });

    socket.on('heartbeat_ack', (data) {
      if (!mounted || data is! Map) return;
      _applySessions(data['sessions']);
    });

    socket.onDisconnect((reason) {
      _heartbeatTimer?.cancel();
      if (!mounted) return;
      setState(() {
        _socketConnected = false;
        _banner = _lastAuthError != null
            ? 'Auth rejected: $_lastAuthError'
            : 'Disconnected ($reason) — reconnecting...';
      });
    });

    socket.on('campaign_state', (data) {
      if (!mounted || data is! Map) return;
      final status = data['status']?.toString();
      final stopReason = data['stopReason']?.toString();
      setState(() {
        _activeCampaignId = data['campaignId']?.toString();
        _activeCampaignStatus = status;
        _lastStopReason = stopReason;
        if (status == 'running') {
          _banner = 'Campaign running';
        } else if (status == 'stopped') {
          _banner = 'Campaign stopped (${stopReason ?? 'manual'}) — manual resume required';
        } else if (status == 'completed') {
          _banner = 'Campaign completed';
        }
      });
      _loadCampaigns();
    });

    socket.on('dial', (data) async {
      if (!mounted || data is! Map) return;
      final call = ActiveCall(
        campaignId: data['campaignId']?.toString() ?? '',
        contactId: data['contactId']?.toString() ?? '',
        attemptId: data['attemptId']?.toString() ?? '',
        phone: data['phone']?.toString() ?? '',
        phoneMasked: data['phoneMasked']?.toString() ?? '',
        contactName: data['contactName']?.toString(),
        callCategory: data['callCategory']?.toString() ?? 'service',
        simulated: data['simulated'] == true,
      );
      String mode = 'direct';
      try {
        mode = await _calls.place(call.phone);
      } catch (e) {
        if (mounted) {
          setState(() => _banner = 'Failed to place call: $e');
        }
      }
      _startClock();
      if (!mounted) return;
      setState(() {
        _activeCall = call;
        _wrapUpCall = null;
        _activeCampaignId = call.campaignId;
        _activeCampaignStatus = 'running';
        _elapsedSeconds = 0;
        _simSawOffhook = false;
        _simCallEnded = false;
        _detectedOutcome = null;
        _detectedDurationSeconds = null;
        _banner = mode == 'direct' ? 'Placing real SIM call...' : 'Opened dialer — tap Call on screen';
      });
    });

    socket.on('hangup', (data) async {
      _cancelAutoNext();
      final ended = await _calls.hangup();
      _callClock?.cancel();
      if (!mounted) return;
      final reason = data is Map ? data['reason']?.toString() ?? 'disconnect' : 'disconnect';
      setState(() {
        _activeCall = null;
        _wrapUpCall = null;
        _simSawOffhook = false;
        _simCallEnded = false;
        _banner = !ended
            ? 'Campaign stopped ($reason) — end the active call manually'
            : 'Hard hangup executed ($reason)';
      });
      _loadCampaigns();
    });
  }

  void _applySessions(dynamic raw) {
    if (raw is! Map) return;
    final web = raw['webConnected'] == true;
    final ready = raw['ready'] == true;
    setState(() {
      _webConnected = web;
      if (_activeCall == null && _activeCampaignStatus != 'running') {
        _banner = ready
            ? 'Both Website & Mobile are ready to call.'
            : 'Mobile connected. Connect the website to start.';
      }
    });
  }

  void _startClock() {
    _callClock?.cancel();
    _callClock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsedSeconds++);
    });
  }

  Future<void> _loadCampaigns() async {
    setState(() => _loadingCampaigns = true);
    try {
      final res = await widget.api.listCampaigns();
      if (mounted) {
        setState(() => _campaigns = (res['campaigns'] as List?) ?? []);
      }
    } catch (_) {
      // Keep previous list on transient error.
    } finally {
      if (mounted) setState(() => _loadingCampaigns = false);
    }
  }

  void _reportMockOutcome(String outcome, {int? durationSeconds}) {
    _cancelAutoNext();
    final call = _activeCall;
    if (call == null) return;
    _callClock?.cancel();
    final resolvedDuration = durationSeconds ?? (outcome == 'answered' ? _detectedDurationSeconds : 0);
    _socket?.emit('call_ended', {
      'attemptId': call.attemptId,
      'contactId': call.contactId,
      'outcome': outcome,
      if (resolvedDuration != null) 'durationSeconds': resolvedDuration,
    });
    if (outcome == 'answered') {
      unawaited(_tryAutoUploadRecording(call));
    }
    final label = outcome == 'answered'
        ? 'Answered${resolvedDuration != null ? ' (${resolvedDuration}s)' : ''}'
        : outcome.replaceAll('_', ' ');
    setState(() {
      _activeCall = null;
      _detectedOutcome = null;
      _detectedDurationSeconds = null;
      _wrapUpCall = _autoAdvanceSim ? null : call;
      _notesCtrl.clear();
      _optOutChecked = false;
      _banner = _autoAdvanceSim
          ? 'Saved: $label — dialing next number...'
          : 'Saved outcome: $label';
    });
    _loadCampaigns();
  }

  Future<void> _saveDisposition(String disposition) async {
    final call = _wrapUpCall;
    if (call == null) return;
    try {
      await widget.api.setDisposition(
        campaignId: call.campaignId,
        contactId: call.contactId,
        disposition: disposition,
        notes: _notesCtrl.text,
        addToOptOut: _optOutChecked || disposition == 'opted_out',
      );
      if (mounted) {
        setState(() {
          _wrapUpCall = null;
          _banner = 'Disposition saved: ${disposition.replaceAll('_', ' ')}';
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _emergencyStop() async {
    final id = _activeCampaignId;
    if (id == null) return;
    try {
      await widget.api.stopCampaign(id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _logout() async {
    _cancelAutoNext();
    await _simCall.setKeepAlive(false);
    await widget.api.logout();
    _socket?.dispose();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => LoginScreen(onToggleTheme: widget.onToggleTheme)),
    );
  }

  String _formatDuration(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.phone_in_talk_rounded, size: 18, color: scheme.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.companyLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(fontSize: 15, height: 1.15),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    widget.userLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(fontSize: 11.5),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          _ThemeToggleButton(onPressed: widget.onToggleTheme),
          IconButton(
            tooltip: 'Refresh History',
            icon: const Icon(Icons.refresh_rounded, size: 20),
            onPressed: _loadCampaigns,
          ),
          IconButton(
            tooltip: 'Disconnect & Sign Out',
            icon: const Icon(Icons.logout_rounded, size: 20),
            onPressed: _logout,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _tabIndex == 0 ? _buildLiveTab() : _buildHistoryTab(),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: scheme.outline, width: 1)),
        ),
        child: NavigationBar(
          selectedIndex: _tabIndex,
          onDestinationSelected: (i) => setState(() => _tabIndex = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.sensors_rounded),
              label: 'Live Control',
            ),
            NavigationDestination(
              icon: Icon(Icons.history_rounded),
              label: 'History',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveTab() {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final bothReady = _socketConnected && _webConnected;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        // Dual session status pills
        Row(
          children: [
            Expanded(
              child: _SessionTile(
                icon: Icons.smartphone_rounded,
                label: 'Mobile App',
                connected: _socketConnected,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _SessionTile(
                icon: Icons.language_rounded,
                label: 'Website',
                connected: _webConnected,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Live status banner
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: (bothReady ? AppColors.success : AppColors.warning)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    bothReady ? Icons.verified_user_rounded : Icons.wifi_tethering_error_rounded,
                    size: 20,
                    color: bothReady ? AppColors.success : AppColors.warning,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _banner,
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                        ),
                      ),
                      if (_lastStopReason != null && _lastStopReason!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Last stop: ${_lastStopReason!.replaceAll('_', ' ')}',
                          style: textTheme.bodySmall?.copyWith(fontSize: 12),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Calling settings (SIM only)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.sim_card_outlined, size: 19, color: scheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'SIM Calling',
                        style: textTheme.titleMedium?.copyWith(fontSize: 14),
                      ),
                    ),
                    if (!_simReady || !_hasCallLogPerm)
                      TextButton(
                        onPressed: _initSimMode,
                        child: const Text('Allow'),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.success.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'READY',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.success,
                          ),
                        ),
                      ),
                  ],
                ),
                if (_simPermNote != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: (_simReady ? AppColors.success : AppColors.warning)
                          .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _simPermNote!,
                      style: textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? (_simReady ? const Color(0xFF6EE7B7) : const Color(0xFFFCD34D))
                            : (_simReady ? const Color(0xFF065F46) : const Color(0xFF92400E)),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    'Auto-dial next call when call ends',
                    style: textTheme.bodyMedium?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  value: _autoAdvanceSim,
                  onChanged: (v) {
                    if (!v) _cancelAutoNext();
                    setState(() => _autoAdvanceSim = v);
                  },
                ),
                const Divider(),
                Row(
                  children: [
                    Icon(
                      _recordingsFolderName != null
                          ? Icons.cloud_done_outlined
                          : Icons.folder_outlined,
                      size: 18,
                      color: _recordingsFolderName != null
                          ? AppColors.success
                          : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Call Recordings',
                            style: textTheme.bodyMedium?.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            _uploadingRecording
                                ? 'Uploading recording to S3...'
                                : (_pendingUploads.isNotEmpty
                                    ? '${_pendingUploads.length} recording${_pendingUploads.length == 1 ? '' : 's'} queued — retrying automatically'
                                    : (_recordingsFolderName != null
                                        ? (_recordingsCanDelete
                                            ? 'Auto-upload & delete ON · $_recordingsFolderName'
                                            : 'Auto-upload ON (re-select to auto-delete) · $_recordingsFolderName')
                                        : 'Pick Phone recordings folder')),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              fontSize: 11.5,
                              color: _pendingUploads.isNotEmpty
                                  ? AppColors.warning
                                  : (_recordingsFolderName != null
                                      ? AppColors.success
                                      : scheme.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_pendingUploads.isNotEmpty && !_uploadingRecording)
                      IconButton(
                        tooltip: 'Retry upload now',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.sync_rounded, size: 19),
                        onPressed: () => unawaited(_drainPendingUploads(forceDue: true)),
                      ),
                    TextButton(
                      onPressed: _uploadingRecording ? null : _pickRecordingsFolder,
                      child: Text(_recordingsFolderName != null ? 'Change' : 'Select Folder'),
                    ),
                  ],
                ),
                if (_lastRecordingStatus != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: (_lastRecordingOk ? AppColors.success : AppColors.warning)
                          .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _lastRecordingOk ? Icons.verified_rounded : Icons.mic_none_rounded,
                          size: 15,
                          color: _lastRecordingOk ? AppColors.success : AppColors.warning,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            _lastRecordingStatus!,
                            style: textTheme.bodySmall?.copyWith(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: _lastRecordingOk ? AppColors.success : AppColors.warning,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Main state area
        if (_activeCall != null) _buildActiveCallCard(_activeCall!),
        if (_activeCall == null && _wrapUpCall != null) _buildWrapUpCard(_wrapUpCall!),
        if (_activeCall == null && _wrapUpCall == null) _buildIdleCard(),

        if (_activeCampaignId != null && _activeCampaignStatus == 'running') ...[
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: _emergencyStop,
            icon: const Icon(Icons.call_end_rounded, size: 20),
            label: const Text('Emergency Stop & Hard Hangup'),
          ),
        ],
      ],
    );
  }

  Widget _buildIdleCard() {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.headset_mic_outlined,
                size: 30,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Ready for Calls',
              style: textTheme.titleMedium?.copyWith(fontSize: 17),
            ),
            const SizedBox(height: 6),
            Text(
              'Keep this screen open. If this app or the connected website disconnects, running campaigns stop and hang up automatically.',
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveCallCard(ActiveCall call) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [const Color(0xFF231F54), const Color(0xFF15192B)]
              : [const Color(0xFFEEECFF), const Color(0xFFFFFFFF)],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.35),
          width: 1.2,
        ),
      ),
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _StatusDot(active: true, size: 7),
                const SizedBox(width: 6),
                Text(
                  '${call.callCategory.toUpperCase()}  •  SIM CALL',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            call.contactName ?? 'Customer',
            style: textTheme.titleLarge?.copyWith(fontSize: 20),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            call.phone,
            style: textTheme.headlineSmall?.copyWith(
              fontSize: 22,
              letterSpacing: 0.8,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _formatDuration(_elapsedSeconds),
            style: textTheme.headlineSmall?.copyWith(
              fontSize: 34,
              fontWeight: FontWeight.w300,
              color: Theme.of(context).colorScheme.primary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (call.simulated) ...[
            const SizedBox(height: 18),
            Text(
              _autoNextSeconds > 0
                  ? '${_detectedOutcome == 'answered' ? 'Answered' : 'Not Answered'} · next in ${_autoNextSeconds}s — tap to override'
                  : (_simCallEnded
                      ? 'SIM call finished — confirm outcome to dial next'
                      : 'Confirm outcome after the SIM call ends'),
              style: textTheme.bodySmall?.copyWith(fontSize: 12.5),
              textAlign: TextAlign.center,
            ),
            if (_autoNextSeconds > 0) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: _autoNextSeconds / 4.0,
                  minHeight: 5,
                  color: AppColors.warning,
                  backgroundColor: AppColors.warning.withValues(alpha: 0.18),
                ),
              ),
              TextButton.icon(
                onPressed: _cancelAutoNext,
                icon: const Icon(Icons.pause_circle_outline_rounded, size: 17),
                label: const Text('Pause auto-next'),
              ),
            ] else
              const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 2.8,
              children: [
                _OutcomeButton(
                  label: 'Answered',
                  icon: Icons.check_circle_outline_rounded,
                  color: AppColors.success,
                  onTap: () => _reportMockOutcome('answered'),
                ),
                _OutcomeButton(
                  label: 'No Answer',
                  icon: Icons.phone_missed_rounded,
                  color: AppColors.warning,
                  onTap: () => _reportMockOutcome('no_answer'),
                ),
                _OutcomeButton(
                  label: 'Busy',
                  icon: Icons.phone_locked_rounded,
                  color: Theme.of(context).colorScheme.primary,
                  onTap: () => _reportMockOutcome('busy'),
                ),
                _OutcomeButton(
                  label: 'Failed',
                  icon: Icons.error_outline_rounded,
                  color: AppColors.danger,
                  onTap: () => _reportMockOutcome('failed'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWrapUpCard(ActiveCall call) {
    final textTheme = Theme.of(context).textTheme;
    const dispositions = [
      'interested',
      'callback_requested',
      'follow_up',
      'not_interested',
      'not_reachable',
      'wrong_number',
      'opted_out',
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.edit_note_rounded, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Wrap-Up: ${call.contactName ?? call.phoneMasked}',
                    style: textTheme.titleMedium?.copyWith(fontSize: 15),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _notesCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Call notes (optional)',
              ),
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: _optOutChecked,
              onChanged: (v) => setState(() => _optOutChecked = v),
              title: Text(
                'Add number to DND / Opt-out list',
                style: textTheme.bodyMedium?.copyWith(fontSize: 13),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final d in dispositions)
                  ActionChip(
                    label: Text(
                      d
                          .split('_')
                          .map((w) => w[0].toUpperCase() + w.substring(1))
                          .join(' '),
                    ),
                    onPressed: () => _saveDisposition(d),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => setState(() => _wrapUpCall = null),
              child: const Text('Skip wrap-up'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryTab() {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    if (_loadingCampaigns && _campaigns.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_campaigns.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.history_rounded, size: 48, color: scheme.onSurfaceVariant),
              const SizedBox(height: 12),
              Text('No call history yet', style: textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                'Calls started from your connected website will appear here.',
                textAlign: TextAlign.center,
                style: textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadCampaigns,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _campaigns.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, idx) {
          final c = _campaigns[idx] as Map<String, dynamic>;
          final rawName = (c['name']?.toString() ?? '').trim();
          final displayName = rawName.replaceFirst(RegExp(r'^call\s+', caseSensitive: false), '').trim();
          final answered = (c['answered_count'] as num?)?.toInt() ?? 0;
          final isAnswered = answered > 0;
          final badgeLabel = isAnswered ? 'Answered' : 'Not Answered';
          final badgeColor = isAnswered ? AppColors.success : AppColors.danger;

          return Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      displayName.isNotEmpty ? displayName : rawName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(fontSize: 15),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badgeLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: badgeColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SessionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool connected;

  const _SessionTile({
    required this.icon,
    required this.label,
    required this.connected,
  });

  @override
  Widget build(BuildContext context) {
    final color = connected ? AppColors.success : AppColors.danger;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.4), width: 1.1),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: textTheme.bodySmall?.copyWith(fontSize: 11)),
                Row(
                  children: [
                    _StatusDot(active: connected, size: 7),
                    const SizedBox(width: 5),
                    Text(
                      connected ? 'Online' : 'Offline',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  final bool active;
  final double size;
  const _StatusDot({required this.active, this.size = 8});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: active ? AppColors.success : AppColors.danger,
        shape: BoxShape.circle,
      ),
    );
  }
}

class _OutcomeButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _OutcomeButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.13),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
