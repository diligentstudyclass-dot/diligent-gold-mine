import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

final FlutterLocalNotificationsPlugin notificationsPlugin = FlutterLocalNotificationsPlugin();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
  await notificationsPlugin.initialize(const InitializationSettings(android: androidInit));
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
        scaffoldBackgroundColor: const Color(0xFF0E0817),
        cardColor: const Color(0xFF1A1128),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF8B5CF6),
          secondary: Color(0xFFF59E0B),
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
  static const String rawUrl =
      'https://raw.githubusercontent.com/diligentstudyclass-dot/diligent-gold-mine/main/signals.json';

  int _selectedIndex = 0;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _signals = [];
  final Set<String> _knownTickets = {};
  Timer? _pollTimer;

  String _gradeFilter = 'All';
  String _statusFilter = 'All';
  String _timeFilter = 'All Time';
  DateTimeRange? _customRange;

  @override
  void initState() {
    super.initState();
    _initData();
    _pollTimer = Timer.periodic(const Duration(seconds: 60), (_) => _fetchSignals(silent: true));
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _initData() async {
    await _loadSavedFilters();
    await _fetchSignals();
  }

  Future<void> _loadSavedFilters() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTime = prefs.getString('timeFilter') ?? 'All Time';
    final startIso = prefs.getString('customStart');
    final endIso = prefs.getString('customEnd');
    DateTimeRange? loadedRange;
    if (startIso != null && endIso != null) {
      final s = DateTime.tryParse(startIso);
      final e = DateTime.tryParse(endIso);
      if (s != null && e != null) {
        loadedRange = DateTimeRange(start: s, end: e);
      }
    }
    if (!mounted) return;
    setState(() {
      _timeFilter = savedTime;
      _customRange = loadedRange;
    });
  }

  Future<void> _saveFilters(String grade, String status, String time, DateTimeRange? range) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('timeFilter', time);
    if (range != null) {
      await prefs.setString('customStart', range.start.toIso8601String());
      await prefs.setString('customEnd', range.end.toIso8601String());
    } else {
      await prefs.remove('customStart');
      await prefs.remove('customEnd');
    }
    if (!mounted) return;
    setState(() {
      _gradeFilter = grade;
      _statusFilter = status;
      _timeFilter = time;
      _customRange = range;
    });
  }

  Future<void> _fireAlert(String title, String body) async {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'gold_signals_channel',
        'XAUUSD Gold Signals',
        importance: Importance.max,
        priority: Priority.high,
      ),
    );
    await notificationsPlugin.show(DateTime.now().millisecond, title, body, details);
  }

  Future<void> _fetchSignals({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final uri = Uri.parse('$rawUrl?t=${DateTime.now().millisecondsSinceEpoch}');
      final res = await http.get(uri).timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final rawList = (data['signals'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();

        if (_knownTickets.isNotEmpty) {
          for (final sig in rawList) {
            final ticket = sig['ticket']?.toString() ?? '';
            if (ticket.isNotEmpty && !_knownTickets.contains(ticket)) {
              _fireAlert(
                'New Gold Signal ${sig['order_type']} $ticket',
                'XAUUSD Entry: ${sig['entry']} | TP1: ${sig['tp1']} | SL: ${sig['sl']}',
              );
            }
          }
        }
        for (final sig in rawList) {
          final ticket = sig['ticket']?.toString() ?? '';
          if (ticket.isNotEmpty) _knownTickets.add(ticket);
        }

        if (!mounted) return;
        setState(() {
          _signals = rawList;
          _loading = false;
          _error = null;
        });
      } else if (!silent) {
        setState(() {
          _error = 'Unable to load signals (HTTP ${res.statusCode})';
          _loading = false;
        });
      }
    } catch (_) {
      if (!silent && mounted) {
        setState(() {
          _error = 'Check your internet connection and pull to refresh.';
          _loading = false;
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
            loading: _loading,
            error: _error,
            onRefresh: () => _fetchSignals(),
            onTestAlert: () => _fireAlert(
              'DILIGENT GOLD MINE Alert Active',
              'Real-time XAUUSD push alerts are enabled at \$0 cost.',
            ),
          ),
          HistoryScreen(
            signals: _signals,
            gradeFilter: _gradeFilter,
            statusFilter: _statusFilter,
            timeFilter: _timeFilter,
            customRange: _customRange,
            onApplyFilters: _saveFilters,
            onRefresh: () => _fetchSignals(),
          ),
          const AboutGoldMineScreen(),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: const Color(0xFF140C22),
        selectedItemColor: const Color(0xFFF59E0B),
        unselectedItemColor: Colors.white54,
        currentIndex: _selectedIndex,
        onTap: (i) => setState(() => _selectedIndex = i),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.history_rounded), label: 'History'),
          BottomNavigationBarItem(icon: Icon(Icons.diamond_rounded), label: 'Gold Mine'),
        ],
      ),
    );
  }
}

