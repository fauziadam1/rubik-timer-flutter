import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'firebase_options.dart';
import 'login.dart';
import 'models/solve.dart';
import 'providers/solve_provider.dart';
import 'services/scramble_generator.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  runApp(const RubikTimerApp());
}

class RubikTimerApp extends StatelessWidget {
  const RubikTimerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        StreamProvider<User?>(
          create: (_) => FirebaseAuth.instance.authStateChanges(),
          initialData: null,
        ),
        ChangeNotifierProxyProvider<User?, SolveProvider?>(
          create: (_) => null,
          update: (_, user, previous) {
            if (user == null) return null;
            if (previous != null && previous.userId == user.uid) return previous;
            return SolveProvider(userId: user.uid);
          },
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Rubik Timer',
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2563EB)),
          useMaterial3: true,
          scaffoldBackgroundColor: const Color(0xFFF6F7FB),
        ),
        home: const AuthGate(),
      ),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<User?>();

    if (user == null) {
      return const LoginPage();
    }

    return const RubikTimerHome();
  }
}

class RubikTimerHome extends StatefulWidget {
  const RubikTimerHome({super.key});

  @override
  State<RubikTimerHome> createState() => _RubikTimerHomeState();
}

class _RubikTimerHomeState extends State<RubikTimerHome> {
  final ScrambleGenerator _scrambleGenerator = ScrambleGenerator();
  final FocusNode _timerFocusNode = FocusNode();

  Timer? _ticker;
  DateTime? _startedAt;
  Duration _elapsed = Duration.zero;
  String _scramble = '';
  int _selectedIndex = 0;
  bool _isHoldingToStart = false;

  bool get _isRunning => _ticker != null;

  @override
  void initState() {
    super.initState();
    _scramble = _scrambleGenerator.generate();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _timerFocusNode.dispose();
    super.dispose();
  }

  void _startTimer() {
    if (_isRunning) return;
    setState(() {
      _isHoldingToStart = false;
      _elapsed = Duration.zero;
      _startedAt = DateTime.now();
      _ticker = Timer.periodic(const Duration(milliseconds: 23), (_) {
        if (_startedAt == null) return;
        setState(() => _elapsed = DateTime.now().difference(_startedAt!));
      });
    });
  }

  Future<void> _stopTimer() async {
    if (!_isRunning) return;
    _ticker?.cancel();
    _ticker = null;

    final solveTime = _elapsed.inMilliseconds / 1000;
    setState(() => _isHoldingToStart = false);

    final provider = context.read<SolveProvider>();
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => ChangeNotifierProvider.value(
        value: provider,
        child: SaveSolveDialog(time: solveTime, scramble: _scramble),
      ),
    );

    if (!mounted) return;
    setState(() {
      if (saved == true) {
        _scramble = _scrambleGenerator.generate();
      }
    });
  }

  void _resetTimer() {
    _ticker?.cancel();
    setState(() {
      _ticker = null;
      _startedAt = null;
      _elapsed = Duration.zero;
      _isHoldingToStart = false;
    });
  }

  void _prepareStart() {
    _timerFocusNode.requestFocus();
    if (_isRunning || _isHoldingToStart) return;
    setState(() {
      _elapsed = Duration.zero;
      _isHoldingToStart = true;
    });
  }

  void _releaseStart() {
    if (!_isHoldingToStart || _isRunning) return;
    _startTimer();
  }

  void _cancelPreparedStart() {
    if (!_isHoldingToStart) return;
    setState(() => _isHoldingToStart = false);
  }

  Future<void> _handlePressDown() async {
    _timerFocusNode.requestFocus();
    if (_isRunning) {
      await _stopTimer();
    } else {
      _prepareStart();
    }
  }

  Future<void> _toggleTimer() async {
    _timerFocusNode.requestFocus();
    if (_isRunning) {
      await _stopTimer();
    } else {
      _startTimer();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      TimerPage(
        focusNode: _timerFocusNode,
        elapsed: _elapsed,
        isRunning: _isRunning,
        isHoldingToStart: _isHoldingToStart,
        scramble: _scramble,
        onToggle: _toggleTimer,
        onPressDown: _handlePressDown,
        onPressUp: _releaseStart,
        onPressCancel: _cancelPreparedStart,
        onReset: _resetTimer,
        onNewScramble: () {
          setState(() => _scramble = _scrambleGenerator.generate());
        },
      ),
      const HistoryPage(),
      const StatsPage(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rubik Timer'),
        actions: [
          IconButton(
            tooltip: 'Clear all history',
            onPressed: () => _confirmClearAll(context),
            icon: const Icon(Icons.delete_sweep_outlined),
          ),
          IconButton(
            tooltip: 'Logout',
            onPressed: _logout,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.timer_outlined),
            selectedIcon: Icon(Icons.timer),
            label: 'Timer',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history),
            label: 'History',
          ),
          NavigationDestination(
            icon: Icon(Icons.query_stats_outlined),
            selectedIcon: Icon(Icons.query_stats),
            label: 'Stats',
          ),
        ],
      ),
    );
  }

  Future<void> _confirmClearAll(BuildContext context) async {
    final provider = context.read<SolveProvider>();
    if (provider.solves.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear all history?'),
        content: const Text('Semua data solve di Firestore akan dihapus.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus semua'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await provider.clearAll();
    }
  }

  Future<void> _logout() async {
    _ticker?.cancel();
    await FirebaseAuth.instance.signOut();
  }
}

