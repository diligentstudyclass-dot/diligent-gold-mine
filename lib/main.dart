import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

final FlutterLocalNotificationsPlugin notificationsPlugin = FlutterLocalNotificationsPlugin();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
  const initSettings = InitializationSettings(android: androidInit);
  await notificationsPlugin.initialize(initSettings);
  await notificationsPlugin
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
      ?.requestNotificationsPermission();
  runApp(const DiligentGoldMineApp());
}

class DiligentGoldMineApp extends StatelessWidget {
  const DiligentGoldMineApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DILIGENT GOLD MINE',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0A0A12),
        primaryColor: const Color(0xFFFFC107),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFFFC107),
          secondary: Color(0xFF8B5CF6),
          surface: Color(0xFF131320),
        ),
      ),
      home: const MainNavigationScreen(),
    );
  }
}

class TimelineEvent {
  final String title;
  final String time;
  final String pips;
  final bool isPositive;
  final bool isStopLoss;

  TimelineEvent({
    required this.title,
    required this.time,
    this.pips = '',
    this.isPositive = true,
    this.isStopLoss = false,
  });

  factory TimelineEvent.fromJson(Map<String, dynamic> json) {
    return TimelineEvent(
      title: json['title'] ?? '',
      time: json['time'] ?? '',
      pips: json['pips'] ?? '',
      isPositive: json['isPositive'] ?? true,
      isStopLoss: json['isStopLoss'] ?? false,
    );
  }
}

class GoldSignal {
  final String id;
  final String symbol;
  final String orderType;
  final String status;
  final String grade;
  final double entry;
  final double tp1;
  final double tp2;
  final double tp3;
  final double sl;
  final bool tp1Hit;
  final bool tp2Hit;
  final bool tp3Hit;
  final bool slHit;
  final bool beMoved;
  final double pips;
  final String createdAt;
  final String dateIso;
  final String aiSummary;
  final String structureTrend;
  final String macdNote;
  final String rsiNote;
  final String aiAnalysis;
  final List<TimelineEvent> timeline;

  GoldSignal({
    required this.id,
    required this.symbol,
    required this.orderType,
    required this.status,
    required this.grade,
    required this.entry,
    required this.tp1,
    required this.tp2,
    required this.tp3,
    required this.sl,
    required this.tp1Hit,
    required this.tp2Hit,
    required this.tp3Hit,
    required this.slHit,
    required this.beMoved,
    required this.pips,
    required this.createdAt,
    required this.dateIso,
    required this.aiSummary,
    required this.structureTrend,
    required this.macdNote,
    required this.rsiNote,
    required this.aiAnalysis,
    required this.timeline,
  });

  factory GoldSignal.fromJson(Map<String, dynamic> json) {
    var list = (json['timeline'] as List? ?? [])
        .map((i) => TimelineEvent.fromJson(i))
        .toList();
    return GoldSignal(
      id: json['id']?.toString() ?? '',
      symbol: json['symbol'] ?? 'XAUUSD',
      orderType: json['orderType'] ?? 'BUY STOP',
      status: json['status'] ?? 'Active',
      grade: json['grade'] ?? 'A+',
      entry: (json['entry'] ?? 0).toDouble(),
      tp1: (json['tp1'] ?? 0).toDouble(),
      tp2: (json['tp2'] ?? 0).toDouble(),
      tp3: (json['tp3'] ?? 0).toDouble(),
      sl: (json['sl'] ?? 0).toDouble(),
      tp1Hit: json['tp1Hit'] ?? false,
      tp2Hit: json['tp2Hit'] ?? false,
      tp3Hit: json['tp3Hit'] ?? false,
      slHit: json['slHit'] ?? false,
      beMoved: json['beMoved'] ?? false,
      pips: (json['pips'] ?? 0).toDouble(),
      createdAt: json['createdAt'] ?? '',
      dateIso: json['dateIso'] ?? '',
      aiSummary: json['aiSummary'] ?? '',
      structureTrend: json['structureTrend'] ?? 'M30 EMA100 trend intact',
      macdNote: json['macdNote'] ?? 'Momentum aligned',
      rsiNote: json['rsiNote'] ?? 'Healthy RSI zone',
      aiAnalysis: json['aiAnalysis'] ?? json['aiSummary'] ?? '',
      timeline: list,
    );
  }

