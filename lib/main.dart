import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

const String kSignalsUrl =
    'https://raw.githubusercontent.com/diligentstudyclass-dot/diligent-gold-mine/main/signals.json';

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

Future<void> initNotifications() async {
  const AndroidInitializationSettings androidInit =
      AndroidInitializationSettings('@mipmap/ic_launcher');
  const InitializationSettings initSettings =
      InitializationSettings(android: androidInit);
  await flutterLocalNotificationsPlugin.initialize(initSettings);

  final androidPlugin =
      flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
  await androidPlugin?.requestNotificationsPermission();
}

Future<void> showSignalAlert(String title, String body) async {
  const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
    'gold_signals_channel',
    'XAUUSD Gold Signals',
    channelDescription: 'Real-time alerts for DILIGENT GOLD MINE',
    importance: Importance.max,
    priority: Priority.high,
    playSound: true,
    enableVibration: true,
  );
  const NotificationDetails details = NotificationDetails(android: androidDetails);
  await flutterLocalNotificationsPlugin.show(
    DateTime.now().millisecondsSinceEpoch ~/ 1000,
    title,
    body,
    details,
  );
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
        scaffoldBackgroundColor: const Color(0xFF120B1E),
        cardColor: const Color(0xFF1D142E),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFFFC107),
          secondary: Color(0xFF9C27B0),
          surface: Color(0xFF1D142E),
        ),
      ),
      home: const MainNavigationScreen(),
    );
  }
}

String formatTo12Hour(String raw) {
  if (raw.isEmpty || raw == 'Active') return raw;
  final regex24 = RegExp(r'(\b\d{1,2}):(\d{2})(?!\s*[AaPp][Mm])');
  return raw.replaceAllMapped(regex24, (match) {
    int hour = int.tryParse(match.group(1)!) ?? 0;
    final minute = match.group(2)!;
    final suffix = hour >= 12 ? 'PM' : 'AM';
    int hour12 = hour % 12;
    if (hour12 == 0) hour12 = 12;
    return '$hour12:$minute $suffix';
  });
}

