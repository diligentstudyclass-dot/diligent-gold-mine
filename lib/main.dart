import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

double _parseDouble(dynamic val) {
  if (val == null) return 0.0;
  if (val is num) return val.toDouble();
  final cleaned = val
      .toString()
      .replaceAll('+', '')
      .replaceAll(',', '')
      .replaceAll('Pips', '')
      .trim();
  return double.tryParse(cleaned) ?? 0.0;
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const AndroidInitializationSettings initAndroid =
      AndroidInitializationSettings('@mipmap/ic_launcher');
  const InitializationSettings initSettings =
      InitializationSettings(android: initAndroid);
  await flutterLocalNotificationsPlugin.initialize(initSettings);
  final androidPlugin = flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
  await androidPlugin?.requestNotificationsPermission();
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
        scaffoldBackgroundColor: const Color(0xFF0A0B0F),
        primaryColor: const Color(0xFFF5B727),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFF5B727),
          secondary: Color(0xFF6348F4),
          surface: Color(0xFF13151E),
        ),
      ),
      home: const MainNavigationScreen(),
    );
  }
}

class TimelineEvent {
  final String title;
  final String timestamp;
  final String pips;
  final bool isSuccess;
  final bool isLoss;

  TimelineEvent({
    required this.title,
    required this.timestamp,
    required this.pips,
    this.isSuccess = true,
    this.isLoss = false,
  });

  factory TimelineEvent.fromJson(Map<String, dynamic> json) {
    final title = (json['title'] ?? json['event'] ?? '').toString();
    final pips = (json['pips'] ?? '').toString();
    final lower = '$title $pips'.toLowerCase();
    final isLoss = json['isLoss'] ??
        (lower.contains('sl hit') ||
            lower.contains('cancelled') ||
            pips.trim().startsWith('-'));
    return TimelineEvent(
      title: title,
      timestamp: (json['timestamp'] ?? json['time'] ?? '').toString(),
      pips: pips,
      isSuccess: json['isSuccess'] ?? !isLoss,
      isLoss: isLoss,
    );
  }
}

class GoldSignal {
  final String id;
  final String pair;
  final String orderType;
  final String status;
  final String grade;
  final double entry;
  final double tp1;
  final double tp2;
  final double tp3;
  final double sl;
  final bool slAtBe;
  final double totalPips;
  final String createdAt;
  final DateTime createdDate;
  final String session;
  final String aiSummary;
  final String structureTrend;
  final String macdText;
  final String rsiText;
  final String aiAnalysis;
  final List<TimelineEvent> timeline;

  GoldSignal({
    required this.id,
    required this.pair,
    required this.orderType,
    required this.status,
    required this.grade,
    required this.entry,
    required this.tp1,
    required this.tp2,
    required this.tp3,
    required this.sl,
    required this.slAtBe,
    required this.totalPips,
    required this.createdAt,
    required this.createdDate,
    required this.session,
    required this.aiSummary,
    required this.structureTrend,
    required this.macdText,
    required this.rsiText,
    required this.aiAnalysis,
    required this.timeline,
  });

  factory GoldSignal.fromJson(Map<String, dynamic> json) {
    final createdAtStr =
        (json['createdAt'] ?? json['created_at'] ?? '').toString();
    DateTime parsedDate = DateTime.now();
    final isoRaw =
        (json['isoDate'] ?? json['created_at_iso'] ?? json['timestamp'])
            ?.toString();

    if (isoRaw != null && isoRaw.isNotEmpty) {
      final dt = DateTime.tryParse(isoRaw);
      if (dt != null) parsedDate = dt.toLocal();
    } else if (createdAtStr.isNotEmpty) {
      const months = [
        'jan', 'feb', 'mar', 'apr', 'may', 'jun',
        'jul', 'aug', 'sep', 'oct', 'nov', 'dec'
      ];
      final m = RegExp(
        r'^([A-Za-z]{3})\s+(\d{1,2})(?:,\s*(\d{1,2}):(\d{2})\s*(AM|PM)?)?',
        caseSensitive: false,
      ).firstMatch(createdAtStr.trim());
      if (m != null) {
        final mIdx = months.indexOf(m.group(1)!.toLowerCase());
        final day = int.tryParse(m.group(2)!) ?? 1;
        int hour = int.tryParse(m.group(3) ?? '0') ?? 0;
        final minute = int.tryParse(m.group(4) ?? '0') ?? 0;
        final ampm = (m.group(5) ?? '').toUpperCase();
        if (ampm == 'PM' && hour < 12) hour += 12;
        if (ampm == 'AM' && hour == 12) hour = 0;
        if (mIdx != -1) {
          parsedDate = DateTime(
            DateTime.now().year,
            mIdx + 1,
            day,
            hour,
            minute,
          );
        }
      }
    }

    final rawTimeline = (json['timeline'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map((e) => TimelineEvent.fromJson(e))
        .toList();

    final entryVal = _parseDouble(json['entry']);
    final slVal = _parseDouble(json['sl']);
    final tp1Hit = json['tp1_hit'] == true;
    final slAtBeVal =
        json['slAtBe'] == true || (tp1Hit && (slVal - entryVal).abs() < 0.01);

    final rawId = (json['id'] ?? json['ticket'] ?? '')
        .toString()
        .replaceAll('#', '')
        .trim();

    final summary =
        (json['aiSummary'] ?? json['ai_summary'] ?? '').toString();
    final pricePlan = (json['price_plan'] ?? '').toString();
    final volatility = (json['volatility'] ?? '').toString();
    final combinedAnalysis = (json['aiAnalysis'] ?? '').toString().isNotEmpty
        ? json['aiAnalysis'].toString()
        : [summary, pricePlan, volatility]
            .where((s) => s.isNotEmpty)
            .join('\n\n');

    return GoldSignal(
      id: rawId,
      pair: (json['pair'] ?? json['symbol'] ?? 'XAUUSD').toString(),
      orderType:
          (json['orderType'] ?? json['order_type'] ?? 'BUY STOP').toString(),
      status: (json['status'] ?? 'Active').toString(),
      grade: (json['grade'] ?? 'A+').toString(),
      entry: entryVal,
      tp1: _parseDouble(json['tp1']),
      tp2: _parseDouble(json['tp2']),
      tp3: _parseDouble(json['tp3']),
      sl: slVal,
      slAtBe: slAtBeVal,
      totalPips: _parseDouble(json['totalPips'] ?? json['total_pips']),
      createdAt: createdAtStr,
      createdDate: parsedDate,
      session: (json['session'] ?? json['timeframe'] ?? 'M30').toString(),
      aiSummary: summary,
      structureTrend: (json['structureTrend'] ??
              json['structure_trend'] ??
              'M30 EMA100 aligned')
          .toString(),
      macdText:
          (json['macdText'] ?? json['macd'] ?? 'Momentum confirmed').toString(),
      rsiText:
          (json['rsiText'] ?? json['rsi'] ?? 'RSI within zone').toString(),
      aiAnalysis: combinedAnalysis,
      timeline: rawTimeline,
    );
  }
}

String formatTo12Hour(String raw) {
  if (raw.isEmpty) return raw;
  if (raw.toUpperCase().contains('AM') || raw.toUpperCase().contains('PM')) {
    return raw;
  }
  final regex = RegExp(r'(\b\d{1,2}):(\d{2})(?::\d{2})?');
  return raw.replaceAllMapped(regex, (m) {
    int h = int.tryParse(m.group(1) ?? '0') ?? 0;
    final min = m.group(2) ?? '00';
    final period = h >= 12 ? 'PM' : 'AM';
    int h12 = h % 12;
    if (h12 == 0) h12 = 12;
    final hStr = h12.toString().padLeft(2, '0');
    return '$hStr:$min $period';
  });
}

String relativeTimeLabel(DateTime dt, String fallback) {
  final diff = DateTime.now().difference(dt);
  if (diff.inSeconds < 0 || diff.inDays > 7) return formatTo12Hour(fallback);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  return '${diff.inDays}d ago';
}

Color statusColor(String status) {
  switch (status) {
    case 'Running':
      return const Color(0xFF38BDF8);
    case 'Active':
    case 'Pending':
      return const Color(0xFF10B981);
    case 'Completed':
      return const Color(0xFF10B981);
    case 'Closed':
      return const Color(0xFF3B82F6);
    case 'Exited':
      return const Color(0xFFF59E0B);
    case 'SL Hit':
      return const Color(0xFFEF4444);
    case 'Cancelled':
      return const Color(0xFF9CA3AF);
    default:
      return const Color(0xFFF5B727);
  }
}

bool isLiveSignalStatus(String status) {
  return status == 'Active' || status == 'Running' || status == 'Pending';
}

/// Net Pips includes Completed (TP3), Closed (TP1/TP2 Secured), SL Hit, and Exited trades
double computeNetPips(List<GoldSignal> list) {
  double total = 0.0;
  for (final s in list) {
    if (s.status == 'Completed' ||
        s.status == 'Closed' ||
        s.status == 'SL Hit' ||
        s.status == 'Exited') {
      total += s.totalPips;
    }
  }
  return total;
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
  bool _isConnected = false;
  String _lastSyncText = 'Connecting live feed...';
  String _errorDetail = '';
  Timer? _pollTimer;
  final Set<String> _notifiedEvents = {};
  bool _initialLoadDone = false;

  static const List<String> _feedUrls = [
    'https://raw.githubusercontent.com/diligentstudyclass-dot/diligent-gold-mine/main/signals.json',
    'https://cdn.jsdelivr.net/gh/diligentstudyclass-dot/diligent-gold-mine@main/signals.json',
  ];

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

  Future<void> _showPushAlert(String title, String body) async {
    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'gold_signals_channel',
      'XAUUSD Gold Signals',
      channelDescription: 'Real-time alerts for DILIGENT GOLD MINE',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
    );
    const NotificationDetails details =
        NotificationDetails(android: androidDetails);
    await flutterLocalNotificationsPlugin.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      details,
    );
  }

