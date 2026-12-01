import 'dart:convert';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/feedback/app_feedback.dart';
import '../../models/usuario.dart';
import '../../providers/auth_provider.dart';
import '../../services/report_service.dart';

class ReportesAdminScreen extends ConsumerStatefulWidget {
  const ReportesAdminScreen({super.key});

  @override
  ConsumerState<ReportesAdminScreen> createState() =>
      _ReportesAdminScreenState();
}

class _ReportesAdminScreenState extends ConsumerState<ReportesAdminScreen> {
  static const _downloadHistoryKey = 'quarterlyReportDownloadHistory';

  final _reportService = ReportService();
  late final TextEditingController _yearController;
  late int _quarter;
  bool _downloading = false;
  List<Map<String, dynamic>> _downloadHistory = [];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _yearController = TextEditingController(text: '${now.year}');
    _quarter = ((now.month - 1) ~/ 3) + 1;
    _loadDownloadHistory();
  }

  @override
  void dispose() {
    _yearController.dispose();
    super.dispose();
  }

  Future<void> _loadDownloadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final encodedHistory = prefs.getString(_downloadHistoryKey);
    if (encodedHistory == null) return;

    try {
      final decodedHistory = jsonDecode(encodedHistory);
      if (!mounted || decodedHistory is! List) return;
      setState(() {
        _downloadHistory = decodedHistory
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      });
    } catch (_) {
      await prefs.remove(_downloadHistoryKey);
    }
  }

  Future<void> _addHistoryEntry(Map<String, dynamic> entry) async {
    final updatedHistory = [entry, ..._downloadHistory].take(50).toList();
    setState(() => _downloadHistory = updatedHistory);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_downloadHistoryKey, jsonEncode(updatedHistory));
  }

  Future<void> _clearDownloadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_downloadHistoryKey);
    if (!mounted) return;
    setState(() => _downloadHistory = []);
  }

  String _formatHistoryDate(String? value) {
    if (value == null) return '';
    final date = DateTime.tryParse(value);
    if (date == null) return value;
    return DateFormat('d MMM y, h:mm a', 'es').format(date.toLocal());
  }

  Future<void> _downloadReport() async {
    final year = int.tryParse(_yearController.text);
    final currentYear = DateTime.now().year;
    if (year == null || year < currentYear - 1 || year > currentYear) {
      showAppFeedback(
        message: 'El año debe ser ${currentYear - 1} o $currentYear.',
        type: AppFeedbackType.error,
      );
      return;
    }

    setState(() => _downloading = true);
    try {
      final bytes = await _reportService.downloadQuarterlyReport(
        year: year,
        quarter: _quarter,
      );
      final filename = 'reporte_trimestral_${year}_T$_quarter';
      final savedPath = await FileSaver.instance.saveAs(
        name: filename,
        bytes: bytes,
        fileExtension: 'xlsx',
        mimeType: MimeType.microsoftExcel,
        dialogTitle: 'Guardar reporte trimestral',
      );
      if (!mounted) return;
      await _addHistoryEntry({
        'id': '${DateTime.now().millisecondsSinceEpoch}-$year-T$_quarter',
        'year': year,
        'quarter': _quarter,
        'status': savedPath == null ? 'cancelled' : 'success',
        'filename': '$filename.xlsx',
        'message': savedPath == null ? 'Descarga cancelada.' : null,
        'date': DateTime.now().toIso8601String(),
      });
      showAppFeedback(
        message: savedPath == null
            ? 'Descarga cancelada.'
            : 'Reporte guardado: $filename.xlsx',
        type:
            savedPath == null ? AppFeedbackType.info : AppFeedbackType.success,
      );
    } catch (error) {
      if (!mounted) return;
      await _addHistoryEntry({
        'id': '${DateTime.now().millisecondsSinceEpoch}-$year-T$_quarter',
        'year': year,
        'quarter': _quarter,
        'status': 'error',
        'message': 'No se pudo descargar el reporte: $error',
        'date': DateTime.now().toIso8601String(),
      });
      showAppFeedback(
        message: 'No se pudo descargar el reporte: $error',
        type: AppFeedbackType.error,
      );
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = ref.watch(authProvider).role == AppRole.admin;
    if (!isAdmin) {
      return const Center(
          child: Text('Solo un administrador puede generar reportes.'));
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Reportes trimestrales',
                    style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 8),
                const Text(
                  'Descarga un Excel con el resumen, el historial de cambios y los registros disponibles del período.',
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _yearController,
                  enabled: !_downloading,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Año',
                    hintText: 'Año actual o anterior',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: _quarter,
                  decoration: const InputDecoration(labelText: 'Trimestre'),
                  items: const [
                    DropdownMenuItem(value: 1, child: Text('T1 · Enero–marzo')),
                    DropdownMenuItem(value: 2, child: Text('T2 · Abril–junio')),
                    DropdownMenuItem(
                        value: 3, child: Text('T3 · Julio–septiembre')),
                    DropdownMenuItem(
                        value: 4, child: Text('T4 · Octubre–diciembre')),
                  ],
                  onChanged: _downloading
                      ? null
                      : (quarter) {
                          if (quarter != null) {
                            setState(() => _quarter = quarter);
                          }
                        },
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _downloading ? null : _downloadReport,
                    icon: _downloading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download),
                    label: Text(_downloading
                        ? 'Generando reporte...'
                        : 'Descargar Excel'),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'El historial detallado empieza desde la instalación de la auditoría. '
                  'Los registros anteriores usan las fechas disponibles en la base de datos.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Historial de descargas',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (_downloadHistory.isNotEmpty)
                      TextButton(
                        onPressed: _clearDownloadHistory,
                        child: const Text('Limpiar'),
                      ),
                  ],
                ),
                if (_downloadHistory.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'Aún no hay descargas o intentos registrados en esta sesión.',
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _downloadHistory.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = _downloadHistory[index];
                      final status = item['status'] as String? ?? 'error';
                      final statusLabel = switch (status) {
                        'success' => 'Descargado',
                        'cancelled' => 'Cancelado',
                        _ => 'No descargado',
                      };
                      final statusColor = switch (status) {
                        'success' => Colors.green,
                        'cancelled' => Colors.grey,
                        _ => Colors.red,
                      };

                      return Card(
                        margin: EdgeInsets.zero,
                        child: ListTile(
                          title: Text('${item['year']} · T${item['quarter']}'),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_formatHistoryDate(item['date'] as String?)),
                              if (status == 'success')
                                Text(
                                  item['filename'] as String? ?? '',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                )
                              else
                                Text(item['message'] as String? ?? ''),
                            ],
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              statusLabel,
                              style: TextStyle(
                                color: statusColor,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
