// Marcos do calendário de produção: entrega, envio para transporte, fim de cada máquina, outros.
import 'models.dart';
import 'util.dart';

class TipoMarco {
  final String id, nome, cor;
  final String? etapaId; // marco "fim da etapa": compara com o fim dessa etapa do pedido
  const TipoMarco(this.id, this.nome, this.cor, [this.etapaId]);
}

const kTiposMarco = [
  TipoMarco('entrega', 'Entrega ao cliente', '#e03131'),
  TipoMarco('transporte', 'Envio para transporte', '#7048e8'),
  TipoMarco('fim_impressao', 'Fim da impressão', '#1f6feb', 'impressao'),
  TipoMarco('fim_prensagem', 'Fim da prensagem', '#d9480f', 'prensagem'),
  TipoMarco('outro', 'Outro', '#495057'),
];
const kCorPrazo = '#ff8787';

TipoMarco tipoMarco(String? id) => kTiposMarco.firstWhere((t) => t.id == id, orElse: () => const TipoMarco('outro', 'Marco', '#495057'));

/// Instante do marco: a hora informada, ou 23:59 se não tiver hora.
int? tMarco(String data, String hora) {
  final d = parseYmd(data);
  if (d == null) return null;
  return atMin(d, hora.isNotEmpty ? hmToMin(hora) : 23 * 60 + 59);
}

/// Marco já resolvido (dos pedidos abertos e soltos).
class MarcoVis {
  final String key, origem, tipoId, titulo, data, hora, obs;
  final String? pedidoId, marcoId, etapaId, maquinaId;
  final int t;
  MarcoVis({
    required this.key,
    required this.origem,
    required this.tipoId,
    required this.titulo,
    required this.data,
    required this.hora,
    required this.obs,
    required this.t,
    this.pedidoId,
    this.marcoId,
    this.etapaId,
    this.maquinaId,
  });
}

List<MarcoVis> todosMarcos(List<Pedido> pedidos, List<Marco> soltos) {
  final out = <MarcoVis>[];
  final pedMap = {for (final p in pedidos) p.id: p};
  for (final p in pedidos) {
    if (!p.ativo) continue;
    for (final m in p.marcos) {
      final t = tMarco(m.data, m.hora);
      if (t == null) continue;
      out.add(MarcoVis(
          key: 'p|${p.id}|${m.id}',
          origem: 'pedido',
          pedidoId: p.id,
          marcoId: m.id,
          tipoId: m.tipoId,
          titulo: '',
          data: m.data,
          hora: m.hora,
          etapaId: tipoMarco(m.tipoId).etapaId,
          obs: m.obs,
          t: t));
    }
  }
  for (final m in soltos) {
    final p = m.pedidoId != null ? pedMap[m.pedidoId] : null;
    if (p != null && !p.ativo) continue;
    final t = tMarco(m.data, m.hora);
    if (t == null) continue;
    out.add(MarcoVis(
        key: 's|${m.id}',
        origem: 'solto',
        pedidoId: p?.id,
        marcoId: m.id,
        tipoId: m.tipoId,
        titulo: m.titulo,
        data: m.data,
        hora: m.hora,
        etapaId: tipoMarco(m.tipoId).etapaId,
        maquinaId: m.maquinaId,
        obs: m.obs,
        t: t));
  }
  out.sort((a, b) => a.t.compareTo(b.t));
  return out;
}

String nomeMarco(MarcoVis mk, Pedido? p) {
  final tp = tipoMarco(mk.tipoId);
  if (mk.origem == 'solto' && mk.titulo.isNotEmpty) return mk.titulo + (p != null ? ' — ${p.codigo}' : '');
  return tp.nome + (p != null ? ' — ${p.codigo} ${p.cliente}' : '');
}

String quando(int t, [int? ref]) {
  final h = hm(t);
  if (ref != null && sod(ref) == sod(t)) return '${kDS[dow(t)]} $h';
  return '${kDS[dow(t)]} ${dm(t)} $h';
}

String _minus(String s) => s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

/// Situação do marco: null se está ok, ou a mensagem de risco.
String? avaliarMarco(MarcoVis mk, Pedido? p, List<Op> opsDoPedido, List<Etapa> etapas, int now) {
  if (p == null || opsDoPedido.isEmpty) return null;
  int fimDe(Op o) => o.status == 'concluida' ? (o.fimReal ?? o.fim) : o.fim;
  Op? op;
  if (mk.etapaId != null) {
    op = opsDoPedido.where((o) => o.etapaId == mk.etapaId).firstOrNull;
    if (op == null) return null;
  } else {
    op = opsDoPedido.reduce((a, b) => fimDe(b) > fimDe(a) ? b : a);
  }
  final en = etapas.where((x) => x.id == op!.etapaId).firstOrNull?.nome ?? op.etapaId;
  final tp = tipoMarco(mk.tipoId);
  final fim = fimDe(op), feito = op.status == 'concluida';
  final rot = mk.origem == 'solto' && mk.titulo.isNotEmpty ? mk.titulo : tp.nome;
  if (fim > mk.t + 30000) {
    return mk.etapaId != null
        ? '${p.codigo}: $en ${feito ? 'terminou' : 'termina'} ${quando(fim)}, depois do marco “$rot” (${quando(mk.t, fim)}).'
        : '${p.codigo}: ${_minus(rot)} ${quando(mk.t)}, mas ${_minus(en)} ${feito ? 'terminou' : 'termina'} ${quando(fim, mk.t)}.';
  }
  if (!feito && mk.t < now) return '${p.codigo}: o marco “$rot” (${quando(mk.t)}) já passou e ${_minus(en)} ainda não terminou.';
  return null;
}