  Future<void> _fetchSignals({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _isLoading = true;
        _lastSyncText = 'Syncing live XAUUSD feed...';
      });
    }

    final ts = DateTime.now().millisecondsSinceEpoch;
    for (final baseUrl in _feedUrls) {
      try {
        final uri = Uri.parse('$baseUrl?t=$ts');
        final response = await http.get(
          uri,
          headers: {
            'Accept': 'application/json',
            'Cache-Control': 'no-cache, no-store, must-revalidate',
            'Pragma': 'no-cache',
          },
        ).timeout(const Duration(seconds: 12));

        if (response.statusCode == 200 && response.body.trim().isNotEmpty) {
          final decoded = json.decode(response.body);
          final List<dynamic> list = decoded is List
              ? decoded
              : (decoded['signals'] as List<dynamic>? ?? []);
          final parsed = list
              .whereType<Map<String, dynamic>>()
              .map((item) => GoldSignal.fromJson(item))
              .toList();

          for (final sig in parsed) {
            final key = '${sig.id}_${sig.status}_${sig.slAtBe}';
            if (!_notifiedEvents.contains(key)) {
              _notifiedEvents.add(key);
              if (_initialLoadDone) {
                _showPushAlert(
                  'XAUUSD ${sig.orderType} (${sig.status})',
                  'Entry: ${sig.entry.toStringAsFixed(2)} | TP1: ${sig.tp1.toStringAsFixed(2)} | SL: ${sig.sl.toStringAsFixed(2)}',
                );
              }
            }
          }
          _initialLoadDone = true;

          final nowStr = formatTo12Hour(
            '${DateTime.now().hour.toString().padLeft(2, '0')}:${DateTime.now().minute.toString().padLeft(2, '0')}',
          );

          if (mounted) {
            setState(() {
              _signals = parsed;
              _isLoading = false;
              _isConnected = true;
              _errorDetail = '';
              _lastSyncText = 'Live 15s Auto-Sync • $nowStr';
            });
          }
          return;
        } else {
          _errorDetail = 'HTTP ${response.statusCode}';
        }
      } catch (e) {
        _errorDetail = e.toString();
      }
    }

    if (mounted) {
      setState(() {
        _isLoading = false;
        _isConnected = false;
        _lastSyncText = 'Retrying live feed (15s)...';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: IndexedStack(
          index: _selectedIndex,
          children: [
            HomeScreen(
              signals: _signals,
              isLoading: _isLoading,
              isConnected: _isConnected,
              lastSyncText: _lastSyncText,
              errorDetail: _errorDetail,
              onRefresh: () => _fetchSignals(silent: false),
              onTestAlert: () => _showPushAlert(
                'DILIGENT GOLD MINE Alert Active',
                'XAUUSD BUY STOP @ 3597.30 | TP1: 3600.30 | SL: 3593.80',
              ),
            ),
            LiveChartScreen(signals: _signals),
            HistoryScreen(
              signals: _signals,
              onRefresh: () => _fetchSignals(silent: false),
            ),
            const GoldMineAboutScreen(),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Color(0xFF13151E),
          border: Border(top: BorderSide(color: Color(0xFF222534), width: 1)),
        ),
        child: BottomNavigationBar(
          currentIndex: _selectedIndex,
          onTap: (idx) => setState(() => _selectedIndex = idx),
          backgroundColor: const Color(0xFF13151E),
          selectedItemColor: const Color(0xFFF5B727),
          unselectedItemColor: const Color(0xFF8A8F9E),
          type: BottomNavigationBarType.fixed,
          items: const [
            BottomNavigationBarItem(icon: Icon(Icons.bolt), label: 'Home'),
            BottomNavigationBarItem(
                icon: Icon(Icons.candlestick_chart), label: 'Chart'),
            BottomNavigationBarItem(icon: Icon(Icons.history), label: 'History'),
            BottomNavigationBarItem(
                icon: Icon(Icons.diamond_outlined), label: 'Gold Mine'),
          ],
        ),
      ),
    );
  }
}
class HomeScreen extends StatelessWidget {
  final List<GoldSignal> signals;
  final bool isLoading;
  final bool isConnected;
  final String lastSyncText;
  final String errorDetail;
  final Future<void> Function() onRefresh;
  final VoidCallback onTestAlert;

