import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

Future<void> initNotifications() async {
  const AndroidInitializationSettings initializationSettingsAndroid =
      AndroidInitializationSettings('@mipmap/ic_launcher');

  const InitializationSettings initializationSettings = InitializationSettings(
    android: initializationSettingsAndroid,
  );

  await flutterLocalNotificationsPlugin.initialize(initializationSettings);

  final androidPlugin =
      flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
  await androidPlugin?.requestNotificationsPermission();
}

Future<void> triggerGoldAlert(String title, String body) async {
  const AndroidNotificationDetails androidPlatformChannelSpecifics =
      AndroidNotificationDetails(
    'diligent_gold_alerts',
    'XAUUSD Gold Signals',
    channelDescription: 'Real-time Gold trading signal alerts',
    importance: Importance.max,
    priority: Priority.high,
    playSound: true,
    enableVibration: true,
  );

  const NotificationDetails platformChannelSpecifics =
      NotificationDetails(android: androidPlatformChannelSpecifics);

  await flutterLocalNotificationsPlugin.show(
    DateTime.now().millisecondsSinceEpoch ~/ 1000,
    title,
    body,
    platformChannelSpecifics,
  );
}

String formatTo12Hour(String rawTime) {
  if (rawTime.isEmpty) return '';
  final upper = rawTime.toUpperCase();
  if (upper.contains('AM') || upper.contains('PM')) {
    return rawTime;
  }

  final iso = DateTime.tryParse(rawTime);
  if (iso != null) {
    final local = iso.toLocal();
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final month = months[local.month - 1];
    final day = local.day.toString().padLeft(2, '0');
    int hour = local.hour;
    final period = hour >= 12 ? 'PM' : 'AM';
    hour = hour % 12;
    if (hour == 0) hour = 12;
    final minute = local.minute.toString().padLeft(2, '0');
    return '$month $day, ${hour.toString().padLeft(2, '0')}:$minute $period';
  }

  final regex24 = RegExp(r'(\d{1,2}):(\d{2})(?::\d{2})?');
  return rawTime.replaceAllMapped(regex24, (match) {
    int hour = int.parse(match.group(1)!);
    final minute = match.group(2)!;
    final period = hour >= 12 ? 'PM' : 'AM';
    hour = hour % 12;
    if (hour == 0) hour = 12;
    return '${hour.toString().padLeft(2, '0')}:$minute $period';
  });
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
        scaffoldBackgroundColor: const Color(0xFF0E0817),
        primaryColor: const Color(0xFF8B5CF6),
        cardColor: const Color(0xFF1A1228),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF8B5CF6),
          secondary: Color(0xFFF59E0B),
          surface: Color(0xFF1A1228),
        ),
      ),
      home: const MainNavigationScreen(),
    );
  }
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
  Timer? _pollingTimer;

  Map<String, dynamic> _performance = {
    'total_signals': 0,
    'win_rate': '0%',
    'total_pips': '+0.0',
    'profitable_days': '0/0',
  };
  List<dynamic> _allSignals = [];

  final String _signalsUrl =
      'https://raw.githubusercontent.com/diligentstudyclass-dot/diligent-gold-mine/main/signals.json';

  @override
  void initState() {
    super.initState();
    _fetchSignals(isInitial: true);
    // Poll GitHub every 60 seconds for real-time Gold signal alerts
    _pollingTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      _fetchSignals(isInitial: false);
    });
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkAndNotifyNewSignals(List<dynamic> signals) async {
    if (signals.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final latest = signals.first;
    final currentSignature =
        '${latest['ticket']}_${latest['status']}_${latest['tp1_hit']}_${latest['tp2_hit']}_${latest['tp3_hit']}';
    final savedSignature = prefs.getString('last_notified_signature');

    if (savedSignature != currentSignature) {
      await prefs.setString('last_notified_signature', currentSignature);
      final status = (latest['status'] ?? 'Active').toString();
      final orderType = (latest['order_type'] ?? 'BUY').toString();
      final entry = latest['entry'] ?? '';
      final tp1 = latest['tp1'] ?? '';
      final sl = latest['sl'] ?? '';

      if (status.toLowerCase() == 'active') {
        await triggerGoldAlert(
          'NEW XAUUSD SIGNAL (${latest['ticket']})',
          '$orderType @ $entry | TP1: $tp1 | SL: $sl',
        );
      } else {
        await triggerGoldAlert(
          'XAUUSD UPDATE (${latest['ticket']}) - $status',
          '$orderType Result: ${latest['total_pips']} Pips',
        );
      }
    }
  }

  Future<void> _fetchSignals({bool isInitial = false}) async {
    if (isInitial) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final response = await http.get(
        Uri.parse('$_signalsUrl?t=${DateTime.now().millisecondsSinceEpoch}'),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final fetchedSignals = data['signals'] ?? [];
        await _checkAndNotifyNewSignals(fetchedSignals);
        if (mounted) {
          setState(() {
            _performance = data['performance_overview'] ?? _performance;
            _allSignals = fetchedSignals;
            _isLoading = false;
            _errorMessage = null;
          });
        }
      } else if (isInitial && mounted) {
        setState(() {
          _errorMessage = 'Failed to load signals (HTTP ${response.statusCode})';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (isInitial && mounted) {
        setState(() {
          _errorMessage = 'Check your internet connection and pull to refresh.';
          _isLoading = false;
        });
      }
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
              signals: _allSignals,
              isLoading: _isLoading,
              errorMessage: _errorMessage,
              onRefresh: () => _fetchSignals(isInitial: true),
            ),
            HistoryScreen(
              performance: _performance,
              signals: _allSignals,
              isLoading: _isLoading,
              onRefresh: () => _fetchSignals(isInitial: true),
            ),
            const AboutFreeAppScreen(),
          ],
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: const Color(0xFF140D21),
        selectedItemColor: const Color(0xFF8B5CF6),
        unselectedItemColor: Colors.grey,
        currentIndex: _selectedIndex,
        onTap: (index) => setState(() => _selectedIndex = index),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.history_rounded), label: 'History'),
          BottomNavigationBarItem(icon: Icon(Icons.workspace_premium_rounded), label: 'Gold Mine'),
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

  static const List<String> _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];

  bool _isSignalFromToday(Map<String, dynamic> s) {
    final now = DateTime.now();
    final todayMonth = _months[now.month - 1].toLowerCase();
    final todayDay = now.day;

    final raw = (s['created_at'] ?? '').toString().trim();
    final regex = RegExp(r'^([A-Za-z]{3})\s+(\d{1,2})');
    final match = regex.firstMatch(raw);
    if (match != null) {
      final m = match.group(1)!.toLowerCase();
      final d = int.tryParse(match.group(2)!) ?? -1;
      return m == todayMonth && d == todayDay;
    }
    return false;
  }

  Map<String, String> _calculateTodayPerformance() {
    final todaySignals = widget.signals
        .where((s) => _isSignalFromToday(s as Map<String, dynamic>))
        .toList();

    final closedToday = todaySignals.where((s) {
      final st = (s['status'] ?? '').toString().toLowerCase();
      return st == 'completed' || st == 'sl hit' || st == 'exited';
    }).toList();

    if (closedToday.isEmpty) {
      return {'win_rate': '0%', 'total_pips': '+0.0'};
    }

    int wins = 0;
    double pipsSum = 0.0;

    for (final s in closedToday) {
      final rawPips = (s['total_pips'] ?? '0').toString().replaceAll('+', '').replaceAll(',', '');
      final val = double.tryParse(rawPips) ?? 0.0;
      pipsSum += val;
      if (val > 0) wins++;
    }

    final winRate = (wins / closedToday.length) * 100;
    final sign = pipsSum >= 0 ? '+' : '';
    return {
      'win_rate': '${winRate.toStringAsFixed(1)}%',
      'total_pips': '$sign${pipsSum.toStringAsFixed(1)}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final todayPerf = _calculateTodayPerformance();
    final activeSignals = widget.signals.where((s) {
      final isActive = (s['status'] ?? '').toString().toLowerCase() == 'active';
      final matchesGrade = _selectedGrade == 'All' || s['grade'] == _selectedGrade;
      return isActive && matchesGrade;
    }).toList();

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      color: const Color(0xFFF59E0B),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFF59E0B), width: 1.5),
                ),
                child: const Icon(Icons.diamond_rounded, color: Color(0xFFF59E0B), size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'DILIGENT GOLD MINE',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.green.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.green),
                          ),
                          child: const Text(
                            '100% FREE',
                            style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.greenAccent),
                          ),
                        ),
                      ],
                    ),
                    const Text(
                      'XAUUSD Exclusive Gold Signals',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Test Push Alert',
                onPressed: () {
                  triggerGoldAlert(
                    'DILIGENT GOLD MINE Alert Active',
                    'Real-time XAUUSD push notifications are enabled!',
                  );
                },
                icon: const Icon(Icons.notifications_active_rounded, color: Color(0xFFF59E0B)),
              ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: widget.onRefresh,
                icon: const Icon(Icons.refresh_rounded, color: Colors.white70),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1228),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Today's Gold Performance",
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white70),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _MetricTile(
                        icon: Icons.emoji_events_rounded,
                        iconColor: const Color(0xFFF59E0B),
                        label: 'Win Rate',
                        value: todayPerf['win_rate']!,
                        valueColor: const Color(0xFFF59E0B),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MetricTile(
                        icon: Icons.trending_up_rounded,
                        iconColor: Colors.greenAccent,
                        label: 'Total Pips',
                        value: todayPerf['total_pips']!,
                        valueColor: todayPerf['total_pips']!.startsWith('-')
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
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
              ),
              PopupMenuButton<String>(
                icon: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A1228),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.filter_list_rounded, size: 18, color: Color(0xFF8B5CF6)),
                      if (_selectedGrade != 'All') ...[
                        const SizedBox(width: 4),
                        Text(_selectedGrade, style: const TextStyle(fontSize: 12, color: Colors.white)),
                      ]
                    ],
                  ),
                ),
                onSelected: (val) => setState(() => _selectedGrade = val),
                itemBuilder: (context) => ['All', 'A+', 'A', 'B', 'C']
                    .map((g) => PopupMenuItem(value: g, child: Text('Confidence: $g')))
                    .toList(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (widget.isLoading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator(color: Color(0xFFF59E0B))),
            )
          else if (widget.errorMessage != null)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(widget.errorMessage!, style: const TextStyle(color: Colors.redAccent)),
            )
          else if (activeSignals.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1228),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white10),
              ),
              child: const Column(
                children: [
                  Icon(Icons.show_chart_rounded, size: 48, color: Colors.white38),
                  SizedBox(height: 12),
                  Text('No active gold signals right now', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  SizedBox(height: 6),
                  Text(
                    'Real-time alerts are active. You will be notified automatically when a new XAUUSD setup triggers.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            )
          else
            ...activeSignals.map((signal) => SignalCard(signal: signal)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFFF59E0B).withOpacity(0.18),
                  const Color(0xFF8B5CF6).withOpacity(0.18),
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFF59E0B).withOpacity(0.4)),
            ),
            child: const Row(
              children: [
                Icon(Icons.lock_open_rounded, color: Color(0xFFF59E0B), size: 28),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'All VIP Gold Signals Unlocked',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.white),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Full Entry, TP1, TP2, TP3, Stop Loss & AI analysis included at \$0 cost.',
                        style: TextStyle(fontSize: 12, color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class HistoryScreen extends StatefulWidget {
  final Map<String, dynamic> performance;
  final List<dynamic> signals;
  final bool isLoading;
  final Future<void> Function() onRefresh;

  const HistoryScreen({
    super.key,
    required this.performance,
    required this.signals,
    required this.isLoading,
    required this.onRefresh,
  });

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _statusFilter = 'All';
  String _gradeFilter = 'All';
  String _timeRangeFilter = 'All Time';
  DateTimeRange? _customDateRange;

  static const List<String> _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];

  DateTime? _parseSignalDate(Map<String, dynamic> signal) {
    final iso = signal['timestamp']?.toString();
    if (iso != null && iso.isNotEmpty) {
      final parsedIso = DateTime.tryParse(iso);
      if (parsedIso != null) return parsedIso;
    }

    final raw = (signal['created_at'] ?? '').toString().trim();
    if (raw.isEmpty) return null;

    final regex = RegExp(r'^([A-Za-z]{3})\s+(\d{1,2})');
    final match = regex.firstMatch(raw);
    if (match != null) {
      final monthStr = match.group(1)!;
      final day = int.tryParse(match.group(2)!) ?? 1;
      final monthIndex = _months.indexWhere((m) => m.toLowerCase() == monthStr.toLowerCase());
      if (monthIndex != -1) {
        final now = DateTime.now();
        return DateTime(now.year, monthIndex + 1, day);
      }
    }
    return null;
  }

  String _formatShortDate(DateTime dt) {
    return '${dt.day} ${_months[dt.month - 1]} ${dt.year}';
  }

  Future<void> _pickCalendarRange(StateSetter setModalState) async {
    final now = DateTime.now();
    final initialRange = _customDateRange ??
        DateTimeRange(
          start: now.subtract(const Duration(days: 7)),
          end: now,
        );

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024, 1, 1),
      lastDate: DateTime(2030, 12, 31),
      initialDateRange: initialRange,
      helpText: 'Select Date Range',
      saveText: 'Select Date Range',
      builder: (context, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFF8B5CF6),
              onPrimary: Colors.white,
              surface: Color(0xFF1A1228),
              onSurface: Colors.white,
            ),
            dialogBackgroundColor: const Color(0xFF1A1228),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setModalState(() {
        _timeRangeFilter = 'Custom';
        _customDateRange = picked;
      });
      setState(() {});
    }
  }

  void _openFilterSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1228),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Filter Gold Signals', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _statusFilter = 'All';
                              _gradeFilter = 'All';
                              _timeRangeFilter = 'All Time';
                              _customDateRange = null;
                            });
                            Navigator.pop(context);
                          },
                          child: const Text('Reset', style: TextStyle(color: Color(0xFF8B5CF6))),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text('Confidence Grade', style: TextStyle(color: Colors.white70, fontSize: 13)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: ['All', 'A+', 'A', 'B', 'C'].map((grade) {
                        final selected = _gradeFilter == grade;
                        return ChoiceChip(
                          label: Text(grade),
                          selected: selected,
                          selectedColor: const Color(0xFF8B5CF6),
                          onSelected: (_) => setModalState(() => _gradeFilter = grade),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    const Text('Signal Status', style: TextStyle(color: Colors.white70, fontSize: 13)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: ['All', 'Active', 'Completed', 'SL Hit', 'Exited', 'Cancelled'].map((st) {
                        final selected = _statusFilter == st;
                        return ChoiceChip(
                          label: Text(st),
                          selected: selected,
                          selectedColor: const Color(0xFF8B5CF6),
                          onSelected: (_) => setModalState(() => _statusFilter = st),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    const Text('Time Range', style: TextStyle(color: Colors.white70, fontSize: 13)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: ['Custom', 'Last 7 Days', 'Last 30 Days', 'All Time'].map((range) {
                        final selected = _timeRangeFilter == range;
                        return ChoiceChip(
                          label: Text(range),
                          selected: selected,
                          selectedColor: const Color(0xFF8B5CF6),
                          onSelected: (_) {
                            if (range == 'Custom') {
                              _pickCalendarRange(setModalState);
                            } else {
                              setModalState(() {
                                _timeRangeFilter = range;
                                _customDateRange = null;
                              });
                            }
                          },
                        );
                      }).toList(),
                    ),
                    if (_timeRangeFilter == 'Custom') ...[
                      const SizedBox(height: 14),
                      const Text('Select Date Range', style: TextStyle(color: Colors.white70, fontSize: 12)),
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: () => _pickCalendarRange(setModalState),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF120B1E),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF8B5CF6).withOpacity(0.5)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _customDateRange != null
                                    ? '${_formatShortDate(_customDateRange!.start)}   →   ${_formatShortDate(_customDateRange!.end)}'
                                    : 'Tap to choose start & end dates',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
                              ),
                              const Icon(Icons.calendar_month_rounded, color: Color(0xFF8B5CF6), size: 20),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF8B5CF6),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () {
                          setState(() {});
                          Navigator.pop(context);
                        },
                        child: const Text('Apply Filter', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final filteredSignals = widget.signals.where((s) {
      final matchStatus = _statusFilter == 'All' || s['status'] == _statusFilter;
      final matchGrade = _gradeFilter == 'All' || s['grade'] == _gradeFilter;
      if (!matchStatus || !matchGrade) return false;

      if (_timeRangeFilter == 'All Time') return true;

      final sigDate = _parseSignalDate(s);
      if (sigDate == null) return true;
      final sigDay = DateTime(sigDate.year, sigDate.month, sigDate.day);

      if (_timeRangeFilter == 'Last 7 Days') {
        return !sigDay.isBefore(today.subtract(const Duration(days: 7)));
      } else if (_timeRangeFilter == 'Last 30 Days') {
        return !sigDay.isBefore(today.subtract(const Duration(days: 30)));
      } else if (_timeRangeFilter == 'Custom' && _customDateRange != null) {
        final start = DateTime(_customDateRange!.start.year, _customDateRange!.start.month, _customDateRange!.start.day);
        final end = DateTime(_customDateRange!.end.year, _customDateRange!.end.month, _customDateRange!.end.day);
        return !sigDay.isBefore(start) && !sigDay.isAfter(end);
      }
      return true;
    }).toList();

    final hasActiveFilters = _statusFilter != 'All' || _gradeFilter != 'All' || _timeRangeFilter != 'All Time';

    return RefreshIndicator(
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
                    tooltip: 'Select Calendar Range',
                    onPressed: _openFilterSheet,
                    icon: const Icon(Icons.calendar_month_rounded, color: Color(0xFFF59E0B)),
                  ),
                  IconButton(
                    tooltip: 'Filter Signals',
                    onPressed: _openFilterSheet,
                    icon: const Icon(Icons.filter_alt_rounded, color: Color(0xFF8B5CF6)),
                  ),
                ],
              ),
            ],
          ),
          if (hasActiveFilters) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF8B5CF6).withOpacity(0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF8B5CF6).withOpacity(0.4)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.date_range_rounded, size: 16, color: Color(0xFF8B5CF6)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _timeRangeFilter == 'Custom' && _customDateRange != null
                          ? '${_formatShortDate(_customDateRange!.start)} - ${_formatShortDate(_customDateRange!.end)}'
                          : 'Filter: $_timeRangeFilter • Grade: $_gradeFilter • $_statusFilter',
                      style: const TextStyle(fontSize: 12, color: Colors.white),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        _statusFilter = 'All';
                        _gradeFilter = 'All';
                        _timeRangeFilter = 'All Time';
                        _customDateRange = null;
                      });
                    },
                    child: const Text('Clear', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFF59E0B))),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1228),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Performance Overview', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _MetricTile(
                        icon: Icons.bolt_rounded,
                        iconColor: Colors.blueAccent,
                        label: 'Total Signals',
                        value: widget.performance['total_signals'].toString(),
                        valueColor: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _MetricTile(
                        icon: Icons.emoji_events_rounded,
                        iconColor: const Color(0xFFF59E0B),
                        label: 'Win Rate',
                        value: widget.performance['win_rate'].toString(),
                        valueColor: const Color(0xFFF59E0B),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _MetricTile(
                        icon: Icons.trending_up_rounded,
                        iconColor: Colors.greenAccent,
                        label: 'Total Pips',
                        value: widget.performance['total_pips'].toString(),
                        valueColor: Colors.greenAccent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _MetricTile(
                        icon: Icons.calendar_today_rounded,
                        iconColor: Colors.purpleAccent,
                        label: 'Profitable Days',
                        value: widget.performance['profitable_days'].toString(),
                        valueColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text('All XAUUSD Signals', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white70)),
          const SizedBox(height: 12),
          if (filteredSignals.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('No signals match the selected date or filter.', style: TextStyle(color: Colors.grey))),
            )
          else
            ...filteredSignals.map((signal) => SignalCard(signal: signal)),
        ],
      ),
    );
  }
}