class TimerPage extends StatelessWidget {
  const TimerPage({
    super.key,
    required this.focusNode,
    required this.elapsed,
    required this.isRunning,
    required this.isHoldingToStart,
    required this.scramble,
    required this.onToggle,
    required this.onPressDown,
    required this.onPressUp,
    required this.onPressCancel,
    required this.onReset,
    required this.onNewScramble,
  });

  final FocusNode focusNode;
  final Duration elapsed;
  final bool isRunning;
  final bool isHoldingToStart;
  final String scramble;
  final Future<void> Function() onToggle;
  final Future<void> Function() onPressDown;
  final VoidCallback onPressUp;
  final VoidCallback onPressCancel;
  final VoidCallback onReset;
  final VoidCallback onNewScramble;

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      focusNode: focusNode,
      onKeyEvent: (node, event) {
        if (event.logicalKey != LogicalKeyboardKey.space) {
          return KeyEventResult.ignored;
        }

        if (event is KeyDownEvent) {
          onPressDown();
          return KeyEventResult.handled;
        }

        if (event is KeyUpEvent) {
          onPressUp();
          return KeyEventResult.handled;
        }

        return KeyEventResult.ignored;
      },
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 640;
            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 980),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ScramblePanel(
                        scramble: scramble,
                        onNewScramble: onNewScramble,
                      ),
                      const SizedBox(height: 18),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (_) => onPressDown(),
                        onTapUp: (_) => onPressUp(),
                        onTapCancel: onPressCancel,
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: compact ? 16 : 32,
                            vertical: compact ? 30 : 46,
                          ),
                          decoration: BoxDecoration(
                            color: isHoldingToStart
                                ? const Color(0xFFDCFCE7)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isHoldingToStart
                                  ? const Color(0xFF22C55E)
                                  : const Color(0xFFE5E7EB),
                              width: isHoldingToStart ? 2 : 1,
                            ),
                          ),
                          child: Column(
                            children: [
                              FittedBox(
                                child: Text(
                                  formatTime(elapsed.inMilliseconds / 1000),
                                  style: TextStyle(
                                    fontSize: compact ? 68 : 104,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0,
                                    color: isRunning
                                        ? const Color(0xFF16A34A)
                                        : isHoldingToStart
                                        ? const Color(0xFF15803D)
                                        : const Color(0xFF111827),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                isRunning
                                    ? 'Tap atau tekan space untuk stop'
                                    : isHoldingToStart
                                    ? 'Lepas untuk mulai'
                                    : 'Hold lalu lepas untuk mulai',
                                style: TextStyle(
                                  color: isHoldingToStart
                                      ? const Color(0xFF15803D)
                                      : const Color(0xFF6B7280),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        alignment: WrapAlignment.center,
                        children: [
                          FilledButton.icon(
                            onPressed: onToggle,
                            icon: Icon(
                              isRunning ? Icons.stop : Icons.play_arrow,
                            ),
                            label: Text(isRunning ? 'Stop' : 'Start'),
                          ),
                          OutlinedButton.icon(
                            onPressed: onReset,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Reset'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const TimerSummaryPanel(),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class TimerSummaryPanel extends StatelessWidget {
  const TimerSummaryPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<SolveProvider>(
      builder: (context, provider, child) {
        final best = provider.bestSolve?.effectiveTime;

        return LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 620;
            final leftItems = [
              _TimerSummaryItem(
                label: 'Rata-rata',
                value: provider.averageTime == null
                    ? '-'
                    : formatTime(provider.averageTime!),
              ),
              _TimerSummaryItem(
                label: 'Terbaik',
                value: best == null ? '-' : formatTime(best),
              ),
              _TimerSummaryItem(
                label: 'Jumlah solve',
                value: provider.totalSolves.toString(),
              ),
            ];
            final rightItems = [
              _TimerSummaryItem(
                label: 'Ao5',
                value: provider.averageOf5 == null
                    ? '-'
                    : formatTime(provider.averageOf5!),
              ),
              _TimerSummaryItem(
                label: 'Ao12',
                value: provider.averageOf12 == null
                    ? '-'
                    : formatTime(provider.averageOf12!),
              ),
              _TimerSummaryItem(
                label: 'Ao50',
                value: provider.averageOf50 == null
                    ? '-'
                    : formatTime(provider.averageOf50!),
              ),
            ];

            return Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: compact
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _TimerSummaryGroup(
                          title: 'Ringkasan',
                          items: leftItems,
                        ),
                        const SizedBox(height: 12),
                        _TimerSummaryGroup(title: 'Average', items: rightItems),
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _TimerSummaryGroup(
                            title: 'Ringkasan',
                            items: leftItems,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _TimerSummaryGroup(
                            title: 'Average',
                            items: rightItems,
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
}

class _TimerSummaryGroup extends StatelessWidget {
  const _TimerSummaryGroup({required this.title, required this.items});

  final String title;
  final List<_TimerSummaryItem> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: Color(0xFF4B5563),
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: items),
      ],
    );
  }
}

class _TimerSummaryItem extends StatelessWidget {
  const _TimerSummaryItem({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 96),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xFF6B7280), fontSize: 12),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScramblePanel extends StatelessWidget {
  const _ScramblePanel({required this.scramble, required this.onNewScramble});

  final String scramble;
  final VoidCallback onNewScramble;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              scramble,
              style: const TextStyle(
                fontSize: 20,
                height: 1.35,
                fontWeight: FontWeight.w700,
                letterSpacing: 0,
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: 'Generate scramble',
            onPressed: onNewScramble,
            icon: const Icon(Icons.shuffle),
          ),
        ],
      ),
    );
  }
}

class SaveSolveDialog extends StatefulWidget {
  const SaveSolveDialog({
    super.key,
    required this.time,
    required this.scramble,
    required this.provider,
  });

  final double time;
  final String scramble;
  final SolveProvider provider;

  @override
  State<SaveSolveDialog> createState() => _SaveSolveDialogState();
}

class _SaveSolveDialogState extends State<SaveSolveDialog> {
  final TextEditingController _commentController = TextEditingController();
  SolveStatus _status = SolveStatus.normal;
  bool _saving = false;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Save Solve?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            formatTime(widget.time),
            style: Theme.of(
              context,
            ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          Text(widget.scramble),
          const SizedBox(height: 16),
          DropdownButtonFormField<SolveStatus>(
            initialValue: _status,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'Status',
            ),
            items: SolveStatus.values
                .map(
                  (status) => DropdownMenuItem(
                    value: status,
                    child: Text(status.label),
                  ),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) setState(() => _status = value);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _commentController,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'Comment',
            ),
            maxLines: 2,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: _saving
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined),
          label: const Text('Simpan'),
        ),
      ],
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);

    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      debugPrint('Attempting to save solve for uid=$uid');

      if (uid == null) {
        throw Exception('User tidak terautentikasi.');
      }

      await widget.provider
          .createSolve(
            time: widget.time,
            scramble: widget.scramble,
            status: _status,
            comment: _commentController.text.trim(),
          )
          .timeout(const Duration(seconds: 15));

      if (mounted) Navigator.pop(context, true);
    } on TimeoutException {
      _showSaveError(
        'Gagal terhubung ke server (Timeout). Solve akan tetap tersimpan di lokal dan akan disinkronkan saat online.',
      );
      // We still pop with true because Firestore will eventually sync it
      if (mounted) Navigator.pop(context, true);
    } on FirebaseException catch (error) {
      debugPrint('Firebase Save Error: ${error.code} - ${error.message}');
      _showSaveError(_firebaseMessage(error));
    } catch (error) {
      debugPrint('General Save Error: $error');
      _showSaveError('Gagal menyimpan solve: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showSaveError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }
}

String _firebaseMessage(FirebaseException error) {
  switch (error.code) {
    case 'permission-denied':
      return 'Firestore menolak penyimpanan. Cek rules Firebase.';
    case 'unavailable':
      return 'Firestore sedang tidak tersedia. Coba lagi.';
    case 'network-request-failed':
      return 'Koneksi bermasalah. Coba lagi.';
    default:
      return error.message ?? 'Gagal menyimpan ke Firestore.';
  }
}

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<SolveProvider>(
      builder: (context, provider, child) {
        final solves = provider.filteredSolves;

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<SolveFilter>(
                  segments: const [
                    ButtonSegment(value: SolveFilter.all, label: Text('All')),
                    ButtonSegment(
                      value: SolveFilter.today,
                      label: Text('Hari ini'),
                    ),
                    ButtonSegment(
                      value: SolveFilter.thisWeek,
                      label: Text('Minggu ini'),
                    ),
                    ButtonSegment(value: SolveFilter.best, label: Text('Best')),
                  ],
                  selected: {provider.filter},
                  onSelectionChanged: (selection) {
                    provider.setFilter(selection.first);
                  },
                ),
              ),
            ),
            Expanded(
              child: solves.isEmpty
                  ? const Center(child: Text('Belum ada solve'))
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: solves.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final solve = solves[index];
                        return Dismissible(
                          key: ValueKey(solve.id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 18),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDC2626),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.delete_outline,
                              color: Colors.white,
                            ),
                          ),
                          confirmDismiss: (_) => _confirmDelete(context, solve),
                          child: SolveTile(
                            solve: solve,
                            onDelete: () => _confirmDelete(context, solve),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Future<bool> _confirmDelete(BuildContext context, Solve solve) async {
    final solveProvider = context.read<SolveProvider>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => ChangeNotifierProvider.value(
        value: solveProvider,
        child: AlertDialog(
          title: const Text('Hapus solve?'),
          content: Text(
            '${formatTime(solve.effectiveTime ?? solve.time)} akan dihapus.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            FilledButton.tonal(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Hapus'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && context.mounted) {
      await context.read<SolveProvider>().deleteSolve(solve.id);
      return true;
    }

    return false;
  }
}

class SolveTile extends StatelessWidget {
  const SolveTile({super.key, required this.solve, required this.onDelete});

  final Solve solve;
  final Future<bool> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    final displayTime = solve.effectiveTime == null
        ? 'DNF'
        : formatTime(solve.effectiveTime!);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        minLeadingWidth: 66,
        title: Text(
          displayTime,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text('${formatDate(solve.date)}\n${solve.scramble}'),
        isThreeLine: true,
        leading: SolveStatusBadge(status: solve.status),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Hapus solve',
              icon: const Icon(Icons.delete_outline, color: Color(0xFFDC2626)),
              onPressed: onDelete,
            ),
            IconButton(
              tooltip: 'Detail',
              icon: const Icon(Icons.chevron_right),
              onPressed: () {
                final provider = context.read<SolveProvider>();
                showDialog<void>(
                  context: context,
                  builder: (_) => ChangeNotifierProvider.value(
                    value: provider,
                    child: SolveDetailDialog(solve: solve),
                  ),
                );
              },
            ),
          ],
        ),
        onTap: () {
          final provider = context.read<SolveProvider>();
          showDialog<void>(
            context: context,
            builder: (_) => ChangeNotifierProvider.value(
              value: provider,
              child: SolveDetailDialog(solve: solve),
            ),
          );
        },
      ),
    );
  }
}