  const HomeScreen({
    super.key,
    required this.signals,
    required this.isLoading,
    required this.isConnected,
    required this.lastSyncText,
    required this.errorDetail,
    required this.onRefresh,
    required this.onTestAlert,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final todaySignals = signals
        .where((s) =>
            s.createdDate.year == now.year &&
            s.createdDate.month == now.month &&
            s.createdDate.day == now.day)
        .toList();

    final closedToday = todaySignals
        .where((s) =>
            s.status == 'Completed' ||
            s.status == 'Closed' ||
            s.status == 'SL Hit' ||
            s.status == 'Exited')
        .toList();

    final winsToday = closedToday
        .where((s) =>
            s.status == 'Completed' ||
            s.status == 'Closed' ||
            (s.status == 'Exited' && s.totalPips > 0))
        .length;

    final winRate = closedToday.isEmpty
        ? 0
        : ((winsToday / closedToday.length) * 100).round();

    final todayPips = computeNetPips(todaySignals);
    final isPositive = todayPips >= 0;
    final pipsColor =
        isPositive ? const Color(0xFF10B981) : const Color(0xFFEF4444);

    final activeSignals =
        signals.where((s) => isLiveSignalStatus(s.status)).toList();

    return RefreshIndicator(
      color: const Color(0xFFF5B727),
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF2B2314),
                  borderRadius: BorderRadius.circular(12),
                ),
                child:
                    const Icon(Icons.diamond, color: Color(0xFFF5B727), size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'DILIGENT GOLD MINE',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: isConnected
                                ? const Color(0xFF10B981)
                                : const Color(0xFFF59E0B),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            lastSyncText,
                            style: TextStyle(
                              fontSize: 12,
                              color: isConnected
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFFF59E0B),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onRefresh,
                icon: const Icon(Icons.sync, color: Colors.white70),
                tooltip: 'Sync Now',
              ),
              IconButton(
                onPressed: onTestAlert,
                icon: const Icon(Icons.notifications_active,
                    color: Color(0xFFF5B727)),
                tooltip: 'Test Push Alert',
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF13151E),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF222534)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Today's Gold Performance",
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Win Rate',
                              style: TextStyle(
                                  color: Colors.white54, fontSize: 12)),
                          const SizedBox(height: 4),
                          Text(
                            '$winRate%',
                            style: const TextStyle(
                                fontSize: 22, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Total Pips (TP3/BE/SL/Exit)',
                              style: TextStyle(
                                  color: Colors.white54, fontSize: 12)),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(
                                isPositive
                                    ? Icons.trending_up
                                    : Icons.trending_down,
                                color: pipsColor,
                                size: 22,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${isPositive ? '+' : ''}${todayPips.toStringAsFixed(1)}',
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: pipsColor,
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
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Active Signals',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF10312B),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${activeSignals.length} live',
                  style: const TextStyle(
                    color: Color(0xFF10B981),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (isLoading && signals.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: CircularProgressIndicator(color: Color(0xFFF5B727)),
              ),
            )
          else if (!isConnected && signals.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF13151E),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF222534)),
              ),
              child: Column(
                children: [
                  const Text(
                    'Unable to reach GitHub signals feed. Check internet or mobile data permissions and tap Retry.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70, height: 1.4),
                  ),
                  if (errorDetail.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorDetail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(color: Colors.white38, fontSize: 11),
                    ),
                  ],
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: onRefresh,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFF5B727),
                      foregroundColor: Colors.black,
                    ),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry Connection',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            )
          else if (activeSignals.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Text(
                  'No active signals right now. Auto-scanning every 15s...',
                  style: TextStyle(color: Colors.white60),
                ),
              ),
            )
          else
            ...activeSignals.map((sig) => SignalCard(signal: sig)),
        ],
      ),
    );
  }
}

class SignalCard extends StatelessWidget {
  final GoldSignal signal;
  const SignalCard({super.key, required this.signal});

  void _copyValue(BuildContext context, String label, double val) {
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
    final badgeColor =
        isBuy ? const Color(0xFF10B981) : const Color(0xFFEF4444);
    final sColor = statusColor(signal.status);
    final stars = signal.grade == 'A+' ? '★★★★★' : '★★★★☆';

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => SignalDetailScreen(signal: signal),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF13151E),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF222534)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2B2314),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.monetization_on,
                      color: Color(0xFFF5B727), size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            signal.pair,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: badgeColor.withOpacity(0.18),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              signal.orderType,
                              style: TextStyle(
                                color: badgeColor,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${relativeTimeLabel(signal.createdDate, signal.createdAt)} • #${signal.id}',
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        border: Border.all(color: sColor),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        signal.status,
                        style: TextStyle(
                          color: sColor,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${signal.grade} $stars',
                      style: const TextStyle(
                        color: Color(0xFFF5B727),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _miniLevel(context, 'Entry', signal.entry, Colors.white),
                _miniLevel(context, 'TP1', signal.tp1, const Color(0xFF10B981)),
                _miniLevel(
                  context,
                  signal.slAtBe ? 'SL (BE)' : 'SL',
                  signal.sl,
                  signal.slAtBe
                      ? const Color(0xFF3B82F6)
                      : const Color(0xFFEF4444),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _miniLevel(context, 'TP2', signal.tp2, const Color(0xFF10B981)),
                _miniLevel(context, 'TP3', signal.tp3, const Color(0xFF10B981)),
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0D0E14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Timeframe',
                                style: TextStyle(
                                    color: Colors.white54, fontSize: 10)),
                            const SizedBox(height: 2),
                            Text(
                              signal.session,
                              style: const TextStyle(
                                  color: Colors.white70,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12),
                            ),
                          ],
                        ),
                        const Icon(Icons.chevron_right,
                            size: 16, color: Color(0xFFF5B727)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniLevel(
      BuildContext context, String label, double value, Color color) {
    return Expanded(
      child: InkWell(
        onTap: () => _copyValue(context, label, value),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF0D0E14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style:
                          const TextStyle(color: Colors.white54, fontSize: 10)),
                  const SizedBox(height: 2),
                  Text(
                    value.toStringAsFixed(2),
                    style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.bold,
                        fontSize: 12),
                  ),
                ],
              ),
              const Icon(Icons.copy, size: 13, color: Colors.white38),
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

  const HistoryScreen({
    super.key,
    required this.signals,
    required this.onRefresh,
  });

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
  DateTime? _customStart;
  DateTime? _customEnd;

  @override
  void initState() {
    super.initState();
    _loadSavedFilters();
  }

  Future<void> _loadSavedFilters() async {
    final prefs = await SharedPreferences.getInstance();
    final savedStatuses = prefs.getStringList('history_statuses');
    final savedRange = prefs.getString('history_range_mode') ?? 'All Time';
    final startMs = prefs.getInt('history_custom_start');
    final endMs = prefs.getInt('history_custom_end');

    if (mounted) {
      setState(() {
        if (savedStatuses != null && savedStatuses.isNotEmpty) {
          _selectedStatuses = savedStatuses.toSet();
        }
        _timeRangeMode = savedRange;
        if (startMs != null && endMs != null) {
          _customStart = DateTime.fromMillisecondsSinceEpoch(startMs);
          _customEnd = DateTime.fromMillisecondsSinceEpoch(endMs);
        }
      });
    }
  }

  Future<void> _saveFilters() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('history_statuses', _selectedStatuses.toList());
    await prefs.setString('history_range_mode', _timeRangeMode);
    if (_customStart != null && _customEnd != null) {
      await prefs.setInt(
          'history_custom_start', _customStart!.millisecondsSinceEpoch);
      await prefs.setInt(
          'history_custom_end', _customEnd!.millisecondsSinceEpoch);
    } else {
      await prefs.remove('history_custom_start');
      await prefs.remove('history_custom_end');
    }
  }

  Future<void> _pickCustomRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
      initialDateRange: (_customStart != null && _customEnd != null)
          ? DateTimeRange(start: _customStart!, end: _customEnd!)
          : null,
      builder: (context, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFFF5B727),
              onPrimary: Colors.black,
              surface: Color(0xFF13151E),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _timeRangeMode = 'Custom';
        _customStart = picked.start;
        _customEnd = picked.end;
      });
      await _saveFilters();
    }
  }

  void _toggleStatus(String status) {
    setState(() {
      if (_selectedStatuses.contains(status)) {
        if (_selectedStatuses.length > 1) {
          _selectedStatuses.remove(status);
        }
      } else {
        _selectedStatuses.add(status);
      }
    });
    _saveFilters();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final historyOnly = widget.signals
        .where((s) => !isLiveSignalStatus(s.status))
        .toList();

    final filtered = historyOnly.where((s) {
      if (!_selectedStatuses.contains(s.status)) return false;
      if (_timeRangeMode == 'Last 7 Days') {
        return now.difference(s.createdDate).inDays <= 7;
      } else if (_timeRangeMode == 'Last 30 Days') {
        return now.difference(s.createdDate).inDays <= 30;
      } else if (_timeRangeMode == 'Custom' &&
          _customStart != null &&
          _customEnd != null) {
        final d = DateTime(
            s.createdDate.year, s.createdDate.month, s.createdDate.day);
        final start = DateTime(
            _customStart!.year, _customStart!.month, _customStart!.day);
        final end =
            DateTime(_customEnd!.year, _customEnd!.month, _customEnd!.day);
        return !d.isBefore(start) && !d.isAfter(end);
      }
      return true;
    }).toList();

    final netPips = computeNetPips(filtered);
    final isPos = netPips >= 0;
    final pipsColor = isPos ? const Color(0xFF10B981) : const Color(0xFFEF4444);

    String rangeLabel = _timeRangeMode;
    if (_timeRangeMode == 'Custom' &&
        _customStart != null &&
        _customEnd != null) {
      final sStr =
          '${_customStart!.year}-${_customStart!.month.toString().padLeft(2, '0')}-${_customStart!.day.toString().padLeft(2, '0')}';
      final eStr =
          '${_customEnd!.year}-${_customEnd!.month.toString().padLeft(2, '0')}-${_customEnd!.day.toString().padLeft(2, '0')}';
      rangeLabel = 'Range: $sStr -> $eStr';
    }

    return RefreshIndicator(
      color: const Color(0xFFF5B727),
      onRefresh: widget.onRefresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Trade History',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              Row(
                children: [
                  IconButton(
                    onPressed: _pickCustomRange,
                    icon: const Icon(Icons.calendar_today,
                        color: Color(0xFFF5B727), size: 20),
                  ),
                  IconButton(
                    onPressed: () {
                      setState(() {
                        _selectedStatuses = Set<String>.from(_allStatuses);
                        _timeRangeMode = 'All Time';
                        _customStart = null;
                        _customEnd = null;
                      });
                      _saveFilters();
                    },
                    icon: const Icon(Icons.filter_alt_off,
                        color: Color(0xFF6348F4), size: 22),
                    tooltip: 'Reset All Filters',
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _allStatuses.map((status) {
                final selected = _selectedStatuses.contains(status);
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(status),
                    selected: selected,
                    onSelected: (_) => _toggleStatus(status),
                    selectedColor: const Color(0xFF6348F4),
                    backgroundColor: const Color(0xFF13151E),
                    checkmarkColor: Colors.white,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : Colors.white70,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          if (_timeRangeMode != 'All Time')
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF2B2314),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFF5B727)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    rangeLabel,
                    style: const TextStyle(
                        color: Color(0xFFF5B727),
                        fontWeight: FontWeight.bold,
                        fontSize: 12),
                  ),
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        _timeRangeMode = 'All Time';
                        _customStart = null;
                        _customEnd = null;
                      });
                      _saveFilters();
                    },
                    child: const Text('Clear',
                        style: TextStyle(color: Colors.white70, fontSize: 12)),
                  ),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF13151E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF222534)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Filtered Trades: ${filtered.length}',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                Text(
                  'Net Pips: ${isPos ? '+' : ''}${netPips.toStringAsFixed(1)}',
                  style: TextStyle(
                    color: pipsColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Text(
                  'No history trades match your selected custom filters.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54),
                ),
              ),
            )
          else
            ...filtered.map((sig) => SignalCard(signal: sig)),
        ],
      ),
    );
  }
}
class SignalDetailScreen extends StatelessWidget {
  final GoldSignal signal;
  const SignalDetailScreen({super.key, required this.signal});