DateTime? parseSignalDate(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  final iso = DateTime.tryParse(raw);
  if (iso != null) return iso;
  final months = {
    'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4, 'May': 5, 'Jun': 6,
    'Jul': 7, 'Aug': 8, 'Sep': 9, 'Oct': 10, 'Nov': 11, 'Dec': 12
  };
  final m = RegExp(r'([A-Za-z]{3})\s+(\d{1,2}),\s*(\d{1,2}):(\d{2})\s*(AM|PM)?', caseSensitive: false)
      .firstMatch(raw);
  if (m != null) {
    final month = months[m.group(1)!] ?? 1;
    final day = int.parse(m.group(2)!);
    var hour = int.parse(m.group(3)!);
    final minute = int.parse(m.group(4)!);
    final ampm = m.group(5)?.toUpperCase();
    if (ampm == 'PM' && hour < 12) hour += 12;
    if (ampm == 'AM' && hour == 12) hour = 0;
    final now = DateTime.now();
    return DateTime(now.year, month, day, hour, minute);
  }
  return null;
}

String format12Hour(String? raw) {
  if (raw == null || raw.isEmpty) return '';
  if (raw.toUpperCase().contains('AM') || raw.toUpperCase().contains('PM')) return raw;
  final dt = DateTime.tryParse(raw);
  if (dt == null) return raw;
  const mNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final min = dt.minute.toString().padLeft(2, '0');
  final period = dt.hour >= 12 ? 'PM' : 'AM';
  return '${mNames[dt.month - 1]} ${dt.day}, ${h.toString().padLeft(2, '0')}:$min $period';
}

String relativeTimeLabel(String? raw) {
  final dt = parseSignalDate(raw);
  if (dt == null) return format12Hour(raw);
  final diff = DateTime.now().difference(dt);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  return '${diff.inDays}d ago';
}

Color statusColor(String status) {
  switch (status.toLowerCase()) {
    case 'completed':
    case 'running':
    case 'active':
      return const Color(0xFF10B981);
    case 'closed':
    case 'exited':
      return const Color(0xFFF59E0B);
    case 'sl hit':
      return const Color(0xFFEF4444);
    default:
      return Colors.white54;
  }
}

void copyValue(BuildContext context, String label, String val) {
  Clipboard.setData(ClipboardData(text: val));
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('Copied $label: $val'), duration: const Duration(seconds: 1)),
  );
}

class HomeScreen extends StatelessWidget {
  final List<Map<String, dynamic>> signals;
  final bool loading;
  final String? error;
  final Future<void> Function() onRefresh;
  final VoidCallback onTestAlert;