DateTime? parseSignalDate(Map<String, dynamic> sig) {
  final iso = sig['created_iso']?.toString();
  if (iso != null && iso.isNotEmpty) {
    final parsed = DateTime.tryParse(iso);
    if (parsed != null) return parsed.toLocal();
  }
  final created = sig['created_at']?.toString() ?? '';
  const months = {
    'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4, 'May': 5, 'Jun': 6,
    'Jul': 7, 'Aug': 8, 'Sep': 9, 'Oct': 10, 'Nov': 11, 'Dec': 12
  };
  final match = RegExp(r'([A-Za-z]{3})\s+(\d{1,2})').firstMatch(created);
  if (match != null) {
    final m = months[match.group(1)] ?? DateTime.now().month;
    final d = int.tryParse(match.group(2)!) ?? DateTime.now().day;
    return DateTime(DateTime.now().year, m, d);
  }
  return null;
}

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _selectedIndex = 0;
  bool _isLoading = true;
  String? _errorMessage;
  List<dynamic> _signals = [];
  Timer? _pollTimer;
  String? _lastKnownSignature;

  @override
  void initState() {
    super.initState();
    _fetchSignals(isBackground: false);
    _pollTimer = Timer.periodic(
      const Duration(seconds: 60),
      (_) => _fetchSignals(isBackground: true),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchSignals({bool isBackground = false}) async {
    if (!isBackground) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }
    try {
      final uri = Uri.parse('$kSignalsUrl?t=${DateTime.now().millisecondsSinceEpoch}');
      final response = await http.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final List<dynamic> fetched = data['signals'] ?? [];

        if (fetched.isNotEmpty) {
          final top = fetched.first;
          final sigKey = '${top['ticket']}_${top['status']}_${top['tp1_hit']}_${top['tp2_hit']}_${top['tp3_hit']}';
          if (_lastKnownSignature != null && _lastKnownSignature != sigKey) {
            await showSignalAlert(
              'XAUUSD ${top['order_type']} (${top['status']})',
              'Ticket ${top['ticket']} • Entry: ${top['entry']} • Pips: ${top['total_pips']}',
            );
          }
          _lastKnownSignature = sigKey;
        }

        if (mounted) {
          setState(() {
            _signals = fetched;
            _isLoading = false;
            _errorMessage = null;
          });
        }
      } else {
        throw Exception('HTTP ${response.statusCode}');
      }
    } catch (_) {
      if (mounted && !isBackground) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Check your internet connection and pull to refresh.';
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
            errorMessage: _errorMessage,
            onRefresh: () => _fetchSignals(isBackground: false),
          ),
          HistoryScreen(
            signals: _signals,
            isLoading: _isLoading,
            onRefresh: () => _fetchSignals(isBackground: false),
          ),
          const AboutGoldMineScreen(),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: const Color(0xFF180F26),
        selectedItemColor: const Color(0xFFFFC107),
        unselectedItemColor: Colors.white54,
        currentIndex: _selectedIndex,
        onTap: (index) => setState(() => _selectedIndex = index),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_filled), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.history), label: 'History'),
          BottomNavigationBarItem(icon: Icon(Icons.diamond_outlined), label: 'Gold Mine'),
        ],
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final List<dynamic> signals;
  final bool isLoading;
  final String? errorMessage;
  final Future<void> Function() onRefresh;

  const HomeScreen({
    super.key,
    required this.signals,
    required this.isLoading,
    required this.errorMessage,
    required this.onRefresh,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _selectedGrade = 'All';

  Map<String, String> _calcTodaysPerformance() {
    final now = DateTime.now();
    final todaysClosed = widget.signals.where((s) {
      final status = s['status']?.toString() ?? '';
      if (status != 'Completed' && status != 'Closed' && status != 'SL Hit') {
        return false;
      }
      final dt = parseSignalDate(s);
      if (dt == null) return false;
      return dt.year == now.year && dt.month == now.month && dt.day == now.day;
    }).toList();

    if (todaysClosed.isEmpty) {
      return {'winRate': '0%', 'totalPips': '+0.0'};
    }

    int wins = 0;
    double pips = 0.0;
    for (final s in todaysClosed) {
      final st = s['status']?.toString() ?? '';
      if (st == 'Completed' || st == 'Closed') wins++;
      final rawPips = s['total_pips']?.toString().replaceAll('+', '') ?? '0';
      pips += double.tryParse(rawPips) ?? 0.0;
    }

    final winRate = '${((wins / todaysClosed.length) * 100).round()}%';
    final pipsStr = pips >= 0 ? '+${pips.toStringAsFixed(1)}' : pips.toStringAsFixed(1);
    return {'winRate': winRate, 'totalPips': pipsStr};
  }

  @override
  Widget build(BuildContext context) {
    final activeSignals = widget.signals.where((s) {
      final isActive = s['status'] == 'Active';
      final gradeMatch = _selectedGrade == 'All' || s['grade'] == _selectedGrade;
      return isActive && gradeMatch;
    }).toList();

    final todayPerf = _calcTodaysPerformance();

    return SafeArea(
      child: RefreshIndicator(
        color: const Color(0xFFFFC107),
        onRefresh: widget.onRefresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFC107).withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.diamond, color: Color(0xFFFFC107), size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Flexible(
                            child: Text(
                              'DILIGENT GOLD MINE',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.green.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              '100% FREE',
                              style: TextStyle(color: Colors.greenAccent, fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      const Text(
                        'XAUUSD Exclusive Gold Signals',
                        style: TextStyle(color: Colors.white60, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.notifications_active, color: Color(0xFFFFC107)),
                  tooltip: 'Test Push Alert',
                  onPressed: () {
                    showSignalAlert(
                      'DILIGENT GOLD MINE Alert Active',
                      'You will receive sound & vibration alerts for live XAUUSD signals.',
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, color: Colors.white70),
                  onPressed: widget.onRefresh,
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1D142E),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Today's Gold Performance",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _StatBox(
                          icon: Icons.emoji_events,
                          iconColor: const Color(0xFFFFC107),
                          label: 'Win Rate',
                          value: todayPerf['winRate']!,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _StatBox(
                          icon: Icons.trending_up,
                          iconColor: Colors.greenAccent,
                          label: 'Total Pips',
                          value: todayPerf['totalPips']!,
                          valueColor: todayPerf['totalPips']!.startsWith('-')
                              ? Colors.redAccent
                              : Colors.greenAccent,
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
                  'Active XAUUSD Signals',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.filter_list, color: Color(0xFFFFC107)),
                  color: const Color(0xFF251A3A),
                  onSelected: (val) => setState(() => _selectedGrade = val),
                  itemBuilder: (_) => ['All', 'A+', 'A', 'B', 'C']
                      .map((g) => PopupMenuItem(value: g, child: Text('Confidence: $g')))
                      .toList(),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (widget.isLoading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator(color: Color(0xFFFFC107))),
              )
            else if (widget.errorMessage != null)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(widget.errorMessage!, style: const TextStyle(color: Colors.redAccent)),
              )
            else if (activeSignals.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFF1D142E),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.show_chart, color: Colors.white38, size: 36),
                    SizedBox(height: 8),
                    Text('No active gold signals right now', style: TextStyle(fontWeight: FontWeight.bold)),
                    SizedBox(height: 4),
                    Text(
                      'Pull down to refresh or check History for closed XAUUSD setups.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  ],
                ),
              )
            else
              ...activeSignals.map((sig) => SignalCard(signal: sig)),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [const Color(0xFFFFC107).withOpacity(0.18), const Color(0xFF1D142E)],
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFFFC107).withOpacity(0.3)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.lock_open, color: Color(0xFFFFC107), size: 28),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('All VIP Gold Signals Unlocked', style: TextStyle(fontWeight: FontWeight.bold)),
                        SizedBox(height: 2),
                        Text(
                          'Full Entry, TP1, TP2, TP3, Break Even SL & AI analysis at \$0 cost.',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HistoryScreen extends StatefulWidget {
  final List<dynamic> signals;
  final bool isLoading;
  final Future<void> Function() onRefresh;

  const HistoryScreen({
    super.key,
    required this.signals,
    required this.isLoading,
    required this.onRefresh,
  });

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _gradeFilter = 'All';
  String _statusFilter = 'All';
  String _timeRange = 'All Time';
  DateTimeRange? _customRange;

  String _fmtDate(DateTime d) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  Future<void> _pickCustomDateRange(StateSetter? modalSetState) async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024, 1, 1),
      lastDate: DateTime(2030, 12, 31),
      initialDateRange: _customRange ??
          DateTimeRange(start: now.subtract(const Duration(days: 7)), end: now),
      builder: (ctx, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFF9C27B0),
              onPrimary: Colors.white,
              secondary: Color(0xFF00E5FF),
              surface: Color(0xFF1D142E),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _timeRange = 'Custom';
        _customRange = picked;
      });
      modalSetState?.call(() {});
    }
  }

  void _openFilterSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1D142E),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, modalSetState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Filter Gold History', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _gradeFilter = 'All';
                            _statusFilter = 'All';
                            _timeRange = 'All Time';
                            _customRange = null;
                          });
                          modalSetState(() {});
                        },
                        child: const Text('Reset', style: TextStyle(color: Color(0xFF9C27B0))),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text('Confidence Grade', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: ['All', 'A+', 'A', 'B', 'C'].map((g) {
                      final selected = _gradeFilter == g;
                      return ChoiceChip(
                        label: Text(g),
                        selected: selected,
                        selectedColor: const Color(0xFF9C27B0),
                        onSelected: (_) {
                          setState(() => _gradeFilter = g);
                          modalSetState(() {});
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  const Text('History Status', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: ['All', 'Completed', 'Closed', 'SL Hit', 'Cancelled'].map((st) {
                      final selected = _statusFilter == st;
                      return ChoiceChip(
                        label: Text(st == 'Closed' ? 'Closed (BE)' : st),
                        selected: selected,
                        selectedColor: const Color(0xFF9C27B0),
                        onSelected: (_) {
                          setState(() => _statusFilter = st);
                          modalSetState(() {});
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  const Text('Time Range', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: ['Custom', 'Last 7 Days', 'Last 30 Days', 'All Time'].map((tr) {
                      final selected = _timeRange == tr;
                      return ChoiceChip(
                        label: Text(tr),
                        selected: selected,
                        selectedColor: const Color(0xFF9C27B0),
                        onSelected: (_) async {
                          if (tr == 'Custom') {
                            await _pickCustomDateRange(modalSetState);
                          } else {
                            setState(() => _timeRange = tr);
                            modalSetState(() {});
                          }
                        },
                      );
                    }).toList(),
                  ),
                  if (_timeRange == 'Custom' && _customRange != null) ...[
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: () => _pickCustomDateRange(modalSetState),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF120B1E),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF9C27B0)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${_fmtDate(_customRange!.start)}  ->  ${_fmtDate(_customRange!.end)}',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            const Icon(Icons.calendar_month, color: Color(0xFF9C27B0), size: 20),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF9C27B0),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Apply Filter', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                  ),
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
    final historyPool = widget.signals.where((s) {
      final st = s['status']?.toString() ?? '';
      return st == 'Closed' || st == 'Cancelled' || st == 'SL Hit' || st == 'Completed';
    }).toList();

    final filtered = historyPool.where((s) {
      final gradeOk = _gradeFilter == 'All' || s['grade'] == _gradeFilter;
      final statusOk = _statusFilter == 'All' || s['status'] == _statusFilter;
      if (!gradeOk || !statusOk) return false;

      if (_timeRange == 'All Time') return true;
      final dt = parseSignalDate(s);
      if (dt == null) return true;

      final now = DateTime.now();
      if (_timeRange == 'Last 7 Days') {
        return dt.isAfter(now.subtract(const Duration(days: 7)));
      } else if (_timeRange == 'Last 30 Days') {
        return dt.isAfter(now.subtract(const Duration(days: 30)));
      } else if (_timeRange == 'Custom' && _customRange != null) {
        final start = DateTime(_customRange!.start.year, _customRange!.start.month, _customRange!.start.day);
        final end = DateTime(_customRange!.end.year, _customRange!.end.month, _customRange!.end.day, 23, 59, 59);
        return !dt.isBefore(start) && !dt.isAfter(end);
      }
      return true;
    }).toList();

    final scored = filtered.where((s) => s['status'] != 'Cancelled').toList();
    final wins = scored.where((s) => s['status'] == 'Completed' || s['status'] == 'Closed').length;
    double pips = 0.0;
    for (final s in scored) {
      pips += double.tryParse(s['total_pips']?.toString().replaceAll('+', '') ?? '0') ?? 0.0;
    }
    final winRate = scored.isEmpty ? '0%' : '${((wins / scored.length) * 100).toStringAsFixed(1)}%';
    final pipsStr = pips >= 0 ? '+${pips.toStringAsFixed(1)}' : pips.toStringAsFixed(1);

    return SafeArea(
      child: RefreshIndicator(
        color: const Color(0xFFFFC107),
        onRefresh: widget.onRefresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('History', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.calendar_month, color: Color(0xFFFFC107)),
                      onPressed: () => _pickCustomDateRange(null),
                    ),
                    IconButton(
                      icon: const Icon(Icons.filter_alt, color: Color(0xFF9C27B0)),
                      onPressed: _openFilterSheet,
                    ),
                  ],
                ),
              ],
            ),
            if (_timeRange != 'All Time')
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF251A3A),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _timeRange == 'Custom' && _customRange != null
                          ? '${_fmtDate(_customRange!.start)} - ${_fmtDate(_customRange!.end)}'
                          : _timeRange,
                      style: const TextStyle(fontSize: 12, color: Colors.white),
                    ),
                    GestureDetector(
                      onTap: () => setState(() {
                        _timeRange = 'All Time';
                        _customRange = null;
                      }),
                      child: const Text('Clear', style: TextStyle(color: Color(0xFFFFC107), fontSize: 12)),
                    ),
                  ],
                ),
              ),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1D142E),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Performance Overview', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _StatBox(
                          icon: Icons.bolt,
                          iconColor: Colors.lightBlueAccent,
                          label: 'Total Signals',
                          value: '${filtered.length}',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _StatBox(
                          icon: Icons.emoji_events,
                          iconColor: const Color(0xFFFFC107),
                          label: 'Win Rate',
                          value: winRate,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _StatBox(
                          icon: Icons.trending_up,
                          iconColor: Colors.greenAccent,
                          label: 'Total Pips',
                          value: pipsStr,
                          valueColor: pips >= 0 ? Colors.greenAccent : Colors.redAccent,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _StatBox(
                          icon: Icons.calendar_today,
                          iconColor: Colors.purpleAccent,
                          label: 'Profitable Days',
                          value: pips > 0 ? '1/1' : '0/1',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const Text('Closed XAUUSD Signals', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 10),
            if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(
                  child: Text('No closed signals match the selected filter.', style: TextStyle(color: Colors.white54)),
                ),
              )
            else
              ...filtered.map((sig) => SignalCard(signal: sig)),
          ],
        ),
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final Color valueColor;

  const _StatBox({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    this.valueColor = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF140D22),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: iconColor, size: 22),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11)),
              const SizedBox(height: 2),
              Text(value, style: TextStyle(color: valueColor, fontWeight: FontWeight.bold, fontSize: 16)),
            ],
          ),
        ],
      ),
    );
  }
}