  Future<void> _openTerminal(String scheme, String pkg) async {
    final uri = Uri.parse(scheme);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      final playUri =
          Uri.parse('https://play.google.com/store/apps/details?id=$pkg');
      await launchUrl(playUri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPos = signal.totalPips >= 0;
    final pipsColor = isPos ? const Color(0xFF10B981) : const Color(0xFFEF4444);
    final sColor = statusColor(signal.status);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0B0F),
        elevation: 0,
        centerTitle: true,
        title: const Text('Signal Details',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy_all, color: Color(0xFFF5B727)),
            onPressed: () {
              final text =
                  '${signal.pair} ${signal.orderType}\nEntry: ${signal.entry}\nTP1: ${signal.tp1}\nTP2: ${signal.tp2}\nTP3: ${signal.tp3}\nSL: ${signal.sl}';
              Clipboard.setData(ClipboardData(text: text));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Full signal copied to clipboard')),
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF13151E),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF222534)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${signal.pair} • ${signal.orderType}',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 4),
                    Text(formatTo12Hour(signal.createdAt),
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 12)),
                  ],
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    border: Border.all(color: sColor),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(signal.status,
                      style: TextStyle(
                          color: sColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF13151E),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF222534)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Total Pips',
                    style: TextStyle(color: Colors.white70, fontSize: 14)),
                Text(
                  '${isPos ? '+' : ''}${signal.totalPips.toStringAsFixed(1)}',
                  style: TextStyle(
                      color: pipsColor,
                      fontSize: 20,
                      fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 1.5,
            children: [
              _gridBox(context, 'Entry', signal.entry.toStringAsFixed(2)),
              _gridBox(context, 'TP1', signal.tp1.toStringAsFixed(2)),
              _gridBox(context, 'TP2', signal.tp2.toStringAsFixed(2)),
              _gridBox(context, 'TP3', signal.tp3.toStringAsFixed(2)),
              _gridBox(context, signal.slAtBe ? 'SL (BE)' : 'SL',
                  signal.sl.toStringAsFixed(2)),
              _gridBox(context, 'Grade', signal.grade),
            ],
          ),
          const SizedBox(height: 16),
          const Text('Trade Timeline',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF13151E),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF222534)),
            ),
            child: Column(
              children: signal.timeline.map((ev) {
                final c = ev.isLoss
                    ? const Color(0xFFEF4444)
                    : const Color(0xFF10B981);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        ev.isLoss ? Icons.cancel : Icons.check_circle,
                        color: c,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(ev.title,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 13)),
                            Text(formatTo12Hour(ev.timestamp),
                                style: const TextStyle(
                                    color: Colors.white54, fontSize: 11)),
                          ],
                        ),
                      ),
                      if (ev.pips.isNotEmpty)
                        Text(
                          ev.pips,
                          style: TextStyle(
                              color: c,
                              fontWeight: FontWeight.bold,
                              fontSize: 13),
                        ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Why AI Likes This Trade',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Row(
            children: [
              _aiFactor('Structure & Trend', signal.structureTrend),
              const SizedBox(width: 8),
              _aiFactor('MACD', signal.macdText),
              const SizedBox(width: 8),
              _aiFactor('RSI', signal.rsiText),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF13151E),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF6348F4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('AI Analysis',
                    style: TextStyle(
                        color: Color(0xFFF5B727),
                        fontWeight: FontWeight.bold,
                        fontSize: 14)),
                const SizedBox(height: 6),
                Text(signal.aiAnalysis,
                    style: const TextStyle(
                        color: Colors.white70, fontSize: 13, height: 1.4)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _openTerminal(
                      'metatrader4://', 'net.metaquotes.metatrader4'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6348F4),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.candlestick_chart),
                  label: const Text('Open MT4'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _openTerminal(
                      'metatrader5://', 'net.metaquotes.metatrader5'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFF5B727),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.show_chart),
                  label: const Text('Open MT5',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _gridBox(BuildContext context, String label, String val) {
    return InkWell(
      onTap: () {
        Clipboard.setData(ClipboardData(text: val));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$label ($val) copied')),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF13151E),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF222534)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label,
                style: const TextStyle(color: Colors.white54, fontSize: 11)),
            const SizedBox(height: 4),
            Text(val,
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 13)),
          ],
        ),
      ),
    );
  }

  Widget _aiFactor(String title, String detail) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF13151E),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF222534)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: const TextStyle(
                    color: Color(0xFFF5B727),
                    fontWeight: FontWeight.bold,
                    fontSize: 11)),
            const SizedBox(height: 4),
            Text(detail,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

class GoldMineAboutScreen extends StatelessWidget {
  const GoldMineAboutScreen({super.key});

  Future<void> _launchLink(String url) async {
    final uri = Uri.parse(url);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Gold Mine Creator & Academy',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFF13151E),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFF5B727)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2B2314),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.person,
                        color: Color(0xFFF5B727), size: 28),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'JOHNSON OLUMIDE BOLAJI',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Professional Computer Scientist & Mathematician',
                          style: TextStyle(
                              color: Color(0xFFF5B727), fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'Creator of DILIGENT GOLD MINE — powered by quantitative mathematical modeling, multi-timeframe M30/M15/M5 EMA100 + RSI/MACD/Stochastic analysis, and automated 24/7 cloud execution.',
                style: TextStyle(
                    color: Colors.white70, fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 16),
              _contactTile(
                icon: Icons.play_circle_fill,
                color: const Color(0xFFEF4444),
                title: 'YouTube: LEARNING REPUBLIC',
                subtitle: 'Subscribe for tutorials & market breakdowns',
                onTap: () =>
                    _launchLink('https://www.youtube.com/@LEARNINGREPUBLIC'),
              ),
              const SizedBox(height: 10),
              _contactTile(
                icon: Icons.phone,
                color: const Color(0xFF10B981),
                title: 'Phone: +2347077867765',
                subtitle: 'Tap to place a direct call',
                onTap: () => _launchLink('tel:+2347077867765'),
              ),
              const SizedBox(height: 10),
              _contactTile(
                icon: Icons.chat,
                color: const Color(0xFF25D366),
                title: 'WhatsApp: +2347036129302',
                subtitle: 'Tap to message directly on WhatsApp',
                onTap: () => _launchLink('https://wa.me/2347036129302'),
              ),
            ],
          ),
        ),
      ],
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
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF0D0E14),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF222534)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13)),
                  Text(subtitle,
                      style: const TextStyle(
                          color: Colors.white54, fontSize: 11)),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios,
                size: 14, color: Colors.white38),
          ],
        ),
      ),
    );
  }
}

