// Máquinas e tempos (só sócios): máquinas, etapas, turno, operadores e filme.
import 'package:material_ui/material_ui.dart';

import '../../core/engine.dart' as eng;
import '../../core/models.dart';
import '../../core/util.dart';
import '../../data/repo.dart';
import '../../main.dart';
import '../../state/app_state.dart';
import '../montagem/ajustes.dart';
import '../theme.dart';
import '../widgets/common.dart';

const kTiposMaquina = {'impressora': 'Impressora', 'prensa': 'Prensa'};
const kPaleta = ['#1f6feb', '#d9480f', '#2f9e44', '#7048e8', '#e8590c', '#0c8599', '#c2255c', '#5c940d', '#495057'];

/// Pedido de referência usado para mostrar quanto tempo cada etapa leva.
Pedido _pedidoRef() => Pedido(id: '_ref', codigo: 'REF', pecas: 50, aplicacoes: [Aplicacao('Frente', 25, 30)], criadoEm: 0);

class MaquinasPage extends StatelessWidget {
  const MaquinasPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final cfg = s.config;
    final ref = _pedidoRef();
    final d = eng.demanda(ref, cfg);
    return Pagina(children: [
      Cabecalho('Máquinas e tempos',
          sub: const Text('Tudo o que muda a programação: tempos por etapa e máquina, turno, operadores e filme.'),
          acoes: [FilledButton.icon(onPressed: () => s.programar('Programação refeita com os tempos atuais.'), icon: const Icon(Icons.refresh), label: const Text('Reprogramar'))]),
      Aviso(
          child: Text('Exemplo usado nos tempos abaixo: pedido de ${ref.pecas} camisetas com 1 estampa 25×30 cm '
              '(${nf(d.metrosFilme)} m de filme, ${d.aplicacoesTotal} aplicações).')),
      _Titulo('Máquinas', acao: TextButton.icon(onPressed: () => _abrirMaquina(context, s, null), icon: const Icon(Icons.add), label: const Text('Nova máquina'))),
      Grade(minLargura: 280, children: [
        for (final m in s.maquinas)
          Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _abrirMaquina(context, s, m.id),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Bolinha(corHex(m.cor), size: 14),
                    const SizedBox(width: 8),
                    Expanded(child: Text(m.nome, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                    if (!m.ativa) const Tag('parada', tipo: 'warn'),
                  ]),
                  const SizedBox(height: 6),
                  Text(kTiposMaquina[m.tipo] ?? m.tipo),
                  Text(_resumoTempos(m.tempos), style: const TextStyle(fontSize: 13)),
                  Text('Atenção do operador: ${pctTxt((m.cargaOperador) * 100)}'
                      '${m.limiteHorasDia != null ? ' · até ${nf(m.limiteHorasDia)} h/dia' : ''}'
                      '${m.janela != null ? ' · horário próprio' : ''}',
                      style: const TextStyle(fontSize: 13)),
                  const SizedBox(height: 4),
                  Text('Exemplo: ${durTxt(_durMaquina(s, m, ref))}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
          ),
      ]),
      _Titulo('Etapas do processo', acao: TextButton.icon(onPressed: () => _abrirEtapa(context, s, null), icon: const Icon(Icons.add), label: const Text('Nova etapa'))),
      Card(
        child: Column(children: [
          for (final (i, e) in s.etapas.indexed)
            ListTile(
              leading: CircleAvatar(radius: 14, child: Text('${i + 1}', style: const TextStyle(fontSize: 13))),
              title: Text(e.nome, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(e.recursoTipo != null
                  ? 'Usa ${kTiposMaquina[e.recursoTipo]?.toLowerCase() ?? e.recursoTipo} (tempos da máquina)'
                  : 'Manual · ${_resumoTempos(e.tempos, manual: true)} · atenção ${pctTxt((e.cargaOperador ?? 1) * 100)} · exemplo ${durTxt(eng.duracaoEtapa(ref, e, null, cfg))}'),
              onTap: () => _abrirEtapa(context, s, e.id),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(tooltip: 'Subir', icon: const Icon(Icons.arrow_upward, size: 18), onPressed: i == 0 ? null : () => _trocar(s, i, i - 1)),
                IconButton(
                    tooltip: 'Descer', icon: const Icon(Icons.arrow_downward, size: 18), onPressed: i == s.etapas.length - 1 ? null : () => _trocar(s, i, i + 1)),
              ]),
            ),
        ]),
      ),
      _Titulo('Turno do operador'),
      _Turno(s: s),
      _Titulo('Operadores', acao: TextButton.icon(onPressed: () => _abrirOperador(context, s, null), icon: const Icon(Icons.add), label: const Text('Novo operador'))),
      Card(
        child: Column(children: [
          for (final o in s.operadores)
            ListTile(
              leading: const Icon(Icons.person),
              title: Text(o.nome),
              subtitle: Text(o.ativo ? 'Ativo' : 'Inativo'),
              trailing: const Icon(Icons.edit, size: 18),
              onTap: () => _abrirOperador(context, s, o.id),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
                'O nº de operadores ativos limita quantas máquinas rodam ao mesmo tempo (pela atenção que cada uma pede). '
                'O login do operador no app é criado à parte, no banco (veja o README).',
                style: TextStyle(fontSize: 13)),
          ),
        ]),
      ),
      _Titulo('Filme e programação'),
      _Filme(s: s),
      _Titulo('Montagem do filme'),
      AjustesDaMontagem(s: s),
    ]);
  }

  static double _durMaquina(AppState s, Maquina m, Pedido ref) {
    final et = s.etapas.where((e) => e.recursoTipo == m.tipo).firstOrNull;
    return et == null ? 0 : eng.duracaoEtapa(ref, et, m, s.config);
  }

  static void _trocar(AppState s, int a, int b) {
    final l = s.etapas;
    final x = l[a], y = l[b];
    final oa = x.ordem == y.ordem ? a : x.ordem, ob = x.ordem == y.ordem ? b : y.ordem;
    for (final (i, e) in l.indexed) {
      if (e.ordem != i && e != x && e != y) s.put(Col.etapas, e..ordem = i);
    }
    s.put(Col.etapas, x..ordem = ob);
    s.put(Col.etapas, y..ordem = oa);
  }
}