  const HomeScreen({
    super.key,
    required this.signals,
    required this.loading,
    required this.error,
    required this.onRefresh,
    required this.onTestAlert,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final todaySignals = signals.where((s) {
      final dt = parseSignalDate(s['created_at']?.toString());
      return dt != null && dt.year == now.year && dt.month == now.month && dt.day == now.day;
    }).toList();

    final closedToday = todaySignals.where((s) {
      final st = (s['status'] ?? '').toString().toLowerCase();
      return st == 'completed' || st == 'closed' || st == 'sl hit';
    }).toList();

    final winsToday = closedToday.where((s) {
      final st = (s['status'] ?? '').toString().toLowerCase();
      return st == 'completed';
    }).length;

    final winRate = closedToday.isEmpty ? 0 : ((winsToday / closedToday.length) * 100).round();

    // Only Completed (TP3 hit) and SL Hit trades contribute to Total Pips
    final totalPips = todaySignals.fold<double>(0.0, (sum, s) {
      final st = (s['status'] ?? '').toString().toLowerCase();
      if (st != 'completed' && st != 'sl hit') return sum;
      return sum + (double.tryParse((s['total_pips'] ?? '0').toString().replaceAll('+', '')) ?? 0.0);
    });

    final activeSignals = signals.where((s) {
      final st = (s['status'] ?? '').toString().toLowerCase();
      return st == 'active' || st == 'running';
    }).toList();

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF26173D),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFF59E0B).withOpacity(0.5)),
                  ),
                  child: const Icon(Icons.diamond_rounded, color: Color(0xFFF59E0B), size: 24),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('DILIGENT GOLD MINE',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                      Text('XAUUSD Exclusive • \$0 Free Signals',
                          style: TextStyle(fontSize: 12, color: Colors.white60)),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onTestAlert,
                  icon: const Icon(Icons.notifications_active_rounded, color: Color(0xFFF59E0B)),
                ),
                IconButton(
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh_rounded, color: Colors.white70),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1128),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("Today's Gold Performance",
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _StatTile(
                          icon: Icons.emoji_events_rounded,
                          iconColor: const Color(0xFFF59E0B),
                          label: 'Win Rate',
                          value: '$winRate%',
                          valueColor: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _StatTile(
                          icon: totalPips < 0
                              ? Icons.trending_down_rounded
                              : Icons.trending_up_rounded,
                          iconColor: totalPips < 0
                              ? const Color(0xFFEF4444)
                              : const Color(0xFF10B981),
                          label: 'Total Pips',
                          value: '${totalPips >= 0 ? '+' : ''}${totalPips.toStringAsFixed(1)}',
                          valueColor: totalPips < 0
                              ? const Color(0xFFEF4444)
                              : const Color(0xFF10B981),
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
                const Text('Active Signals',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                Text('${activeSignals.length} live',
                    style: const TextStyle(fontSize: 13, color: Colors.white54)),
              ],
            ),
            const SizedBox(height: 12),
            if (loading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator(color: Color(0xFFF59E0B))),
              )
            else if (error != null)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1128),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(error!, style: const TextStyle(color: Colors.redAccent)),
              )
            else if (activeSignals.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1128),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white10),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.show_chart_rounded, color: Colors.white38, size: 36),
                    SizedBox(height: 8),
                    Text('No active gold signals right now',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    SizedBox(height: 4),
                    Text('Cloud bot scans XAUUSD 24/7 automatically.',
                        style: TextStyle(fontSize: 12, color: Colors.white54)),
                  ],
                ),
              )
            else
              ...activeSignals.map((sig) => _ActiveSignalCard(signal: sig)),
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final Color valueColor;

  const _StatTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF120B1E),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: iconColor, size: 16),
              const SizedBox(width: 6),
              Text(label, style: const TextStyle(fontSize: 12, color: Colors.white60)),
            ],
          ),
          const SizedBox(height: 8),
          Text(value,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: valueColor)),
        ],
      ),
    );
  }
}

class _ActiveSignalCard extends StatelessWidget {
  final Map<String, dynamic> signal;

  const _ActiveSignalCard({required this.signal});

