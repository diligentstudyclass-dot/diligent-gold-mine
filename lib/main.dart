import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Primary & Edge CDN endpoints for signals.json & candles.json
const List<String> kSignalsFeedUrls = [
  'https://raw.githubusercontent.com/diligentstudyclass-dot/diligent-gold-mine/main/signals.json',
  'https://cdn.jsdelivr.net/gh/diligentstudyclass-dot/diligent-gold-mine@main/signals.json',
];

const List<String> kCandlesFeedUrls = [
  'https://raw.githubusercontent.com/diligentstudyclass-dot/diligent-gold-mine/main/candles.json',
  'https://cdn.jsdelivr.net/gh/diligentstudyclass-dot/diligent-gold-mine@main/candles.json',
];

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

Future<void> initNotifications() async {
  const AndroidInitializationSettings initAndroid =
      AndroidInitializationSettings('@mipmap/ic_launcher');
  const InitializationSettings initSettings =
      InitializationSettings(android: initAndroid);
  await flutterLocalNotificationsPlugin.initialize(initSettings);

  final androidImpl =
      flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
  await androidImpl?.requestNotificationsPermission();
}

Future<void> triggerGoldAlert({
  required int id,
  required String title,
  required String body,
}) async {
  const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
    'gold_mine_alerts',
    'DILIGENT GOLD MINE Signals',
    channelDescription: 'Real-time XAUUSD entries, TP hits, and trade closures',
    importance: Importance.max,
    priority: Priority.high,
    playSound: true,
    enableVibration: true,
  );
  const NotificationDetails details =
      NotificationDetails(android: androidDetails);
  await flutterLocalNotificationsPlugin.show(id, title, body, details);
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initNotifications();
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
        cardColor: const Color(0xFF13151E),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFF5B727),
          secondary: Color(0xFF6348F4),
          surface: Color(0xFF13151E),
        ),
        textTheme: ThemeData.dark().textTheme.apply(fontFamily: 'Roboto'),
      ),
      home: const MainNavigationScreen(),
    );
  }
}

class TradeEvent {
  final String title;
  final String timestamp;
  final String pips;
  final bool isLoss;

  TradeEvent({
    required this.title,
    required this.timestamp,
    this.pips = '',
    this.isLoss = false,
  });

  factory TradeEvent.fromJson(Map<String, dynamic> json) {
    final evTitle = (json['event'] ?? '').toString();
    final evPips = (json['pips'] ?? '').toString();
    final lower = evTitle.toLowerCase();
    return TradeEvent(
      title: evTitle,
      timestamp: (json['time'] ?? '').toString(),
      pips: evPips,
      isLoss: lower.contains('sl') ||
          lower.contains('cancel') ||
          evPips.startsWith('-'),
    );
  }
}

class GoldSignal {
  final String id;
  final String pair;
  final String orderType;
  final String status;
  final double entry;
  final double tp1;
  final double tp2;
  final double tp3;
  final double sl;
  final String timeframe;
  final String grade;
  final double totalPips;
  final String createdAt;
  final String closedAt;
  final bool entryMatched;
  final bool tp1Hit;
  final bool tp2Hit;
  final bool tp3Hit;
  final bool slAtBe;
  final List<TradeEvent> timeline;
  final String aiAnalysis;
  final String structureTrend;
  final String macdText;
  final String rsiText;

  GoldSignal({
    required this.id,
    required this.pair,
    required this.orderType,
    required this.status,
    required this.entry,
    required this.tp1,
    required this.tp2,
    required this.tp3,
    required this.sl,
    required this.timeframe,
    required this.grade,
    required this.totalPips,
    required this.createdAt,
    required this.closedAt,
    required this.entryMatched,
    required this.tp1Hit,
    required this.tp2Hit,
    required this.tp3Hit,
    required this.slAtBe,
    required this.timeline,
    required this.aiAnalysis,
    required this.structureTrend,
    required this.macdText,
    required this.rsiText,
  });