  bool get isActive => status.toLowerCase() == 'active';

  double get netCalculatedPips {
    if (status == 'Completed' || tp3Hit) return pips;
    if (status == 'SL Hit' || slHit) return pips < 0 ? pips : -pips.abs();
    if (status == 'Exited') return pips;
    return 0.0;
  }

  String get relativeTime {
    final dt = DateTime.tryParse(dateIso);
    if (dt == null) return createdAt;
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;
  List<GoldSignal> _signals = [];
  bool _isLoading = true;
  bool _hasError = false;
  DateTime? _lastSync;
  Timer? _pollTimer;
  final Map<String, String> _knownStates = {};
  bool _initialLoadDone = false;

  static const String _signalsUrl =
      'https://raw.githubusercontent.com/diligentstudyclass-dot/diligent-gold-mine/main/signals.json';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _fetchSignals();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _fetchSignals(silent: true),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _fetchSignals(silent: true);
    }
  }

  Future<void> _showNotification(String title, String body) async {
    const androidDetails = AndroidNotificationDetails(
      'gold_signals_channel',
      'XAUUSD Gold Signals',
      channelDescription: 'Real-time XAUUSD trade alerts',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
    );
    await notificationsPlugin.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      const NotificationDetails(android: androidDetails),
    );
  }

  Future<void> _fetchSignals({bool silent = false}) async {
    if (!silent) setState(() => _isLoading = true);
    try {
      final uri = Uri.parse('$_signalsUrl?t=${DateTime.now().millisecondsSinceEpoch}');
      final response = await http.get(
        uri,
        headers: {'Cache-Control': 'no-cache', 'Pragma': 'no-cache'},
      ).timeout(const Duration(seconds: 12));

      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        final List rawList = decoded is List ? decoded : (decoded['signals'] ?? []);
        final fetched = rawList.map((e) => GoldSignal.fromJson(e)).toList();

        if (_initialLoadDone) {
          for (final sig in fetched) {
            final stateKey = '${sig.status}_${sig.tp1Hit}_${sig.tp2Hit}_${sig.tp3Hit}';
            final prev = _knownStates[sig.id];
            if (prev == null) {
              _showNotification(
                'New Gold Signal #${sig.id} (${sig.grade})',
                '${sig.orderType} XAUUSD @ ${sig.entry.toStringAsFixed(2)} | TP1: ${sig.tp1.toStringAsFixed(2)} | SL: ${sig.sl.toStringAsFixed(2)}',
              );
            } else if (prev != stateKey) {
              _showNotification(
                'Signal #${sig.id} Update: ${sig.status}',
                '${sig.orderType} XAUUSD • ${sig.timeline.isNotEmpty ? sig.timeline.last.title : sig.status}',
              );
            }
            _knownStates[sig.id] = stateKey;
          }
        } else {
          for (final sig in fetched) {
            _knownStates[sig.id] = '${sig.status}_${sig.tp1Hit}_${sig.tp2Hit}_${sig.tp3Hit}';
          }
          _initialLoadDone = true;
        }

        if (mounted) {
          setState(() {
            _signals = fetched;
            _isLoading = false;
            _hasError = false;
            _lastSync = DateTime.now();
          });
        }
      } else if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = _signals.isEmpty;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = _signals.isEmpty;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          HomeScreen(
            signals: _signals,
            isLoading: _isLoading,
            hasError: _hasError,
            lastSync: _lastSync,
            onRefresh: () => _fetchSignals(),
            onTestAlert: () => _showNotification(
              'DILIGENT GOLD MINE Alert Active',
              'Real-time 15s auto-sync & push notifications are running.',
            ),
          ),
          HistoryScreen(
            signals: _signals.where((s) => !s.isActive).toList(),
            onRefresh: () => _fetchSignals(),
          ),
          const GoldMineAboutScreen(),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Color(0xFF1F1F30), width: 1)),
        ),
        child: BottomNavigationBar(
          currentIndex: _selectedIndex,
          onTap: (idx) => setState(() => _selectedIndex = idx),
          backgroundColor: const Color(0xFF0E0E18),
          selectedItemColor: const Color(0xFFFFC107),
          unselectedItemColor: Colors.grey,
          items: const [
            BottomNavigationBarItem(icon: Icon(Icons.bolt), label: 'Home'),
            BottomNavigationBarItem(icon: Icon(Icons.history), label: 'History'),
            BottomNavigationBarItem(icon: Icon(Icons.diamond), label: 'Gold Mine'),
          ],
        ),
      ),
    );
  }
}

