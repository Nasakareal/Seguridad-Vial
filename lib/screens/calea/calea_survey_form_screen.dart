import 'package:material_ui/material_ui.dart';
import '../../services/calea_survey_service.dart';

String foldCaleaSurveySearch(String value) {
  const accented = 'áéíóúüñÁÉÍÓÚÜÑ';
  const plain = 'aeiouunAEIOUUN';
  var result = value;
  for (var i = 0; i < accented.length; i++) {
    result = result.replaceAll(accented[i], plain[i]);
  }
  return result.toLowerCase();
}

class CaleaSurveyFormScreen extends StatefulWidget {
  final int? surveyId;
  const CaleaSurveyFormScreen({super.key, this.surveyId});
  @override
  State<CaleaSurveyFormScreen> createState() => _CaleaSurveyFormScreenState();
}

class _QuestionDraft {
  final int? id;
  final text = TextEditingController();
  final List<_OptionDraft> options;
  int correct = 0;

  _QuestionDraft({this.id, List<_OptionDraft>? options})
    : options = options ?? [_OptionDraft(), _OptionDraft()];

  factory _QuestionDraft.fromMap(Map<String, dynamic> row) {
    final options = (row['opciones'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => _OptionDraft.fromMap(Map<String, dynamic>.from(e)))
        .toList();
    final draft = _QuestionDraft(
      id: int.tryParse('${row['id']}'),
      options: options.isEmpty ? null : options,
    );
    draft.text.text = '${row['texto'] ?? ''}';
    final correct = draft.options.indexWhere((o) => o.correct);
    draft.correct = correct < 0 ? 0 : correct;
    return draft;
  }

  void dispose() {
    text.dispose();
    for (final o in options) {
      o.dispose();
    }
  }
}

class _OptionDraft {
  final int? id;
  final bool correct;
  final text = TextEditingController();

  _OptionDraft({this.id, this.correct = false});

  factory _OptionDraft.fromMap(Map<String, dynamic> row) {
    final draft = _OptionDraft(
      id: int.tryParse('${row['id']}'),
      correct: row['es_correcta'] == true,
    );
    draft.text.text = '${row['texto'] ?? ''}';
    return draft;
  }

