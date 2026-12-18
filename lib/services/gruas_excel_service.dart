import 'dart:io';

import 'package:excel_community/excel_community.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class GruaExcelRow {
  final int numero;
  final int servicioId;
  final String fecha;
  final String placas;
  final String marca;
  final String linea;
  final String modelo;
  final String tipo;
  final String color;
  final bool tieneSeguro;
  final String aseguradora;
  final String numeroInventario;
  final String corralon;
  final String delegacion;
  final String origen;
  final int vehiculoId;

  const GruaExcelRow({
    required this.numero,
    required this.servicioId,
    required this.fecha,
    required this.placas,
    required this.marca,
    required this.linea,
    required this.modelo,
    required this.tipo,
    required this.color,
    required this.tieneSeguro,
    required this.aseguradora,
    required this.numeroInventario,
    required this.corralon,
    required this.delegacion,
    required this.origen,
    required this.vehiculoId,
  });
}

class GruasExcelService {
  static const String _mimeType =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  static List<int> crearExcel({
    required String gruaNombre,
    required String periodo,
    required List<GruaExcelRow> servicios,
  }) {
    final excel = Excel.createExcel();
    const sheetName = 'Servicios';
    final sheet = excel[sheetName];
    final defaultSheet = excel.getDefaultSheet();
    if (defaultSheet != null && defaultSheet != sheetName) {
      excel.delete(defaultSheet);
    }
    excel.setDefaultSheet(sheetName);

    final titleStyle = CellStyle(
      bold: true,
      fontSize: 14,
      fontColorHex: ExcelColor.fromHexString('#233B50'),
    );
    final labelStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#233B50'),
    );
    final headerStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
      backgroundColorHex: ExcelColor.fromHexString('#233B50'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
      textWrapping: TextWrapping.WrapText,
    );

    sheet.cell(CellIndex.indexByString('A1'))
      ..value = TextCellValue('Servicios de grúa')
      ..cellStyle = titleStyle;
    sheet.cell(CellIndex.indexByString('A2'))
      ..value = TextCellValue('Grúa')
      ..cellStyle = labelStyle;
    sheet.cell(CellIndex.indexByString('B2')).value = TextCellValue(gruaNombre);
    sheet.cell(CellIndex.indexByString('A3'))
      ..value = TextCellValue('Periodo')
      ..cellStyle = labelStyle;
    sheet.cell(CellIndex.indexByString('B3')).value = TextCellValue(periodo);
    sheet.cell(CellIndex.indexByString('A4'))
      ..value = TextCellValue('Total de servicios')
      ..cellStyle = labelStyle;
    sheet.cell(CellIndex.indexByString('B4')).value = IntCellValue(
      servicios.length,
    );

    const headers = <String>[
      'No.',
      'Servicio',
      'Fecha',
      'Placas',
      'Marca',
      'Línea',
      'Modelo',
      'Tipo',
      'Color',
      'Seguro',
      'Aseguradora',
      'Inventario',
      'Corralón',
      'Delegación',
      'Origen',
      'Vehículo ID',
    ];
    sheet.appendRow(headers.map(TextCellValue.new).toList());
    for (var column = 0; column < headers.length; column++) {
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: column, rowIndex: 4),
              )
              .cellStyle =
          headerStyle;
    }

    for (final servicio in servicios) {
      sheet.appendRow(<CellValue>[
        IntCellValue(servicio.numero),
        servicio.servicioId > 0
            ? IntCellValue(servicio.servicioId)
            : TextCellValue(''),
        TextCellValue(servicio.fecha),
        TextCellValue(servicio.placas),
        TextCellValue(servicio.marca),
        TextCellValue(servicio.linea),
        TextCellValue(servicio.modelo),
        TextCellValue(servicio.tipo),
        TextCellValue(servicio.color),
        TextCellValue(servicio.tieneSeguro ? 'Sí' : 'No'),
        TextCellValue(servicio.aseguradora),
        TextCellValue(servicio.numeroInventario),
        TextCellValue(servicio.corralon),
        TextCellValue(servicio.delegacion),
        TextCellValue(servicio.origen),
        servicio.vehiculoId > 0
            ? IntCellValue(servicio.vehiculoId)
            : TextCellValue(''),
      ]);
    }

    const widths = <double>[
      7,
      11,
      20,
      14,
      16,
      16,
      11,
      16,
      13,
      10,
      20,
      16,
      20,
      24,
      28,
      13,
    ];
    for (var column = 0; column < widths.length; column++) {
      sheet.setColumnWidth(column, widths[column]);
    }
    sheet.setRowHeight(4, 30);

    final bytes = excel.encode();
    if (bytes == null || bytes.isEmpty) {
      throw Exception('No se pudo generar el archivo de Excel.');
    }
    return bytes;
  }

  static Future<void> compartir({
    required String gruaNombre,
    required String periodo,
    required List<GruaExcelRow> servicios,
  }) async {
    if (servicios.isEmpty) {
      throw Exception('No hay servicios para exportar en este periodo.');
    }

    final bytes = crearExcel(
      gruaNombre: gruaNombre,
      periodo: periodo,
      servicios: servicios,
    );
    final directory = await getTemporaryDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final safeName = _safeFilePart(gruaNombre);
    final file = File(
      path.join(directory.path, 'servicios_grua_${safeName}_$timestamp.xlsx'),
    );
    await file.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(file.path, mimeType: _mimeType)],
        subject: 'Servicios de grúa: $gruaNombre',
        text: 'Servicios de $gruaNombre. $periodo.',
      ),
    );
  }

  static String _safeFilePart(String value) {
    final normalized = value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9áéíóúüñ]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return normalized.isEmpty ? 'sin_nombre' : normalized;
  }
}
