import 'package:flutter/material.dart';

/// Keeps the consultation offset while a reload temporarily removes its content.
class CiclaRetainedScrollView extends StatefulWidget {
  const CiclaRetainedScrollView({
    super.key,
    required this.contentReady,
    required this.children,
    this.resetKey,
    this.padding,
    this.physics,
  });

  final bool contentReady;
  final Object? resetKey;
  final List<Widget> children;
  final EdgeInsetsGeometry? padding;
  final ScrollPhysics? physics;

  @override
  State<CiclaRetainedScrollView> createState() =>
      _CiclaRetainedScrollViewState();
}

class _CiclaRetainedScrollViewState extends State<CiclaRetainedScrollView> {
  final _controller = ScrollController();
  double? _retainedOffset;
  bool _restoreScheduled = false;

  @override
  void didUpdateWidget(covariant CiclaRetainedScrollView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.resetKey != widget.resetKey) {
      _retainedOffset = null;
    } else if (oldWidget.contentReady &&
        !widget.contentReady &&
        _controller.hasClients) {
      _retainedOffset = _controller.offset;
    }
    if (widget.contentReady) _scheduleRestore();
  }

  void _scheduleRestore() {
    if (_retainedOffset == null || _restoreScheduled) return;
    _restoreScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _restoreScheduled = false;
      if (!mounted || !widget.contentReady || !_controller.hasClients) return;
      final offset = _retainedOffset;
      if (offset == null) return;
      final position = _controller.position;
      final target = offset.clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      // Graphs can finish loading after the history sources and grow the list.
      // Until then, stay at the available end; a user scroll cancels restoration.
      if ((position.pixels - target).abs() > 0.1) {
        _controller.jumpTo(target);
        // Validate again after lazy list children have laid out at this offset.
        _scheduleRestore();
      } else if (offset <= position.maxScrollExtent) {
        _retainedOffset = null;
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) {
          if (notification.depth == 0 && widget.contentReady) {
            _scheduleRestore();
          }
          return false;
        },
        child: NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (notification.depth == 0 &&
                (notification is UserScrollNotification ||
                    notification is ScrollStartNotification &&
                        notification.dragDetails != null)) {
              _retainedOffset = null;
            }
            return false;
          },
          child: ListView(
            controller: _controller,
            padding: widget.padding,
            physics: widget.physics,
            children: widget.children,
          ),
        ),
      );
}
