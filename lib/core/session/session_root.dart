import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

/// Gives each signed-in session its own [ProviderContainer].
///
/// 23 Dec: after a sign-out, signing in as another driver showed the previous
/// driver's name, phone and vehicle, because every Riverpod provider (profile,
/// earnings, trips, payouts...) outlived the session. Invalidating them one
/// by one would miss the next provider someone adds, so the whole container
/// is replaced instead: when [resetWhen] says the session ended, a fresh
/// container from [create] takes over and the old one is disposed after the
/// frame. Nothing a previous user loaded can reach the next one.
class SessionRoot<T> extends StatefulWidget {
  const SessionRoot({
    super.key,
    required this.initial,
    required this.create,
    required this.session,
    required this.resetWhen,
    required this.child,
  });

  /// The container the app started with.
  final ProviderContainer initial;

  /// Builds (and prepares) the container for the next session.
  final Future<ProviderContainer> Function() create;

  /// What is watched to see a session end (the auth state).
  final ProviderListenable<T> session;

  /// True when moving from [previous] to [next] ends the session.
  final bool Function(T? previous, T next) resetWhen;

  final Widget child;

  @override
  State<SessionRoot<T>> createState() => _SessionRootState<T>();
}

class _SessionRootState<T> extends State<SessionRoot<T>> {
  late ProviderContainer _container = widget.initial;
  ProviderSubscription<T>? _subscription;
  int _generation = 0;
  bool _resetting = false;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  void _listen() {
    _subscription?.close();
    _subscription = _container.listen<T>(widget.session, (previous, next) {
      if (!_resetting && widget.resetWhen(previous, next)) _reset();
    });
  }

  Future<void> _reset() async {
    _resetting = true;
    try {
      final old = _container;
      final fresh = await widget.create();
      if (!mounted) {
        fresh.dispose();
        return;
      }
      _subscription?.close();
      setState(() {
        _container = fresh;
        _generation++;
      });
      _listen();
      // The old tree unmounts in the next frame; dispose after it. A frame
      // is requested so this also happens while the app is in the
      // background (a session can expire there), never leaving two live
      // containers with two sockets and two push listeners.
      WidgetsBinding.instance.scheduleFrame();
      await WidgetsBinding.instance.endOfFrame;
      old.dispose();
    } finally {
      _resetting = false;
    }
  }

  @override
  void dispose() {
    _subscription?.close();
    _container.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return UncontrolledProviderScope(
      key: ValueKey<int>(_generation),
      container: _container,
      child: widget.child,
    );
  }
}