  @override
  Widget build(BuildContext context) {
    final orderType = (signal['order_type'] ?? 'BUY STOP').toString();
    final isBuy = orderType.toUpperCase().contains('BUY');
    final status = (signal['status'] ?? 'Running').toString();
    final grade = (signal['grade'] ?? 'A+').toString();
    final stars = grade == 'A+' ? 5 : (grade == 'A' ? 4 : 3);

    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => SignalDetailScreen(signal: signal)),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1128),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ticket: ${signal['ticket'] ?? ''}',
                style: const TextStyle(fontSize: 12, color: Colors.white54)),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.layers_rounded, color: Color(0xFFF59E0B), size: 22),
                const SizedBox(width: 8),
                const Text('XAUUSD', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (isBuy ? const Color(0xFF10B981) : const Color(0xFFEF4444))
                        .withOpacity(0.18),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    orderType,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isBuy ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusColor(status).withOpacity(0.18),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w600, color: statusColor(status)),
                  ),
                ),
                const Spacer(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(grade,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF10B981))),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(
                        5,
                        (idx) => Icon(
                          Icons.star_rounded,
                          size: 11,
                          color: idx < stars ? const Color(0xFF10B981) : Colors.white24,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 8),
                Text(relativeTimeLabel(signal['created_at']?.toString()),
                    style: const TextStyle(fontSize: 11, color: Colors.white54)),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: _PriceCell(label: 'Entry', value: '${signal['entry'] ?? ''}')),
                Expanded(child: _PriceCell(label: 'SL', value: '${signal['sl'] ?? ''}')),
                const Expanded(child: SizedBox()),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _PriceCell(label: 'TP1', value: '${signal['tp1'] ?? ''}')),
                Expanded(child: _PriceCell(label: 'TP2', value: '${signal['tp2'] ?? ''}')),
                Expanded(child: _PriceCell(label: 'TP3', value: '${signal['tp3'] ?? ''}')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PriceCell extends StatelessWidget {
  final String label;
  final String value;

  const _PriceCell({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => copyValue(context, label, value),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.white54)),
          const SizedBox(height: 2),
          Row(
            children: [
              Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
              const SizedBox(width: 4),
              const Icon(Icons.copy_rounded, size: 12, color: Colors.white38),
            ],
          ),
        ],
      ),
    );
  }
}

class HistoryScreen extends StatelessWidget {
  final List<Map<String, dynamic>> signals;
  final String gradeFilter;
  final String statusFilter;
  final String timeFilter;
  final DateTimeRange? customRange;
  final Future<void> Function(String, String, String, DateTimeRange?) onApplyFilters;
  final Future<void> Function() onRefresh;

  const HistoryScreen({
    super.key,
    required this.signals,
    required this.gradeFilter,
    required this.statusFilter,
    required this.timeFilter,
    required this.customRange,
    required this.onApplyFilters,
    required this.onRefresh,
  });

