import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_action_dialog.dart';
import '../theme/cicla_app_bar.dart';
import '../theme/cicla_theme.dart';
import 'blood_analysis_document_screen.dart';
import 'file_size_label.dart';
import 'other_study_edit_screen.dart';
import 'study_style.dart';

/// A study saved as its original PDF. Pops `true` once it is deleted.
class OtherStudyDetailScreen extends StatefulWidget {
  const OtherStudyDetailScreen({
    super.key,
    required this.apiClient,
    required this.study,
  });

  final CiclaApiClient apiClient;
  final OtherStudy study;

  @override
  State<OtherStudyDetailScreen> createState() => _OtherStudyDetailScreenState();
}

class _OtherStudyDetailScreenState extends State<OtherStudyDetailScreen> {
  late OtherStudy _study = widget.study;
  bool _deleting = false;

  Future<void> _edit() async {
    final updated = await Navigator.of(context).push<OtherStudy>(
      MaterialPageRoute(
        builder: (_) =>
            OtherStudyEditScreen(apiClient: widget.apiClient, study: _study),
      ),
    );
    if (!mounted || updated == null) return;
    setState(() => _study = updated);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Actualizamos el estudio.')));
  }

  Future<void> _openDocument() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => BloodAnalysisDocumentScreen(
        apiClient: widget.apiClient,
        analysisId: _study.id,
        fileName: _study.document.fileName,
        displayName: _study.name,
        isOtherStudy: true,
      ),
    ),
  );

  Future<void> _delete() async {
    if (_deleting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => CiclaActionDialog(
        title: '¿Eliminar estudio?',
        icon: Icons.delete_outline_rounded,
        destructive: true,
        content: Text(
          'Se borrará «${_study.name}» junto con su PDF. No se puede deshacer.',
        ),
        cancelKey: const Key('cancel-delete-other-study'),
        confirmKey: const Key('confirm-delete-other-study'),
        onCancel: () => Navigator.of(context).pop(false),
        onConfirm: () => Navigator.of(context).pop(true),
        confirmLabel: 'Eliminar',
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _deleting = true);
    try {
      await widget.apiClient.deleteOtherStudy(_study.id);
      if (!mounted) return;
      setState(() => _deleting = false);
      // Updates PopScope before closing with the result.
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
  Widget build(BuildContext context) {
    final style = _study.style;
    final date = _study.studyDate;
    return PopScope(
      canPop: !_deleting,
      child: Scaffold(
        appBar: ciclaAppBar(
          context,
          'Estudio',
          canGoBack: !_deleting,
          actions: [
            StudyHeaderAction(
              key: const Key('edit-other-study'),
              tooltip: 'Editar estudio',
              icon: Icons.edit_outlined,
              color: CiclaColors.primaryStrong,
              onPressed: _deleting ? null : _edit,
            ),
            const SizedBox(width: CiclaSpace.xs),
            StudyHeaderAction(
              key: const Key('delete-other-study'),
              tooltip: 'Eliminar estudio',
              icon: Icons.delete_outline_rounded,
              color: CiclaColors.error,
              onPressed: _deleting ? null : _delete,
            ),
            const SizedBox(width: CiclaSpace.md),
          ],
        ),
        body: AbsorbPointer(
          absorbing: _deleting,
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                  children: [
                    Container(
                      key: const Key('other-study-summary'),
                      padding: const EdgeInsets.all(CiclaSpace.md),
                      decoration: BoxDecoration(
                        color: CiclaColors.surface,
                        borderRadius: BorderRadius.circular(CiclaRadius.lg),
                        boxShadow: CiclaShadows.card,
                      ),
                      child: Row(
                        children: [
                          StudyIcon(style, size: 52),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  (_study.category?.style.label ?? 'Sin tipo')
                                      .toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1,
                                    color: style.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _study.name,
                                  style: CiclaText.body.copyWith(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    height: 1.3,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  date == null
                                      ? 'Fecha sin informar'
                                      : dateLabel(date),
                                  style: CiclaText.secondary,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    const StudySectionTitle('Documento'),
                    const SizedBox(height: 10),
                    StudyDocumentCard(
                      fileName: _study.document.fileName,
                      sizeBytes: _study.document.sizeBytes,
                      buttonKey: const Key('open-other-study-document'),
                      onOpen: _openDocument,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Round white icon button for a detail screen's header.
class StudyHeaderAction extends StatelessWidget {
  const StudyHeaderAction({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      boxShadow: CiclaShadows.card,
    ),
    child: IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: CiclaColors.surface,
        disabledBackgroundColor: CiclaColors.surface,
        minimumSize: const Size(44, 44),
      ),
      icon: Icon(icon, size: 20, color: color),
    ),
  );
}

/// Small uppercase heading between the cards of a study screen.
class StudySectionTitle extends StatelessWidget {
  const StudySectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Semantics(
      header: true,
      child: Text(
        text.toUpperCase(),
        style: CiclaText.secondary.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
        ),
      ),
    ),
  );
}

/// The study's original PDF with a button to open it.
class StudyDocumentCard extends StatelessWidget {
  const StudyDocumentCard({
    super.key,
    required this.fileName,
    required this.sizeBytes,
    required this.onOpen,
    this.buttonKey,
  });

  final String fileName;
  final int sizeBytes;
  final VoidCallback onOpen;
  final Key? buttonKey;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: CiclaColors.surface,
      borderRadius: BorderRadius.circular(CiclaRadius.lg),
      boxShadow: CiclaShadows.card,
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Container(
            height: 180,
            color: const Color(0xFFF6F1F3),
            alignment: Alignment.center,
            child: Container(
              width: 104,
              height: 140,
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
              decoration: BoxDecoration(
                color: CiclaColors.surface,
                borderRadius: BorderRadius.circular(6),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1F2B2027),
                    blurRadius: 16,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _PaperLine(widthFactor: 0.7, height: 7),
                  _PaperLine(widthFactor: 0.9),
                  _PaperLine(widthFactor: 0.85),
                  Expanded(child: _PaperLine(widthFactor: 1, height: null)),
                  _PaperLine(widthFactor: 0.9),
                  _PaperLine(widthFactor: 0.6),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CiclaText.label.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'PDF · ${fileSizeLabel(sizeBytes)}',
                      style: CiclaText.secondary.copyWith(fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: CiclaSpace.sm),
              FilledButton(
                key: buttonKey,
                onPressed: onOpen,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                ),
                child: const Text('Abrir'),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _PaperLine extends StatelessWidget {
  const _PaperLine({required this.widthFactor, this.height = 4});

  final double widthFactor;
  final double? height;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: FractionallySizedBox(
      widthFactor: widthFactor,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: const Color(0xFFF0E7EB),
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    ),
  );
}