class SignalCard extends StatelessWidget {
  final Map<String, dynamic> signal;

  const SignalCard({super.key, required this.signal});

  Color _statusColor(String status) {
    switch (status) {
      case 'Completed':
        return Colors.greenAccent;
      case 'Closed':
        return Colors.amberAccent;
      case 'SL Hit':
        return Colors.redAccent;
      case 'Cancelled':
        return Colors.grey;
      default:
        return const Color(0xFF00E5FF);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = signal['status']?.toString() ?? 'Active';
    final statusColor = _statusColor(status);
    final isBuy = (signal['order_type']?.toString() ?? '').contains('BUY');
    final displayStatus = status == 'Closed' ? 'Closed (BE)' : status;

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => SignalDetailScreen(signal: signal)),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF1D142E),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  radius: 14,
                  backgroundColor: Color(0xFFFFC107),
                  child: Icon(Icons.monetization_on, color: Colors.black, size: 18),
                ),
                const SizedBox(width: 8),
                const Text('XAUUSD', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (isBuy ? Colors.green : Colors.red).withOpacity(0.2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    signal['order_type'] ?? 'BUY STOP',
                    style: TextStyle(
                      color: isBuy ? Colors.greenAccent : Colors.redAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    displayStatus,
                    style: TextStyle(color: statusColor, fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Ticket: ${signal['ticket']} • Grade: ${signal['grade']}',
              style: const TextStyle(color: Colors.white60, fontSize: 12),
            ),
            const SizedBox(height: 4),
            Text(
              'Entry: ${signal['entry']}  •  SL: ${signal['sl']}',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _TpPill(label: 'TP1: ${signal['tp1']}', hit: signal['tp1_hit'] == true),
                const SizedBox(width: 6),
                _TpPill(label: 'TP2: ${signal['tp2']}', hit: signal['tp2_hit'] == true),
                const SizedBox(width: 6),
                _TpPill(label: 'TP3: ${signal['tp3']}', hit: signal['tp3_hit'] == true),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                formatTo12Hour(signal['created_at']?.toString() ?? ''),
                style: const TextStyle(color: Colors.white38, fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TpPill extends StatelessWidget {
  final String label;
  final bool hit;

  const _TpPill({required this.label, required this.hit});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
        decoration: BoxDecoration(
          color: hit ? Colors.green.withOpacity(0.22) : const Color(0xFF140D22),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: hit ? Colors.greenAccent : Colors.white12),
        ),
        child: Text(
          hit ? '$label ✓' : label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: hit ? Colors.greenAccent : Colors.white70,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class SignalDetailScreen extends StatelessWidget {
  final Map<String, dynamic> signal;

  const SignalDetailScreen({super.key, required this.signal});

  void _copy(BuildContext context, String label, String val) {
    Clipboard.setData(ClipboardData(text: val));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label ($val) copied!'),
        duration: const Duration(seconds: 1),
        backgroundColor: const Color(0xFF2B1E42),
      ),
    );
  }

  Future<void> _openTerminal(
      BuildContext context, String scheme, String storePackage, String label) async {
    final appUri = Uri.parse(scheme);
    if (await canLaunchUrl(appUri)) {
      await launchUrl(appUri, mode: LaunchMode.externalApplication);
      return;
    }
    final storeUri =
        Uri.parse('https://play.google.com/store/apps/details?id=$storePackage');
    if (await canLaunchUrl(storeUri)) {
      await launchUrl(storeUri, mode: LaunchMode.externalApplication);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$label app is not installed on this device.')),
      );
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Completed':
        return Colors.greenAccent;
      case 'Closed':
        return Colors.amberAccent;
      case 'SL Hit':
        return Colors.redAccent;
      case 'Cancelled':
        return Colors.grey;
      default:
        return const Color(0xFF00E5FF);
    }
  }

  Widget _buildGridCell({
    required BuildContext context,
    required String label,
    required String value,
    Color valueColor = Colors.white,
    bool showCheck = false,
    bool showCopy = true,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: showCopy ? () => _copy(context, label, value) : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    value,
                    style: TextStyle(
                      color: valueColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 15.5,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (showCheck) ...[
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.check_circle_outline,
                    color: Colors.greenAccent,
                    size: 16,
                  ),
                ],
                if (showCopy) ...[
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.copy_rounded,
                    color: Colors.white70,
                    size: 15,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<dynamic> timeline = signal['timeline'] ?? [];
    final status = signal['status']?.toString() ?? 'Active';
    final displayStatus = status == 'Closed' ? 'Closed (BE)' : status;
    final statusColor = _statusColor(status);
    final isBuy = (signal['order_type']?.toString() ?? '').contains('BUY');
    final totalPips = signal['total_pips']?.toString() ?? '+0.0';
    final isNegativePips = totalPips.startsWith('-');
    final entryMatched =
        signal['entry_matched'] == true || status == 'Completed' || status == 'Closed' || status == 'SL Hit';

    return Scaffold(
      backgroundColor: const Color(0xFF100A1C),
      body: SafeArea(
        child: Column(
          children: [
            // Custom Top Navigation Bar matching reference
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  InkWell(
                    onTap: () => Navigator.pop(context),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1D152E),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: const Icon(Icons.chevron_left, color: Colors.white, size: 26),
                    ),
                  ),
                  const Text(
                    'Signal Details',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                  ),
                  InkWell(
                    onTap: () {
                      final shareText =
                          'DILIGENT GOLD MINE • XAUUSD ${signal['order_type']}\n'
                          'Entry: ${signal['entry']} | SL: ${signal['sl']}\n'
                          'TP1: ${signal['tp1']} | TP2: ${signal['tp2']} | TP3: ${signal['tp3']}\n'
                          'Status: $displayStatus ($totalPips Pips)';
                      _copy(context, 'Signal Summary', shareText);
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1D152E),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: const Icon(Icons.ios_share_rounded, color: Colors.white, size: 20),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  // 1. Header Card: Gold Icon + XAUUSD + Order Badge + Timestamp + Outlined Status Pill
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF181126),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFC107).withOpacity(0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.grid_view_rounded, color: Color(0xFFFFC107), size: 26),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Text(
                                    'XAUUSD',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: (isBuy ? Colors.green : Colors.red).withOpacity(0.18),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: (isBuy ? Colors.greenAccent : Colors.redAccent).withOpacity(0.4),
                                      ),
                                    ),
                                    child: Text(
                                      signal['order_type'] ?? 'BUY STOP',
                                      style: TextStyle(
                                        color: isBuy ? Colors.greenAccent : Colors.redAccent,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text(
                                formatTo12Hour(signal['created_at']?.toString() ?? ''),
                                style: const TextStyle(color: Colors.white54, fontSize: 12.5),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: statusColor.withOpacity(0.10),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: statusColor.withOpacity(0.55)),
                          ),
                          child: Text(
                            displayStatus,
                            style: TextStyle(
                              color: statusColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 2. Total Pips Banner Card
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF181126),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Total Pips',
                          style: TextStyle(color: Colors.white70, fontSize: 15, fontWeight: FontWeight.w500),
                        ),
                        Text(
                          totalPips,
                          style: TextStyle(
                            color: isNegativePips ? Colors.redAccent : Colors.greenAccent,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 3. 3x2 Trade Levels Grid Card (Entry, TP1, TP2 / TP3, SL, Status)
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xFF181126),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            _buildGridCell(
                              context: context,
                              label: 'Entry',
                              value: '${signal['entry']}',
                              valueColor: Colors.white,
                              showCheck: entryMatched,
                            ),
                            const SizedBox(width: 8),
                            _buildGridCell(
                              context: context,
                              label: 'TP1',
                              value: '${signal['tp1']}',
                              valueColor: Colors.greenAccent,
                              showCheck: signal['tp1_hit'] == true,
                            ),
                            const SizedBox(width: 8),
                            _buildGridCell(
                              context: context,
                              label: 'TP2',
                              value: '${signal['tp2']}',
                              valueColor: Colors.greenAccent,
                              showCheck: signal['tp2_hit'] == true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            _buildGridCell(
                              context: context,
                              label: 'TP3',
                              value: '${signal['tp3']}',
                              valueColor: Colors.greenAccent,
                              showCheck: signal['tp3_hit'] == true,
                            ),
                            const SizedBox(width: 8),
                            _buildGridCell(
                              context: context,
                              label: signal['tp1_hit'] == true ? 'SL (BE)' : 'SL',
                              value: '${signal['sl']}',
                              valueColor: signal['tp1_hit'] == true ? Colors.amberAccent : Colors.redAccent,
                              showCheck: false,
                            ),
                            const SizedBox(width: 8),
                            _buildGridCell(
                              context: context,
                              label: 'Status',
                              value: displayStatus,
                              valueColor: Colors.white,
                              showCheck: false,
                              showCopy: false,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 4. Vertical Connected Trade Timeline Card
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xFF181126),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Trade Timeline',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 16),
                        ...List.generate(timeline.length, (index) {
                          final item = timeline[index];
                          final isLast = index == timeline.length - 1;
                          final eventName = item['event']?.toString() ?? '';
                          final eventTime = formatTo12Hour(item['time']?.toString() ?? '');
                          final eventPips = item['pips']?.toString() ?? '';
                          final isLossEvent = eventName.contains('SL Hit') || eventName.contains('Cancelled');
                          final nodeColor = isLossEvent ? Colors.redAccent : Colors.greenAccent;

                          return IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 28,
                                  child: Column(
                                    children: [
                                      Container(
                                        width: 24,
                                        height: 24,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: nodeColor.withOpacity(0.15),
                                          border: Border.all(color: nodeColor, width: 1.6),
                                        ),
                                        child: Icon(
                                          isLossEvent ? Icons.close : Icons.check,
                                          color: nodeColor,
                                          size: 14,
                                        ),
                                      ),
                                      if (!isLast)
                                        Expanded(
                                          child: Container(
                                            width: 2,
                                            color: Colors.greenAccent.withOpacity(0.55),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Padding(
                                    padding: EdgeInsets.only(bottom: isLast ? 4 : 18),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                eventName,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14.5,
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                eventTime,
                                                style: const TextStyle(
                                                  color: Colors.white54,
                                                  fontSize: 12.5,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (eventPips.isNotEmpty)
                                          Text(
                                            eventPips,
                                            style: TextStyle(
                                              color: eventPips.startsWith('-')
                                                  ? Colors.redAccent
                                                  : Colors.greenAccent,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 5. AI Summary Glow Card
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF1F1633), Color(0xFF2B1742)],
                      ),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFF9C27B0).withOpacity(0.35)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Row(
                                    children: [
                                      Icon(Icons.auto_awesome, color: Color(0xFFCE93D8), size: 18),
                                      SizedBox(width: 6),
                                      Text(
                                        'AI Summary',
                                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    signal['ai_summary']?.toString() ??
                                        signal['structure_trend']?.toString() ??
                                        '',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 13.5,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: const SweepGradient(
                                  colors: [
                                    Color(0xFF00E5FF),
                                    Color(0xFF9C27B0),
                                    Color(0xFFFFC107),
                                    Color(0xFF00E5FF),
                                  ],
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF9C27B0).withOpacity(0.45),
                                    blurRadius: 14,
                                  ),
                                ],
                              ),
                              padding: const EdgeInsets.all(4),
                              child: Container(
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(0xFF160E26),
                                ),
                                child: const Center(
                                  child: Text(
                                    'AI',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 18,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const Divider(color: Colors.white12, height: 24),
                        Text(
                          'Indicators: ${signal['macd'] ?? ''} • ${signal['rsi'] ?? ''}',
                          style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Volatility: ${signal['volatility'] ?? ''}',
                          style: const TextStyle(color: Colors.white60, fontSize: 12.5),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Plan: ${signal['price_plan'] ?? ''}',
                          style: const TextStyle(color: Color(0xFFFFC107), fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 6. Side-by-side Open MT4 & Open MT5 Buttons
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFFFC107),
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: () => _openTerminal(
                            context,
                            'metatrader4://',
                            'net.metaquotes.metatrader4',
                            'MetaTrader 4',
                          ),
                          icon: const Icon(Icons.open_in_new, size: 18),
                          label: const Text('Open MT4', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF9C27B0),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: () => _openTerminal(
                            context,
                            'metatrader5://',
                            'net.metaquotes.metatrader5',
                            'MetaTrader 5',
                          ),
                          icon: const Icon(Icons.open_in_new, size: 18),
                          label: const Text('Open MT5', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CopyRow extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onCopy;

  const _CopyRow({required this.label, required this.value, required this.onCopy});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.white70)),
          Row(
            children: [
              Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              IconButton(
                icon: const Icon(Icons.copy, size: 16, color: Color(0xFFFFC107)),
                onPressed: onCopy,
                constraints: const BoxConstraints(),
                padding: const EdgeInsets.only(left: 8),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class AboutGoldMineScreen extends StatelessWidget {
  const AboutGoldMineScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.diamond, color: Color(0xFFFFC107), size: 64),
              const SizedBox(height: 16),
              const Text('DILIGENT GOLD MINE', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text('Free Community Edition • \$0 Cost', style: TextStyle(color: Colors.greenAccent, fontSize: 12)),
              ),
              const SizedBox(height: 16),
              const Text(
                'Dedicated exclusively to XAUUSD (Gold) trading signals. Unfulfilled orders auto-cancel after 30 minutes, and Stop Loss moves to Break Even (BE) automatically when TP1 is reached.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