String _resumoTempos(Tempos t, {bool manual = false}) {
  final p = <String>[
    if (t.setupMin > 0) 'preparo ${nf(t.setupMin)} min',
    if (manual && t.fixoMin > 0) 'fixo ${nf(t.fixoMin)} min',
    if (t.porMetroMin > 0) '${nf(t.porMetroMin)} min/m',
    if (t.porAplicacaoMin > 0) '${nf(t.porAplicacaoMin)} min/aplicação',
    if (t.porPecaMin > 0) '${nf(t.porPecaMin)} min/peça',
  ];
  return p.isEmpty ? 'sem tempo definido' : p.join(' + ');
}

class _Titulo extends StatelessWidget {
  final String t;
  final Widget? acao;
  const _Titulo(this.t, {this.acao});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Row(children: [
          Expanded(child: Text(t, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
          ?acao,
        ]),
      );
}

/// Campos de tempo (min). Etapas manuais têm "fixo"; máquinas têm "preparo".
class EditorTempos extends StatelessWidget {
  final Tempos t;
  final bool manual;
  final VoidCallback onChanged;
  const EditorTempos({super.key, required this.t, required this.manual, required this.onChanged});
  @override
  Widget build(BuildContext context) => Linha(min: 140, children: [
        if (manual)
          CampoNum(rotulo: 'Tempo fixo', sufixo: 'min', valor: t.fixoMin, onChanged: (v) { t.fixoMin = v ?? 0; onChanged(); })
        else
          CampoNum(rotulo: 'Preparo (setup)', sufixo: 'min', valor: t.setupMin, onChanged: (v) { t.setupMin = v ?? 0; onChanged(); }),
        CampoNum(rotulo: 'Por metro de filme', sufixo: 'min', valor: t.porMetroMin, onChanged: (v) { t.porMetroMin = v ?? 0; onChanged(); }),
        CampoNum(rotulo: 'Por aplicação', sufixo: 'min', valor: t.porAplicacaoMin, onChanged: (v) { t.porAplicacaoMin = v ?? 0; onChanged(); }),
        CampoNum(rotulo: 'Por peça', sufixo: 'min', valor: t.porPecaMin, onChanged: (v) { t.porPecaMin = v ?? 0; onChanged(); }),
      ]);
}

class _EditorDias extends StatelessWidget {
  final List<int> dias;
  final ValueChanged<List<int>> onChanged;
  const _EditorDias({required this.dias, required this.onChanged});
  @override
  Widget build(BuildContext context) => Wrap(spacing: 6, runSpacing: 6, children: [
        for (final d in [1, 2, 3, 4, 5, 6, 0])
          FilterChip(
            label: Text(kDS[d]),
            selected: dias.contains(d),
            onSelected: (v) => onChanged(v ? ([...dias, d]..sort()) : dias.where((x) => x != d).toList()),
          ),
      ]);
}

class _EditorPausas extends StatelessWidget {
  final List<Pausa> pausas;
  final VoidCallback onChanged;
  const _EditorPausas({required this.pausas, required this.onChanged});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, p) in pausas.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Expanded(child: CampoHora(rotulo: 'Pausa de', valor: p.inicio, onChanged: (v) { p.inicio = v; onChanged(); })),
              const SizedBox(width: 8),
              Expanded(child: CampoHora(rotulo: 'até', valor: p.fim, onChanged: (v) { p.fim = v; onChanged(); })),
              IconButton(tooltip: 'Remover pausa', icon: const Icon(Icons.delete_outline), onPressed: () { pausas.removeAt(i); onChanged(); }),
            ]),
          ),
        TextButton.icon(onPressed: () { pausas.add(Pausa('15:00', '15:15')); onChanged(); }, icon: const Icon(Icons.add), label: const Text('Adicionar pausa')),
      ]);
}