class GoldCandle {
  final DateTime time;
  final double open;
  final double high;
  final double low;
  final double close;

  GoldCandle({
    required this.time,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
  });
}

class LiveChartScreen extends StatefulWidget {
  final List<GoldSignal> signals;

  const LiveChartScreen({super.key, required this.signals});

  @override
  State<LiveChartScreen> createState() => _LiveChartScreenState();
}

class _LiveChartScreenState extends State<LiveChartScreen> {
  String _selectedTf = '15m';
  String? _selectedTicketId;
  List<GoldCandle> _candles = [];
  List<double> _ema100 = [];
  bool _isLoading = true;
  String _errorMsg = '';
  double _livePrice = 0.0;
  double _priceChange = 0.0;
  Timer? _refreshTimer;

  static const Map<String, Map<String, String>> _tfConfig = {
    '1m': {'interval': '1m', 'range': '1d', 'label': 'M1'},
    '5m': {'interval': '5m', 'range': '1d', 'label': 'M5'},
    '15m': {'interval': '15m', 'range': '5d', 'label': 'M15'},
    '30m': {'interval': '30m', 'range': '1mo', 'label': 'M30'},
  };

  @override
  void initState() {
    super.initState();
    _loadChartData();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _loadChartData(silent: true),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<Map<String, dynamic>?> _fetchYahoo(
      String symbol, String interval, String range) async {
    final uri = Uri.parse(
      'https://query1.finance.yahoo.com/v8/finance/chart/$symbol?interval=$interval&range=$range',
    );
    final resp = await http.get(
      uri,
      headers: {'User-Agent': 'Mozilla/5.0'},
    ).timeout(const Duration(seconds: 12));

    if (resp.statusCode == 200) {
      return json.decode(resp.body) as Map<String, dynamic>;
    }
    return null;
  }

  List<double> _computeEma(List<double> closes, int period) {
    if (closes.isEmpty) return [];
    final List<double> out = List.filled(closes.length, closes.first);
    final double k = 2.0 / (period + 1);
    double ema = closes.first;
    out[0] = ema;
    for (int i = 1; i < closes.length; i++) {
      ema = (closes[i] * k) + (ema * (1.0 - k));
      out[i] = ema;
    }
    return out;
  }

  Future<void> _loadChartData({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _isLoading = true;
        _errorMsg = '';
      });
    }