  factory GoldSignal.fromJson(Map<String, dynamic> json) {
    final rawPips = (json['total_pips'] ?? '0').toString().replaceAll('+', '');
    final parsedPips = double.tryParse(rawPips) ?? 0.0;
    final entryVal = double.tryParse((json['entry'] ?? '0').toString()) ?? 0.0;
    final slVal = double.tryParse((json['sl'] ?? '0').toString()) ?? 0.0;
    final statusStr = (json['status'] ?? 'Active').toString();
    final tl = (json['timeline'] as List<dynamic>? ?? [])
        .map((e) => TradeEvent.fromJson(e as Map<String, dynamic>))
        .toList();

    final bool matchedFlag = json['entry_matched'] == true ||
        statusStr == 'Running' ||
        statusStr == 'Completed' ||
        statusStr == 'SL Hit' ||
        statusStr == 'Exited' ||
        tl.any((e) => e.title.toLowerCase().contains('matched'));

    final bool t1Flag = json['tp1_hit'] == true ||
        statusStr == 'Completed' ||
        tl.any((e) => e.title.toLowerCase().contains('tp1'));

    final bool t2Flag = json['tp2_hit'] == true ||
        statusStr == 'Completed' ||
        tl.any((e) => e.title.toLowerCase().contains('tp2'));

    final bool t3Flag = json['tp3_hit'] == true ||
        statusStr == 'Completed' ||
        tl.any((e) => e.title.toLowerCase().contains('tp3'));

    String resolvedClosedAt = (json['closed_at'] ?? '').toString();
    if (resolvedClosedAt.isEmpty &&
        isHistorySignalStatus(statusStr) &&
        tl.isNotEmpty) {
      resolvedClosedAt = tl.last.timestamp;
    }

    return GoldSignal(
      id: (json['ticket'] ?? '').toString().replaceAll('#', ''),
      pair: (json['symbol'] ?? 'XAUUSD').toString(),
      orderType: (json['order_type'] ?? 'SELL LIMIT').toString(),
      status: statusStr,
      entry: entryVal,
      tp1: double.tryParse((json['tp1'] ?? '0').toString()) ?? 0.0,
      tp2: double.tryParse((json['tp2'] ?? '0').toString()) ?? 0.0,
      tp3: double.tryParse((json['tp3'] ?? '0').toString()) ?? 0.0,
      sl: slVal,
      timeframe: (json['timeframe'] ?? 'M30').toString(),
      grade: (json['grade'] ?? 'A').toString(),
      totalPips: parsedPips,
      createdAt: (json['created_at'] ?? '').toString(),
      closedAt: resolvedClosedAt,
      entryMatched: matchedFlag,
      tp1Hit: t1Flag,
      tp2Hit: t2Flag,
      tp3Hit: t3Flag,
      slAtBe: (entryVal > 0 && (slVal - entryVal).abs() < 0.05),
      timeline: tl,
      aiAnalysis: [
        json['structure_trend'],
        json['price_plan'],
        json['volatility'],
      ].where((e) => e != null && e.toString().isNotEmpty).join('\n\n'),
      structureTrend: (json['structure_trend'] ?? '').toString(),
      macdText: (json['macd'] ?? '').toString(),
      rsiText: (json['rsi'] ?? '').toString(),
    );
  }
}

bool isLiveSignalStatus(String status) {
  return status == 'Active' || status == 'Running';
}

bool isHistorySignalStatus(String status) {
  return status == 'Completed' ||
      status == 'Closed' ||
      status == 'SL Hit' ||
      status == 'Exited' ||
      status == 'Cancelled';
}

DateTime? parseSignalDate(String createdAt) {
  try {
    final clean = createdAt.trim();
    if (clean.isEmpty) return null;
    final parts = clean.split(',');
    final md = parts[0].trim().split(' ');
    if (md.length < 2) return null;
    const months = {
      'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4, 'May': 5, 'Jun': 6,
      'Jul': 7, 'Aug': 8, 'Sep': 9, 'Oct': 10, 'Nov': 11, 'Dec': 12,
    };
    final month = months[md[0]] ?? DateTime.now().month;
    final day = int.tryParse(md[1]) ?? DateTime.now().day;
    final now = DateTime.now();
    int year = now.year;
    final candidate = DateTime(year, month, day);
    if (candidate.isAfter(now.add(const Duration(days: 2)))) {
      year -= 1;
    }
    return DateTime(year, month, day);
  } catch (_) {
    return null;
  }
}