class HomeScreen extends StatelessWidget {
  final List<GoldSignal> signals;
  final bool isLoading;
  final bool hasError;
  final DateTime? lastSync;
  final Future<void> Function() onRefresh;
  final VoidCallback onTestAlert;

  const HomeScreen({
    super.key,
    required this.signals,
    required this.isLoading,
    required this.hasError,
    required this.lastSync,
    required this.onRefresh,
    required this.onTestAlert,
  });

  bool _isToday(String dateIso) {
    final dt = DateTime.tryParse(dateIso);
    if (dt == null) return true;
    final now = DateTime.now();
    return dt.year == now.year && dt.month == now.month && dt.day == now.day;
  }

  @override
  Widget build(BuildContext context) {
    final activeSignals = signals.where((s) => s.isActive).toList();
    final todayClosed = signals.where((s) => !s.isActive && _isToday(s.dateIso)).toList();

    double todayPips = 0;
    int wins = 0;
    int losses = 0;
    for (final s in todayClosed) {
      final p = s.netCalculatedPips;
      todayPips += p;
      if (s.status == 'Completed' || (s.status == 'Exited' && p > 0)) wins++;
      if (s.status == 'SL Hit' || (s.status == 'Exited' && p < 0)) losses++;
    }
    final totalDecided = wins + losses;
    final winRate = totalDecided > 0 ? ((wins / totalDecided) * 100).round() : 0;
    final pipsPositive = todayPips >= 0;

    return SafeArea(
      child: RefreshIndicator(
        color: const Color(0xFFFFC107),
        onRefresh: onRefresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFC107).withOpacity(0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.diamond, color: Color(0xFFFFC107), size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'DILIGENT GOLD MINE',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 0.6),
                      ),
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: Color(0xFF10B981),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            lastSync != null
                                ? 'Live 15s Auto-Sync • ${TimeOfDay.fromDateTime(lastSync!).format(context)}'
                                : 'Connecting live feed...',
                            style: const TextStyle(color: Color(0xFF10B981), fontSize: 11),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onRefresh,
                  icon: const Icon(Icons.sync, color: Colors.white70, size: 20),
                  tooltip: 'Refresh Now',
                ),
                IconButton(
                  onPressed: onTestAlert,
                  icon: const Icon(Icons.notifications_active, color: Color(0xFFFFC107), size: 20),
                  tooltip: 'Test Alert',
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF1E1B38), Color(0xFF141422)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF2D2A4A)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Today's Gold Performance",
                    style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Win Rate', style: TextStyle(color: Colors.grey, fontSize: 12)),
                            const SizedBox(height: 4),
                            Text(
                              '$winRate%',
                              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Total Pips (TP3/SL/Exit)', style: TextStyle(color: Colors.grey, fontSize: 12)),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(
                                  pipsPositive ? Icons.trending_up : Icons.trending_down,
                                  color: pipsPositive ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                                  size: 20,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${todayPips >= 0 ? '+' : ''}${todayPips.toStringAsFixed(1)}',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                    color: pipsPositive ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Active Signals',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withOpacity(0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${activeSignals.length} live',
                    style: const TextStyle(color: Color(0xFF10B981), fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (isLoading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator(color: Color(0xFFFFC107))),
              )
            else if (hasError)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    'Check your internet connection and pull to refresh.',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              )
            else if (activeSignals.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFF131320),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Center(
                  child: Text(
                    'Scanning XAUUSD M30/M15/M1 for next high-probability setup...',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              )
            else
              ...activeSignals.map((sig) => SignalCard(signal: sig)),
          ],
        ),
      ),
    );
  }
}

class SignalCard extends StatelessWidget {
  final GoldSignal signal;
  final bool showHistoryStatus;