    try {
      final cfg = _tfConfig[_selectedTf]!;
      final futData = await _fetchYahoo('GC=F', cfg['interval']!, cfg['range']!);
      final spotData = await _fetchYahoo('XAUUSD=X', '1m', '1d');

      if (futData == null) {
        throw Exception('Unable to fetch gold market feed');
      }

      final result = futData['chart']['result'][0];
      final meta = result['meta'] as Map<String, dynamic>? ?? {};
      final double? futLive = (meta['regularMarketPrice'] as num?)?.toDouble();

      double? spotLive;
      if (spotData != null) {
        final sRes = spotData['chart']['result'][0];
        final sMeta = sRes['meta'] as Map<String, dynamic>? ?? {};
        spotLive = (sMeta['regularMarketPrice'] as num?)?.toDouble();
      }

      double basisOffset = 0.0;
      if (futLive != null &&
          spotLive != null &&
          (futLive - spotLive).abs() < 60.0) {
        basisOffset = futLive - spotLive;
      }

      final timestamps = (result['timestamp'] as List<dynamic>? ?? []);
      final quote = result['indicators']['quote'][0];
      final opens = quote['open'] as List<dynamic>? ?? [];
      final highs = quote['high'] as List<dynamic>? ?? [];
      final lows = quote['low'] as List<dynamic>? ?? [];
      final closes = quote['close'] as List<dynamic>? ?? [];

      final List<GoldCandle> parsed = [];
      for (int i = 0; i < timestamps.length; i++) {
        if (i >= opens.length ||
            i >= highs.length ||
            i >= lows.length ||
            i >= closes.length) {
          continue;
        }
        final o = opens[i];
        final h = highs[i];
        final l = lows[i];
        final c = closes[i];
        if (o == null || h == null || l == null || c == null) continue;

        parsed.add(
          GoldCandle(
            time: DateTime.fromMillisecondsSinceEpoch(
              (timestamps[i] as num).toInt() * 1000,
            ).toLocal(),
            open: (o as num).toDouble() - basisOffset,
            high: (h as num).toDouble() - basisOffset,
            low: (l as num).toDouble() - basisOffset,
            close: (c as num).toDouble() - basisOffset,
          ),
        );
      }

      if (parsed.isEmpty) {
        throw Exception('No candles available');
      }

      final allCloses = parsed.map((e) => e.close).toList();
      final allEma = _computeEma(allCloses, 100);

      final int takeCount = math.min(60, parsed.length);
      final visibleCandles = parsed.sublist(parsed.length - takeCount);
      final visibleEma = allEma.sublist(allEma.length - takeCount);

      final double lastPx = visibleCandles.last.close;
      final double firstPx = visibleCandles.first.open;

      if (mounted) {
        setState(() {
          _candles = visibleCandles;
          _ema100 = visibleEma;
          _livePrice = lastPx;
          _priceChange = lastPx - firstPx;
          _isLoading = false;
          _errorMsg = '';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMsg = 'Chart feed reconnecting...';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeSignals =
        widget.signals.where((s) => isLiveSignalStatus(s.status)).toList();

    GoldSignal? selectedSignal;
    if (activeSignals.isNotEmpty) {
      selectedSignal = activeSignals.firstWhere(
        (s) => s.id == _selectedTicketId,
        orElse: () => activeSignals.first,
      );
    }

    final bool isUp = _priceChange >= 0;
    final Color trendColor =
        isUp ? const Color(0xFF10B981) : const Color(0xFFEF4444);

    return RefreshIndicator(
      color: const Color(0xFFF5B727),
      onRefresh: () => _loadChartData(silent: false),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.candlestick_chart,
                          color: Color(0xFFF5B727), size: 22),
                      SizedBox(width: 8),
                      Text(
                        'XAUUSD LIVE CHART',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        _livePrice > 0
                            ? _livePrice.toStringAsFixed(2)
                            : '--.--',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_livePrice > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: trendColor.withOpacity(0.18),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${isUp ? '+' : ''}${_priceChange.toStringAsFixed(2)}',
                            style: TextStyle(
                              color: trendColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              IconButton(
                onPressed: () => _loadChartData(silent: false),
                icon: const Icon(Icons.refresh, color: Color(0xFFF5B727)),
                tooltip: 'Refresh Chart',
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: _tfConfig.entries.map((entry) {
              final bool selected = _selectedTf == entry.key;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: ChoiceChip(
                    label: Center(child: Text(entry.value['label']!)),
                    selected: selected,
                    onSelected: (_) {
                      setState(() => _selectedTf = entry.key);
                      _loadChartData(silent: false);
                    },
                    selectedColor: const Color(0xFFF5B727),
                    backgroundColor: const Color(0xFF13151E),
                    labelStyle: TextStyle(
                      color: selected ? Colors.black : Colors.white70,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          if (activeSignals.length > 1) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFF13151E),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF222534)),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: selectedSignal?.id,
                  isExpanded: true,
                  dropdownColor: const Color(0xFF13151E),
                  icon: const Icon(Icons.expand_more, color: Color(0xFFF5B727)),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  items: activeSignals.map((sig) {
                    return DropdownMenuItem<String>(
                      value: sig.id,
                      child: Text(
                        '#${sig.id} • ${sig.orderType} @ ${sig.entry.toStringAsFixed(2)} (${sig.status})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedTicketId = val);
                    }
                  },
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            height: 350,
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
            decoration: BoxDecoration(
              color: const Color(0xFF13151E),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF222534)),
            ),
            child: _isLoading && _candles.isEmpty
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFFF5B727)),
                  )
                : _candles.isEmpty
                    ? Center(
                        child: Text(
                          _errorMsg.isNotEmpty
                              ? _errorMsg
                              : 'No chart data available',
                          style: const TextStyle(color: Colors.white60),
                        ),
                      )
                    : CustomPaint(
                        size: Size.infinite,
                        painter: _GoldCandlestickPainter(
                          candles: _candles,
                          ema100: _ema100,
                          activeSignal: selectedSignal,
                        ),
                      ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _legendItem('EMA 100', const Color(0xFFF5B727)),
              if (selectedSignal != null) ...[
                _legendItem(
                    'Entry (${selectedSignal.entry.toStringAsFixed(2)})',
                    const Color(0xFF38BDF8)),
                _legendItem('TP1 (${selectedSignal.tp1.toStringAsFixed(2)})',
                    const Color(0xFF10B981)),
                _legendItem('TP2 (${selectedSignal.tp2.toStringAsFixed(2)})',
                    const Color(0xFF34D399)),
                _legendItem('TP3 (${selectedSignal.tp3.toStringAsFixed(2)})',
                    const Color(0xFF6EE7B7)),
                _legendItem('SL (${selectedSignal.sl.toStringAsFixed(2)})',
                    const Color(0xFFEF4444)),
              ],
            ],
          ),
          const SizedBox(height: 16),
          if (selectedSignal != null) ...[
            const Text(
              'Active Chart Overlay Signal',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            SignalCard(signal: selectedSignal),
          ] else
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF13151E),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF222534)),
              ),
              child: const Text(
                'No live signal overlay active. Monitoring EMA100 + M30 MACD + RSI confluence.',
                style: TextStyle(color: Colors.white60, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _legendItem(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 3,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 11),
        ),
      ],
    );
  }
}

class GoldCandle {
  final DateTime time;
  final double open;
  final double high;
  final double low;
  final double close;

  GoldCandle({
    required this.time,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
  });
}

class LiveChartScreen extends StatefulWidget {
  final List<GoldSignal> signals;

  const LiveChartScreen({super.key, required this.signals});

  @override
  State<LiveChartScreen> createState() => _LiveChartScreenState();
}

class _LiveChartScreenState extends State<LiveChartScreen> {
  String _selectedTf = '15m';
  String? _selectedTicketId;
  List<GoldCandle> _candles = [];
  List<double> _ema100 = [];
  bool _isLoading = true;
  String _errorMsg = '';
  double _livePrice = 0.0;
  double _priceChange = 0.0;
  Timer? _refreshTimer;

  static const Map<String, Map<String, String>> _tfConfig = {
    '1m': {'interval': '1m', 'range': '1d', 'label': 'M1'},
    '5m': {'interval': '5m', 'range': '1d', 'label': 'M5'},
    '15m': {'interval': '15m', 'range': '5d', 'label': 'M15'},
    '30m': {'interval': '30m', 'range': '1mo', 'label': 'M30'},
  };

  @override
  void initState() {
    super.initState();
    _loadChartData();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _loadChartData(silent: true),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<double?> _fetchSwissquoteSpot() async {
    try {
      final uri = Uri.parse(
        'https://forex-data-feed.swissquote.com/public-quotes/bboquotes/instrument/XAU/USD',
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final decoded = json.decode(resp.body);
        if (decoded is List && decoded.isNotEmpty) {
          final spreads =
              decoded[0]['spreadProfilePrices'] as List<dynamic>? ?? [];
          if (spreads.isNotEmpty) {
            final bid = (spreads[0]['bid'] as num).toDouble();
            final ask = (spreads[0]['ask'] as num).toDouble();
            final mid = (bid + ask) / 2.0;
            if (mid > 1000.0) return mid;
          }
        }
      }
    } catch (_) {}

    try {
      final uri = Uri.parse('https://api.gold-api.com/price/XAU');
      final resp = await http.get(uri).timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final decoded = json.decode(resp.body) as Map<String, dynamic>;
        final px = (decoded['price'] as num?)?.toDouble();
        if (px != null && px > 1000.0) return px;
      }
    } catch (_) {}

    return null;
  }

  Future<Map<String, dynamic>?> _fetchYahoo(
      String symbol, String interval, String range) async {
    final uri = Uri.parse(
      'https://query1.finance.yahoo.com/v8/finance/chart/$symbol?interval=$interval&range=$range',
    );
    final resp = await http.get(
      uri,
      headers: {'User-Agent': 'Mozilla/5.0'},
    ).timeout(const Duration(seconds: 12));

    if (resp.statusCode == 200) {
      return json.decode(resp.body) as Map<String, dynamic>;
    }
    return null;
  }