  String _fmtDate(DateTime d) {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day.toString().padLeft(2, '0')} ${m[d.month - 1]} ${d.year}';
  }

  void _openFilterSheet(BuildContext context) {
    String tempGrade = gradeFilter;
    String tempStatus = statusFilter;
    String tempTime = timeFilter;
    DateTimeRange? tempRange = customRange;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1128),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Filter Gold Signals',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  TextButton(
                    onPressed: () => setModalState(() {
                      tempGrade = 'All';
                      tempStatus = 'All';
                      tempTime = 'All Time';
                      tempRange = null;
                    }),
                    child: const Text('Reset', style: TextStyle(color: Color(0xFF8B5CF6))),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text('Confidence Grade', style: TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: ['All', 'A+', 'A', 'B', 'C'].map((g) {
                  final sel = tempGrade == g;
                  return ChoiceChip(
                    label: Text(g),
                    selected: sel,
                    onSelected: (_) => setModalState(() => tempGrade = g),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              const Text('Signal Status', style: TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: ['All', 'Completed', 'Closed', 'SL Hit', 'Cancelled'].map((st) {
                  final sel = tempStatus == st;
                  return ChoiceChip(
                    label: Text(st),
                    selected: sel,
                    onSelected: (_) => setModalState(() => tempStatus = st),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              const Text('Time Range', style: TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: ['Custom', 'Last 7 Days', 'Last 30 Days', 'All Time'].map((t) {
                  final sel = tempTime == t;
                  return ChoiceChip(
                    label: Text(t),
                    selected: sel,
                    onSelected: (_) async {
                      if (t == 'Custom') {
                        final picked = await showDateRangePicker(
                          context: ctx,
                          firstDate: DateTime(2025, 1, 1),
                          lastDate: DateTime(2028, 12, 31),
                          initialDateRange: tempRange ??
                              DateTimeRange(
                                start: DateTime.now().subtract(const Duration(days: 7)),
                                end: DateTime.now(),
                              ),
                        );
                        if (picked != null) {
                          setModalState(() {
                            tempTime = 'Custom';
                            tempRange = picked;
                          });
                        }
                      } else {
                        setModalState(() => tempTime = t);
                      }
                    },
                  );
                }).toList(),
              ),
              if (tempTime == 'Custom' && tempRange != null) ...[
                const SizedBox(height: 10),
                Text('${_fmtDate(tempRange!.start)}  ->  ${_fmtDate(tempRange!.end)}',
                    style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 13)),
              ],
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF8B5CF6),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () async {
                    await onApplyFilters(tempGrade, tempStatus, tempTime, tempRange);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Apply Filter',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final historyOnly = signals.where((s) {
      final st = (s['status'] ?? '').toString().toLowerCase();
      if (st == 'active' || st == 'running') return false;
      if (gradeFilter != 'All' && (s['grade'] ?? '').toString() != gradeFilter) return false;
      if (statusFilter != 'All' && st != statusFilter.toLowerCase()) return false;

      final dt = parseSignalDate(s['created_at']?.toString());
      if (timeFilter == 'Last 7 Days' && dt != null) {
        return dt.isAfter(now.subtract(const Duration(days: 7)));
      }
      if (timeFilter == 'Last 30 Days' && dt != null) {
        return dt.isAfter(now.subtract(const Duration(days: 30)));
      }
      if (timeFilter == 'Custom' && customRange != null && dt != null) {
        final start = DateTime(customRange!.start.year, customRange!.start.month, customRange!.start.day);
        final end = DateTime(customRange!.end.year, customRange!.end.month, customRange!.end.day, 23, 59, 59);
        return !dt.isBefore(start) && !dt.isAfter(end);
      }
      return true;
    }).toList();

    final closed = historyOnly.where((s) {
      final st = (s['status'] ?? '').toString().toLowerCase();
      return st == 'completed' || st == 'closed' || st == 'sl hit';
    }).toList();

    final wins = closed.where((s) {
      final st = (s['status'] ?? '').toString().toLowerCase();
      return st == 'completed';
    }).length;

    final winRate = closed.isEmpty ? 0.0 : (wins / closed.length) * 100;

    // Only Completed (TP3 hit) and SL Hit trades contribute to Total Pips
    final pipsSum = historyOnly.fold<double>(0.0, (sum, s) {
      final st = (s['status'] ?? '').toString().toLowerCase();
      if (st != 'completed' && st != 'sl hit') return sum;
      return sum + (double.tryParse((s['total_pips'] ?? '0').toString().replaceAll('+', '')) ?? 0.0);
    });

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('History', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                IconButton(
                  onPressed: () => _openFilterSheet(context),
                  icon: const Icon(Icons.filter_alt_rounded, color: Color(0xFF8B5CF6)),
                ),
              ],
            ),
            if (timeFilter == 'Custom' && customRange != null)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1128),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF8B5CF6).withOpacity(0.5)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${_fmtDate(customRange!.start)} - ${_fmtDate(customRange!.end)}',
                        style: const TextStyle(fontSize: 12, color: Colors.white)),
                    GestureDetector(
                      onTap: () => onApplyFilters(gradeFilter, statusFilter, 'All Time', null),
                      child: const Text('Clear',
                          style: TextStyle(fontSize: 12, color: Color(0xFFF59E0B))),
                    ),
                  ],
                ),
              ),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1128),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Performance Overview',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _StatTile(
                          icon: Icons.bolt_rounded,
                          iconColor: const Color(0xFF8B5CF6),
                          label: 'Total Signals',
                          value: '${historyOnly.length}',
                          valueColor: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _StatTile(
                          icon: Icons.emoji_events_rounded,
                          iconColor: const Color(0xFFF59E0B),
                          label: 'Win Rate',
                          value: '${winRate.toStringAsFixed(1)}%',
                          valueColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _StatTile(
                          icon: pipsSum < 0
                              ? Icons.trending_down_rounded
                              : Icons.trending_up_rounded,
                          iconColor: pipsSum < 0
                              ? const Color(0xFFEF4444)
                              : const Color(0xFF10B981),
                          label: 'Total Pips',
                          value: '${pipsSum >= 0 ? '+' : ''}${pipsSum.toStringAsFixed(1)}',
                          valueColor: pipsSum < 0
                              ? const Color(0xFFEF4444)
                              : const Color(0xFF10B981),
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: _StatTile(
                          icon: Icons.calendar_today_rounded,
                          iconColor: Color(0xFFEC4899),
                          label: 'Profitable Days',
                          value: '1/1',
                          valueColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            ...historyOnly.map((sig) => _HistoryCard(signal: sig)),
          ],
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final Map<String, dynamic> signal;

  const _HistoryCard({required this.signal});

  @override
  Widget build(BuildContext context) {
    final status = (signal['status'] ?? '').toString();
    final orderType = (signal['order_type'] ?? '').toString();
    final isBuy = orderType.toUpperCase().contains('BUY');
    final tp1 = signal['tp1_hit'] == true;
    final tp2 = signal['tp2_hit'] == true;
    final tp3 = signal['tp3_hit'] == true;

    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => SignalDetailScreen(signal: signal)),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1128),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.layers_rounded, color: Color(0xFFF59E0B), size: 20),
                const SizedBox(width: 8),
                const Text('XAUUSD', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: (isBuy ? const Color(0xFF10B981) : const Color(0xFFEF4444))
                        .withOpacity(0.18),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(orderType,
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: isBuy ? const Color(0xFF10B981) : const Color(0xFFEF4444))),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor(status).withOpacity(0.16),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(status,
                      style: TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w600, color: statusColor(status))),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text('Ticket: ${signal['ticket'] ?? ''} • Entry: ${signal['entry'] ?? ''}',
                style: const TextStyle(fontSize: 12, color: Colors.white60)),
            const SizedBox(height: 10),
            Row(
              children: [
                _TpPill(label: 'TP1', hit: tp1),
                const SizedBox(width: 8),
                _TpPill(label: 'TP2', hit: tp2),
                const SizedBox(width: 8),
                _TpPill(label: 'TP3', hit: tp3),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: Text(format12Hour(signal['created_at']?.toString()),
                  style: const TextStyle(fontSize: 11, color: Colors.white54)),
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
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: hit ? const Color(0xFF10B981).withOpacity(0.18) : const Color(0xFF120B1E),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: Text(
            hit ? '$label ✓' : '$label —',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: hit ? const Color(0xFF10B981) : Colors.white54,
            ),
          ),
        ),
      ),
    );
  }
}

