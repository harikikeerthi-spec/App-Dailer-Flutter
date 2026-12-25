import 'dart:async';
import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:wakelock_plus/wakelock_plus.dart';
import 'api_client.dart';
import 'calling.dart';

const _defaultServer = String.fromEnvironment('SERVER', defaultValue: 'http://10.0.2.2:3000');
const _defaultToken = String.fromEnvironment('TOKEN', defaultValue: '');

void main() => runApp(const DialerApp());

class DialerApp extends StatelessWidget {
  const DialerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Universal Dialer',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF3B82F6),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF0B1120),
        cardColor: const Color(0xFF111827),
      ),
      home: _defaultToken.isNotEmpty
          ? ControlHome(
              api: DialerApiClient(serverUrl: _defaultServer, accessToken: _defaultToken),
              userLabel: 'Debug Session',
              companyLabel: 'Sandbox',
            )
          : const LoginScreen(),
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _serverCtrl = TextEditingController(text: _defaultServer);
  final _pairCodeCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _slugCtrl = TextEditingController();
  int _authMode = 0; // 0 = Pair with any website (primary), 1 = Direct Sign In
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _serverCtrl.dispose();
    _pairCodeCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _slugCtrl.dispose();
    super.dispose();
  }

  Future<void> _pairWithWebsite() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = DialerApiClient(serverUrl: _serverCtrl.text);
      final data = await api.claimPairing(code: _pairCodeCtrl.text);
      if (!mounted) return;
      final user = data['user'] as Map<String, dynamic>? ?? {};
      final company = data['company'] as Map<String, dynamic>? ?? {};
      final partnerSite = data['partnerSite']?.toString() ?? company['name']?.toString() ?? 'Partner Website';
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ControlHome(
            api: api,
            userLabel: user['name']?.toString() ?? user['email']?.toString() ?? 'Agent',
            companyLabel: partnerSite,
          ),
        ),
      );
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _signIn() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = DialerApiClient(serverUrl: _serverCtrl.text);
      final data = await api.login(
        email: _emailCtrl.text,
        password: _passCtrl.text,
        companySlug: _slugCtrl.text,
      );
      if (!mounted) return;
      final user = data['user'] as Map<String, dynamic>? ?? {};
      final company = data['company'] as Map<String, dynamic>? ?? {};
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ControlHome(
            api: api,
            userLabel: user['name']?.toString() ?? user['email']?.toString() ?? 'Agent',
            companyLabel: company['name']?.toString() ?? 'Company',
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
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(Icons.phone_in_talk_rounded, size: 44, color: Color(0xFF60A5FA)),
                      const SizedBox(height: 12),
                      Text(
                        'Universal Dialer',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Connects to any website using our SDK',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Colors.grey.shade400,
                            ),
                      ),
                      const SizedBox(height: 20),
                      SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(value: 0, label: Text('Pair Website')),
                          ButtonSegment(value: 1, label: Text('Email Login')),
                        ],
                        selected: {_authMode},
                        onSelectionChanged: (s) => setState(() {
                          _authMode = s.first;
                          _error = null;
                        }),
                      ),
                      const SizedBox(height: 18),
                      TextField(
                        controller: _serverCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Dialer API Server URL',
                          hintText: 'http://192.168.1.5:3000',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_authMode == 0) ...[
                        TextField(
                          controller: _pairCodeCtrl,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 24, letterSpacing: 8, fontWeight: FontWeight.bold),
                          decoration: const InputDecoration(
                            labelText: '6-Digit Pairing Code',
                            hintText: '123456',
                            counterText: '',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Enter the 6-digit code displayed on your company website to link this phone.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                        ),
                      ] else ...[
                        TextField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'Email',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _passCtrl,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'Password',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _slugCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Company Slug (optional)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(_error!, style: const TextStyle(color: Colors.redAccent)),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _loading ? null : (_authMode == 0 ? _pairWithWebsite : _signIn),
                        child: _loading
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(_authMode == 0 ? 'Connect to Website' : 'Sign In & Connect'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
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

  const ControlHome({
    super.key,
    required this.api,
    required this.userLabel,
    required this.companyLabel,
  });

  @override
  State<ControlHome> createState() => _ControlHomeState();
}

class _ControlHomeState extends State<ControlHome> with WidgetsBindingObserver {
  final TestCall _testCall = TestCall();
  final SimCall _simCall = SimCall();
  bool _useSim = false;
  bool _autoAdvanceSim = true;
  bool _simSawOffhook = false;
  bool _simCallEnded = false;
  int _autoNextSeconds = 0;
  Timer? _autoNextTimer;
  String? _simPermNote;
  StreamSubscription<String>? _simStateSub;

  CallMethod get _calls => _useSim ? _simCall : _testCall;

  io.Socket? _socket;
  Timer? _heartbeatTimer;
  Timer? _callClock;

  int _tabIndex = 0;
  bool _socketConnected = false;
  bool _webConnected = false;
  String _provider = 'mock';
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
    }
  }

  void _cancelAutoNext() {
    _autoNextTimer?.cancel();
    _autoNextTimer = null;
    if (_autoNextSeconds != 0 && mounted) {
      setState(() => _autoNextSeconds = 0);
    }
  }

  void _startAutoNextCountdown() {
    _autoNextTimer?.cancel();
    if (!_autoAdvanceSim || _activeCall == null) return;
    setState(() => _autoNextSeconds = 4);
    _autoNextTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _activeCall == null) {
        t.cancel();
        return;
      }
      if (_autoNextSeconds <= 1) {
        t.cancel();
        _autoNextTimer = null;
        _reportMockOutcome('answered');
      } else {
        setState(() => _autoNextSeconds--);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoNextTimer?.cancel();
    _simStateSub?.cancel();
    _simCall.setKeepAlive(false);
    _heartbeatTimer?.cancel();
    _callClock?.cancel();
    _socket?.dispose();
    _notesCtrl.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  Future<void> _setCallingMode(bool enableSim) async {
    if (!enableSim) {
      _cancelAutoNext();
      _simStateSub?.cancel();
      _simStateSub = null;
      await _simCall.setKeepAlive(false);
      setState(() {
        _useSim = false;
        _simPermNote = null;
        _banner = 'Switched to Sandbox mode (no real calls)';
      });
      return;
    }

    try {
      final perms = await _simCall.requestPermissions();
      await _simCall.setKeepAlive(true);
      _simStateSub?.cancel();
      _simStateSub = _simCall.callStates.listen((state) {
        if (!mounted || !_useSim || _activeCall == null) return;
        if (state == 'offhook') {
          _cancelAutoNext();
          setState(() {
            _simSawOffhook = true;
            _simCallEnded = false;
            _banner = 'SIM call in progress (session kept alive)...';
          });
        } else if (state == 'idle' && _simSawOffhook) {
          _callClock?.cancel();
          setState(() {
            _simSawOffhook = false;
            _simCallEnded = true;
            _banner = _autoAdvanceSim
                ? 'SIM call ended — dialing next automatically...'
                : 'SIM call ended — confirm outcome to dial next';
          });
          _startAutoNextCountdown();
        }
      }, onError: (_) {});

      final direct = perms['callPhone'] == true;
      final hangupOk = perms['answerPhoneCalls'] == true;
      setState(() {
        _useSim = true;
        _simPermNote = direct
            ? (hangupOk
                ? 'SIM permissions + keep-alive active (auto-returns & dials next when call ends)'
                : 'Direct call + keep-alive active (hangup permission denied — end calls manually)')
            : 'CALL_PHONE denied — dialer screen will open instead of auto-dialing';
        _banner = 'Real SIM Mode active';
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('SIM mode unavailable: $e')),
        );
      }
    }
  }

  void _connectSocket() {
    final socket = io.io(
      widget.api.baseUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'token': widget.api.accessToken})
          .enableReconnection()
          .build(),
    );
    _socket = socket;

    socket.onConnect((_) {
      if (!mounted) return;
      setState(() {
        _socketConnected = true;
        _banner = 'Mobile session connected. Waiting for web dashboard...';
      });
      _heartbeatTimer?.cancel();
      _heartbeatTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (socket.connected) socket.emit('heartbeat');
      });
    });

    socket.on('connected', (data) {
      if (!mounted || data is! Map) return;
      _applySessions(data['sessions']);
      setState(() => _provider = data['provider']?.toString() ?? 'mock');
    });

    socket.on('session_status', (data) {
      if (!mounted) return;
      _applySessions(data);
    });

    socket.on('heartbeat_ack', (data) {
      if (!mounted || data is! Map) return;
      _applySessions(data['sessions']);
    });

    socket.onDisconnect((_) {
      _heartbeatTimer?.cancel();
      if (!mounted) return;
      setState(() {
        _socketConnected = false;
        _banner = 'Disconnected — backend will auto-stop & hang up active calls';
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
      String mode = 'sandbox';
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
        _banner = _useSim
            ? (mode == 'direct' ? 'Placing real SIM call...' : 'Opened dialer — tap Call on screen')
            : 'Simulated call active';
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
        _banner = _useSim && !ended
            ? 'Campaign stopped ($reason) — Android blocked auto-hangup; please end call manually'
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
            ? 'Both Web & Mobile ready. Start campaign from Web.'
            : 'Mobile connected. Open & connect Web dashboard to start.';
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

  void _reportMockOutcome(String outcome) {
    _cancelAutoNext();
    final call = _activeCall;
    if (call == null) return;
    _callClock?.cancel();
    _socket?.emit('call_ended', {
      'attemptId': call.attemptId,
      'contactId': call.contactId,
      'outcome': outcome,
    });
    setState(() {
      _activeCall = null;
      _wrapUpCall = _useSim && _autoAdvanceSim ? null : call;
      _notesCtrl.clear();
      _optOutChecked = false;
      _banner = _useSim && _autoAdvanceSim
          ? 'Saved: $outcome — dialing next number shortly...'
          : 'Saved outcome: $outcome';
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
          _banner = 'Disposition saved: $disposition';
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
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  String _formatDuration(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.companyLabel, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text('${widget.userLabel} • ${_provider.toUpperCase()}', style: const TextStyle(fontSize: 12)),
          ],
        ),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadCampaigns),
          IconButton(icon: const Icon(Icons.logout), onPressed: _logout),
        ],
      ),
      body: _tabIndex == 0 ? _buildLiveTab() : _buildCampaignsTab(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.sensors), label: 'Live Control'),
          NavigationDestination(icon: Icon(Icons.list_alt), label: 'Campaigns'),
        ],
      ),
    );
  }

  Widget _buildLiveTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(child: _SessionChip(label: 'Mobile App', connected: _socketConnected)),
            const SizedBox(width: 10),
            Expanded(child: _SessionChip(label: 'Web Dashboard', connected: _webConnected)),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.sim_card, size: 18),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('Calling Mode', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Sandbox')),
                        ButtonSegment(value: true, label: Text('Real SIM')),
                      ],
                      selected: {_useSim},
                      onSelectionChanged: (s) => _setCallingMode(s.first),
                    ),
                  ],
                ),
                if (_simPermNote != null) ...[
                  const SizedBox(height: 6),
                  Text(_simPermNote!, style: TextStyle(fontSize: 11, color: Colors.amberAccent.shade100)),
                ],
                if (_useSim)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Auto-dial next call when call ends', style: TextStyle(fontSize: 13)),
                    value: _autoAdvanceSim,
                    onChanged: (v) {
                      if (!v) _cancelAutoNext();
                      setState(() => _autoAdvanceSim = v);
                    },
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: Icon(
              _socketConnected && _webConnected ? Icons.verified_user : Icons.warning_amber_rounded,
              color: _socketConnected && _webConnected ? Colors.greenAccent : Colors.amberAccent,
            ),
            title: Text(_banner),
            subtitle: _lastStopReason != null ? Text('Last stop reason: $_lastStopReason') : null,
          ),
        ),
        const SizedBox(height: 16),
        if (_activeCall != null) _buildActiveCallCard(_activeCall!),
        if (_activeCall == null && _wrapUpCall != null) _buildWrapUpCard(_wrapUpCall!),
        if (_activeCall == null && _wrapUpCall == null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Icon(Icons.headset_mic_outlined, size: 48, color: Colors.blueGrey.shade300),
                  const SizedBox(height: 12),
                  const Text(
                    'No active call right now',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Keep this screen open. If this app or the connected website disconnects, running campaigns stop and hang up automatically.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey.shade400, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        if (_activeCampaignId != null && _activeCampaignStatus == 'running') ...[
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: _emergencyStop,
            icon: const Icon(Icons.call_end),
            label: const Text('Emergency Stop & Hard Hangup'),
          ),
        ],
      ],
    );
  }

  Widget _buildActiveCallCard(ActiveCall call) {
    return Card(
      color: const Color(0xFF172554),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Chip(
              label: Text(
                '${call.callCategory.toUpperCase()} • ${_useSim ? 'REAL SIM' : 'SANDBOX'}',
                style: const TextStyle(fontSize: 11),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              call.contactName ?? 'Customer',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(call.phone, style: const TextStyle(fontSize: 22, letterSpacing: 1)),
            const SizedBox(height: 8),
            Text(
              _formatDuration(_elapsedSeconds),
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w300),
            ),
            const SizedBox(height: 16),
            if (call.simulated) ...[
              Text(
                _useSim
                    ? (_autoNextSeconds > 0
                        ? 'Dialing next in ${_autoNextSeconds}s — tap below to override outcome:'
                        : (_simCallEnded
                            ? 'SIM call finished — confirm outcome to dial next:'
                            : 'Confirm outcome after the SIM call ends:'))
                    : 'Select simulated call outcome:',
                style: const TextStyle(fontSize: 12),
                textAlign: TextAlign.center,
              ),
              if (_autoNextSeconds > 0)
                TextButton(
                  onPressed: _cancelAutoNext,
                  child: const Text('Pause auto-next'),
                ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final o in ['answered', 'no_answer', 'busy', 'failed'])
                    FilledButton.tonal(
                      onPressed: () => _reportMockOutcome(o),
                      child: Text(o.replaceAll('_', ' ').toUpperCase()),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildWrapUpCard(ActiveCall call) {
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
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Wrap-Up: ${call.contactName ?? call.phoneMasked}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notesCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _optOutChecked,
              onChanged: (v) => setState(() => _optOutChecked = v ?? false),
              title: const Text('Add number to DND / Opt-out list'),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final d in dispositions)
                  ActionChip(
                    label: Text(d.replaceAll('_', ' ')),
                    onPressed: () => _saveDisposition(d),
                  ),
              ],
            ),
            TextButton(
              onPressed: () => setState(() => _wrapUpCall = null),
              child: const Text('Skip wrap-up'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCampaignsTab() {
    if (_loadingCampaigns && _campaigns.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_campaigns.isEmpty) {
      return const Center(child: Text('No campaigns yet. Create one from the web dashboard.'));
    }
    return RefreshIndicator(
      onRefresh: _loadCampaigns,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _campaigns.length,
        itemBuilder: (context, idx) {
          final c = _campaigns[idx] as Map<String, dynamic>;
          final total = (c['total_contacts'] as num?)?.toInt() ?? 0;
          final pending = (c['pending_count'] as num?)?.toInt() ?? 0;
          final done = (total - pending).clamp(0, total);
          final progress = total > 0 ? done / total : 0.0;
          final status = c['status']?.toString() ?? 'draft';
          final stopReason = c['stop_reason']?.toString();

          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          c['name']?.toString() ?? 'Campaign',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ),
                      Chip(label: Text(status.toUpperCase())),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Category: ${c['call_category']} • Total: $total • Answered: ${c['answered_count'] ?? 0} • Interrupted: ${c['interrupted_count'] ?? 0}',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                  ),
                  if (stopReason != null && stopReason.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text('Stop reason: $stopReason',
                        style: const TextStyle(fontSize: 12, color: Colors.amberAccent)),
                  ],
                  const SizedBox(height: 10),
                  LinearProgressIndicator(value: progress),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SessionChip extends StatelessWidget {
  final String label;
  final bool connected;

  const _SessionChip({required this.label, required this.connected});

  @override
  Widget build(BuildContext context) {
    final color = connected ? Colors.greenAccent : Colors.redAccent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$label: ${connected ? 'ON' : 'OFF'}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