  List<double> _computeEma(List<double> closes, int period) {
    if (closes.isEmpty) return [];
    final List<double> out = List.filled(closes.length, closes.first);
    final double k = 2.0 / (period + 1);
    double ema = closes.first;
    out[0] = ema;
    for (int i = 1; i < closes.length; i++) {
      ema = (closes[i] * k) + (ema * (1.0 - k));
      out[i] = ema;
    }
    return out;
  }

  Future<void> _loadChartData({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _isLoading = true;
        _errorMsg = '';
      });
    }

    try {
      final cfg = _tfConfig[_selectedTf]!;
      final results = await Future.wait([
        _fetchYahoo('GC=F', cfg['interval']!, cfg['range']!),
        _fetchSwissquoteSpot(),
      ]);

      final futData = results[0] as Map<String, dynamic>?;
      final double? spotLive = results[1] as double?;

      if (futData == null) {
        throw Exception('Unable to fetch gold market feed');
      }

      final result = futData['chart']['result'][0];
      final meta = result['meta'] as Map<String, dynamic>? ?? {};
      final double? futLive = (meta['regularMarketPrice'] as num?)?.toDouble();

      final timestamps = (result['timestamp'] as List<dynamic>? ?? []);
      final quote = result['indicators']['quote'][0];
      final opens = quote['open'] as List<dynamic>? ?? [];
      final highs = quote['high'] as List<dynamic>? ?? [];
      final lows = quote['low'] as List<dynamic>? ?? [];
      final closes = quote['close'] as List<dynamic>? ?? [];

      final List<GoldCandle> raw = [];
      for (int i = 0; i < timestamps.length; i++) {
        if (i >= opens.length ||
            i >= highs.length ||
            i >= lows.length ||
            i >= closes.length) {
          continue;
        }
        final o = opens[i];
        final h = highs[i];
        final l = lows[i];
        final c = closes[i];
        if (o == null || h == null || l == null || c == null) continue;

        raw.add(
          GoldCandle(
            time: DateTime.fromMillisecondsSinceEpoch(
              (timestamps[i] as num).toInt() * 1000,
            ).toLocal(),
            open: (o as num).toDouble(),
            high: (h as num).toDouble(),
            low: (l as num).toDouble(),
            close: (c as num).toDouble(),
          ),
        );
      }

      if (raw.isEmpty) {
        throw Exception('No candles available');
      }

      final double refFut = futLive ?? raw.last.close;
      double basisOffset = 0.0;
      if (spotLive != null && (refFut - spotLive).abs() < 80.0) {
        basisOffset = refFut - spotLive;
      }

      final List<GoldCandle> parsed = raw
          .map(
            (c) => GoldCandle(
              time: c.time,
              open: c.open - basisOffset,
              high: c.high - basisOffset,
              low: c.low - basisOffset,
              close: c.close - basisOffset,
            ),
          )
          .toList();

      if (spotLive != null) {
        final last = parsed.last;
        parsed[parsed.length - 1] = GoldCandle(
          time: last.time,
          open: last.open,
          high: math.max(last.high, spotLive),
          low: math.min(last.low, spotLive),
          close: spotLive,
        );
      }

      final allCloses = parsed.map((e) => e.close).toList();
      final allEma = _computeEma(allCloses, 100);

      // Zoom to last 36 candles so levels match Exness clarity without label crowding
      final int takeCount = math.min(36, parsed.length);
      final visibleCandles = parsed.sublist(parsed.length - takeCount);
      final visibleEma = allEma.sublist(allEma.length - takeCount);

      final double lastPx = visibleCandles.last.close;
      final double firstPx = visibleCandles.first.open;

      if (mounted) {
        setState(() {
          _candles = visibleCandles;
          _ema100 = visibleEma;
          _livePrice = lastPx;
          _priceChange = lastPx - firstPx;
          _isLoading = false;
          _errorMsg = '';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMsg = 'Chart feed reconnecting...';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeSignals =
        widget.signals.where((s) => isLiveSignalStatus(s.status)).toList();

    GoldSignal? selectedSignal;
    if (activeSignals.isNotEmpty) {
      selectedSignal = activeSignals.firstWhere(
        (s) => s.id == _selectedTicketId,
        orElse: () => activeSignals.first,
      );
    }

    final bool isUp = _priceChange >= 0;
    final Color trendColor =
        isUp ? const Color(0xFF10B981) : const Color(0xFFEF4444);

    return RefreshIndicator(
      color: const Color(0xFFF5B727),
      onRefresh: () => _loadChartData(silent: false),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.candlestick_chart,
                          color: Color(0xFFF5B727), size: 22),
                      SizedBox(width: 8),
                      Text(
                        'XAUUSD LIVE SPOT',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        _livePrice > 0
                            ? _livePrice.toStringAsFixed(2)
                            : '--.--',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_livePrice > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: trendColor.withOpacity(0.18),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${isUp ? '+' : ''}${_priceChange.toStringAsFixed(2)}',
                            style: TextStyle(
                              color: trendColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              IconButton(
                onPressed: () => _loadChartData(silent: false),
                icon: const Icon(Icons.refresh, color: Color(0xFFF5B727)),
                tooltip: 'Refresh Spot Chart',
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: _tfConfig.entries.map((entry) {
              final bool selected = _selectedTf == entry.key;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: ChoiceChip(
                    label: Center(child: Text(entry.value['label']!)),
                    selected: selected,
                    onSelected: (_) {
                      setState(() => _selectedTf = entry.key);
                      _loadChartData(silent: false);
                    },
                    selectedColor: const Color(0xFFF5B727),
                    backgroundColor: const Color(0xFF13151E),
                    labelStyle: TextStyle(
                      color: selected ? Colors.black : Colors.white70,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          if (activeSignals.length > 1) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFF13151E),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF222534)),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: selectedSignal?.id,
                  isExpanded: true,
                  dropdownColor: const Color(0xFF13151E),
                  icon: const Icon(Icons.expand_more, color: Color(0xFFF5B727)),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  items: activeSignals.map((sig) {
                    return DropdownMenuItem<String>(
                      value: sig.id,
                      child: Text(
                        '#${sig.id} • ${sig.orderType} @ ${sig.entry.toStringAsFixed(2)} (${sig.status})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedTicketId = val);
                    }
                  },
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            height: 360,
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
            decoration: BoxDecoration(
              color: const Color(0xFF13151E),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF222534)),
            ),
            child: _isLoading && _candles.isEmpty
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFFF5B727)),
                  )
                : _candles.isEmpty
                    ? Center(
                        child: Text(
                          _errorMsg.isNotEmpty
                              ? _errorMsg
                              : 'No chart data available',
                          style: const TextStyle(color: Colors.white60),
                        ),
                      )
                    : CustomPaint(
                        size: Size.infinite,
                        painter: _GoldCandlestickPainter(
                          candles: _candles,
                          ema100: _ema100,
                          activeSignal: selectedSignal,
                        ),
                      ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _legendItem('EMA 100', const Color(0xFFF5B727)),
              if (selectedSignal != null) ...[
                _legendItem(
                    'Entry (${selectedSignal.entry.toStringAsFixed(2)})',
                    const Color(0xFF38BDF8)),
                _legendItem('TP1 (${selectedSignal.tp1.toStringAsFixed(2)})',
                    const Color(0xFF10B981)),
                _legendItem('TP2 (${selectedSignal.tp2.toStringAsFixed(2)})',
                    const Color(0xFF34D399)),
                _legendItem('TP3 (${selectedSignal.tp3.toStringAsFixed(2)})',
                    const Color(0xFF6EE7B7)),
                _legendItem('SL (${selectedSignal.sl.toStringAsFixed(2)})',
                    const Color(0xFFEF4444)),
              ],
            ],
          ),
          const SizedBox(height: 16),
          if (selectedSignal != null) ...[
            const Text(
              'Active Chart Overlay Signal',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            SignalCard(signal: selectedSignal),
          ] else
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF13151E),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF222534)),
              ),
              child: const Text(
                'No live signal overlay active. Monitoring EMA100 + M30 MACD + RSI confluence.',
                style: TextStyle(color: Colors.white60, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _legendItem(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 3,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 11),
        ),
      ],
    );
  }
}