  const SignalCard({super.key, required this.signal, this.showHistoryStatus = false});

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
      case 'closed':
        return const Color(0xFF10B981);
      case 'sl hit':
        return const Color(0xFFEF4444);
      case 'exited':
        return const Color(0xFFF59E0B);
      case 'cancelled':
        return Colors.grey;
      default:
        return const Color(0xFF8B5CF6);
    }
  }

  Widget _buildStars(String grade) {
    int fullStars = grade == 'A+' ? 5 : (grade == 'A' ? 4 : 3);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(
        5,
        (i) => Icon(
          i < fullStars ? Icons.star : Icons.star_border,
          size: 11,
          color: const Color(0xFFFFC107),
        ),
      ),
    );
  }

  void _copy(BuildContext context, String label, double val) {
    Clipboard.setData(ClipboardData(text: val.toStringAsFixed(2)));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label (${val.toStringAsFixed(2)}) copied'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isBuy = signal.orderType.toUpperCase().contains('BUY');
    final sColor = _statusColor(signal.status);

    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => SignalDetailScreen(signal: signal)),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF131320),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF222236)),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFC107).withOpacity(0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.monetization_on, color: Color(0xFFFFC107), size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            signal.symbol,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: (isBuy ? const Color(0xFF10B981) : const Color(0xFFEF4444)).withOpacity(0.18),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              signal.orderType,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: isBuy ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${signal.relativeTime} • ${signal.createdAt}',
                        style: const TextStyle(color: Colors.grey, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                if (showHistoryStatus)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          border: Border.all(color: sColor),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          signal.status,
                          style: TextStyle(color: sColor, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ),
                      if (signal.status == 'Completed' || signal.status == 'SL Hit' || signal.status == 'Exited')
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '${signal.netCalculatedPips >= 0 ? '+' : ''}${signal.netCalculatedPips.toStringAsFixed(1)} Pips',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: signal.netCalculatedPips >= 0 ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                            ),
                          ),
                        ),
                    ],
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        signal.grade,
                        style: const TextStyle(
                          color: Color(0xFFFFC107),
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      _buildStars(signal.grade),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _levelTile(context, 'Entry', signal.entry, false),
                const SizedBox(width: 8),
                _levelTile(context, 'TP1', signal.tp1, signal.tp1Hit),
                const SizedBox(width: 8),
                _levelTile(context, signal.beMoved ? 'SL (BE)' : 'SL', signal.sl, false, isSl: true),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _levelTile(BuildContext context, String label, double value, bool hit, {bool isSl = false}) {
    return Expanded(
      child: GestureDetector(
        onTap: () => _copy(context, label, value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFF1B1B2C),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(label, style: const TextStyle(color: Colors.grey, fontSize: 10)),
                      if (hit) ...[
                        const SizedBox(width: 3),
                        const Icon(Icons.check_circle, color: Color(0xFF10B981), size: 11),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value.toStringAsFixed(2),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: isSl ? const Color(0xFFEF4444) : Colors.white,
                    ),
                  ),
                ],
              ),
              const Icon(Icons.copy, size: 12, color: Colors.white38),
            ],
          ),
        ),
      ),
    );
  }
}

class HistoryScreen extends StatefulWidget {
  final List<GoldSignal> signals;
  final Future<void> Function() onRefresh;

  const HistoryScreen({super.key, required this.signals, required this.onRefresh});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  static const List<String> _allStatuses = [
    'Completed',
    'Closed',
    'Exited',
    'SL Hit',
    'Cancelled',
  ];

  Set<String> _selectedStatuses = Set<String>.from(_allStatuses);
  String _timeRangeMode = 'All Time';
  DateTimeRange? _customRange;

  @override
  void initState() {
    super.initState();
    _loadSavedFilters();
  }

  Future<void> _loadSavedFilters() async {
    final prefs = await SharedPreferences.getInstance();
    final savedMode = prefs.getString('history_time_mode') ?? 'All Time';
    final startStr = prefs.getString('history_custom_start');
    final endStr = prefs.getString('history_custom_end');
    final savedStatuses = prefs.getStringList('history_custom_statuses');

    DateTimeRange? loadedRange;
    if (startStr != null && endStr != null) {
      final s = DateTime.tryParse(startStr);
      final e = DateTime.tryParse(endStr);
      if (s != null && e != null) {
        loadedRange = DateTimeRange(start: s, end: e);
      }
    }

    if (mounted) {
      setState(() {
        _timeRangeMode = savedMode;
        _customRange = loadedRange;
        if (savedStatuses != null && savedStatuses.isNotEmpty) {
          _selectedStatuses = savedStatuses.toSet();
        }
      });
    }
  }