String? _erroJanela(Janela j) {
  if (j.dias.isEmpty) return 'Escolha pelo menos um dia de trabalho.';
  if (hmToMin(j.fim) <= hmToMin(j.inicio)) return 'O fim do expediente precisa ser depois do início.';
  for (final p in j.pausas ?? <Pausa>[]) {
    if (hmToMin(p.fim) <= hmToMin(p.inicio)) return 'Cada pausa precisa terminar depois de começar.';
    if (hmToMin(p.inicio) < hmToMin(j.inicio) || hmToMin(p.fim) > hmToMin(j.fim)) return 'As pausas precisam estar dentro do expediente.';
  }
  return null;
}

// ---------------------------------------------------------------- turno
class _Turno extends StatefulWidget {
  final AppState s;
  const _Turno({required this.s});
  @override
  State<_Turno> createState() => _TurnoState();
}

class _TurnoState extends State<_Turno> {
  late Janela t = widget.s.config.turno.copy();
  bool mudou = false;
  String? erro;
  void _m() => setState(() => mudou = true);

  @override
  Widget build(BuildContext context) {
    final min = _minDia(t);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _EditorDias(dias: t.dias, onChanged: (v) { t.dias = v; _m(); }),
          const SizedBox(height: 10),
          Linha(children: [
            CampoHora(rotulo: 'Início', valor: t.inicio, onChanged: (v) { t.inicio = v; _m(); }),
            CampoHora(rotulo: 'Fim', valor: t.fim, onChanged: (v) { t.fim = v; _m(); }),
          ]),
          const SizedBox(height: 10),
          _EditorPausas(pausas: t.pausas ??= [], onChanged: _m),
          Text('${durTxt(min.toDouble())} de trabalho por dia · ${durTxt((min * t.dias.length).toDouble())} por semana', style: const TextStyle(fontSize: 13)),
          if (erro != null) Text(erro!, style: const TextStyle(color: Cores.bad)),
          if (mudou)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Wrap(spacing: 8, children: [
                FilledButton(
                  onPressed: () {
                    final e = _erroJanela(t);
                    if (e != null) return setState(() => erro = e);
                    final c = widget.s.config;
                    c.turno = t.copy();
                    widget.s.putConfig(c);
                    widget.s.programar('Turno salvo e programação refeita.');
                    setState(() { mudou = false; erro = null; });
                  },
                  child: const Text('Salvar turno e reprogramar'),
                ),
                TextButton(onPressed: () => setState(() { t = widget.s.config.turno.copy(); mudou = false; erro = null; }), child: const Text('Desfazer')),
              ]),
            ),
        ]),
      ),
    );
  }
}

