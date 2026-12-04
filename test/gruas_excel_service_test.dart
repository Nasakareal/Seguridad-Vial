import 'package:excel_community/excel_community.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seguridad_vial_app/services/gruas_excel_service.dart';

void main() {
  test('genera un xlsx con metadatos, encabezados y servicios', () {
    final bytes = GruasExcelService.crearExcel(
      gruaNombre: 'Grúas Morelia',
      periodo: 'Día 01/12/2026',
      servicios: const <GruaExcelRow>[
        GruaExcelRow(
          numero: 1,
          servicioId: 321,
          fecha: '2026-12-01 09:30',
          placas: 'ABC-123-A',
          marca: 'Nissan',
          linea: 'Versa',
          modelo: '2024',
          tipo: 'Sedán',
          color: 'Blanco',
          tieneSeguro: true,
          aseguradora: 'Ejemplo Seguros',
          numeroInventario: 'INV-20',
          corralon: 'Central',
          delegacion: 'Morelia',
          origen: 'Hecho #50',
          vehiculoId: 99,
        ),
      ],
    );

    final excel = Excel.decodeBytes(bytes);
    final sheet = excel.tables['Servicios'];

    expect(sheet, isNotNull);
    expect(
      sheet!.cell(CellIndex.indexByString('A1')).value.toString(),
      'Servicios de grúa',
    );
    expect(
      sheet.cell(CellIndex.indexByString('B2')).value.toString(),
      'Grúas Morelia',
    );
    expect(sheet.cell(CellIndex.indexByString('B4')).value.toString(), '1');
    expect(
      sheet.cell(CellIndex.indexByString('D6')).value.toString(),
      'ABC-123-A',
    );
    expect(sheet.cell(CellIndex.indexByString('J6')).value.toString(), 'Sí');
    expect(
      sheet.cell(CellIndex.indexByString('O6')).value.toString(),
      'Hecho #50',
    );
  });
}