class SignalDetailScreen extends StatelessWidget {
  final Map<String, dynamic> signal;

  const SignalDetailScreen({super.key, required this.signal});

  Future<void> _openTerminal(String scheme, String fallbackPkg) async {
    final uri = Uri.parse(scheme);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      await launchUrl(Uri.parse('https://play.google.com/store/apps/details?id=$fallbackPkg'),
          mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = (signal['status'] ?? '').toString();
    final orderType = (signal['order_type'] ?? '').toString();
    final isBuy = orderType.toUpperCase().contains('BUY');
    final pips = (signal['total_pips'] ?? '+0.0').toString();
    final isNeg = pips.startsWith('-');
    final timeline = (signal['timeline'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: const Text('Signal Details', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: () => copyValue(
              context,
              'Signal',
              'XAUUSD $orderType | Entry: ${signal['entry']} | TP1: ${signal['tp1']} | TP2: ${signal['tp2']} | TP3: ${signal['tp3']} | SL: ${signal['sl']}',
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1128),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(
              children: [
                const Icon(Icons.layers_rounded, color: Color(0xFFF59E0B), size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text('XAUUSD',
                              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: (isBuy ? const Color(0xFF10B981) : const Color(0xFFEF4444))
                                  .withOpacity(0.18),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(orderType,
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color:
                                        isBuy ? const Color(0xFF10B981) : const Color(0xFFEF4444))),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(format12Hour(signal['created_at']?.toString()),
                          style: const TextStyle(fontSize: 12, color: Colors.white54)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: statusColor(status)),
                  ),
                  child: Text(status,
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.bold, color: statusColor(status))),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1128),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Total Pips', style: TextStyle(color: Colors.white70, fontSize: 14)),
                Text(pips,
                    style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: isNeg ? const Color(0xFFEF4444) : const Color(0xFF10B981))),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1128),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: _PriceCell(label: 'Entry', value: '${signal['entry'] ?? ''}')),
                    Expanded(child: _PriceCell(label: 'TP1', value: '${signal['tp1'] ?? ''}')),
                    Expanded(child: _PriceCell(label: 'TP2', value: '${signal['tp2'] ?? ''}')),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(child: _PriceCell(label: 'TP3', value: '${signal['tp3'] ?? ''}')),
                    Expanded(child: _PriceCell(label: 'SL', value: '${signal['sl'] ?? ''}')),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Status',
                              style: TextStyle(fontSize: 11, color: Colors.white54)),
                          const SizedBox(height: 2),
                          Text(status,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6D28D9),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => _openTerminal('metatrader4://', 'net.metaquotes.metatrader4'),
                  icon: const Icon(Icons.swap_horiz_rounded, color: Colors.white),
                  label: const Text('Open MT4',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => _openTerminal('metatrader5://', 'net.metaquotes.metatrader5'),
                  icon: const Icon(Icons.candlestick_chart_rounded, color: Colors.white),
                  label: const Text('Open MT5',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1128),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Trade Timeline',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                ...timeline.map((step) {
                  final stepPips = (step['pips'] ?? '').toString();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline_rounded,
                            color: Color(0xFF10B981), size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${step['event'] ?? ''}',
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                              Text(format12Hour(step['time']?.toString()),
                                  style: const TextStyle(fontSize: 11, color: Colors.white54)),
                            ],
                          ),
                        ),
                        if (stepPips.isNotEmpty)
                          Text(
                            stepPips,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: stepPips.startsWith('-')
                                  ? const Color(0xFFEF4444)
                                  : const Color(0xFF10B981),
                            ),
                          ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF2B1644), Color(0xFF1A1128)]),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFF8B5CF6).withOpacity(0.4)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.auto_awesome, color: Color(0xFFF59E0B), size: 16),
                          SizedBox(width: 6),
                          Text('AI Summary', style: TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text('${signal['ai_summary'] ?? ''}',
                          style: const TextStyle(fontSize: 12, color: Colors.white70)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 48,
                  height: 48,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(colors: [Color(0xFFEC4899), Color(0xFF8B5CF6)]),
                  ),
                  child: const Center(
                    child: Text('AI',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1128),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.thumb_up_alt_outlined, color: Color(0xFF8B5CF6), size: 18),
                    SizedBox(width: 8),
                    Text('Why AI Likes This Trade',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _MiniAiCol(
                        icon: Icons.trending_up_rounded,
                        title: 'Structure & Trend',
                        body: '${signal['structure_trend'] ?? ''}',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _MiniAiCol(
                        icon: Icons.bar_chart_rounded,
                        title: 'MACD',
                        body: '${signal['macd'] ?? ''}',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _MiniAiCol(
                        icon: Icons.speed_rounded,
                        title: 'RSI',
                        body: '${signal['rsi'] ?? ''}',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1128),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.psychology_rounded, color: Color(0xFFEC4899), size: 20),
                    SizedBox(width: 8),
                    Text('AI Analysis',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 12),
                _BulletItem(title: 'Structure & trend', text: '${signal['structure_trend'] ?? ''}'),
                _BulletItem(title: 'Momentum', text: '${signal['rsi'] ?? ''}, ${signal['macd'] ?? ''}'),
                _BulletItem(title: 'Volatility', text: '${signal['volatility'] ?? ''}'),
                _BulletItem(title: 'Price plan', text: '${signal['price_plan'] ?? ''}'),
                _BulletItem(title: 'Risk', text: '${signal['risk'] ?? ''}'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniAiCol extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;

  const _MiniAiCol({required this.icon, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF120B1E),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: const Color(0xFF8B5CF6), size: 16),
          const SizedBox(height: 6),
          Text(title, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(body, style: const TextStyle(fontSize: 10, color: Colors.white60)),
        ],
      ),
    );
  }
}