int _minDia(Janela j) {
  var m = hmToMin(j.fim) - hmToMin(j.inicio);
  for (final p in j.pausas ?? <Pausa>[]) {
    m -= hmToMin(p.fim) - hmToMin(p.inicio);
  }
  return m < 0 ? 0 : m;
}

// ---------------------------------------------------------------- filme
class _Filme extends StatefulWidget {
  final AppState s;
  const _Filme({required this.s});
  @override
  State<_Filme> createState() => _FilmeState();
}

class _FilmeState extends State<_Filme> {
  late final Config c = widget.s.config.copy();
  bool mudou = false;
  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Linha(children: [
              CampoNum(rotulo: 'Largura útil do filme', sufixo: 'cm', valor: c.filme.larguraUtilCm, onChanged: (v) => setState(() { c.filme.larguraUtilCm = v ?? 58; mudou = true; })),
              CampoNum(rotulo: 'Perda / espaçamento', sufixo: '%', valor: c.filme.perdaPct, onChanged: (v) => setState(() { c.filme.perdaPct = v ?? 15; mudou = true; })),
              CampoEscolha<int>(
                  rotulo: 'Precisão da agenda',
                  valor: c.slotMin,
                  opcoes: const {5: 'blocos de 5 min', 10: 'blocos de 10 min', 15: 'blocos de 15 min'},
                  onChanged: (v) => setState(() { c.slotMin = v ?? 5; mudou = true; })),
              CampoEscolha<int>(
                  rotulo: 'Programar até',
                  valor: c.horizonteDias,
                  opcoes: const {30: '30 dias à frente', 60: '60 dias à frente', 90: '90 dias à frente'},
                  onChanged: (v) => setState(() { c.horizonteDias = v ?? 60; mudou = true; })),
            ]),
            const Text(
                'Perda / espaçamento vale só para pedido feito à mão: área das estampas ÷ largura útil, mais a perda. '
                'Pedido que nasceu no Mockup usa os metros da montagem.',
                style: TextStyle(fontSize: 13)),
            if (mudou)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: FilledButton(
                  onPressed: () {
                    final atual = widget.s.config;
                    atual.filme = c.filme;
                    atual.slotMin = c.slotMin;
                    atual.horizonteDias = c.horizonteDias;
                    widget.s.putConfig(atual);
                    widget.s.programar('Configuração salva e programação refeita.');
                    setState(() => mudou = false);
                  },
                  child: const Text('Salvar e reprogramar'),
                ),
              ),
          ]),
        ),
      );
}

// ---------------------------------------------------------------- máquina
Future<void> _abrirMaquina(BuildContext context, AppState s, String? id) {
  final m = id != null
      ? s.maq(id)!.copy()
      : Maquina(id: uid('maq'), nome: '', tipo: 'prensa', cor: kPaleta[s.maquinas.length % kPaleta.length], tempos: Tempos(setupMin: 10, porAplicacaoMin: 1), ordem: s.maquinas.length);
  return abrirPainel(context, (c) => _PainelMaquina(s: s, m: m, novo: id == null));
}

class _PainelMaquina extends StatefulWidget {
  final AppState s;
  final Maquina m;
  final bool novo;
  const _PainelMaquina({required this.s, required this.m, required this.novo});
  @override
  State<_PainelMaquina> createState() => _PainelMaquinaState();
}

