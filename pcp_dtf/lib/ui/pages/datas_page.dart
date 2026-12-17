// Datas comemorativas de Boituva e região + aniversários dos clientes (só sócios).
import 'package:material_ui/material_ui.dart';

import '../../core/datas_comerciais.dart';
import '../../core/models.dart';
import '../../core/util.dart';
import '../../data/repo.dart';
import '../../main.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'clientes_page.dart' show abrirCliente;

const kCorTipoData = {'cidade': '#1f6feb', 'festa': '#e8590c', 'comercio': '#2f9e44', 'outro': '#495057', 'aniversario': '#c2255c'};

int _diasAte(String ymdAlvo) {
  final hoje = sod(agoraMs());
  return ((parseYmd(ymdAlvo)! - hoje) / kDiaMs).round();
}

String _faltam(int n) => n == 0 ? 'hoje' : (n == 1 ? 'amanhã' : (n < 0 ? 'há ${-n} dia(s)' : 'em $n dias'));

String _msgParabens(EventoComercial e) => e.pj
    ? 'Olá! Parabéns pelos ${e.anos > 0 ? '${e.anos} anos' : 'aniversário'} da ${e.nome}! 🎉 Que tal camisetas ou brindes personalizados para comemorar? Conte com a gente.'
    : 'Olá, ${e.nome}! Feliz aniversário! 🎉 Muita saúde e alegria. Um abraço da equipe!';

class DatasPage extends StatefulWidget {
  const DatasPage({super.key});
  @override
  State<DatasPage> createState() => _DatasPageState();
}

class _DatasPageState extends State<DatasPage> {
  int ano = dt(agoraMs()).year;
  String tipo = 'todos';

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final hoje = ymd(agoraMs());
    final ate = ymd(addDays(agoraMs(), 120));
    final prox = eventosEntre(s.datasComerciais, s.clientes, hoje, ate);
    final campanha = prox.where((e) => _diasAte(e.ymd) <= e.antec).toList();
    final doAno = eventosAno(s.datasComerciais, s.clientes, ano).where((e) => tipo == 'todos' || e.tipo == tipo).toList();
    final porMes = <int, List<EventoComercial>>{};
    for (final e in doAno) {
      (porMes[int.parse(e.ymd.substring(5, 7))] ??= []).add(e);
    }
    final faltamPadrao = kDatasPadrao.where((d) => !s.datasComerciais.any((x) => x.id == d.id)).toList();
    return Pagina(children: [
      Cabecalho('Datas comemorativas',
          sub: const Text('Boituva e região, datas do comércio e aniversários dos clientes, com aviso de quando começar a campanha.'),
          acoes: [FilledButton.icon(onPressed: () => abrirData(context, s, null), icon: const Icon(Icons.add), label: const Text('Nova data'))]),
      if (faltamPadrao.isNotEmpty && s.carregado.contains(Col.datasComerciais))
        Aviso(
          child: Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(s.datasComerciais.isEmpty
                ? 'Comece carregando ${kDatasPadrao.length} datas já pesquisadas de Boituva, Iperó, Tatuí, Sorocaba e do comércio. Depois é só editar.'
                : '${faltamPadrao.length} data(s) da lista de Boituva e região ainda não estão no seu calendário.'),
            OutlinedButton(
              onPressed: () {
                for (final d in faltamPadrao) {
                  s.put(Col.datasComerciais, DataComercial.fromJson(d.toJson()));
                }
                s.toast('${faltamPadrao.length} datas carregadas.');
              },
              child: const Text('Carregar datas de Boituva e região'),
            ),
          ]),
        ),
      if (campanha.isNotEmpty) ...[
        Text('Hora de agir', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        for (final e in campanha) _CartaoEvento(s: s, e: e, destaque: true),
        const SizedBox(height: 12),
      ],
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        IconButton.outlined(onPressed: () => setState(() => ano--), icon: const Icon(Icons.chevron_left), tooltip: 'Ano anterior'),
        Text('$ano', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        IconButton.outlined(onPressed: () => setState(() => ano++), icon: const Icon(Icons.chevron_right), tooltip: 'Próximo ano'),
        const SizedBox(width: 8),
        Segmentos<String>(
          valor: tipo,
          opcoes: [('todos', 'Todas'), for (final x in kTiposData.entries) (x.key, x.value)],
          onChanged: (v) => setState(() => tipo = v),
        ),
      ]),
      const SizedBox(height: 10),
      if (doAno.isEmpty) const Text('Nenhuma data neste ano com esse filtro.'),
      for (final m in porMes.keys.toList()..sort()) ...[
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 6),
          child: Text(kMeses[m - 1], style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        ),
        for (final e in porMes[m]!) _CartaoEvento(s: s, e: e),
      ],
    ]);
  }
}