class SignalCard extends StatelessWidget {
  final Map<String, dynamic> signal;
  const SignalCard({super.key, required this.signal});

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
      case 'active':
        return Colors.greenAccent;
      case 'exited':
        return Colors.amberAccent;
      case 'sl hit':
        return Colors.redAccent;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = (signal['status'] ?? 'Active').toString();
    final orderType = (signal['order_type'] ?? 'BUY').toString();
    final isBuy = orderType.toUpperCase().contains('BUY');

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => SignalDetailsScreen(signal: signal)),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1228),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.monetization_on_rounded, color: Color(0xFFF59E0B), size: 28),
                const SizedBox(width: 8),
                Text(
                  signal['symbol'] ?? 'XAUUSD',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (isBuy ? Colors.green : Colors.red).withOpacity(0.2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    orderType,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isBuy ? Colors.greenAccent : Colors.redAccent,
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _statusColor(status).withOpacity(0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _statusColor(status).withOpacity(0.6)),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _statusColor(status)),
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right_rounded, color: Colors.grey),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Ticket: ${signal['ticket']}  •  Grade: ${signal['grade'] ?? 'A'}',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            Text(
              'Entry: ${signal['entry']}  •  SL: ${signal['sl']}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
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
                formatTo12Hour((signal['created_at'] ?? '').toString()),
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SignalDetailsScreen extends StatelessWidget {
  final Map<String, dynamic> signal;
  const SignalDetailsScreen({super.key, required this.signal});

  void _copyValue(BuildContext context, String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label ($value) copied!'), duration: const Duration(seconds: 1)),
    );
  }

  Future<void> _openMetaTrader() async {
    final uri = Uri.parse('metatrader4://');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalPips = (signal['total_pips'] ?? '+0.0').toString();
    final isNegative = totalPips.startsWith('-');
    final timeline = (signal['timeline'] as List<dynamic>?) ?? [];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0E0817),
        title: const Text('Signal Analysis'),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1228),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(
              children: [
                const Icon(Icons.monetization_on_rounded, color: Color(0xFFF59E0B), size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${signal['symbol']} • ${signal['order_type']}',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'Ticket: ${signal['ticket']} • ${signal['timeframe'] ?? 'M30'}',
                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text('Rating', style: TextStyle(fontSize: 11, color: Colors.grey)),
                    Text(
                      signal['grade'] ?? 'A',
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.greenAccent),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1228),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Total Pips', style: TextStyle(fontSize: 15, color: Colors.white70)),
                Text(
                  totalPips,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: isNegative ? Colors.redAccent : Colors.greenAccent,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1228),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Trade Setup (Tap to Copy)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _CopyField(label: 'Entry', value: signal['entry'].toString(), onTap: () => _copyValue(context, 'Entry', signal['entry'].toString())),
                    _CopyField(label: 'TP1', value: signal['tp1'].toString(), valueColor: Colors.greenAccent, onTap: () => _copyValue(context, 'TP1', signal['tp1'].toString())),
                    _CopyField(label: 'TP2', value: signal['tp2'].toString(), valueColor: Colors.greenAccent, onTap: () => _copyValue(context, 'TP2', signal['tp2'].toString())),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _CopyField(label: 'TP3', value: signal['tp3'].toString(), valueColor: Colors.greenAccent, onTap: () => _copyValue(context, 'TP3', signal['tp3'].toString())),
                    _CopyField(label: 'SL', value: signal['sl'].toString(), valueColor: Colors.redAccent, onTap: () => _copyValue(context, 'SL', signal['sl'].toString())),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Status', style: TextStyle(fontSize: 11, color: Colors.grey)),
                          const SizedBox(height: 4),
                          Text(signal['status'].toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (timeline.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1228),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Trade Timeline', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 12),
                  ...timeline.map((item) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            const Icon(Icons.check_circle_rounded, color: Colors.greenAccent, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(item['event'] ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                                  Text(
                                    formatTo12Hour((item['time'] ?? '').toString()),
                                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                                  ),
                                ],
                              ),
                            ),
                            if ((item['pips'] ?? '').toString().isNotEmpty)
                              Text(
                                item['pips'],
                                style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.greenAccent),
                              ),
                          ],
                        ),
                      )),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1228),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF8B5CF6).withOpacity(0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.auto_awesome_rounded, color: Color(0xFF8B5CF6), size: 20),
                    SizedBox(width: 8),
                    Text('Technical & AI Breakdown', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  ],
                ),
                const SizedBox(height: 12),
                _AnalysisRow(title: 'Structure & Trend', detail: signal['structure_trend'] ?? ''),
                _AnalysisRow(title: 'Momentum', detail: '${signal['rsi'] ?? ''}  •  ${signal['macd'] ?? ''}'),
                _AnalysisRow(title: 'Volatility', detail: signal['volatility'] ?? ''),
                _AnalysisRow(title: 'Price Plan', detail: signal['price_plan'] ?? ''),
                _AnalysisRow(title: 'Risk Note', detail: signal['risk'] ?? ''),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'This analysis is for educational purposes only and not financial advice. Past performance does not guarantee future results.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF8B5CF6),
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _openMetaTrader,
              icon: const Icon(Icons.open_in_new_rounded, color: Colors.white),
              label: const Text('Open MT4', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }
}

