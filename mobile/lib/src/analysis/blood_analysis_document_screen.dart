import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_theme.dart';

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
  });

  final CiclaApiClient apiClient;
  final int analysisId;
  final bool isOtherStudy;
  final String fileName;
  final String? displayName;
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final bytes = widget.isOtherStudy
          ? await widget.apiClient.getOtherStudyDocument(widget.analysisId)
          : await widget.apiClient.getBloodAnalysisDocument(widget.analysisId);
      if (mounted) setState(() => _bytes = bytes);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.displayName ?? widget.fileName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: editorialStyle.copyWith(fontSize: 22),
      ),
    ),
    body: SafeArea(
      child: switch ((_loading, _failed, _bytes)) {
        (true, _, _) => const Center(child: CircularProgressIndicator()),
        (_, true, _) => _DocumentError(onRetry: _load),
        (_, _, final bytes?) =>
          widget.viewerBuilder?.call(bytes, widget.fileName) ??
              PdfViewer.data(bytes, sourceName: widget.fileName),
        _ => _DocumentError(onRetry: _load),
      },
    ),
  );
}

class _DocumentError extends StatelessWidget {
  const _DocumentError({required this.onRetry});

  final VoidCallback onRetry;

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
          const Text(
            'No pudimos abrir el documento original.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: onRetry, child: const Text('Reintentar')),
        ],
      ),
    ),
  );
}