class _BulletItem extends StatelessWidget {
  final String title;
  final String text;

  const _BulletItem({required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('• $title', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          const SizedBox(height: 2),
          Text(text, style: const TextStyle(fontSize: 12, color: Colors.white70)),
        ],
      ),
    );
  }
}

class AboutGoldMineScreen extends StatelessWidget {
  const AboutGoldMineScreen({super.key});

  Future<void> _launch(String url) async {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 12),
          const Center(
            child: Icon(Icons.diamond_rounded, color: Color(0xFFF59E0B), size: 54),
          ),
          const SizedBox(height: 12),
          const Center(
            child: Text('DILIGENT GOLD MINE',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 8),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withOpacity(0.18),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text('Free Community Edition • \$0 Cost',
                  style: TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.w600)),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Dedicated exclusively to XAUUSD (Gold) trading signals. All entries, take-profit targets, stop-loss levels, and technical breakdowns are provided 100% free of charge.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, height: 1.4),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1128),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFF59E0B).withOpacity(0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.person_pin_rounded, color: Color(0xFFF59E0B), size: 22),
                    SizedBox(width: 8),
                    Text('About the Creator',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'JOHNSON OLUMIDE BOLAJI',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFFF59E0B)),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Professional Computer Scientist and Mathematician',
                  style: TextStyle(fontSize: 13, color: Colors.white70),
                ),
                const Divider(height: 24, color: Colors.white12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.play_circle_fill_rounded, color: Colors.redAccent),
                  title: const Text('YouTube Channel: LEARNING REPUBLIC',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  subtitle: const Text('Tap to search on YouTube',
                      style: TextStyle(fontSize: 12, color: Colors.white54)),
                  onTap: () => _launch(
                      'https://www.youtube.com/results?search_query=LEARNING+REPUBLIC'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.phone_rounded, color: Color(0xFF8B5CF6)),
                  title: const Text('Phone: +2347077867765',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  subtitle: const Text('Tap to call',
                      style: TextStyle(fontSize: 12, color: Colors.white54)),
                  onTap: () => _launch('tel:+2347077867765'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.chat_rounded, color: Color(0xFF10B981)),
                  title: const Text('WhatsApp: +2347036129302',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  subtitle: const Text('Tap to message on WhatsApp',
                      style: TextStyle(fontSize: 12, color: Colors.white54)),
                  onTap: () => _launch('https://wa.me/2347036129302'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