class _GoldCandlestickPainter extends CustomPainter {
  final List<GoldCandle> candles;
  final List<double> ema100;
  final GoldSignal? activeSignal;

  _GoldCandlestickPainter({
    required this.candles,
    required this.ema100,
    this.activeSignal,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (candles.isEmpty) return;

    const double rightMargin = 56.0;
    const double bottomMargin = 16.0;
    final double chartWidth = size.width - rightMargin;
    final double chartHeight = size.height - bottomMargin;

    double minPrice = candles.map((c) => c.low).reduce(math.min);
    double maxPrice = candles.map((c) => c.high).reduce(math.max);

    if (ema100.isNotEmpty) {
      final double lastEma = ema100.last;
      if ((lastEma - candles.last.close).abs() < 25.0) {
        minPrice = math.min(minPrice, ema100.reduce(math.min));
        maxPrice = math.max(maxPrice, ema100.reduce(math.max));
      }
    }

    if (activeSignal != null) {
      final levels = [
        activeSignal!.entry,
        activeSignal!.tp1,
        activeSignal!.tp2,
        activeSignal!.tp3,
        activeSignal!.sl,
      ];
      for (final lvl in levels) {
        if ((lvl - candles.last.close).abs() < 25.0) {
          minPrice = math.min(minPrice, lvl);
          maxPrice = math.max(maxPrice, lvl);
        }
      }
    }

    final double pad = math.max((maxPrice - minPrice) * 0.10, 0.5);
    minPrice -= pad;
    maxPrice += pad;
    final double range = maxPrice - minPrice;

    double priceToY(double price) {
      return chartHeight - ((price - minPrice) / range) * chartHeight;
    }

    final Paint gridPaint = Paint()
      ..color = const Color(0xFF222534)
      ..strokeWidth = 0.8;

    const int gridSteps = 5;
    for (int i = 0; i <= gridSteps; i++) {
      final double y = (chartHeight / gridSteps) * i;
      canvas.drawLine(Offset(0, y), Offset(chartWidth, y), gridPaint);
      final double labelPrice = maxPrice - (range / gridSteps) * i;
      _drawText(
        canvas,
        labelPrice.toStringAsFixed(2),
        Offset(chartWidth + 4, y - 6),
        const Color(0xFF8A8F9E),
        9.0,
      );
    }

    final double slotWidth = chartWidth / candles.length;
    final double bodyWidth = math.max(slotWidth * 0.62, 3.0);

    for (int i = 0; i < candles.length; i++) {
      final c = candles[i];
      final bool bullish = c.close >= c.open;
      final Color col =
          bullish ? const Color(0xFF10B981) : const Color(0xFFEF4444);

      final Paint wickPaint = Paint()
        ..color = col
        ..strokeWidth = 1.2;

      final double xCenter = i * slotWidth + slotWidth / 2;
      canvas.drawLine(
        Offset(xCenter, priceToY(c.high)),
        Offset(xCenter, priceToY(c.low)),
        wickPaint,
      );

      final double yOpen = priceToY(c.open);
      final double yClose = priceToY(c.close);
      final double top = math.min(yOpen, yClose);
      final double height = math.max((yClose - yOpen).abs(), 1.5);

      final Paint bodyPaint = Paint()..color = col;
      canvas.drawRect(
        Rect.fromLTWH(xCenter - bodyWidth / 2, top, bodyWidth, height),
        bodyPaint,
      );
    }

    if (ema100.length == candles.length && candles.length > 1) {
      final Path emaPath = Path();
      bool started = false;
      for (int i = 0; i < ema100.length; i++) {
        final double y = priceToY(ema100[i]);
        if (y < 0 || y > chartHeight) continue;
        final double x = i * slotWidth + slotWidth / 2;
        if (!started) {
          emaPath.moveTo(x, y);
          started = true;
        } else {
          emaPath.lineTo(x, y);
        }
      }
      if (started) {
        final Paint emaPaint = Paint()
          ..color = const Color(0xFFF5B727)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6;
        canvas.drawPath(emaPath, emaPaint);
      }
    }

    if (activeSignal != null) {
      _drawSignalLine(
        canvas,
        chartWidth,
        chartHeight,
        priceToY(activeSignal!.sl),
        const Color(0xFFEF4444),
        activeSignal!.slAtBe ? 'SL (BE)' : 'SL',
        alignRight: false,
      );
      _drawSignalLine(
        canvas,
        chartWidth,
        chartHeight,
        priceToY(activeSignal!.entry),
        const Color(0xFF38BDF8),
        'ENTRY',
        alignRight: true,
      );
      _drawSignalLine(
        canvas,
        chartWidth,
        chartHeight,
        priceToY(activeSignal!.tp1),
        const Color(0xFF10B981),
        'TP1',
        alignRight: false,
      );
      _drawSignalLine(
        canvas,
        chartWidth,
        chartHeight,
        priceToY(activeSignal!.tp2),
        const Color(0xFF34D399),
        'TP2',
        alignRight: true,
      );
      _drawSignalLine(
        canvas,
        chartWidth,
        chartHeight,
        priceToY(activeSignal!.tp3),
        const Color(0xFF6EE7B7),
        'TP3',
        alignRight: false,
      );
    }

    // Live Spot Price Tag on Right Axis (matches Exness green/teal live pill)
    final double lastY =
        priceToY(candles.last.close).clamp(8.0, chartHeight - 8.0);
    final Paint tagBg = Paint()..color = const Color(0xFF10B981);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(chartWidth + 2, lastY - 8, rightMargin - 3, 16),
        const Radius.circular(4),
      ),
      tagBg,
    );
    _drawText(
      canvas,
      candles.last.close.toStringAsFixed(2),
      Offset(chartWidth + 4, lastY - 5.5),
      Colors.black,
      8.8,
      bold: true,
    );
  }

  void _drawSignalLine(
    Canvas canvas,
    double width,
    double maxHeight,
    double y,
    Color color,
    String tag, {
    bool alignRight = false,
  }) {
    if (y < 4 || y > maxHeight - 4) return;
    final Paint p = Paint()
      ..color = color.withOpacity(0.85)
      ..strokeWidth = 1.1;

    const double dashW = 5.0;
    const double dashSpace = 4.0;
    double startX = 0.0;
    while (startX < width) {
      canvas.drawLine(
        Offset(startX, y),
        Offset(math.min(startX + dashW, width), y),
        p,
      );
      startX += dashW + dashSpace;
    }

    final double labelX = alignRight ? width - 38.0 : 4.0;
    final Paint pillBg = Paint()..color = const Color(0xFF0A0B0F).withOpacity(0.85);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(labelX - 2, y - 11, 36, 11),
        const Radius.circular(3),
      ),
      pillBg,
    );
    _drawText(canvas, tag, Offset(labelX, y - 10.5), color, 8.5, bold: true);
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset offset,
    Color color,
    double fontSize, {
    bool bold = false,
  }) {
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _GoldCandlestickPainter oldDelegate) => true;
}