class _PainelMaquinaState extends State<_PainelMaquina> {
  late final Maquina m = widget.m;
  String? erro;
  void _m() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final ref = _pedidoRef();
    final opsFuturas = s.ops.where((o) => o.maquinaId == m.id && o.status != 'concluida').length;
    return Painel(titulo: widget.novo ? 'Nova máquina' : m.nome, rodape: [
      FilledButton(
        onPressed: () {
          m.nome = m.nome.trim();
          if (m.nome.isEmpty) return setState(() => erro = 'Dê um nome à máquina.');
          if (m.janela != null) {
            final e = _erroJanela(eng.janelaMaquina(m, s.config.turno));
            if (e != null) return setState(() => erro = e);
          }
          s.put(Col.maquinas, m);
          s.programar('Máquina salva e programação refeita.');
          Navigator.pop(context);
        },
        child: const Text('Salvar e reprogramar'),
      ),
      if (!widget.novo)
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: Cores.bad),
          onPressed: () async {
            if (s.ops.any((o) => o.maquinaId == m.id)) {
              if (await confirmar(context, 'Esta máquina tem produções no histórico. Ela será marcada como parada (sai da programação).', sim: 'Marcar como parada', perigo: false)) {
                s.put(Col.maquinas, m..ativa = false);
                s.programar();
                if (context.mounted) Navigator.pop(context);
              }
            } else if (await confirmar(context, 'Excluir ${m.nome}?', sim: 'Excluir')) {
              s.del(Col.maquinas, m.id);
              if (context.mounted) Navigator.pop(context);
            }
          },
          child: const Text('Excluir'),
        ),
    ], children: [
      CampoTexto(rotulo: 'Nome', valor: m.nome, dica: 'Ex.: Prensa 3 (boné)', onChanged: (v) => m.nome = v),
      Linha(children: [
        CampoEscolha<String>(rotulo: 'Tipo', valor: m.tipo, opcoes: kTiposMaquina, onChanged: (v) => setState(() => m.tipo = v ?? 'prensa')),
        CampoNum(
            rotulo: 'Limite de horas por dia',
            sufixo: 'h',
            dica: 'Vazio = o turno todo',
            valor: m.limiteHorasDia,
            onChanged: (v) => setState(() => m.limiteHorasDia = v == null || v <= 0 ? null : v)),
      ]),
      const Text('Cor no gráfico'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final c in kPaleta)
          InkWell(
            onTap: () => setState(() => m.cor = c),
            customBorder: const CircleBorder(),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                  color: corHex(c),
                  shape: BoxShape.circle,
                  border: Border.all(color: m.cor == c ? Theme.of(context).colorScheme.onSurface : Colors.transparent, width: 3)),
            ),
          ),
      ]),
      Grupo('Tempos', children: [
        EditorTempos(t: m.tempos, manual: false, onChanged: _m),
        Text('Exemplo (${ref.pecas} camisetas, estampa 25×30): ${durTxt(MaquinasPage._durMaquina(s, m, ref))}', style: const TextStyle(fontWeight: FontWeight.w600)),
      ]),
      Grupo('Atenção do operador: ${pctTxt((m.cargaOperador) * 100)}', children: [
        Slider(value: m.cargaOperador.clamp(0, 1), divisions: 20, label: pctTxt((m.cargaOperador) * 100), onChanged: (v) => setState(() => m.cargaOperador = r2(v))),
        const Text(
            'Quanto do tempo do operador a máquina pede enquanto roda. Ex.: impressora 20% (só abastece e acompanha), prensa 50%. '
            'A soma das máquinas rodando juntas não passa do nº de operadores.',
            style: TextStyle(fontSize: 13)),
      ]),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: m.janela != null,
        title: const Text('Horário próprio (diferente do turno)'),
        subtitle: const Text('Ex.: impressora que pode rodar até mais tarde'),
        onChanged: (v) => setState(() => m.janela = v ? s.config.turno.copy() : null),
      ),
      if (m.janela != null) ...[
        _EditorDias(dias: m.janela!.dias, onChanged: (v) => setState(() => m.janela!.dias = v)),
        Linha(children: [
          CampoHora(rotulo: 'Início', valor: m.janela!.inicio, onChanged: (v) => setState(() => m.janela!.inicio = v)),
          CampoHora(rotulo: 'Fim', valor: m.janela!.fim, onChanged: (v) => setState(() => m.janela!.fim = v)),
        ]),
        _EditorPausas(pausas: m.janela!.pausas ??= [], onChanged: _m),
      ],
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: m.ativa,
        title: const Text('Máquina funcionando'),
        subtitle: Text(m.ativa ? 'Entra na programação' : 'Parada: não recebe produções${opsFuturas > 0 ? ' ($opsFuturas serão reprogramadas)' : ''}'),
        onChanged: (v) => setState(() => m.ativa = v),
      ),
      if (erro != null) Text(erro!, style: const TextStyle(color: Cores.bad, fontWeight: FontWeight.w600)),
    ]);
  }
}

// ---------------------------------------------------------------- etapa
Future<void> _abrirEtapa(BuildContext context, AppState s, String? id) {
  final e = id != null
      ? Etapa.fromJson(s.etp(id)!.toJson())
      : Etapa(id: uid('etp'), nome: '', cargaOperador: 1, tempos: Tempos(fixoMin: 5), ordem: s.etapas.length);
  return abrirPainel(context, (c) => _PainelEtapa(s: s, e: e, novo: id == null));
}

