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
class SignalCard extends StatelessWidget {
  final GoldSignal signal;
  const SignalCard({super.key, required this.signal});

  void _copyValue(BuildContext context, String label, String val) {
    Clipboard.setData(ClipboardData(text: val));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label ($val) copied!'),
        duration: const Duration(seconds: 1),
        backgroundColor: const Color(0xFF1E2230),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isBuy = signal.orderType.toUpperCase().contains('BUY');
    final badgeColor = statusColor(signal.status);
    final isHist = isHistorySignalStatus(signal.status);

    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => SignalDetailScreen(signal: signal)),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF13151E),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5B727).withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Text(
                      '\$',
                      style: TextStyle(
                        color: Color(0xFFF5B727),
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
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
                                fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: isBuy
                                  ? const Color(0xFF10B981).withOpacity(0.2)
                                  : const Color(0xFFEF4444).withOpacity(0.2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              signal.orderType,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isBuy
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFFEF4444),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Created: ${formatTimeOnly12Hour(signal.createdAt)} • #${signal.id}',
                        style: const TextStyle(
                            fontSize: 12, color: Colors.white54),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: badgeColor),
                      ),
                      child: Text(
                        signal.status,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: badgeColor,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Text(
                          '${signal.grade} ',
                          style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFFF5B727),
                              fontWeight: FontWeight.bold),
                        ),
                        ...List.generate(
                          5,
                          (i) => Icon(
                            i < 4 ? Icons.star : Icons.star_border,
                            size: 13,
                            color: const Color(0xFFF5B727),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                _priceBox(
                  context,
                  'Entry',
                  signal.entry.toStringAsFixed(2),
                  Colors.white,
                  isChecked: signal.entryMatched,
                ),
                const SizedBox(width: 8),
                _priceBox(
                  context,
                  'TP1',
                  signal.tp1.toStringAsFixed(2),
                  const Color(0xFF10B981),
                  isChecked: signal.tp1Hit,
                ),
                const SizedBox(width: 8),
                _priceBox(
                  context,
                  signal.slAtBe ? 'SL (BE)' : 'SL',
                  signal.sl.toStringAsFixed(2),
                  signal.slAtBe
                      ? const Color(0xFF38BDF8)
                      : const Color(0xFFEF4444),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _priceBox(
                  context,
                  'TP2',
                  signal.tp2.toStringAsFixed(2),
                  const Color(0xFF10B981),
                  isChecked: signal.tp2Hit,
                ),
                const SizedBox(width: 8),
                _priceBox(
                  context,
                  'TP3',
                  signal.tp3.toStringAsFixed(2),
                  const Color(0xFF10B981),
                  isChecked: signal.tp3Hit,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1D29),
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
                                    fontSize: 10, color: Colors.white54)),
                            const SizedBox(height: 2),
                            Text(signal.timeframe,
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.bold)),
                          ],
                        ),
                        const Icon(Icons.chevron_right,
                            color: Colors.white54, size: 18),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (isHist && signal.closedAt.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Net: ${signal.totalPips >= 0 ? '+' : ''}${signal.totalPips.toStringAsFixed(1)} pips',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: signal.totalPips >= 0
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444),
                    ),
                  ),
                  Text(
                    'Closed: ${formatTimeOnly12Hour(signal.closedAt)}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.white60,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _priceBox(
    BuildContext context,
    String label,
    String value,
    Color valColor, {
    bool isChecked = false,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: () => _copyValue(context, label, value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: isChecked
                ? const Color(0xFF10B981).withOpacity(0.10)
                : const Color(0xFF1A1D29),
            borderRadius: BorderRadius.circular(10),
            border: isChecked
                ? Border.all(color: const Color(0xFF10B981).withOpacity(0.45))
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(label,
                            style: const TextStyle(
                                fontSize: 10, color: Colors.white54)),
                        if (isChecked) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.check_circle,
                              size: 12, color: Color(0xFF10B981)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: valColor,
                      ),
                    ),
                  ],
                ),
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
  final VoidCallback onRefresh;

  const HistoryScreen({
    super.key,
    required this.signals,
    required this.onRefresh,
  });

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  static const String _prefStatusesKey = 'history_filter_statuses';
  static const String _prefStartMsKey = 'history_filter_start_ms';
  static const String _prefEndMsKey = 'history_filter_end_ms';

  final Set<String> _selectedStatuses = {};
  DateTimeRange? _selectedDateRange;

  @override
  void initState() {
    super.initState();
    _loadSavedFilters();
  }

  Future<void> _loadSavedFilters() async {
    final prefs = await SharedPreferences.getInstance();
    final savedStatuses = prefs.getStringList(_prefStatusesKey);
    final startMs = prefs.getInt(_prefStartMsKey);
    final endMs = prefs.getInt(_prefEndMsKey);

    if (!mounted) return;
    setState(() {
      if (savedStatuses != null) {
        _selectedStatuses
          ..clear()
          ..addAll(savedStatuses);
      }
      if (startMs != null && endMs != null) {
        _selectedDateRange = DateTimeRange(
          start: DateTime.fromMillisecondsSinceEpoch(startMs),
          end: DateTime.fromMillisecondsSinceEpoch(endMs),
        );
      }
    });
  }

  Future<void> _saveFilters() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_prefStatusesKey, _selectedStatuses.toList());
    if (_selectedDateRange != null) {
      await prefs.setInt(
          _prefStartMsKey, _selectedDateRange!.start.millisecondsSinceEpoch);
      await prefs.setInt(
          _prefEndMsKey, _selectedDateRange!.end.millisecondsSinceEpoch);
    } else {
      await prefs.remove(_prefStartMsKey);
      await prefs.remove(_prefEndMsKey);
    }
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024, 1, 1),
      lastDate: now.add(const Duration(days: 1)),
      initialDateRange: _selectedDateRange,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFFF5B727),
              onPrimary: Colors.black,
              surface: Color(0xFF13151E),
              onSurface: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() => _selectedDateRange = picked);
      await _saveFilters();
    }
  }

  String _formatShortDate(DateTime dt) {
    final y = dt.year.toString();
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  @override
  Widget build(BuildContext context) {
    final historyBase = widget.signals
        .where((s) => isHistorySignalStatus(s.status))
        .toList();

    final filtered = historyBase.where((s) {
      if (_selectedStatuses.isNotEmpty &&
          !_selectedStatuses.contains(s.status)) {
        return false;
      }
      if (_selectedDateRange != null) {
        final sigDate = parseSignalDate(s.createdAt);
        if (sigDate == null) return false;
        final start = DateTime(
          _selectedDateRange!.start.year,
          _selectedDateRange!.start.month,
          _selectedDateRange!.start.day,
        );
        final end = DateTime(
          _selectedDateRange!.end.year,
          _selectedDateRange!.end.month,
          _selectedDateRange!.end.day,
        );
        if (sigDate.isBefore(start) || sigDate.isAfter(end)) {
          return false;
        }
      }
      return true;
    }).toList();

    final filteredNetPips = computeNetPips(filtered);
    final isPositive = filteredNetPips >= 0;
    const filterOptions = [
      'Completed',
      'Closed',
      'Exited',
      'SL Hit',
      'Cancelled'
    ];
    final hasAnyFilter =
        _selectedStatuses.isNotEmpty || _selectedDateRange != null;

    return RefreshIndicator(
      color: const Color(0xFFF5B727),
      onRefresh: () async => widget.onRefresh(),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Trade History',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.calendar_today,
                  color: _selectedDateRange != null
                      ? const Color(0xFFF5B727)
                      : Colors.white70,
                ),
                tooltip: 'Filter by Date Range',
                onPressed: _pickDateRange,
              ),
              if (hasAnyFilter)
                IconButton(
                  icon: const Icon(Icons.filter_alt_off,
                      color: Color(0xFFEF4444)),
                  tooltip: 'Clear All Filters',
                  onPressed: () async {
                    setState(() {
                      _selectedStatuses.clear();
                      _selectedDateRange = null;
                    });
                    await _saveFilters();
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: filterOptions.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final status = filterOptions[index];
                final isSelected = _selectedStatuses.contains(status);
                return FilterChip(
                  label: Text(
                    status,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isSelected ? Colors.white : Colors.white70,
                    ),
                  ),
                  selected: isSelected,
                  selectedColor: const Color(0xFF6348F4),
                  backgroundColor: const Color(0xFF1A1D29),
                  checkmarkColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: isSelected
                          ? const Color(0xFF6348F4)
                          : Colors.white12,
                    ),
                  ),
                  onSelected: (val) async {
                    setState(() {
                      if (val) {
                        _selectedStatuses.add(status);
                      } else {
                        _selectedStatuses.remove(status);
                      }
                    });
                    await _saveFilters();
                  },
                );
              },
            ),
          ),
          if (_selectedDateRange != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF5B727).withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: const Color(0xFFF5B727).withOpacity(0.4)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Range: ${_formatShortDate(_selectedDateRange!.start)} -> ${_formatShortDate(_selectedDateRange!.end)}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFFF5B727),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  GestureDetector(
                    onTap: () async {
                      setState(() => _selectedDateRange = null);
                      await _saveFilters();
                    },
                    child: const Text(
                      'Clear',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white70,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF13151E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Filtered Trades: ${filtered.length}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: Colors.white70,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Net Pips (TP3/SL/Exit): ${isPositive ? '+' : ''}${filteredNetPips.toStringAsFixed(1)}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: isPositive
                        ? const Color(0xFF10B981)
                        : const Color(0xFFEF4444),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (filtered.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: const Color(0xFF13151E),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white12),
              ),
              child: const Center(
                child: Text(
                  'No historical trades match your selected filter.',
                  style: TextStyle(color: Colors.white60),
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

  Future<void> _launchBroker(BuildContext context, String scheme) async {
    final uri = Uri.parse(scheme);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Broker terminal app not installed on this device.'),
          ),
        );
      }
    }
  }

  void _copy(BuildContext context, String label, String val) {
    Clipboard.setData(ClipboardData(text: val));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label ($val) copied!'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isPos = signal.totalPips >= 0;
    final badgeColor = statusColor(signal.status);
    final isHist = isHistorySignalStatus(signal.status);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0B0F),
        elevation: 0,
        title: const Text('Signal Details',
            style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.copy_all, color: Color(0xFFF5B727)),
            tooltip: 'Copy Full Setup',
            onPressed: () {
              final text =
                  'DILIGENT GOLD MINE • ${signal.pair} ${signal.orderType}\n'
                  'Entry: ${signal.entry}\n'
                  'TP1: ${signal.tp1} | TP2: ${signal.tp2} | TP3: ${signal.tp3}\n'
                  'SL: ${signal.sl}';
              _copy(context, 'Full Setup', text);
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
              color: const Color(0xFF13151E),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${signal.pair} • ${signal.orderType}',
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isHist && signal.closedAt.isNotEmpty
                              ? 'Created: ${formatTo12Hour(signal.createdAt)} • Closed: ${formatTimeOnly12Hour(signal.closedAt)}'
                              : 'Created: ${formatTo12Hour(signal.createdAt)}',
                          style: const TextStyle(
                              fontSize: 12, color: Colors.white54),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: badgeColor),
                      ),
                      child: Text(
                        signal.status,
                        style: TextStyle(
                          color: badgeColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24, color: Colors.white12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Total Pips',
                        style: TextStyle(fontSize: 14, color: Colors.white70)),
                    Text(
                      '${isPos ? '+' : ''}${signal.totalPips.toStringAsFixed(1)}',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: isPos
                            ? const Color(0xFF10B981)
                            : const Color(0xFFEF4444),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.55,
            children: [
              _detailTile(
                context,
                'Entry',
                signal.entry.toStringAsFixed(2),
                Colors.white,
                isChecked: signal.entryMatched,
              ),
              _detailTile(
                context,
                'TP1',
                signal.tp1.toStringAsFixed(2),
                const Color(0xFF10B981),
                isChecked: signal.tp1Hit,
              ),
              _detailTile(
                context,
                'TP2',
                signal.tp2.toStringAsFixed(2),
                const Color(0xFF10B981),
                isChecked: signal.tp2Hit,
              ),
              _detailTile(
                context,
                'TP3',
                signal.tp3.toStringAsFixed(2),
                const Color(0xFF10B981),
                isChecked: signal.tp3Hit,
              ),
              _detailTile(
                context,
                signal.slAtBe ? 'SL (BE)' : 'SL',
                signal.sl.toStringAsFixed(2),
                signal.slAtBe
                    ? const Color(0xFF38BDF8)
                    : const Color(0xFFEF4444),
              ),
              _detailTile(
                context,
                'Grade',
                signal.grade,
                const Color(0xFFF5B727),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Text('Trade Timeline',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF13151E),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              children: signal.timeline.asMap().entries.map((entry) {
                final idx = entry.key;
                final ev = entry.value;
                final isLast = idx == signal.timeline.length - 1;
                final dotColor = ev.isLoss
                    ? const Color(0xFFEF4444)
                    : const Color(0xFF10B981);

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      children: [
                        Icon(
                          ev.isLoss ? Icons.cancel : Icons.check_circle,
                          color: dotColor,
                          size: 20,
                        ),
                        if (!isLast)
                          Container(width: 2, height: 28, color: dotColor),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ev.title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  formatTo12Hour(ev.timestamp),
                                  style: const TextStyle(
                                      fontSize: 12, color: Colors.white54),
                                ),
                              ],
                            ),
                            if (ev.pips.isNotEmpty)
                              Text(
                                ev.pips,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: dotColor,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 20),
          const Text('Why AI Likes This Trade',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Row(
            children: [
              _factorChip(Icons.show_chart, 'Structure & Trend',
                  signal.structureTrend),
              const SizedBox(width: 8),
              _factorChip(Icons.analytics, 'MACD', signal.macdText),
              const SizedBox(width: 8),
              _factorChip(Icons.speed, 'RSI', signal.rsiText),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF13151E),
              borderRadius: BorderRadius.circular(16),
              border:
                  Border.all(color: const Color(0xFF6348F4).withOpacity(0.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'AI Analysis',
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFF5B727)),
                ),
                const SizedBox(height: 8),
                Text(
                  signal.aiAnalysis,
                  style: const TextStyle(
                      fontSize: 13, height: 1.5, color: Colors.white70),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6348F4),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.candlestick_chart),
                  label: const Text('Open MT4',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: () => _launchBroker(context, 'metatrader4://'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFF5B727),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.show_chart),
                  label: const Text('Open MT5',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: () => _launchBroker(context, 'metatrader5://'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _detailTile(
    BuildContext context,
    String title,
    String val,
    Color color, {
    bool isChecked = false,
  }) {
    return GestureDetector(
      onTap: () => _copy(context, title, val),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isChecked
              ? const Color(0xFF10B981).withOpacity(0.10)
              : const Color(0xFF13151E),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isChecked
                ? const Color(0xFF10B981).withOpacity(0.5)
                : Colors.white12,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(title,
                    style:
                        const TextStyle(fontSize: 11, color: Colors.white54)),
                if (isChecked) ...[
                  const SizedBox(width: 4),
                  const Icon(Icons.check_circle,
                      size: 13, color: Color(0xFF10B981)),
                ],
              ],
            ),
            const SizedBox(height: 4),
            Text(val,
                style: TextStyle(
                    fontSize: 14, fontWeight: FontWeight.bold, color: color)),
          ],
        ),
      ),
    );
  }

  Widget _factorChip(IconData icon, String heading, String body) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF13151E),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 16, color: const Color(0xFFF5B727)),
            const SizedBox(height: 6),
            Text(heading,
                style:
                    const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
            const SizedBox(height: 3),
            Text(
              body,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, color: Colors.white60),
            ),
          ],
        ),
      ),
    );
  }
}