  Future<void> _saveFilters() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('history_time_mode', _timeRangeMode);
    await prefs.setStringList('history_custom_statuses', _selectedStatuses.toList());
    if (_customRange != null) {
      await prefs.setString('history_custom_start', _customRange!.start.toIso8601String());
      await prefs.setString('history_custom_end', _customRange!.end.toIso8601String());
    } else {
      await prefs.remove('history_custom_start');
      await prefs.remove('history_custom_end');
    }
  }

  bool _matchesDate(String dateIso) {
    if (_timeRangeMode == 'All Time') return true;
    final dt = DateTime.tryParse(dateIso);
    if (dt == null) return true;
    final now = DateTime.now();
    if (_timeRangeMode == 'Last 7 Days') {
      return dt.isAfter(now.subtract(const Duration(days: 7)));
    }
    if (_timeRangeMode == 'Last 30 Days') {
      return dt.isAfter(now.subtract(const Duration(days: 30)));
    }
    if (_timeRangeMode == 'Custom' && _customRange != null) {
      final start = DateTime(_customRange!.start.year, _customRange!.start.month, _customRange!.start.day);
      final end = DateTime(_customRange!.end.year, _customRange!.end.month, _customRange!.end.day, 23, 59, 59);
      return !dt.isBefore(start) && !dt.isAfter(end);
    }
    return true;
  }

  Future<void> _pickCalendarRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year + 1),
      initialDateRange: _customRange ??
          DateTimeRange(start: now.subtract(const Duration(days: 7)), end: now),
      builder: (context, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFFFFC107),
              onPrimary: Colors.black,
              surface: Color(0xFF131320),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _timeRangeMode = 'Custom';
        _customRange = picked;
      });
      await _saveFilters();
    }
  }

  void _openFilterSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF131320),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Custom History Filters', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                      TextButton(
                        onPressed: () async {
                          setState(() {
                            _selectedStatuses = Set<String>.from(_allStatuses);
                            _timeRangeMode = 'All Time';
                            _customRange = null;
                          });
                          await _saveFilters();
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        child: const Text('Reset All', style: TextStyle(color: Color(0xFFFFC107))),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text('Custom Signal Status (Multi-Select)', style: TextStyle(color: Colors.grey, fontSize: 12)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _allStatuses.map((st) {
                      final selected = _selectedStatuses.contains(st);
                      return FilterChip(
                        label: Text(st),
                        selected: selected,
                        selectedColor: const Color(0xFF8B5CF6),
                        checkmarkColor: Colors.white,
                        onSelected: (val) async {
                          setModalState(() {
                            if (val) {
                              _selectedStatuses.add(st);
                            } else if (_selectedStatuses.length > 1) {
                              _selectedStatuses.remove(st);
                            }
                          });
                          setState(() {});
                          await _saveFilters();
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  const Text('Time Range', style: TextStyle(color: Colors.grey, fontSize: 12)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: ['Custom', 'Last 7 Days', 'Last 30 Days', 'All Time'].map((mode) {
                      final active = _timeRangeMode == mode;
                      return ChoiceChip(
                        label: Text(mode),
                        selected: active,
                        selectedColor: const Color(0xFFFFC107),
                        labelStyle: TextStyle(color: active ? Colors.black : Colors.white),
                        onSelected: (_) async {
                          if (mode == 'Custom') {
                            Navigator.pop(ctx);
                            await _pickCalendarRange();
                          } else {
                            setModalState(() => _timeRangeMode = mode);
                            setState(() => _timeRangeMode = mode);
                            await _saveFilters();
                          }
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = widget.signals.where((s) {
      final statusMatch = _selectedStatuses.any((st) => st.toLowerCase() == s.status.toLowerCase());
      return statusMatch && _matchesDate(s.dateIso);
    }).toList();

    double totalPips = 0;
    for (final s in filtered) {
      totalPips += s.netCalculatedPips;
    }
    final isPos = totalPips >= 0;

    return SafeArea(
      child: RefreshIndicator(
        color: const Color(0xFFFFC107),
        onRefresh: widget.onRefresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Trade History', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                ),
                IconButton(
                  onPressed: _pickCalendarRange,
                  icon: const Icon(Icons.calendar_month, color: Color(0xFFFFC107)),
                  tooltip: 'Custom Date Range',
                ),
                IconButton(
                  onPressed: _openFilterSheet,
                  icon: const Icon(Icons.tune, color: Color(0xFF8B5CF6)),
                  tooltip: 'Custom Status & Filters',
                ),
              ],
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _allStatuses.map((st) {
                  final selected = _selectedStatuses.contains(st);
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text(st, style: const TextStyle(fontSize: 11)),
                      selected: selected,
                      selectedColor: const Color(0xFF8B5CF6),
                      checkmarkColor: Colors.white,
                      onSelected: (val) async {
                        setState(() {
                          if (val) {
                            _selectedStatuses.add(st);
                          } else if (_selectedStatuses.length > 1) {
                            _selectedStatuses.remove(st);
                          }
                        });
                        await _saveFilters();
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
            if (_timeRangeMode == 'Custom' && _customRange != null)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFC107).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Range: ${_customRange!.start.toString().split(' ')[0]} -> ${_customRange!.end.toString().split(' ')[0]}',
                      style: const TextStyle(color: Color(0xFFFFC107), fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    GestureDetector(
                      onTap: () async {
                        setState(() {
                          _timeRangeMode = 'All Time';
                          _customRange = null;
                        });
                        await _saveFilters();
                      },
                      child: const Text('Clear', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF131320),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF222236)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Filtered Trades: ${filtered.length}', style: const TextStyle(color: Colors.white70)),
                  Text(
                    'Net Pips: ${totalPips >= 0 ? '+' : ''}${totalPips.toStringAsFixed(1)}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: isPos ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(
                  child: Text('No history trades match your selected custom filters.', style: TextStyle(color: Colors.grey)),
                ),
              )
            else
              ...filtered.map((s) => SignalCard(signal: s, showHistoryStatus: true)),
          ],
        ),
      ),
    );
  }
}

class SignalDetailScreen extends StatelessWidget {
  final GoldSignal signal;

  const SignalDetailScreen({super.key, required this.signal});

  Future<void> _launchTerminal(String scheme, String fallbackUrl) async {
    final uri = Uri.parse(scheme);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      await launchUrl(Uri.parse(fallbackUrl), mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final netPips = signal.netCalculatedPips;
    final isPos = netPips >= 0;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0A12),
        elevation: 0,
        centerTitle: true,
        title: const Text('Signal Details', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.share, size: 20),
            onPressed: () {
              final text =
                  'DILIGENT GOLD MINE #${signal.id}\n${signal.symbol} ${signal.orderType}\nEntry: ${signal.entry}\nTP1: ${signal.tp1} | TP2: ${signal.tp2} | TP3: ${signal.tp3}\nSL: ${signal.sl}';
              Clipboard.setData(ClipboardData(text: text));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Signal details copied to clipboard')),
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF131320),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF222236)),
            ),
            child: Row(
              children: [
                const Icon(Icons.monetization_on, color: Color(0xFFFFC107), size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${signal.symbol} • ${signal.orderType}',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(signal.createdAt, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0xFF8B5CF6)),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(signal.status, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFF131320),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF222236)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Total Pips', style: TextStyle(color: Colors.white70, fontSize: 14)),
                Text(
                  '${netPips >= 0 ? '+' : ''}${netPips.toStringAsFixed(1)}',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: isPos ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.55,
            children: [
              _gridBox(context, 'Entry', signal.entry.toStringAsFixed(2), false),
              _gridBox(context, 'TP1', signal.tp1.toStringAsFixed(2), signal.tp1Hit),
              _gridBox(context, 'TP2', signal.tp2.toStringAsFixed(2), signal.tp2Hit),
              _gridBox(context, 'TP3', signal.tp3.toStringAsFixed(2), signal.tp3Hit),
              _gridBox(context, signal.beMoved ? 'SL (BE)' : 'SL', signal.sl.toStringAsFixed(2), false),
              _gridBox(context, 'Status', signal.status, signal.status == 'Completed', copyable: false),
            ],
          ),
          const SizedBox(height: 16),
          const Text('Trade Timeline', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF131320),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: signal.timeline.map((ev) {
                final c = ev.isStopLoss
                    ? const Color(0xFFEF4444)
                    : (ev.isPositive ? const Color(0xFF10B981) : const Color(0xFFF59E0B));
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      Icon(ev.isStopLoss ? Icons.cancel : Icons.check_circle, color: c, size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(ev.title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                            Text(ev.time, style: const TextStyle(color: Colors.grey, fontSize: 11)),
                          ],
                        ),
                      ),
                      if (ev.pips.isNotEmpty)
                        Text(ev.pips, style: TextStyle(color: c, fontWeight: FontWeight.bold, fontSize: 12)),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Why AI Likes This Trade', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Row(
            children: [
              _aiFactorCard('Structure & Trend', signal.structureTrend),
              const SizedBox(width: 8),
              _aiFactorCard('MACD', signal.macdNote),
              const SizedBox(width: 8),
              _aiFactorCard('RSI', signal.rsiNote),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF231D42), Color(0xFF151525)]),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF3A2F6B)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('AI Analysis', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF8B5CF6),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text('AI', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(signal.aiAnalysis, style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.4)),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFC107),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => _launchTerminal(
                    'metatrader4://',
                    'https://play.google.com/store/apps/details?id=net.metaquotes.metatrader4',
                  ),
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text('Open MT4', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF8B5CF6),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => _launchTerminal(
                    'metatrader5://',
                    'https://play.google.com/store/apps/details?id=net.metaquotes.metatrader5',
                  ),
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text('Open MT5', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _gridBox(BuildContext context, String title, String val, bool hit, {bool copyable = true}) {
    return GestureDetector(
      onTap: copyable
          ? () {
              Clipboard.setData(ClipboardData(text: val));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('$title ($val) copied'), duration: const Duration(seconds: 1)),
              );
            }
          : null,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF131320),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF222236)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(title, style: const TextStyle(color: Colors.grey, fontSize: 11)),
                if (hit)
                  const Icon(Icons.check_circle, color: Color(0xFF10B981), size: 13)
                else if (copyable)
                  const Icon(Icons.copy, color: Colors.white38, size: 12),
              ],
            ),
            const SizedBox(height: 4),
            Text(val, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          ],
        ),
      ),
    );
  }

  Widget _aiFactorCard(String title, String body) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF131320),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF222236)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(color: Color(0xFFFFC107), fontSize: 11, fontWeight: FontWeight.bold)),
            const SizedBox(height: 5),
            Text(body, style: const TextStyle(color: Colors.white70, fontSize: 11), maxLines: 3, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }
}