class _CartaoEvento extends StatelessWidget {
  final AppState s;
  final EventoComercial e;
  final bool destaque;
  const _CartaoEvento({required this.s, required this.e, this.destaque = false});
  @override
  Widget build(BuildContext context) {
    final n = _diasAte(e.ymd);
    final cor = corHex(kCorTipoData[e.tipo] ?? '#495057');
    final t = parseYmd(e.ymd)!;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: destaque ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: cor, width: 2)) : null,
      child: ListTile(
        leading: Container(
          width: 48,
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(color: cor.withValues(alpha: .14), borderRadius: BorderRadius.circular(8)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${dt(t).day}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: cor)),
            Text(kDS[dow(t)], style: TextStyle(fontSize: 11, color: cor)),
          ]),
        ),
        title: Text(e.titulo + (e.anos > 0 ? ' (${e.anos} anos)' : ''), style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text([
          [kTiposData[e.tipo] ?? e.tipo, if (e.cidade.isNotEmpty) e.cidade, if (n >= 0 && n <= 366) _faltam(n)].join(' · '),
          if (destaque && n > 0) 'Comece a campanha já: a antecedência sugerida é de ${e.antec} dias.',
          if (e.ideia.isNotEmpty) e.ideia,
        ].join('\n')),
        isThreeLine: e.ideia.isNotEmpty || destaque,
        trailing: e.clienteId != null && (e.whats ?? '').isNotEmpty
            ? IconButton(
                tooltip: 'Mandar parabéns no WhatsApp',
                icon: const Icon(Icons.cake, color: Color(0xFFC2255C)),
                onPressed: () => abrirLink('https://wa.me/${e.whats}?text=${Uri.encodeComponent(_msgParabens(e))}'),
              )
            : (e.fonte.isNotEmpty ? IconButton(tooltip: 'Ver fonte', icon: const Icon(Icons.open_in_new, size: 18), onPressed: () => abrirLink(e.fonte)) : null),
        onTap: () => e.clienteId != null ? abrirCliente(context, s, e.clienteId) : abrirData(context, s, e.id),
      ),
    );
  }
}

Future<void> abrirData(BuildContext context, AppState s, String? id) {
  final orig = id == null ? null : s.datasComerciais.where((d) => d.id == id).firstOrNull;
  final d = orig != null ? DataComercial.fromJson(orig.toJson()) : DataComercial(id: uid('dc'), titulo: '', regra: Regra(mes: dt(agoraMs()).month, dia: 1), cidade: 'Boituva');
  String? erro;
  return abrirPainel(context, (c) {
    return StatefulBuilder(builder: (c, set) {
      final r = d.regra;
      final prox = dataDaRegra(r, dt(agoraMs()).year) ?? dataDaRegra(r, dt(agoraMs()).year + 1);
      return Painel(titulo: orig == null ? 'Nova data' : d.titulo, rodape: [
        FilledButton(
          onPressed: () {
            d.titulo = d.titulo.trim();
            if (d.titulo.isEmpty) return set(() => erro = 'Dê um nome à data.');
            if (r.tipo == 'fixa' && (r.dia < 1 || r.dia > diasNoMes(2024, r.mes))) return set(() => erro = 'Esse dia não existe nesse mês.');
            if (r.tipo == 'unica' && parseYmd(r.data) == null) return set(() => erro = 'Escolha a data.');
            if (r.tipo == 'movel' && !kMoveis.containsKey(r.chave)) return set(() => erro = 'Escolha qual data móvel.');
            s.put(Col.datasComerciais, d);
            Navigator.pop(c);
          },
          child: const Text('Salvar'),
        ),
        if (orig != null)
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: Cores.bad),
            onPressed: () async {
              if (await confirmar(c, 'Excluir “${d.titulo}”?', sim: 'Excluir')) {
                s.del(Col.datasComerciais, d.id);
                if (c.mounted) Navigator.pop(c);
              }
            },
            child: const Text('Excluir'),
          ),
      ], children: [
        CampoTexto(rotulo: 'Nome', valor: d.titulo, dica: 'Ex.: Festa do Peão de Tatuí', onChanged: (v) => d.titulo = v),
        Linha(children: [
          CampoEscolha<String>(
              rotulo: 'Tipo', valor: d.tipo, opcoes: Map.of(kTiposData)..remove('aniversario'), onChanged: (v) => set(() => d.tipo = v ?? 'outro')),
          CampoTexto(rotulo: 'Cidade', valor: d.cidade, onChanged: (v) => d.cidade = v),
        ]),
        Segmentos<String>(
          valor: r.tipo,
          opcoes: const [('fixa', 'Todo ano no mesmo dia'), ('movel', 'Data móvel'), ('unica', 'Só uma vez')],
          onChanged: (v) => set(() => r.tipo = v),
        ),
        if (r.tipo == 'fixa')
          Linha(children: [
            CampoEscolha<int>(rotulo: 'Dia', valor: r.dia, opcoes: {for (var i = 1; i <= 31; i++) i: '$i'}, onChanged: (v) => set(() => r.dia = v ?? 1)),
            CampoEscolha<int>(rotulo: 'Mês', valor: r.mes, opcoes: {for (var i = 1; i <= 12; i++) i: kMeses[i - 1]}, onChanged: (v) => set(() => r.mes = v ?? 1)),
          ])
        else if (r.tipo == 'movel')
          CampoEscolha<String>(
              rotulo: 'Qual', valor: r.chave.isEmpty ? null : r.chave, opcoes: {for (final x in kMoveis.entries) x.key: x.value.nome}, onChanged: (v) => set(() => r.chave = v ?? ''))
        else
          CampoData(rotulo: 'Data', valor: r.data.isEmpty ? null : r.data, onChanged: (v) => set(() => r.data = v ?? '')),
        if (prox != null) Text('Próxima: ${dataLonga(parseYmd(prox)!)}', style: const TextStyle(fontWeight: FontWeight.w600)),
        CampoNum(
            rotulo: 'Começar a campanha com quantos dias de antecedência',
            sufixo: 'dias',
            valor: d.antecedenciaDias,
            onChanged: (v) => d.antecedenciaDias = (v ?? 30).round()),
        CampoTexto(rotulo: 'Ideia de produto', valor: d.ideia, maxLinhas: 3, dica: 'Ex.: camisetas da equipe, bonés para brinde', onChanged: (v) => d.ideia = v),
        CampoTexto(rotulo: 'Fonte (link)', valor: d.fonte, onChanged: (v) => d.fonte = v),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: d.ativo, title: const Text('Mostrar no calendário'), onChanged: (v) => set(() => d.ativo = v)),
        if (erro != null) Text(erro!, style: const TextStyle(color: Cores.bad)),
      ]);
    });
  });
}