class AboutFreeAppScreen extends StatelessWidget {
  const AboutFreeAppScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.diamond_rounded, size: 64, color: Color(0xFFF59E0B)),
          const SizedBox(height: 16),
          const Text(
            'DILIGENT GOLD MINE',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.green.withOpacity(0.2),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text('Free Community Edition • \$0 Cost', style: TextStyle(color: Colors.greenAccent)),
          ),
          const SizedBox(height: 20),
          const Text(
            'Dedicated exclusively to XAUUSD (Gold) trading signals. All entries, take-profit targets, stop-loss levels, and technical breakdowns are provided 100% free of charge.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, height: 1.5),
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final Color valueColor;

  const _MetricTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF120B1E),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: iconColor, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                const SizedBox(height: 2),
                Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: valueColor)),
              ],
            ),
          ),
        ],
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
          color: hit ? Colors.green.withOpacity(0.2) : const Color(0xFF120B1E),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: hit ? Colors.greenAccent : Colors.white10),
        ),
        child: Text(
          hit ? '$label ✓' : label,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: hit ? Colors.greenAccent : Colors.white70,
          ),
        ),
      ),
    );
  }
}

class _CopyField extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;
  final VoidCallback onTap;

  const _CopyField({
    required this.label,
    required this.value,
    this.valueColor = Colors.white,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
            const SizedBox(height: 4),
            Row(
              children: [
                Text(value, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: valueColor)),
                const SizedBox(width: 4),
                const Icon(Icons.copy_rounded, size: 12, color: Colors.grey),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AnalysisRow extends StatelessWidget {
  final String title;
  final String detail;
  const _AnalysisRow({required this.title, required this.detail});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('• $title', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white)),
          const SizedBox(height: 2),
          Text(detail, style: const TextStyle(fontSize: 12, color: Colors.white70)),
        ],
      ),
    );
  }
}