class GoldMineAboutScreen extends StatelessWidget {
  const GoldMineAboutScreen({super.key});

  Future<void> _openUrl(String url) async {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Gold Mine Creator', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF231D42), Color(0xFF131320)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFFFC107).withOpacity(0.4)),
            ),
            child: Column(
              children: [
                const CircleAvatar(
                  radius: 36,
                  backgroundColor: Color(0xFFFFC107),
                  child: Icon(Icons.person, size: 40, color: Colors.black),
                ),
                const SizedBox(height: 14),
                const Text(
                  'JOHNSON OLUMIDE BOLAJI',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFFFFC107)),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Professional Computer Scientist & Mathematician',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 20),
                _contactTile(
                  icon: Icons.play_circle_fill,
                  color: const Color(0xFFEF4444),
                  title: 'YouTube Channel',
                  subtitle: 'LEARNING REPUBLIC',
                  onTap: () => _openUrl('https://www.youtube.com/results?search_query=LEARNING+REPUBLIC'),
                ),
                const SizedBox(height: 10),
                _contactTile(
                  icon: Icons.phone,
                  color: const Color(0xFF8B5CF6),
                  title: 'Phone Call',
                  subtitle: '+2347077867765',
                  onTap: () => _openUrl('tel:+2347077867765'),
                ),
                const SizedBox(height: 10),
                _contactTile(
                  icon: Icons.chat,
                  color: const Color(0xFF10B981),
                  title: 'WhatsApp',
                  subtitle: '+2347036129302',
                  onTap: () => _openUrl('https://wa.me/2347036129302'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _contactTile({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF131320),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF26263A)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 26),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(color: Colors.grey, fontSize: 11)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.white54),
          ],
        ),
      ),
    );
  }
}
