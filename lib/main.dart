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
      final bool isConcluded = isHistorySignalStatus(sig.status);

      if (isConcluded) {
        if (!seenSet.contains(createKey)) {
          seenSet.add(createKey);
          updated = true;
        }
        for (final ev in sig.timeline) {
          final String evKey = '${sig.id}_${ev.title}_${ev.timestamp}';
          if (!seenSet.contains(evKey)) {
            seenSet.add(evKey);
            updated = true;
          }
        }
        continue;
      }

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
        final String lowerTitle = ev.title.toLowerCase();
        final bool isClosureEvent = lowerTitle.contains('sl') ||
            lowerTitle.contains('closed') ||
            lowerTitle.contains('completed') ||
            lowerTitle.contains('exited') ||
            lowerTitle.contains('cancel') ||
            lowerTitle.contains('tp3');

        if (!seenSet.contains(evKey)) {
          seenSet.add(evKey);
          updated = true;
          if (!isInitial &&
              !isClosureEvent &&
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

class GoldMineAboutScreen extends StatelessWidget {
  const GoldMineAboutScreen({super.key});

  Future<void> _launchExternal(BuildContext context, String urlStr) async {
    final uri = Uri.parse(urlStr);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open $urlStr')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Gold Mine Engine',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF1B1E2B), Color(0xFF13151E)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
            border:
                Border.all(color: const Color(0xFFF5B727).withOpacity(0.4)),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.diamond, color: Color(0xFFF5B727), size: 26),
                  SizedBox(width: 10),
                  Text(
                    'DILIGENT GOLD MINE',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 12),
              Text(
                'Autonomous XAUUSD multi-timeframe signal engine powered by institutional spot calibration, EMA100 structure filtering, cascade MACD + RSI momentum confirmation, and automated 3-tier TP/SL tracking.',
                style: TextStyle(
                    fontSize: 13, height: 1.5, color: Colors.white70),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFF13151E),
            borderRadius: BorderRadius.circular(18),
            border:
                Border.all(color: const Color(0xFF6348F4).withOpacity(0.45)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.person_pin, color: Color(0xFFF5B727), size: 22),
                  SizedBox(width: 8),
                  Text(
                    'About the Creator',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFF5B727),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'JOHNSON OLUMIDE BOLAJI',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Professional Computer Scientist and Mathematician',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF38BDF8),
                ),
              ),
              const SizedBox(height: 14),
              GestureDetector(
                onTap: () => _launchExternal(
                    context, 'https://www.youtube.com/@LearningRepublicEdu'),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444).withOpacity(0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: const Color(0xFFEF4444).withOpacity(0.4)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.play_circle_fill,
                          color: Color(0xFFEF4444), size: 22),
                      SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'LEARNING REPUBLIC',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              'YouTube • @LearningRepublicEdu',
                              style: TextStyle(
                                  fontSize: 11, color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.open_in_new, size: 16, color: Colors.white70),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1A1D29),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: const BorderSide(color: Colors.white12),
                        ),
                      ),
                      icon: const Icon(Icons.phone,
                          size: 18, color: Color(0xFFF5B727)),
                      label: const Text(
                        '+2347077867765',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      onPressed: () =>
                          _launchExternal(context, 'tel:+2347077867765'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.chat, size: 18),
                      label: const Text(
                        'WhatsApp',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      onPressed: () =>
                          _launchExternal(context, 'https://wa.me/2347036129302'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Center(
                child: Text(
                  'WhatsApp: +2347036129302',
                  style: TextStyle(fontSize: 11, color: Colors.white54),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF13151E),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white12),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Strategy & Execution Rules',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFF5B727)),
              ),
              SizedBox(height: 10),
              Text(
                '• Multi-Timeframe Filter: M30 / M15 EMA100 structure with M30 -> M15 -> M5 -> M1 MACD & RSI cascade.\n'
                '• Target Ladder: TP1 (+30 pips), TP2 (+50 pips), TP3 (+90 pips).\n'
                '• Risk Management: Fixed 40-pip Stop Loss and 27-minute pending order expiration.\n'
                '• 24/7 Cloud Execution: Cloud engine scans live Gold market data every 5 minutes even when your phone is off; mobile app polls every 15 seconds.',
                style: TextStyle(
                    fontSize: 13, height: 1.6, color: Colors.white70),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        GestureDetector(
          onTap: () => _launchExternal(
              context, 'https://github.com/diligentstudyclass-dot/diligent-gold-mine'),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF13151E),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white12),
            ),
            child: const Row(
              children: [
                Icon(Icons.cloud_done, color: Color(0xFF10B981)),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Cloud Feed Status: Connected',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      SizedBox(height: 2),
                      Text(
                          'github.com/diligentstudyclass-dot/diligent-gold-mine',
                          style:
                              TextStyle(fontSize: 12, color: Colors.white54)),
                    ],
                  ),
                ),
                Icon(Icons.open_in_new, size: 16, color: Colors.white54),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class GoldCandle {
  final double open;
  final double high;
  final double low;
  final double close;

  GoldCandle({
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
  static const Map<String, String> _browserHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
    'Accept': 'application/json',
  };

  String _selectedTf = '15m';
  Map<String, List<GoldCandle>> _candlesByTf = {};
  List<GoldCandle> _candles = [];
  List<double> _ema100 = [];
  double _livePrice = 0.0;
  double _prevClose = 0.0;
  bool _loading = true;
  String? _selectedTicketId;
  Timer? _chartTimer;

  double _ema100M30 = 0.0;
  bool _macdM30Pos = false;
  bool _macdM15Pos = false;
  bool _macdM5Pos = false;
  bool _macdM1Pos = false;
  int _rsiM30 = 50;
  int _rsiM15 = 50;
  int _rsiM5 = 50;
  int _rsiM1 = 50;

  @override
  void initState() {
    super.initState();
    _loadChartData();
    _chartTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _loadChartData(silent: true),
    );
  }

  @override
  void dispose() {
    _chartTimer?.cancel();
    super.dispose();
  }

  Future<double?> _fetchInstitutionalSpot() async {
    try {
      final sqRes = await http
          .get(
            Uri.parse(
                'https://forex-data-feed.swissquote.com/public-quotes/bboquotes/instrument/XAU/USD'),
            headers: _browserHeaders,
          )
          .timeout(const Duration(seconds: 8));
      if (sqRes.statusCode == 200) {
        final sqData = json.decode(sqRes.body);
        if (sqData is List && sqData.isNotEmpty) {
          final spreads = sqData[0]['spreadProfilePrices'] as List<dynamic>?;
          if (spreads != null && spreads.isNotEmpty) {
            final bid = (spreads[0]['bid'] as num).toDouble();
            final ask = (spreads[0]['ask'] as num).toDouble();
            final mid = (bid + ask) / 2.0;
            if (mid > 1000.0) return mid;
          }
        }
      }
    } catch (_) {}

    try {
      final gRes = await http
          .get(Uri.parse('https://api.gold-api.com/price/XAU'),
              headers: _browserHeaders)
          .timeout(const Duration(seconds: 8));
      if (gRes.statusCode == 200) {
        final gData = json.decode(gRes.body);
        final px = (gData['price'] as num?)?.toDouble() ?? 0.0;
        if (px > 1000.0) return px;
      }
    } catch (_) {}

    return null;
  }

  List<double> _computeEmaSeries(List<double> closes, int period) {
    if (closes.isEmpty) return [];
    final List<double> out = [];
    final double k = 2.0 / (period + 1);
    double ema = closes.first;
    for (int i = 0; i < closes.length; i++) {
      if (i == 0) {
        ema = closes[i];
      } else {
        ema = (closes[i] * k) + (ema * (1.0 - k));
      }
      out.add(ema);
    }
    return out;
  }

  int _computeRsiLatest(List<double> closes, {int period = 14}) {
    if (closes.length <= period) return 50;
    final List<double> gains = [];
    final List<double> losses = [];
    for (int i = 1; i < closes.length; i++) {
      final diff = closes[i] - closes[i - 1];
      gains.add(diff > 0 ? diff : 0.0);
      losses.add(diff < 0 ? -diff : 0.0);
    }
    double avgGain = gains.take(period).reduce((a, b) => a + b) / period;
    double avgLoss = losses.take(period).reduce((a, b) => a + b) / period;
    for (int i = period; i < gains.length; i++) {
      avgGain = (avgGain * (period - 1) + gains[i]) / period;
      avgLoss = (avgLoss * (period - 1) + losses[i]) / period;
    }
    if (avgLoss == 0) return 100;
    final rs = avgGain / avgLoss;
    return (100.0 - (100.0 / (1.0 + rs))).round();
  }

  bool _computeMacdPositive(List<double> closes) {
    if (closes.length < 26) return true;
    final ema12 = _computeEmaSeries(closes, 12).last;
    final ema26 = _computeEmaSeries(closes, 26).last;
    return (ema12 - ema26) >= 0;
  }

  List<GoldCandle> _parseCandleArray(dynamic rawList) {
    if (rawList is! List) return [];
    final List<GoldCandle> out = [];
    for (final item in rawList) {
      if (item is Map<String, dynamic>) {
        final o = (item['o'] as num?)?.toDouble();
        final h = (item['h'] as num?)?.toDouble();
        final l = (item['l'] as num?)?.toDouble();
        final c = (item['c'] as num?)?.toDouble();
        if (o != null && h != null && l != null && c != null) {
          out.add(GoldCandle(open: o, high: h, low: l, close: c));
        }
      }
    }
    return out;
  }

  void _applySelectedTimeframe(double? spotOverride) {
    final key = _selectedTf.toUpperCase();
    final fullList = _candlesByTf[key] ?? [];
    if (fullList.isEmpty) return;

    final List<GoldCandle> working = List<GoldCandle>.from(fullList);
    if (spotOverride != null && spotOverride > 1000.0) {
      final last = working.last;
      working[working.length - 1] = GoldCandle(
        open: last.open,
        high: math.max(last.high, spotOverride),
        low: math.min(last.low, spotOverride),
        close: spotOverride,
      );
    }

    final closes = working.map((c) => c.close).toList();
    final fullEma = _computeEmaSeries(closes, 100);
    final visibleCount = math.min(36, working.length);
    final visibleCandles = working.sublist(working.length - visibleCount);
    final visibleEma = fullEma.sublist(fullEma.length - visibleCount);

    _candles = visibleCandles;
    _ema100 = visibleEma;
    _livePrice = spotOverride ?? visibleCandles.last.close;
    _prevClose = visibleCandles.length > 1
        ? visibleCandles[visibleCandles.length - 2].close
        : visibleCandles.first.open;
  }

  Future<void> _loadChartData({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);

    Map<String, dynamic>? candlesJson;
    for (final baseUrl in kCandlesFeedUrls) {
      try {
        final cacheBust = DateTime.now().millisecondsSinceEpoch;
        final res = await http
            .get(Uri.parse('$baseUrl?t=$cacheBust'), headers: _browserHeaders)
            .timeout(const Duration(seconds: 10));
        if (res.statusCode == 200) {
          candlesJson = json.decode(res.body) as Map<String, dynamic>;
          break;
        }
      } catch (_) {}
    }

    final double? institutionalSpot = await _fetchInstitutionalSpot();

    if (candlesJson != null) {
      final rawCandlesMap =
          candlesJson['candles'] as Map<String, dynamic>? ?? {};
      final parsedMap = <String, List<GoldCandle>>{
        '1M': _parseCandleArray(rawCandlesMap['1M']),
        '5M': _parseCandleArray(rawCandlesMap['5M']),
        '15M': _parseCandleArray(rawCandlesMap['15M']),
        '30M': _parseCandleArray(rawCandlesMap['30M']),
      };

      final c30 = parsedMap['30M']!.map((e) => e.close).toList();
      final c15 = parsedMap['15M']!.map((e) => e.close).toList();
      final c5 = parsedMap['5M']!.map((e) => e.close).toList();
      final c1 = parsedMap['1M']!.map((e) => e.close).toList();

      final indicators =
          candlesJson['indicators'] as Map<String, dynamic>? ?? {};
      final backendSpot = (candlesJson['live_spot'] as num?)?.toDouble();
      final effectiveSpot = institutionalSpot ?? backendSpot;

      if (mounted) {
        setState(() {
          _candlesByTf = parsedMap;
          _applySelectedTimeframe(effectiveSpot);

          if (c30.isNotEmpty) {
            _ema100M30 = (indicators['ema100_m30'] as num?)?.toDouble() ??
                _computeEmaSeries(c30, 100).last;
            _macdM30Pos = indicators['macd_m30_pos'] is bool
                ? indicators['macd_m30_pos'] as bool
                : _computeMacdPositive(c30);
            _rsiM30 = (indicators['rsi_m30'] as num?)?.toInt() ??
                _computeRsiLatest(c30);
          }
          if (c15.isNotEmpty) {
            _macdM15Pos = indicators['macd_m15_pos'] is bool
                ? indicators['macd_m15_pos'] as bool
                : _computeMacdPositive(c15);
            _rsiM15 = (indicators['rsi_m15'] as num?)?.toInt() ??
                _computeRsiLatest(c15);
          }
          if (c5.isNotEmpty) {
            _macdM5Pos = indicators['macd_m5_pos'] is bool
                ? indicators['macd_m5_pos'] as bool
                : _computeMacdPositive(c5);
            _rsiM5 = (indicators['rsi_m5'] as num?)?.toInt() ??
                _computeRsiLatest(c5);
          }
          if (c1.isNotEmpty) {
            _macdM1Pos = indicators['macd_m1_pos'] is bool
                ? indicators['macd_m1_pos'] as bool
                : _computeMacdPositive(c1);
            _rsiM1 = (indicators['rsi_m1'] as num?)?.toInt() ??
                _computeRsiLatest(c1);
          }
          _loading = false;
        });
      }
      return;
    }

    if (institutionalSpot != null && mounted) {
      setState(() {
        if (_candles.isEmpty) {
          _candles = [
            GoldCandle(
              open: institutionalSpot,
              high: institutionalSpot,
              low: institutionalSpot,
              close: institutionalSpot,
            ),
          ];
          _ema100 = [institutionalSpot];
          _ema100M30 = institutionalSpot;
        } else {
          final last = _candles.last;
          _candles[_candles.length - 1] = GoldCandle(
            open: last.open,
            high: math.max(last.high, institutionalSpot),
            low: math.min(last.low, institutionalSpot),
            close: institutionalSpot,
          );
        }
        _prevClose = _livePrice > 0 ? _livePrice : institutionalSpot;
        _livePrice = institutionalSpot;
        _loading = false;
      });
      return;
    }

    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final liveSignals =
        widget.signals.where((s) => isLiveSignalStatus(s.status)).toList();

    GoldSignal? activeSig;
    if (liveSignals.isNotEmpty) {
      activeSig = liveSignals.firstWhere(
        (s) => s.id == _selectedTicketId,
        orElse: () => liveSignals.first,
      );
    }

    final diff = _livePrice - _prevClose;
    final isUp = diff >= 0;
    const timeframes = ['1m', '5m', '15m', '30m'];

    final double emaM30Dist = _livePrice - _ema100M30;
    final bool isBullStruct = emaM30Dist > 0;

    String activeCascadeTf = 'M30';
    bool activeMacdPos = _macdM30Pos;
    int activeRsi = _rsiM30;
    bool cascadeReady = false;

    final cascadeList = [
      ('M30', _macdM30Pos, _rsiM30),
      ('M15', _macdM15Pos, _rsiM15),
      ('M5', _macdM5Pos, _rsiM5),
      ('M1', _macdM1Pos, _rsiM1),
    ];

    if (isBullStruct) {
      for (final item in cascadeList) {
        if (item.$2 && item.$3 >= 52) {
          cascadeReady = true;
          activeCascadeTf = item.$1;
          activeMacdPos = item.$2;
          activeRsi = item.$3;
          break;
        }
      }
    } else {
      for (final item in cascadeList) {
        if (!item.$2 && item.$3 <= 47) {
          cascadeReady = true;
          activeCascadeTf = item.$1;
          activeMacdPos = item.$2;
          activeRsi = item.$3;
          break;
        }
      }
    }

    String readinessText;
    Color readinessColor;
    if (cascadeReady && isBullStruct) {
      readinessText = 'BUY CONFLUENCE READY ($activeCascadeTf)';
      readinessColor = const Color(0xFF10B981);
    } else if (cascadeReady && !isBullStruct) {
      readinessText = 'SELL CONFLUENCE READY ($activeCascadeTf)';
      readinessColor = const Color(0xFFEF4444);
    } else if (isBullStruct) {
      readinessText = 'Waiting for MACD > 0 & RSI >= 52';
      readinessColor = const Color(0xFFF5B727);
    } else {
      readinessText = 'Waiting for MACD < 0 & RSI <= 47';
      readinessColor = const Color(0xFFF5B727);
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Text(
                        'XAUUSD LIVE SPOT',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      SizedBox(width: 8),
                      Icon(Icons.sensors, color: Color(0xFF10B981), size: 18),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        _livePrice > 0
                            ? _livePrice.toStringAsFixed(2)
                            : 'Loading...',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFF5B727),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_livePrice > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: isUp
                                ? const Color(0xFF10B981).withOpacity(0.18)
                                : const Color(0xFFEF4444).withOpacity(0.18),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${isUp ? '+' : ''}${diff.toStringAsFixed(2)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: isUp
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFFEF4444),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.refresh, color: Colors.white70),
                onPressed: () => _loadChartData(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              ...timeframes.map((tf) {
                final selected = tf == _selectedTf;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(
                      tf.toUpperCase(),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: selected ? Colors.black : Colors.white70,
                      ),
                    ),
                    selected: selected,
                    selectedColor: const Color(0xFFF5B727),
                    backgroundColor: const Color(0xFF1A1D29),
                    onSelected: (_) {
                      setState(() {
                        _selectedTf = tf;
                        if (_candlesByTf.isNotEmpty) {
                          _applySelectedTimeframe(
                              _livePrice > 0 ? _livePrice : null);
                        }
                      });
                      if (_candlesByTf.isEmpty) _loadChartData();
                    },
                  ),
                );
              }),
              const Spacer(),
              const Row(
                children: [
                  Icon(Icons.show_chart, size: 14, color: Color(0xFFF5B727)),
                  SizedBox(width: 4),
                  Text('EMA 100',
                      style: TextStyle(fontSize: 11, color: Colors.white70)),
                ],
              ),
            ],
          ),
          if (liveSignals.length > 1) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF13151E),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white12),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: activeSig?.id,
                  isExpanded: true,
                  dropdownColor: const Color(0xFF1A1D29),
                  iconEnabledColor: const Color(0xFFF5B727),
                  items: liveSignals.map((sig) {
                    return DropdownMenuItem<String>(
                      value: sig.id,
                      child: Text(
                        'Overlay: #${sig.id} • ${sig.orderType} @ ${sig.entry.toStringAsFixed(2)} (${sig.status})',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    );
                  }).toList(),
                  onChanged: (val) => setState(() => _selectedTicketId = val),
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(10, 14, 10, 14),
              decoration: BoxDecoration(
                color: const Color(0xFF13151E),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white12),
              ),
              child: _loading
                  ? const Center(
                      child:
                          CircularProgressIndicator(color: Color(0xFFF5B727)))
                  : _candles.isEmpty
                      ? const Center(
                          child: Text(
                            'Unable to load live candles. Tap refresh.',
                            style: TextStyle(color: Colors.white60),
                          ),
                        )
                      : CustomPaint(
                          painter: _GoldCandlestickPainter(
                            candles: _candles,
                            ema100: _ema100,
                            livePrice: _livePrice,
                            activeSignal: activeSig,
                          ),
                          child: Container(),
                        ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF13151E),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: readinessColor.withOpacity(0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Live Confluence Monitor',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.white70,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: readinessColor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        readinessText,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: readinessColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _indicatorMetric(
                      'EMA 100 (M30)',
                      _livePrice > 0
                          ? '${emaM30Dist >= 0 ? '+' : ''}${emaM30Dist.toStringAsFixed(2)} pts'
                          : '--',
                      emaM30Dist >= 0
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444),
                    ),
                    const SizedBox(width: 8),
                    _indicatorMetric(
                      'MACD ($activeCascadeTf)',
                      _livePrice > 0
                          ? (activeMacdPos ? 'POSITIVE' : 'NEGATIVE')
                          : '--',
                      activeMacdPos
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444),
                    ),
                    const SizedBox(width: 8),
                    _indicatorMetric(
                      'RSI ($activeCascadeTf)',
                      _livePrice > 0 ? '$activeRsi' : '--',
                      activeRsi >= 52
                          ? const Color(0xFF10B981)
                          : (activeRsi <= 47
                              ? const Color(0xFFEF4444)
                              : const Color(0xFFF5B727)),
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

  Widget _indicatorMetric(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1D29),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 10, color: Colors.white54),
            ),
            const SizedBox(height: 3),
            Text(
              value,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GoldCandlestickPainter extends CustomPainter {
  final List<GoldCandle> candles;
  final List<double> ema100;
  final double livePrice;
  final GoldSignal? activeSignal;

  _GoldCandlestickPainter({
    required this.candles,
    required this.ema100,
    required this.livePrice,
    this.activeSignal,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (candles.isEmpty) return;

    double minP = candles.map((c) => c.low).reduce(math.min);
    double maxP = candles.map((c) => c.high).reduce(math.max);

    if (ema100.isNotEmpty) {
      minP = math.min(minP, ema100.reduce(math.min));
      maxP = math.max(maxP, ema100.reduce(math.max));
    }

    if (livePrice > 0) {
      minP = math.min(minP, livePrice);
      maxP = math.max(maxP, livePrice);
    }

    if (activeSignal != null) {
      minP = math.min(
          minP,
          math.min(
              activeSignal!.sl,
              math.min(activeSignal!.entry,
                  math.min(activeSignal!.tp1, activeSignal!.tp3))));
      maxP = math.max(
          maxP,
          math.max(
              activeSignal!.sl,
              math.max(activeSignal!.entry,
                  math.max(activeSignal!.tp1, activeSignal!.tp3))));
    }

    final pad = (maxP - minP) * 0.12 + 0.5;
    minP -= pad;
    maxP += pad;

    const rightMargin = 62.0;
    final chartW = size.width - rightMargin;
    final chartH = size.height;

    double yForPrice(double p) {
      return chartH - ((p - minP) / (maxP - minP)) * chartH;
    }

    final gridPaint = Paint()
      ..color = Colors.white10
      ..strokeWidth = 1;

    for (int i = 0; i <= 4; i++) {
      final y = (chartH / 4) * i;
      canvas.drawLine(Offset(0, y), Offset(chartW, y), gridPaint);
      final priceVal = maxP - ((maxP - minP) / 4) * i;
      final tp = TextPainter(
        text: TextSpan(
          text: priceVal.toStringAsFixed(1),
          style: const TextStyle(color: Colors.white38, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(chartW + 6, y - 6));
    }

    final stepW = chartW / candles.length;
    final bodyW = math.max(2.5, stepW * 0.62);

    for (int i = 0; i < candles.length; i++) {
      final c = candles[i];
      final x = (i * stepW) + (stepW / 2);
      final isBull = c.close >= c.open;
      final color = isBull ? const Color(0xFF10B981) : const Color(0xFFEF4444);

      final paint = Paint()
        ..color = color
        ..strokeWidth = 1.3;

      canvas.drawLine(
        Offset(x, yForPrice(c.high)),
        Offset(x, yForPrice(c.low)),
        paint,
      );

      final top = yForPrice(math.max(c.open, c.close));
      final bottom = yForPrice(math.min(c.open, c.close));
      final rect = Rect.fromLTWH(
        x - bodyW / 2,
        top,
        bodyW,
        math.max(1.5, bottom - top),
      );
      canvas.drawRect(rect, paint..style = PaintingStyle.fill);
    }

    if (ema100.length == candles.length && ema100.length > 1) {
      final emaPath = Path();
      for (int i = 0; i < ema100.length; i++) {
        final x = (i * stepW) + (stepW / 2);
        final y = yForPrice(ema100[i]);
        if (i == 0) {
          emaPath.moveTo(x, y);
        } else {
          emaPath.lineTo(x, y);
        }
      }
      final emaPaint = Paint()
        ..color = const Color(0xFFF5B727)
        ..strokeWidth = 1.6
        ..style = PaintingStyle.stroke;
      canvas.drawPath(emaPath, emaPaint);
    }

    void drawDashedLevel(
      double price,
      Color color,
      String tag, {
      bool alignRight = false,
    }) {
      if (price <= 0) return;
      final y = yForPrice(price);
      final p = Paint()
        ..color = color.withOpacity(0.9)
        ..strokeWidth = 1.2;

      double startX = 0;
      while (startX < chartW) {
        canvas.drawLine(
          Offset(startX, y),
          Offset(math.min(startX + 5, chartW), y),
          p,
        );
        startX += 9;
      }

      final tp = TextPainter(
        text: TextSpan(
          text: ' $tag ',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 9,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final boxX = alignRight ? (chartW - tp.width - 4) : 4.0;
      final pillRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(boxX, y - 13, tp.width, 13),
        const Radius.circular(3),
      );
      canvas.drawRRect(pillRect, Paint()..color = color.withOpacity(0.85));
      tp.paint(canvas, Offset(boxX, y - 12));
    }

    if (activeSignal != null) {
      drawDashedLevel(
        activeSignal!.sl,
        const Color(0xFFEF4444),
        activeSignal!.slAtBe ? 'SL (BE)' : 'SL',
        alignRight: false,
      );
      drawDashedLevel(
        activeSignal!.entry,
        const Color(0xFF38BDF8),
        'ENTRY',
        alignRight: true,
      );
      drawDashedLevel(
        activeSignal!.tp1,
        const Color(0xFF10B981),
        'TP1',
        alignRight: false,
      );
      drawDashedLevel(
        activeSignal!.tp2,
        const Color(0xFF10B981),
        'TP2',
        alignRight: true,
      );
      drawDashedLevel(
        activeSignal!.tp3,
        const Color(0xFF10B981),
        'TP3',
        alignRight: false,
      );
    }

    if (livePrice > 0) {
      final y = yForPrice(livePrice);
      final livePaint = Paint()
        ..color = const Color(0xFF10B981)
        ..strokeWidth = 1.4;
      canvas.drawLine(Offset(0, y), Offset(chartW, y), livePaint);

      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(chartW + 2, y - 9, rightMargin - 4, 18),
        const Radius.circular(4),
      );
      canvas.drawRRect(rect, Paint()..color = const Color(0xFF10B981));

      final tp = TextPainter(
        text: TextSpan(
          text: livePrice.toStringAsFixed(2),
          style: const TextStyle(
            color: Colors.black,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(chartW + 5, y - 6));
    }
  }

  @override
  bool shouldRepaint(covariant _GoldCandlestickPainter oldDelegate) => true;
}
