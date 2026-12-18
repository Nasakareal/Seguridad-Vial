import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import '../services/auth_service.dart';
import 'safe_network_image.dart';

Future<void> showPhotoViewer({
  required BuildContext context,
  required String title,
  required String photoUrl,
}) async {
  final url = photoUrl.trim();
  if (url.isEmpty) return;
  var downloading = false;

  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setDialogState) => Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 24,
          ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560, maxHeight: 760),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  color: const Color(0xFF0F172A),
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Cerrar',
                        onPressed: () => Navigator.pop(dialogContext),
                        icon: const Icon(Icons.close, color: Colors.white),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: Container(
                    color: Colors.black,
                    width: double.infinity,
                    child: InteractiveViewer(
                      minScale: 1,
                      maxScale: 4,
                      child: Center(
                        child: SafeNetworkImage(
                          url,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.medium,
                          errorBuilder: (_, _, _) => const Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'No se pudo cargar la foto.',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => Navigator.pop(dialogContext),
                          icon: const Icon(Icons.arrow_back),
                          label: const Text('Cerrar'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: downloading
                              ? null
                              : () async {
                                  setDialogState(() => downloading = true);
                                  try {
                                    final savedPath = await downloadPhotoInApp(
                                      url: url,
                                      suggestedName: title,
                                    );
                                    if (!dialogContext.mounted) return;
                                    final pathMessage = savedPath.trim().isEmpty
                                        ? ''
                                        : ' Ruta: $savedPath';
                                    ScaffoldMessenger.of(
                                      dialogContext,
                                    ).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Foto descargada.$pathMessage',
                                        ),
                                      ),
                                    );
                                  } catch (error) {
                                    if (!dialogContext.mounted) return;
                                    ScaffoldMessenger.of(
                                      dialogContext,
                                    ).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'No se pudo descargar la foto: $error',
                                        ),
                                      ),
                                    );
                                  } finally {
                                    if (dialogContext.mounted) {
                                      setDialogState(() => downloading = false);
                                    }
                                  }
                                },
                          icon: downloading
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.download),
                          label: Text(
                            downloading ? 'Descargando…' : 'Descargar',
                          ),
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
    },
  );
}

Future<String> downloadPhotoInApp({
  required String url,
  required String suggestedName,
  http.Client? client,
}) async {
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
    throw const FormatException('URL de foto inválida.');
  }

  final token = await AuthService.getToken();
  final ownClient = client == null;
  final httpClient = client ?? http.Client();
  late final http.Response response;
  try {
    response = await httpClient.get(
      uri,
      headers: <String, String>{
        'Accept': 'image/*,application/octet-stream',
        if (token != null && token.trim().isNotEmpty)
          'Authorization': 'Bearer ${token.trim()}',
        ...await AuthService.mobileSessionHeaders(),
      },
    );
  } finally {
    if (ownClient) httpClient.close();
  }

  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw Exception('Error HTTP ${response.statusCode}');
  }
  if (response.bodyBytes.isEmpty) {
    throw Exception('La foto descargada está vacía.');
  }

  final type = _downloadedPhotoType(
    bytes: response.bodyBytes,
    contentType: response.headers['content-type'],
    url: url,
  );
  final safeName = suggestedName
      .trim()
      .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');

  return FileSaver.instance.saveFile(
    name: safeName.isEmpty ? 'evidencia_fotografica' : safeName,
    bytes: response.bodyBytes,
    fileExtension: type.extension,
    mimeType: type.mimeType,
  );
}

_PhotoFileType _downloadedPhotoType({
  required Uint8List bytes,
  required String? contentType,
  required String url,
}) {
  final mime = (contentType ?? '').split(';').first.trim().toLowerCase();
  if (mime == 'image/png' ||
      (bytes.length >= 8 &&
          bytes[0] == 0x89 &&
          bytes[1] == 0x50 &&
          bytes[2] == 0x4E &&
          bytes[3] == 0x47)) {
    return const _PhotoFileType('png', MimeType.png);
  }
  if (mime == 'image/webp' || url.toLowerCase().contains('.webp')) {
    return const _PhotoFileType('webp', MimeType.webp);
  }
  if (mime == 'image/gif' || url.toLowerCase().contains('.gif')) {
    return const _PhotoFileType('gif', MimeType.gif);
  }
  if (mime == 'image/bmp' || url.toLowerCase().contains('.bmp')) {
    return const _PhotoFileType('bmp', MimeType.bmp);
  }
  if (mime == 'image/heic' || url.toLowerCase().contains('.heic')) {
    return const _PhotoFileType('heic', MimeType.heic);
  }
  return const _PhotoFileType('jpg', MimeType.jpeg);
}

class _PhotoFileType {
  final String extension;
  final MimeType mimeType;

  const _PhotoFileType(this.extension, this.mimeType);
}