DateTime? parseSignalDateTime(String raw) {
  try {
    final clean = raw.trim();
    if (clean.isEmpty) return null;
    final baseDate = parseSignalDate(clean);
    if (baseDate == null) return null;
    final commaIdx = clean.indexOf(',');
    if (commaIdx < 0) return baseDate;
    final timePart = clean.substring(commaIdx + 1).trim();
    final match =
        RegExp(r'^(\d{1,2}):(\d{2})\s*([AaPp][Mm])$').firstMatch(timePart);
    if (match == null) return baseDate;
    int hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    final ampm = match.group(3)!.toUpperCase();
    if (ampm == 'PM' && hour != 12) hour += 12;
    if (ampm == 'AM' && hour == 12) hour = 0;
    return DateTime(baseDate.year, baseDate.month, baseDate.day, hour, minute);
  } catch (_) {
    return null;
  }
}

bool _isRecentEvent(String rawTimestamp, {int maxAgeMinutes = 12}) {
  final dt = parseSignalDateTime(rawTimestamp);
  if (dt == null) return false;
  final diffMins = DateTime.now().difference(dt).inMinutes.abs();
  return diffMins <= maxAgeMinutes;
}

String formatTimeOnly12Hour(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  final commaIdx = trimmed.indexOf(',');
  final timePart =
      commaIdx >= 0 ? trimmed.substring(commaIdx + 1).trim() : trimmed;
  final match =
      RegExp(r'^(\d{1,2}):(\d{2})\s*([AaPp][Mm])$').firstMatch(timePart);
  if (match != null) {
    final hh = match.group(1)!.padLeft(2, '0');
    final mm = match.group(2)!;
    final ampm = match.group(3)!.toUpperCase();
    return '$hh:$mm$ampm';
  }
  return timePart;
}

String formatTo12Hour(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return trimmed;
  final ampmRegex = RegExp(r'(\d{1,2}):(\d{2})\s*([AaPp][Mm])$');
  final m1 = ampmRegex.firstMatch(trimmed);
  if (m1 != null) {
    final hh = m1.group(1)!.padLeft(2, '0');
    final mm = m1.group(2)!;
    final ampm = m1.group(3)!.toUpperCase();
    return trimmed.replaceRange(m1.start, m1.end, '$hh:$mm $ampm');
  }
  final h24Regex = RegExp(r'(\d{1,2}):(\d{2})(?::\d{2})?$');
  final m2 = h24Regex.firstMatch(trimmed);
  if (m2 != null) {
    int hour = int.tryParse(m2.group(1)!) ?? 0;
    final mm = m2.group(2)!;
    final ampm = hour >= 12 ? 'PM' : 'AM';
    int h12 = hour % 12;
    if (h12 == 0) h12 = 12;
    final hh = h12.toString().padLeft(2, '0');
    return trimmed.replaceRange(m2.start, m2.end, '$hh:$mm $ampm');
  }
  return trimmed;
}

double computeNetPips(List<GoldSignal> list) {
  double total = 0.0;
  for (final s in list) {
    if (s.status == 'Completed' || s.status == 'SL Hit' || s.status == 'Exited') {
      total += s.totalPips;
    }
  }
  return total;
}

double computeWinRate(List<GoldSignal> list) {
  final tracked = list
      .where((s) =>
          s.status == 'Completed' ||
          s.status == 'Closed' ||
          s.status == 'SL Hit' ||
          s.status == 'Exited')
      .toList();
  if (tracked.isEmpty) return 0.0;
  final wins = tracked
      .where((s) =>
          s.status == 'Completed' ||
          s.status == 'Closed' ||
          (s.status == 'Exited' && s.totalPips > 0))
      .length;
  return (wins / tracked.length) * 100.0;
}