class _PainelEtapa extends StatefulWidget {
  final AppState s;
  final Etapa e;
  final bool novo;
  const _PainelEtapa({required this.s, required this.e, required this.novo});
  @override
  State<_PainelEtapa> createState() => _PainelEtapaState();
}

class _PainelEtapaState extends State<_PainelEtapa> {
  late final Etapa e = widget.e;
  String? erro;
  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final ref = _pedidoRef();
    final usada = s.ops.any((o) => o.etapaId == e.id);
    return Painel(titulo: widget.novo ? 'Nova etapa' : e.nome, rodape: [
      FilledButton(
        onPressed: () {
          e.nome = e.nome.trim();
          if (e.nome.isEmpty) return setState(() => erro = 'Dê um nome à etapa.');
          s.put(Col.etapas, e);
          s.programar('Etapa salva e programação refeita.');
          Navigator.pop(context);
        },
        child: const Text('Salvar e reprogramar'),
      ),
      if (!widget.novo)
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: Cores.bad),
          onPressed: () async {
            if (await confirmar(context,
                usada ? 'Excluir ${e.nome}? As produções já registradas desta etapa continuam no histórico.' : 'Excluir ${e.nome}?',
                sim: 'Excluir')) {
              s.del(Col.etapas, e.id);
              s.programar();
              if (context.mounted) Navigator.pop(context);
            }
          },
          child: const Text('Excluir'),
        ),
    ], children: [
      CampoTexto(rotulo: 'Nome', valor: e.nome, dica: 'Ex.: Dobra e etiqueta', onChanged: (v) => e.nome = v),
      CampoEscolha<String>(
        rotulo: 'Onde é feita',
        valor: e.recursoTipo ?? 'manual',
        opcoes: {'manual': 'Manual (bancada)', for (final x in kTiposMaquina.entries) x.key: 'Na ${x.value.toLowerCase()}'},
        onChanged: (v) => setState(() => e.recursoTipo = v == 'manual' ? null : v),
      ),
      if (e.recursoTipo == null) ...[
        Grupo('Tempos', children: [
          EditorTempos(t: e.tempos, manual: true, onChanged: () => setState(() {})),
          Text('Exemplo (${ref.pecas} camisetas, estampa 25×30): ${durTxt(eng.duracaoEtapa(ref, e, null, s.config))}', style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
        Grupo('Atenção do operador: ${pctTxt((e.cargaOperador ?? 1) * 100)}', children: [
          Slider(value: (e.cargaOperador ?? 1).clamp(0, 1), divisions: 20, onChanged: (v) => setState(() => e.cargaOperador = r2(v))),
          const Text('Trabalho manual normalmente ocupa 100% do operador.', style: TextStyle(fontSize: 13)),
        ]),
      ] else
        Text('Os tempos desta etapa vêm de cada ${kTiposMaquina[e.recursoTipo]?.toLowerCase()} (edite na máquina). '
            'A programação escolhe a máquina que terminar antes.'),
      if (erro != null) Text(erro!, style: const TextStyle(color: Cores.bad, fontWeight: FontWeight.w600)),
    ]);
  }
}

// ---------------------------------------------------------------- operador
Future<void> _abrirOperador(BuildContext context, AppState s, String? id) async {
  final o = id != null ? Operador.fromJson(s.operadores.firstWhere((x) => x.id == id).toJson()) : Operador(id: uid('op'), nome: '');
  var nome = o.nome;
  await abrirPainel(context, (c) {
    return StatefulBuilder(
      builder: (c, set) => Painel(titulo: id == null ? 'Novo operador' : o.nome, rodape: [
        FilledButton(
          onPressed: () {
            if (nome.trim().isEmpty) return;
            o.nome = nome.trim();
            s.put(Col.operadores, o);
            s.programar('Operadores atualizados e programação refeita.');
            Navigator.pop(c);
          },
          child: const Text('Salvar'),
        ),
      ], children: [
        CampoTexto(rotulo: 'Nome', valor: nome, onChanged: (v) => nome = v),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: o.ativo, title: const Text('Ativo (trabalhando)'), onChanged: (v) => set(() => o.ativo = v)),
      ]),
    );
  });
}
