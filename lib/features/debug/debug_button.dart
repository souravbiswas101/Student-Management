import 'package:material_ui/material_ui.dart';

import '../../core/routes/app_routes.dart';
import '../../core/services/debug_log.dart';

/// A small draggable bug button above every screen. Tap → Debug screen.
/// Turns red with a count when errors were logged.
class DebugButtonOverlay extends StatefulWidget {
  const DebugButtonOverlay({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<DebugButtonOverlay> createState() => _DebugButtonOverlayState();
}

class _DebugButtonOverlayState extends State<DebugButtonOverlay> {
  Offset? _pos;
  static const double _size = 44;

  void _open() {
    final nav = widget.navigatorKey.currentState;
    if (nav == null) return;
    var onDebug = false;
    nav.popUntil((r) {
      onDebug = r.settings.name == AppRoutes.debug;
      return true;
    });
    if (!onDebug) nav.pushNamed(AppRoutes.debug);
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final pos = _pos ?? Offset(8, screen.height * 0.55);
    return Stack(
      children: [
        widget.child,
        Positioned(
          left: pos.dx,
          top: pos.dy,
          child: GestureDetector(
            onPanUpdate: (d) => setState(() {
              final p = pos + d.delta;
              _pos = Offset(
                p.dx.clamp(0, screen.width - _size),
                p.dy.clamp(0, screen.height - _size),
              );
            }),
            onTap: _open,
            child: ListenableBuilder(
              listenable: DebugLog.instance,
              builder: (context, _) {
                final errors = DebugLog.instance.errorCount;
                return Material(
                  elevation: 4,
                  shape: const CircleBorder(),
                  color: (errors > 0 ? Colors.red : Colors.black87).withValues(
                    alpha: 0.75,
                  ),
                  child: SizedBox(
                    width: _size,
                    height: _size,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const Icon(
                          Icons.bug_report_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                        if (errors > 0)
                          Positioned(
                            right: 2,
                            top: 2,
                            child: Text(
                              errors > 99 ? '99+' : '$errors',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