Color statusColor(String status) {
  switch (status) {
    case 'Running':
      return const Color(0xFF10B981);
    case 'Active':
      return const Color(0xFFF5B727);
    case 'Completed':
      return const Color(0xFF10B981);
    case 'Closed':
      return const Color(0xFF38BDF8);
    case 'SL Hit':
      return const Color(0xFFEF4444);
    case 'Exited':
      return const Color(0xFFF59E0B);
    case 'Cancelled':
      return const Color(0xFF9CA3AF);
    default:
      return const Color(0xFFF5B727);
  }
}

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _selectedIndex = 0;
  List<GoldSignal> _signals = [];
  bool _isLoading = true;
  String _lastSyncText = 'Syncing...';
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _fetchSignals(isInitial: true);
    _pollTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _fetchSignals(isInitial: false),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchSignals({bool isInitial = false}) async {
    String lastError = 'Offline';
    for (final baseUrl in kSignalsFeedUrls) {
      try {
        final cacheBust = DateTime.now().millisecondsSinceEpoch;
        final uri = Uri.parse('$baseUrl?t=$cacheBust');
        final response = await http
            .get(uri, headers: {'User-Agent': 'Mozilla/5.0'})
            .timeout(const Duration(seconds: 10));

        if (response.statusCode == 200) {
          final Map<String, dynamic> decoded = json.decode(response.body);
          final List<dynamic> rawSignals = decoded['signals'] ?? [];
          final parsed = rawSignals
              .map((e) => GoldSignal.fromJson(e as Map<String, dynamic>))
              .toList();

          await _checkAndNotifyEvents(parsed, isInitial: isInitial);

          final now = DateTime.now();
          final h12 = (now.hour % 12 == 0 ? 12 : now.hour % 12)
              .toString()
              .padLeft(2, '0');
          final minStr = now.minute.toString().padLeft(2, '0');
          final ampm = now.hour >= 12 ? 'PM' : 'AM';

          if (mounted) {
            setState(() {
              _signals = parsed;
              _isLoading = false;
              _lastSyncText = '$h12:$minStr $ampm';
            });
          }
          return;
        } else {
          lastError = 'Offline (HTTP ${response.statusCode})';
        }
      } catch (e) {
        lastError = 'Offline (Check Data)';
      }
    }

    if (mounted) {
      setState(() {
        _isLoading = false;
        if (_signals.isEmpty) {
          _lastSyncText = lastError;
        }
      });
    }
  }

  Future<void> _checkAndNotifyEvents(
    List<GoldSignal> latest, {
    required bool isInitial,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final List<String> seenKeys =
        prefs.getStringList('notified_signal_events') ?? [];
    final Set<String> seenSet = seenKeys.toSet();
    bool updated = false;

    for (final sig in latest) {
      final String createKey = '${sig.id}_created';
      if (!seenSet.contains(createKey)) {
        seenSet.add(createKey);
        updated = true;
        if (!isInitial &&
            isLiveSignalStatus(sig.status) &&
            _isRecentEvent(sig.createdAt)) {
          await triggerGoldAlert(
            id: sig.id.hashCode,
            title: '🚨 NEW ${sig.pair} ${sig.orderType} (#${sig.id})',
            body:
                'Entry: ${sig.entry} | TP1: ${sig.tp1} | TP2: ${sig.tp2} | SL: ${sig.sl}',
          );
        }
      }

      for (final ev in sig.timeline) {
        final String evKey = '${sig.id}_${ev.title}_${ev.timestamp}';
        if (!seenSet.contains(evKey)) {
          seenSet.add(evKey);
          updated = true;
          if (!isInitial &&
              ev.title != 'Signal Created' &&
              _isRecentEvent(ev.timestamp)) {
            await triggerGoldAlert(
              id: evKey.hashCode,
              title: '⚡ #${sig.id} ${sig.pair}: ${ev.title}',
              body: ev.pips.isNotEmpty
                  ? '${sig.orderType} • ${ev.pips}'
                  : '${sig.orderType} updated at ${formatTo12Hour(ev.timestamp)}',
            );
          }
        }
      }
    }

    if (updated) {
      final trimmed = seenSet.toList();
      if (trimmed.length > 500) {
        trimmed.removeRange(0, trimmed.length - 500);
      }
      await prefs.setStringList('notified_signal_events', trimmed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      HomeScreen(
        signals: _signals,
        isLoading: _isLoading,
        lastSyncText: _lastSyncText,
        onRefresh: () => _fetchSignals(isInitial: false),
      ),
      LiveChartScreen(signals: _signals),
      HistoryScreen(
        signals: _signals,
        onRefresh: () => _fetchSignals(isInitial: false),
      ),
      const GoldMineAboutScreen(),
    ];

    return Scaffold(
      body: SafeArea(child: screens[_selectedIndex]),
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: const Color(0xFF0D0E14),
        selectedItemColor: const Color(0xFFF5B727),
        unselectedItemColor: Colors.white54,
        type: BottomNavigationBarType.fixed,
        currentIndex: _selectedIndex,
        onTap: (idx) => setState(() => _selectedIndex = idx),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.bolt), label: 'Home'),
          BottomNavigationBarItem(
              icon: Icon(Icons.candlestick_chart), label: 'Chart'),
          BottomNavigationBarItem(icon: Icon(Icons.history), label: 'History'),
          BottomNavigationBarItem(
              icon: Icon(Icons.diamond_outlined), label: 'Gold Mine'),
        ],
      ),
    );
  }
}