class SolveStatusBadge extends StatelessWidget {
  const SolveStatusBadge({super.key, required this.status});

  final SolveStatus status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      SolveStatus.normal => const Color(0xFF2563EB),
      SolveStatus.plusTwo => const Color(0xFFF59E0B),
      SolveStatus.dnf => const Color(0xFFDC2626),
    };

    return Align(
      widthFactor: 1,
      child: Container(
        constraints: const BoxConstraints(minWidth: 56, maxWidth: 70),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            status.label,
            maxLines: 1,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0,
            ),
          ),
        ),
      ),
    );
  }
}

class SolveDetailDialog extends StatefulWidget {
  const SolveDetailDialog({super.key, required this.solve});

  final Solve solve;

  @override
  State<SolveDetailDialog> createState() => _SolveDetailDialogState();
}

class _SolveDetailDialogState extends State<SolveDetailDialog> {
  late final TextEditingController _commentController;
  late SolveStatus _status;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _commentController = TextEditingController(text: widget.solve.comment);
    _status = widget.solve.status;
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final effectiveTime = widget.solve.effectiveTime;

    return AlertDialog(
      title: const Text('Detail Solve'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              effectiveTime == null ? 'DNF' : formatTime(effectiveTime),
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(formatDate(widget.solve.date)),
            const SizedBox(height: 12),
            SelectableText(widget.solve.scramble),
            const SizedBox(height: 16),
            DropdownButtonFormField<SolveStatus>(
              initialValue: _status,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Status',
              ),
              items: SolveStatus.values
                  .map(
                    (status) => DropdownMenuItem(
                      value: status,
                      child: Text(status.label),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _status = value);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _commentController,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Comment',
              ),
              maxLines: 3,
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: _saving ? null : _delete,
          icon: const Icon(Icons.delete_outline),
          label: const Text('Hapus'),
          style: TextButton.styleFrom(foregroundColor: const Color(0xFFDC2626)),
        ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Tutup'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: _saving
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined),
          label: const Text('Update'),
        ),
      ],
    );
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await context.read<SolveProvider>().updateSolve(
      id: widget.solve.id,
      comment: _commentController.text.trim(),
      status: _status,
    );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus solve?'),
        content: Text(
          '${formatTime(widget.solve.effectiveTime ?? widget.solve.time)} akan dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    await context.read<SolveProvider>().deleteSolve(widget.solve.id);
    if (mounted) Navigator.pop(context);
  }
}

