import 'package:flutter/material.dart';

import '../analysis/study_list.dart';
import '../theme/cicla_feedback_panel.dart';
import '../theme/cicla_theme.dart';
import 'study_page_controller.dart';

/// The two study collections share loading, retry and lazy year/row rendering.
class PagedStudiesView extends StatefulWidget {
  const PagedStudiesView({
    super.key,
    required this.controller,
    required this.onOpen,
    required this.header,
    this.keyOf,
    this.failureTitle = 'No pudimos cargar tus estudios.',
  });
  final StudyPageController controller;
  final Future<void> Function(StudyListEntry) onOpen;
  final List<Widget> Function() header;
  final Key Function(StudyListEntry)? keyOf;
  final String failureTitle;
  @override
  State<PagedStudiesView> createState() => _PagedStudiesViewState();
}

class _PagedStudiesViewState extends State<PagedStudiesView> {
  final scroll = ScrollController();
  late String filterKey;
  late int session;
  bool wasLoading = false;
  double? retainedOffset;
  bool restoreScheduled = false;

  @override
  void initState() {
    super.initState();
    filterKey = StudyPageController.filterKey(widget.controller.filters);
    session = widget.controller.apiClient.sessionRevision.value;
    widget.controller.addListener(_changed);
    scroll.addListener(_nearEnd);
  }

  @override
  void didUpdateWidget(covariant PagedStudiesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
      filterKey = StudyPageController.filterKey(widget.controller.filters);
      session = widget.controller.apiClient.sessionRevision.value;
      retainedOffset = null;
      wasLoading = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && scroll.hasClients) scroll.jumpTo(0);
      });
    }
  }

  void _changed() {
    final c = widget.controller;
    final key = StudyPageController.filterKey(c.filters);
    final changed =
        key != filterKey || session != c.apiClient.sessionRevision.value;
    if (changed) {
      filterKey = key;
      session = c.apiClient.sessionRevision.value;
      retainedOffset = null;
      if (scroll.hasClients) scroll.jumpTo(0);
    } else if (c.loading && !wasLoading && scroll.hasClients) {
      retainedOffset ??= scroll.offset;
    }
    wasLoading = c.loading;
    if (!c.loading &&
        !c.failed &&
        retainedOffset != null &&
        !restoreScheduled) {
      restoreScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        restoreScheduled = false;
        if (!mounted || !scroll.hasClients || retainedOffset == null) return;
        final target = retainedOffset!.clamp(
          0.0,
          scroll.position.maxScrollExtent,
        );
        scroll.jumpTo(target);
        if (retainedOffset! <= scroll.position.maxScrollExtent ||
            c.nextCursor == null) {
          retainedOffset = null;
        } else if (!c.moreFailed) {
          c.loadMore();
        }
      });
    }
  }

  void _nearEnd() {
    final c = widget.controller;
    if (scroll.hasClients &&
        scroll.position.extentAfter < 300 &&
        !c.moreFailed &&
        !c.failed) {
      c.loadMore();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final c = widget.controller;
      final rows = <({String? year, StudyListEntry? entry})>[];
      String? previous;
      for (final entry in c.items) {
        final year = entry.date?.year.toString() ?? 'Sin fecha';
        if (year != previous) rows.add((year: year, entry: null));
        previous = year;
        rows.add((year: null, entry: entry));
      }
      return RefreshIndicator(
        onRefresh: c.load,
        child: CustomScrollView(
          controller: scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              sliver: SliverList.list(children: widget.header()),
            ),
            if (c.loading)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
            if (c.failed)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: CiclaFeedbackPanel(
                    icon: Icons.cloud_off_outlined,
                    title: widget.failureTitle,
                    description: 'Revisá tu conexión e intentá de nuevo.',
                    actionLabel: 'Reintentar',
                    onAction: c.load,
                  ),
                ),
              ),
            if (!c.loading && !c.failed && c.items.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: CiclaFeedbackPanel(
                    icon: c.filters.isActive
                        ? Icons.filter_alt_off_outlined
                        : Icons.biotech_outlined,
                    title: c.filters.isActive
                        ? 'No hay estudios para los filtros elegidos.'
                        : 'Todavía no tenés estudios guardados.',
                    description: c.filters.isActive
                        ? 'Probá con otras fechas o tipos, o quitá los filtros.'
                        : 'Cargá un estudio con el botón +. Tus análisis confirmados y otros PDFs van a aparecer acá.',
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverList.builder(
                itemCount: c.loading || c.failed ? 0 : rows.length,
                itemBuilder: (context, index) {
                  final row = rows[index];
                  if (row.year != null) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
                      child: Text(
                        row.year!.toUpperCase(),
                        style: CiclaText.secondary,
                      ),
                    );
                  }
                  final entry = row.entry!;
                  return Material(
                    color: CiclaColors.surface,
                    child: StudyListRow(
                      key: widget.keyOf?.call(entry) ?? entry.key,
                      entry: entry,
                      onTap: () async {
                        await widget.onOpen(entry);
                        if (mounted) await c.load();
                      },
                    ),
                  );
                },
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                child: c.loadingMore
                    ? const Center(child: CircularProgressIndicator())
                    : c.moreFailed
                    ? Column(
                        children: [
                          const Text('No pudimos cargar más estudios.'),
                          TextButton(
                            key: const Key('retry-more-studies'),
                            onPressed: c.loadMore,
                            child: const Text('Reintentar'),
                          ),
                        ],
                      )
                    : c.nextCursor != null && !c.loading && !c.failed
                    ? TextButton(
                        key: const Key('load-more-studies'),
                        onPressed: c.loadMore,
                        child: const Text('Cargar más'),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ],
        ),
      );
    },
  );
}