class HomeScreen extends StatelessWidget {
  final List<GoldSignal> signals;
  final bool isLoading;
  final String lastSyncText;
  final VoidCallback onRefresh;

  const HomeScreen({
    super.key,
    required this.signals,
    required this.isLoading,
    required this.lastSyncText,
    required this.onRefresh,
  });

  List<GoldSignal> _todaysSignals() {
    final now = DateTime.now();
    final todayOnly = DateTime(now.year, now.month, now.day);
    return signals.where((s) {
      final dt = parseSignalDate(s.createdAt);
      if (dt == null) return false;
      return dt.year == todayOnly.year &&
          dt.month == todayOnly.month &&
          dt.day == todayOnly.day;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final liveSignals =
        signals.where((s) => isLiveSignalStatus(s.status)).toList();
    final todayList = _todaysSignals();
    final todayNetPips = computeNetPips(todayList);
    final todayWinRate = computeWinRate(todayList);
    final isPositive = todayNetPips >= 0;
    final isOffline = lastSyncText.startsWith('Offline');

    return RefreshIndicator(
      color: const Color(0xFFF5B727),
      onRefresh: () async => onRefresh(),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5B727).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.diamond,
                    color: Color(0xFFF5B727), size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'DILIGENT GOLD MINE',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: isOffline
                                ? const Color(0xFFEF4444)
                                : const Color(0xFF10B981),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Live 15s Auto-Sync • $lastSyncText',
                          style: TextStyle(
                            fontSize: 12,
                            color: isOffline
                                ? const Color(0xFFEF4444)
                                : const Color(0xFF10B981),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.sync, color: Colors.white70),
                tooltip: 'Sync Now',
                onPressed: onRefresh,
              ),
              IconButton(
                icon: const Icon(Icons.notifications_active,
                    color: Color(0xFFF5B727)),
                tooltip: 'Test Alert Sound',
                onPressed: () {
                  triggerGoldAlert(
                    id: 99999,
                    title: '🔔 DILIGENT GOLD MINE Alerts Active',
                    body:
                        'You will receive instant alerts for XAUUSD entries, TP hits, and closures.',
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1B1E2B), Color(0xFF13151E)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Today's Gold Performance",
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.white70),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Win Rate',
                              style: TextStyle(
                                  fontSize: 12, color: Colors.white54)),
                          const SizedBox(height: 4),
                          Text(
                            '${todayWinRate.toStringAsFixed(0)}%',
                            style: const TextStyle(
                                fontSize: 24, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Total Pips (TP3/SL/Exit)',
                              style: TextStyle(
                                  fontSize: 12, color: Colors.white54)),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(
                                isPositive
                                    ? Icons.trending_up
                                    : Icons.trending_down,
                                color: isPositive
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFFEF4444),
                                size: 22,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${isPositive ? '+' : ''}${todayNetPips.toStringAsFixed(1)}',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  color: isPositive
                                      ? const Color(0xFF10B981)
                                      : const Color(0xFFEF4444),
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
          const SizedBox(height: 22),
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
                  color: const Color(0xFF10B981).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${liveSignals.length} live',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF10B981),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (isLoading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(
                  child: CircularProgressIndicator(color: Color(0xFFF5B727))),
            )
          else if (liveSignals.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: const Color(0xFF13151E),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white12),
              ),
              child: const Center(
                child: Text(
                  'No active signals right now. Auto-scanning every 15s...',
                  style: TextStyle(color: Colors.white60),
                ),
              ),
            )
          else
            ...liveSignals.map((sig) => SignalCard(signal: sig)),
        ],
      ),
    );
  }
}