class StatsPage extends StatelessWidget {
  const StatsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<SolveProvider>(
      builder: (context, provider, child) {
        final best = provider.bestSolve?.effectiveTime;
        final trendPoints = provider.trendPoints;
        final latest = trendPoints.isEmpty ? null : trendPoints.last;
        final previous = trendPoints.length < 2
            ? null
            : trendPoints[trendPoints.length - 2];
        final change = latest == null || previous == null
            ? null
            : latest - previous;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                StatBox(
                  label: 'Best',
                  value: best == null ? '-' : formatTime(best),
                  icon: Icons.emoji_events_outlined,
                ),
                StatBox(
                  label: 'Ao5',
                  value: provider.averageOf5 == null
                      ? '-'
                      : formatTime(provider.averageOf5!),
                  icon: Icons.looks_5_outlined,
                ),
                StatBox(
                  label: 'Ao12',
                  value: provider.averageOf12 == null
                      ? '-'
                      : formatTime(provider.averageOf12!),
                  icon: Icons.grid_3x3_outlined,
                ),
                StatBox(
                  label: 'Total',
                  value: provider.totalSolves.toString(),
                  icon: Icons.numbers,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Progress Trend',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      _TrendBadge(change: change),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Menampilkan solve valid dari awal sampai terbaru. Lebih rendah lebih baik.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: const Color(0xFF6B7280),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      MiniMetric(
                        label: 'Latest',
                        value: latest == null ? '-' : formatTime(latest),
                      ),
                      MiniMetric(
                        label: 'Best',
                        value: best == null ? '-' : formatTime(best),
                      ),
                      MiniMetric(
                        label: 'Valid solves',
                        value: trendPoints.length.toString(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 280,
                    child: CustomPaint(
                      painter: TrendPainter(trendPoints),
                      child: const SizedBox.expand(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Wrap(
                    spacing: 14,
                    runSpacing: 8,
                    children: [
                      _LegendDot(color: Color(0xFF2563EB), label: 'Solve time'),
                      _LegendDot(color: Color(0xFF16A34A), label: 'Best'),
                      _LegendDot(color: Color(0xFFF59E0B), label: 'Rata-rata'),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class StatBox extends StatelessWidget {
  const StatBox({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 170,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFE5E7EB)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text(label, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 4),
            FittedBox(
              child: Text(
                value,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MiniMetric extends StatelessWidget {
  const MiniMetric({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 110),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: Color(0xFF6B7280), fontSize: 12),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _TrendBadge extends StatelessWidget {
  const _TrendBadge({required this.change});

  final double? change;

  @override
  Widget build(BuildContext context) {
    if (change == null) {
      return const SizedBox.shrink();
    }

    final improved = change! < 0;
    final color = improved ? const Color(0xFF16A34A) : const Color(0xFFDC2626);
    final icon = improved ? Icons.trending_down : Icons.trending_up;
    final prefix = improved ? '-' : '+';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 4),
          Text(
            '$prefix${formatTime(change!.abs())}',
            style: TextStyle(color: color, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(color: Color(0xFF4B5563))),
      ],
    );
  }
}

class TrendPainter extends CustomPainter {
  TrendPainter(this.points);

  final List<double> points;

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 48.0;
    const rightPad = 16.0;
    const topPad = 18.0;
    const bottomPad = 34.0;
    final chart = Rect.fromLTWH(
      leftPad,
      topPad,
      math.max(size.width - leftPad - rightPad, 1),
      math.max(size.height - topPad - bottomPad, 1),
    );

    final gridPaint = Paint()
      ..color = const Color(0xFFE5E7EB)
      ..strokeWidth = 1;

    if (points.length < 2) {
      final textPainter = TextPainter(
        text: const TextSpan(
          text: 'Belum cukup data untuk trend',
          style: TextStyle(color: Color(0xFF6B7280), fontSize: 14),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width);
      textPainter.paint(
        canvas,
        Offset(
          chart.left + (chart.width - textPainter.width) / 2,
          chart.top + (chart.height - textPainter.height) / 2,
        ),
      );
      return;
    }

    final minValue = points.reduce(math.min).toDouble();
    final maxValue = points.reduce(math.max).toDouble();
    final average = points.reduce((a, b) => a + b) / points.length;
    final padding = math.max((maxValue - minValue) * 0.12, 0.5).toDouble();
    final lowerBound = math.max(minValue - padding, 0).toDouble();
    final upperBound = maxValue + padding;
    final range = math.max(upperBound - lowerBound, 1).toDouble();

    double xFor(int index) {
      return chart.left + chart.width * index / (points.length - 1);
    }

    double yFor(double value) {
      final normalized = (value - lowerBound) / range;
      return chart.bottom - (normalized * chart.height);
    }

    final labelStyle = const TextStyle(color: Color(0xFF6B7280), fontSize: 11);
    for (var i = 0; i <= 4; i++) {
      final y = chart.top + chart.height * i / 4;
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), gridPaint);

      final value = upperBound - (range * i / 4);
      final label = TextPainter(
        text: TextSpan(text: formatTime(value), style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: leftPad - 8);
      label.paint(canvas, Offset(chart.left - label.width - 8, y - 7));
    }

    canvas.drawLine(
      Offset(chart.left, chart.bottom),
      Offset(chart.right, chart.bottom),
      Paint()
        ..color = const Color(0xFF9CA3AF)
        ..strokeWidth = 1.2,
    );
    canvas.drawLine(
      Offset(chart.left, chart.top),
      Offset(chart.left, chart.bottom),
      Paint()
        ..color = const Color(0xFF9CA3AF)
        ..strokeWidth = 1.2,
    );

    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = xFor(i);
      final y = yFor(points[i]);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    final areaPath = Path.from(path)
      ..lineTo(chart.right, chart.bottom)
      ..lineTo(chart.left, chart.bottom)
      ..close();
    canvas.drawPath(
      areaPath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x332563EB), Color(0x002563EB)],
        ).createShader(chart),
    );

    final averageY = yFor(average);
    canvas.drawLine(
      Offset(chart.left, averageY),
      Offset(chart.right, averageY),
      Paint()
        ..color = const Color(0xFFF59E0B)
        ..strokeWidth = 2,
    );

    final linePaint = Paint()
      ..color = const Color(0xFF2563EB)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(path, linePaint);

    final bestIndex = points.indexOf(minValue);
    for (var i = 0; i < points.length; i++) {
      final point = Offset(xFor(i), yFor(points[i]));
      final isBest = i == bestIndex;
      final isLatest = i == points.length - 1;

      canvas.drawCircle(
        point,
        isBest || isLatest ? 5.5 : 3.8,
        Paint()
          ..color = isBest ? const Color(0xFF16A34A) : Colors.white
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        point,
        isBest ? 5.5 : 4,
        Paint()
          ..color = isBest ? const Color(0xFF16A34A) : const Color(0xFF2563EB)
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke,
      );
    }

    _paintBubble(
      canvas,
      'Best ${formatTime(minValue)}',
      Offset(xFor(bestIndex), yFor(minValue)),
      const Color(0xFF16A34A),
      chart,
    );
    _paintBubble(
      canvas,
      'Latest ${formatTime(points.last)}',
      Offset(xFor(points.length - 1), yFor(points.last)),
      const Color(0xFF2563EB),
      chart,
    );

    final firstLabel = TextPainter(
      text: TextSpan(text: '#1', style: labelStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    firstLabel.paint(canvas, Offset(chart.left, chart.bottom + 10));

    final lastLabel = TextPainter(
      text: TextSpan(text: '#${points.length}', style: labelStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    lastLabel.paint(
      canvas,
      Offset(chart.right - lastLabel.width, chart.bottom + 10),
    );

    final averageLabel = TextPainter(
      text: TextSpan(text: 'Avg ${formatTime(average)}', style: labelStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    averageLabel.paint(
      canvas,
      Offset(chart.right - averageLabel.width, averageY - 18),
    );
  }

  void _paintBubble(
    Canvas canvas,
    String text,
    Offset anchor,
    Color color,
    Rect chart,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    const padding = EdgeInsets.symmetric(horizontal: 8, vertical: 5);
    final bubbleSize = Size(
      painter.width + padding.horizontal,
      painter.height + padding.vertical,
    );
    var left = anchor.dx - bubbleSize.width / 2;
    left = left.clamp(chart.left, chart.right - bubbleSize.width).toDouble();
    var top = anchor.dy - bubbleSize.height - 10;
    if (top < chart.top) top = anchor.dy + 10;

    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, top, bubbleSize.width, bubbleSize.height),
      const Radius.circular(6),
    );
    canvas.drawRRect(rect, Paint()..color = color);
    painter.paint(canvas, Offset(left + padding.left, top + padding.top));
  }

  @override
  bool shouldRepaint(covariant TrendPainter oldDelegate) {
    return oldDelegate.points != points;
  }
}

String formatTime(double seconds) {
  final minutes = seconds ~/ 60;
  final remainingSeconds = seconds - (minutes * 60);
  if (minutes > 0) {
    return '$minutes:${remainingSeconds.toStringAsFixed(2).padLeft(5, '0')}';
  }
  return remainingSeconds.toStringAsFixed(2);
}

String formatDate(DateTime date) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  return '$day/$month/${date.year} $hour:$minute';
}
onth/${date.year} $hour:$minute';
}