  void dispose() => text.dispose();
}

class _CaleaSurveyFormScreenState extends State<CaleaSurveyFormScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController(),
      _description = TextEditingController(),
      _userSearch = TextEditingController();
  final List<_QuestionDraft> _questions = [_QuestionDraft()];
  Map<String, dynamic>? _catalogs;
  int _minutes = 10, _passing = 70;
  bool _public = false, _saving = false, _questionsLocked = false;
  String _assignment = 'unidad';
  int? _unitId;
  final Set<int> _users = {};
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _userSearch.dispose();
    for (final q in _questions) {
      q.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final c = await CaleaSurveyService.catalogs();
      final survey = widget.surveyId == null
          ? null
          : await CaleaSurveyService.find(widget.surveyId!);
      final units = c['unidades'] as List? ?? [];
      if (mounted) {
        if (survey != null) {
          _title.text = '${survey['titulo'] ?? ''}';
          _description.text = '${survey['descripcion'] ?? ''}';
          _minutes = int.tryParse('${survey['duracion_minutos']}') ?? 10;
          _passing = int.tryParse('${survey['calificacion_minima']}') ?? 70;
          _public = survey['permite_externos'] == true;
          _questionsLocked = (survey['intentos_count'] as num? ?? 0) > 0;
          final assignment = survey['asignacion'] is Map
              ? Map<String, dynamic>.from(survey['asignacion'] as Map)
              : <String, dynamic>{};
          _assignment = '${assignment['tipo'] ?? 'unidad'}';
          _unitId = int.tryParse('${assignment['unidad_id']}');
          _users
            ..clear()
            ..addAll(
              (assignment['usuarios'] as List? ?? const [])
                  .map((id) => int.tryParse('$id'))
                  .whereType<int>(),
            );
          for (final q in _questions) {
            q.dispose();
          }
          _questions
            ..clear()
            ..addAll(
              (survey['preguntas'] as List? ?? const []).whereType<Map>().map(
                (q) => _QuestionDraft.fromMap(Map<String, dynamic>.from(q)),
              ),
            );
        }
        setState(() {
          _catalogs = c;
          if (_unitId == null && units.isNotEmpty) {
            _unitId = int.tryParse('${(units.first as Map)['id']}');
          }
          if (c['alcance_global'] != true) {
            _assignment = 'unidad';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(CaleaSurveyService.clean(e))));
      }
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_assignment == 'usuarios' && _users.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecciona al menos un usuario.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final payload = <String, dynamic>{
        'titulo': _title.text.trim(),
        'descripcion': _description.text.trim(),
        'duracion_minutos': _minutes,
        'calificacion_minima': _passing,
        'activa': true,
        'permite_externos': _public,
        'asignacion': {
          'tipo': _assignment,
          if (_assignment == 'unidad') 'unidad_id': _unitId,
          if (_assignment == 'usuarios') 'usuarios': _users.toList(),
        },
        'preguntas': _questions
            .map(
              (q) => {
                'texto': q.text.text.trim(),
                'tipo': 'opcion_unica',
                'puntos': 1,
                if (q.id != null) 'id': q.id,
                'opciones': q.options
                    .asMap()
                    .entries
                    .map(
                      (e) => {
                        if (e.value.id != null) 'id': e.value.id,
                        'texto': e.value.text.text.trim(),
                        'es_correcta': e.key == q.correct,
                      },
                    )
                    .toList(),
              },
            )
            .toList(),
      };
      if (widget.surveyId == null) {
        await CaleaSurveyService.create(payload);
      } else {
        await CaleaSurveyService.update(widget.surveyId!, payload);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(CaleaSurveyService.clean(e)),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final global = _catalogs?['alcance_global'] == true;
    final units = (_catalogs?['unidades'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    final users = (_catalogs?['usuarios'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    final query = foldCaleaSurveySearch(_userSearch.text.trim());
    final visibleUsers = query.isEmpty
        ? users
        : users
              .where(
                (u) => foldCaleaSurveySearch(
                  '${u['name']} ${u['email']}',
                ).contains(query),
              )
              .toList();
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF102A43),
        foregroundColor: Colors.white,
        title: Text(
          widget.surveyId == null
              ? 'Nueva encuesta CALEA'
              : 'Editar encuesta CALEA',
        ),
      ),
      body: _catalogs == null
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _section('Identidad y reglas', Icons.badge_outlined, [
                    TextFormField(
                      controller: _title,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Título de la encuesta',
                        border: OutlineInputBorder(),
                      ),
                      validator: _required,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _description,
                      textCapitalization: TextCapitalization.sentences,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Descripción e instrucciones',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: _minutes,
                            decoration: const InputDecoration(
                              labelText: 'Tiempo límite',
                              border: OutlineInputBorder(),
                            ),
                            items: [5, 10, 15, 20, 30, 45, 60]
                                .map(
                                  (v) => DropdownMenuItem(
                                    value: v,
                                    child: Text('$v minutos'),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _minutes = v ?? 10),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: _passing,
                            decoration: const InputDecoration(
                              labelText: 'Aprobación',
                              border: OutlineInputBorder(),
                            ),
                            items: [0, 60, 70, 80, 90, 100]
                                .map(
                                  (v) => DropdownMenuItem(
                                    value: v,
                                    child: Text('$v%'),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _passing = v ?? 70),
                          ),
                        ),
                      ],
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Permitir personas sin cuenta',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: const Text(
                        'Se generará un código público; se pedirán nombre, teléfono e identificador.',
                      ),
                      value: _public,
                      onChanged: (v) => setState(() => _public = v),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  _section('Asignación', Icons.groups_outlined, [
                    DropdownButtonFormField<String>(
                      initialValue: _assignment,
                      decoration: const InputDecoration(
                        labelText: 'Quién debe contestar',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        if (global)
                          const DropdownMenuItem(
                            value: 'todos',
                            child: Text('Todos los usuarios'),
                          ),
                        const DropdownMenuItem(
                          value: 'unidad',
                          child: Text('Una unidad completa'),
                        ),
                        const DropdownMenuItem(
                          value: 'usuarios',
                          child: Text('Usuarios específicos'),
                        ),
                      ],
                      onChanged: (v) =>
                          setState(() => _assignment = v ?? 'unidad'),
                    ),
                    if (_assignment == 'unidad') ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        initialValue: _unitId,
                        decoration: const InputDecoration(
                          labelText: 'Unidad',
                          border: OutlineInputBorder(),
                        ),
                        items: units
                            .map(
                              (u) => DropdownMenuItem(
                                value: int.parse('${u['id']}'),
                                child: Text('${u['nombre']}'),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => _unitId = v),
                      ),
                    ],
                    if (_assignment == 'usuarios') ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: _userSearch,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Buscar usuario específico',
                          hintText: 'Nombre o correo; acepta acentos',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _userSearch.text.isEmpty
                              ? null
                              : IconButton(
                                  onPressed: () =>
                                      setState(() => _userSearch.clear()),
                                  icon: const Icon(Icons.clear),
                                ),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${_users.length} usuario(s) seleccionado(s)',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        constraints: const BoxConstraints(maxHeight: 240),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.blueGrey.shade200),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ListView(
                          shrinkWrap: true,
                          children: visibleUsers.map((u) {
                            final id = int.parse('${u['id']}');
                            return CheckboxListTile(
                              value: _users.contains(id),
                              title: Text('${u['name']}'),
                              subtitle: Text('${u['email']}'),
                              onChanged: (v) => setState(
                                () => v == true
                                    ? _users.add(id)
                                    : _users.remove(id),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ]),
                  const SizedBox(height: 14),
                  ..._questions.asMap().entries.map(
                    (entry) => _question(entry.key, entry.value),
                  ),
                  if (_questionsLocked)
                    const Card(
                      color: Color(0xFFFFF4D1),
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          'Ya existen respuestas. Puedes corregir textos y acentos, pero no cambiar la estructura ni la respuesta correcta.',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: () =>
                          setState(() => _questions.add(_QuestionDraft())),
                      icon: const Icon(Icons.add),
                      label: const Text('Agregar pregunta'),
                    ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.rocket_launch_outlined),
                    label: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      child: Text(
                        widget.surveyId == null
                            ? 'Publicar y asignar encuesta'
                            : 'Guardar cambios',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ),
                  const SizedBox(height: 30),
                ],
              ),
            ),
    );
  }

  Widget _section(String title, IconData icon, List<Widget> children) => Card(
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(color: Colors.blueGrey.shade100),
    ),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: const Color(0xFF245B78)),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          ...children,
        ],
      ),
    ),
  );
  Widget _question(int index, _QuestionDraft q) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: _section('Pregunta ${index + 1}', Icons.quiz_outlined, [
        TextFormField(
          controller: q.text,
          textCapitalization: TextCapitalization.sentences,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Enunciado',
            border: OutlineInputBorder(),
          ),
          validator: _required,
        ),
        const SizedBox(height: 10),
        const Text(
          'Marca la respuesta correcta:',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        RadioGroup<int>(
          groupValue: q.correct,
          onChanged: (v) {
            if (!_questionsLocked) {
              setState(() => q.correct = v ?? 0);
            }
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: q.options.asMap().entries.map<Widget>((entry) {
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Radio<int>(value: entry.key, enabled: !_questionsLocked),
                    Expanded(
                      child: TextFormField(
                        controller: entry.value.text,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          labelText: 'Opción ${entry.key + 1}',
                          border: const OutlineInputBorder(),
                        ),
                        validator: _required,
                      ),
                    ),
                    if (!_questionsLocked && q.options.length > 2)
                      IconButton(
                        onPressed: () {
                          setState(() {
                            entry.value.dispose();
                            q.options.removeAt(entry.key);
                            if (q.correct >= q.options.length) q.correct = 0;
                          });
                        },
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
        OutlinedButton.icon(
          onPressed: _questionsLocked
              ? null
              : () => setState(() => q.options.add(_OptionDraft())),
          icon: const Icon(Icons.add),
          label: const Text('Agregar opción'),
        ),
        if (!_questionsLocked && _questions.length > 1)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () {
                setState(() {
                  q.dispose();
                  _questions.removeAt(index);
                });
              },
              icon: const Icon(Icons.delete_outline),
              label: const Text('Eliminar pregunta'),
            ),
          ),
      ]),
    );
  }

  String? _required(String? value) =>
      (value ?? '').trim().isEmpty ? 'Campo obligatorio' : null;
}
