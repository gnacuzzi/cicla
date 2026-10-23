import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_theme.dart';
import '../theme/cicla_action_dialog.dart';

typedef AnalysisDocumentViewerBuilder = Widget Function(
  Uint8List bytes,
  String fileName,
);

class BloodAnalysisDocumentScreen extends StatefulWidget {
  const BloodAnalysisDocumentScreen({
    super.key,
    required this.apiClient,
    required this.analysisId,
    required this.fileName,
    this.viewerBuilder,
    this.isOtherStudy = false,
    this.displayName,
    this.allowDeletion = false,
  });

  final CiclaApiClient apiClient;
  final int analysisId;
  final bool isOtherStudy;
  final String fileName;
  final String? displayName;
  final bool allowDeletion;
  final AnalysisDocumentViewerBuilder? viewerBuilder;

  @override
  State<BloodAnalysisDocumentScreen> createState() =>
      _BloodAnalysisDocumentScreenState();
}

class _BloodAnalysisDocumentScreenState
    extends State<BloodAnalysisDocumentScreen> {
  Uint8List? _bytes;
  bool _loading = true;
  bool _failed = false;
  bool _notFound = false;
  bool _deleting = false;
  bool _confirmingDeletion = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
      _notFound = false;
      _bytes = null;
    });
    try {
      final bytes = widget.isOtherStudy
          ? await widget.apiClient.getOtherStudyDocument(widget.analysisId)
          : await widget.apiClient.getBloodAnalysisDocument(widget.analysisId);
      if (mounted) setState(() => _bytes = bytes);
    } on OtherStudyNotFoundException {
      if (mounted) setState(() => _notFound = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _delete() async {
    if (_deleting || _confirmingDeletion) return;
    _confirmingDeletion = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => CiclaActionDialog(
        title: '¿Eliminar estudio?',
        content: Text(
          'Se eliminará «${widget.displayName ?? widget.fileName}» de tu historia junto con su documento PDF original. Esta acción no se puede deshacer.',
        ),
        cancelKey: const Key('cancel-delete-other-study'),
        confirmKey: const Key('confirm-delete-other-study'),
        onCancel: () => Navigator.of(context).pop(false),
        onConfirm: () => Navigator.of(context).pop(true),
        confirmLabel: 'Eliminar',
      ),
    );
    _confirmingDeletion = false;
    if (!mounted || confirmed != true) return;
    setState(() => _deleting = true);
    try {
      await widget.apiClient.deleteOtherStudy(widget.analysisId);
      if (!mounted) return;
      setState(() => _deleting = false);
      // Actualiza PopScope antes de cerrar la pantalla con el resultado.
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No pudimos eliminar el estudio. Intentá de nuevo.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_deleting,
    child: Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !_deleting,
        actions: [
          if (widget.isOtherStudy && widget.allowDeletion)
            IconButton(
              key: const Key('delete-other-study'),
              tooltip: 'Eliminar estudio',
              onPressed: _deleting ? null : _delete,
              icon: _deleting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.delete_outline_rounded),
            ),
        ],
        title: Text(
          widget.displayName ?? widget.fileName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: editorialStyle.copyWith(fontSize: 22),
        ),
      ),
      body: AbsorbPointer(
        absorbing: _deleting,
        child: SafeArea(
          child: switch ((_loading, _failed, _bytes)) {
            (true, _, _) => const Center(child: CircularProgressIndicator()),
            (_, _, _) when _notFound => _DocumentError(
              message: 'Este estudio ya no está disponible.',
              onBack: () => Navigator.of(context).pop(),
            ),
            (_, true, _) => _DocumentError(onRetry: _load),
            (_, _, final bytes?) =>
              widget.viewerBuilder?.call(bytes, widget.fileName) ??
                  StudyPdfViewer(
                    bytes: bytes,
                    fileName: widget.fileName,
                    onRetry: _load,
                  ),
            _ => _DocumentError(onRetry: _load),
          },
        ),
      ),
    ),
  );
}

class _DocumentError extends StatelessWidget {
  const _DocumentError({
    this.onRetry,
    this.onBack,
    this.message = 'No pudimos abrir el documento original.',
  });

  final VoidCallback? onRetry;
  final VoidCallback? onBack;
  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: CiclaColors.error,
            size: 36,
          ),
          const SizedBox(height: 14),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          if (onRetry != null)
            OutlinedButton(onPressed: onRetry, child: const Text('Reintentar')),
          if (onBack != null)
            OutlinedButton(
              onPressed: onBack,
              child: const Text('Volver a estudios'),
            ),
        ],
      ),
    ),
  );
}

/// Shared original-document viewer for blood analyses and other studies.
class StudyPdfViewer extends StatefulWidget {
  const StudyPdfViewer({
    super.key,
    required this.bytes,
    required this.fileName,
    required this.onRetry,
  });

  final Uint8List bytes;
  final String fileName;
  final VoidCallback onRetry;

  @override
  State<StudyPdfViewer> createState() => _StudyPdfViewerState();
}

class _StudyPdfViewerState extends State<StudyPdfViewer> {
  final _controller = PdfViewerController();
  int _page = 1;
  int _pageCount = 0;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: PdfViewer.data(
          widget.bytes,
          sourceName: widget.fileName,
          controller: _controller,
          params: PdfViewerParams(
            onViewerReady: (document, controller) {
              if (!mounted) return;
              setState(() {
                _pageCount = document.pages.length;
                _page = controller.pageNumber ?? 1;
              });
            },
            onPageChanged: (page) {
              if (mounted && page != null) setState(() => _page = page);
            },
            loadingBannerBuilder: (context, downloaded, total) =>
                const Center(child: CircularProgressIndicator()),
            errorBannerBuilder: (context, error, stackTrace, document) =>
                _DocumentError(
                  message:
                      'No pudimos mostrar este PDF. Intentá abrirlo de nuevo.',
                  onRetry: widget.onRetry,
                ),
          ),
        ),
      ),
      if (_pageCount > 0)
        PdfPageNavigation(
          page: _page,
          pageCount: _pageCount,
          onGoToPage: (page) => _controller.goToPage(pageNumber: page),
        ),
    ],
  );
}

class PdfPageNavigation extends StatelessWidget {
  const PdfPageNavigation({
    super.key,
    required this.page,
    required this.pageCount,
    required this.onGoToPage,
  });

  final int page;
  final int pageCount;
  final ValueChanged<int> onGoToPage;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: 'Página anterior',
          onPressed: page > 1 ? () => onGoToPage(page - 1) : null,
          icon: const Icon(Icons.chevron_left),
        ),
        Flexible(
          child: Semantics(
            liveRegion: true,
            child: Text('Página $page de $pageCount'),
          ),
        ),
        IconButton(
          tooltip: 'Página siguiente',
          onPressed: page < pageCount ? () => onGoToPage(page + 1) : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    ),
  );
}
