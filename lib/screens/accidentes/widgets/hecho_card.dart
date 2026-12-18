import 'package:material_ui/material_ui.dart';

import '../../../screens/accidentes/widgets/photo_block.dart';
import '../../../screens/accidentes/widgets/photos_strip.dart';
import 'hecho_photos_carousel.dart';

class HechoCardMenuAction {
  final String id;
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool loading;

  const HechoCardMenuAction({
    required this.id,
    required this.label,
    required this.icon,
    required this.onTap,
    this.loading = false,
  });
}

class HechoCard extends StatelessWidget {
  final Map<String, dynamic> hecho;

  final String folio;
  final String fecha;
  final String hora;
  final String situacion;
  final String perito;
  final String ubicacion;

  final String fotoHecho;
  final String fotoHecho2;
  final String fotoSituacion;
  final List<String> fotosVehiculos;
  final String fotoConvenio;

  final bool isDownloading;
  final bool isSending;

  final VoidCallback onTapShow;
  final VoidCallback? onTapEdit;
  final VoidCallback? onDownload;
  final VoidCallback? onEnviarWhatsapp;
  final bool delegacionesIncompleto;
  final String? delegacionLabel;
  final List<String> capturaFaltanteDetalles;
  final List<HechoCardMenuAction> additionalMenuActions;
  final bool showViewAction;

  const HechoCard({
    super.key,
    required this.hecho,
    required this.folio,
    required this.fecha,
    required this.hora,
    required this.situacion,
    required this.perito,
    required this.ubicacion,
    required this.fotoHecho,
    required this.fotoHecho2,
    required this.fotoSituacion,
    required this.fotosVehiculos,
    required this.fotoConvenio,
    required this.isDownloading,
    required this.isSending,
    required this.onTapShow,
    required this.onTapEdit,
    required this.onDownload,
    required this.onEnviarWhatsapp,
    this.delegacionesIncompleto = false,
    this.delegacionLabel,
    this.capturaFaltanteDetalles = const [],
    this.additionalMenuActions = const [],
    this.showViewAction = true,
  });

  @override
  Widget build(BuildContext context) {
    final responsable = (hecho['responsable'] ?? '').toString().trim();
    final delegacion = (delegacionLabel ?? '').trim();
    final faltantes = capturaFaltanteDetalles
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList();
    final menuActions = <HechoCardMenuAction>[
      if (showViewAction)
        HechoCardMenuAction(
          id: 'show',
          label: 'Ver detalles',
          icon: Icons.visibility_outlined,
          onTap: onTapShow,
        ),
      if (onDownload != null || isDownloading)
        HechoCardMenuAction(
          id: 'download-report',
          label: 'Descargar informe',
          icon: Icons.download_outlined,
          onTap: isDownloading ? null : onDownload,
          loading: isDownloading,
        ),
      ...additionalMenuActions,
      if (onTapEdit != null)
        HechoCardMenuAction(
          id: 'edit',
          label: 'Editar',
          icon: Icons.edit_outlined,
          onTap: onTapEdit,
        ),
    ];

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: delegacionesIncompleto ? Colors.red.shade50 : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: delegacionesIncompleto
            ? BorderSide(color: Colors.red.shade300, width: 1.2)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTapShow,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(Icons.directions_car),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (delegacionesIncompleto)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                _StatusBadge(
                                  text: 'DELEGACIONES',
                                  color: Colors.red.shade700,
                                ),
                                _StatusBadge(
                                  text: 'CAPTURA INCOMPLETA',
                                  color: Colors.red.shade700,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              faltantes.isEmpty
                                  ? 'Falta completar la captura esperada.'
                                  : 'Falta capturar: ${faltantes.join(', ')}.',
                              style: TextStyle(
                                color: Colors.red.shade700,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    Text(
                      'Folio: $folio',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text('Fecha: $fecha ${hora == '—' ? '' : hora}'.trim()),
                    Text('Ubicación: $ubicacion'),
                    Text('Situación: $situacion'),
                    Text('Perito: $perito'),
                    if (delegacion.isNotEmpty) Text('Delegación: $delegacion'),
                    if (responsable.isNotEmpty)
                      Text('Responsable: $responsable'),
                    HechoPhotosCarousel(
                      primaryUrl: fotoHecho,
                      secondaryUrl: fotoHecho2,
                    ),
                    PhotoBlock(
                      label: 'Foto de la situacion',
                      url: fotoSituacion,
                    ),
                    if (fotosVehiculos.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          'Fotos de vehículos: ${fotosVehiculos.length}',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: Colors.blue.shade700,
                          ),
                        ),
                      ),
                    PhotosStrip(urls: fotosVehiculos),
                    PhotoBlock(label: 'Convenio / Descargo', url: fotoConvenio),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 54,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (onEnviarWhatsapp != null || isSending) ...[
                      Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: const Color(0x1425D366),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFF25D366),
                              width: 1.1,
                            ),
                          ),
                          child: isSending
                              ? const Center(
                                  child: SizedBox(
                                    height: 18,
                                    width: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Color(0xFF25D366),
                                    ),
                                  ),
                                )
                              : IconButton(
                                  onPressed: onEnviarWhatsapp,
                                  tooltip: 'Compartir por WhatsApp',
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(
                                    Icons.chat_bubble_rounded,
                                    color: Color(0xFF25D366),
                                    size: 22,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    if (menuActions.isNotEmpty)
                      Align(
                        alignment: Alignment.centerRight,
                        child: PopupMenuButton<String>(
                          tooltip: 'Más opciones',
                          icon: const Icon(Icons.more_vert),
                          onSelected: (id) {
                            for (final action in menuActions) {
                              if (action.id == id) {
                                action.onTap?.call();
                                return;
                              }
                            }
                          },
                          itemBuilder: (context) => menuActions
                              .map(
                                (action) => PopupMenuItem<String>(
                                  value: action.id,
                                  enabled:
                                      action.onTap != null && !action.loading,
                                  child: Row(
                                    children: [
                                      if (action.loading)
                                        const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      else
                                        Icon(action.icon, size: 20),
                                      const SizedBox(width: 10),
                                      Expanded(child: Text(action.label)),
                                    ],
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String text;
  final Color color;

  const _StatusBadge({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w900,
          fontSize: 11,
        ),
      ),
    );
  }
}
