// Etapa ORÇAMENTO: cliente, prazo, preço e envio. Os números vêm prontos de Orcamento.
import 'package:material_ui/material_ui.dart';

import '../../core/documentos.dart';
import '../../core/mockup.dart';
import '../../core/models.dart';
import '../../core/util.dart';
import '../../state/app_state.dart';
import '../pages/clientes_page.dart' show Mascara;
import '../theme.dart';
import '../widgets/common.dart';
import 'rascunho.dart';

class EtapaOrcamento extends StatefulWidget {
  final AppState s;
  final RascunhoMockup r;
  final Orcamento orcamento;
  final VoidCallback onMudou, onSalvar, onBaixar, onAbrirWhats, onNovo;

  /// Já aprovado, recusado etc.: não muda mais.
  final String? respondido;
  const EtapaOrcamento({
    super.key,
    required this.s,
    required this.r,
    required this.orcamento,
    required this.onMudou,
    required this.onSalvar,
    required this.onBaixar,
    required this.onAbrirWhats,
    required this.onNovo,
    this.respondido,
  });
  @override
  State<EtapaOrcamento> createState() => _EtapaOrcamentoState();
}

class _EtapaOrcamentoState extends State<EtapaOrcamento> {
  int _kPreco = 0; // recria o campo ao voltar para o sugerido
  RascunhoMockup get r => widget.r;

  @override
  Widget build(BuildContext context) {
    final s = widget.s, o = widget.orcamento, temPecas = o.pecas > 0;
    final p = s.ped(r.m.id);
    const vao = SizedBox(height: 14);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.respondido != null)
        Aviso.texto('O orçamento ${p?.codigo ?? ''} ${p?.status == 'cancelado' ? 'foi recusado ou cancelado' : 'já foi aprovado'} e não muda mais. Comece um mockup novo.'),
      const SizedBox(height: 6),
      _cliente(),
      if (r.clienteId == null && r.cliente.trim().isNotEmpty) ...[
        ..._jaCadastrados(),
        vao,
        CampoTexto(
          key: const ValueKey('whats'),
          rotulo: 'WhatsApp do cliente novo',
          valor: formatarTel(r.whatsapp),
          dica: '(15) 99999-9999',
          teclado: TextInputType.phone,
          formatadores: [Mascara('tel')],
          onChanged: (v) => r.whatsapp = digitos(v),
        ),
      ],
      vao,
      CampoData(
        rotulo: 'Prazo de entrega',
        valor: r.prazo,
        onChanged: (v) {
          r.prazo = v;
          widget.onMudou();
        },
      ),
      if (temPecas) ...[
        vao,
        CampoNum(
          key: ValueKey('preco$_kPreco'),
          rotulo: 'Preço por peça (R\$)',
          valor: o.precoUnit,
          onChanged: (v) {
            r.m.precoUnit = v == null || v < 0 ? 0 : r2(v); // centavos: o mesmo valor no texto, no salvo e no Financeiro
            widget.onMudou();
          },
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Sugerido ${brl(o.precoSugeridoUnit)}${o.temFaixa ? ' · mercado ${brl(o.mercadoMin)} a ${brl(o.mercadoMax)}' : ''}', style: const TextStyle(fontSize: 14.5, color: Tema.textoFraco)),
          if (brl(o.precoUnit) != brl(o.precoSugeridoUnit))
            TextButton(
              onPressed: () {
                r.m.precoUnit = 0;
                _kPreco++;
                widget.onMudou();
              },
              child: const Text('Usar o sugerido'),
            ),
        ]),
        for (final a in o.avisos) Aviso.texto(a, tipo: 'warn'),
        vao,
        Grupo('Só para você', children: [
          _numero('Lucro estimado', brl(o.lucro), cor: o.lucro < 0 ? Tema.ruim : Tema.ok, tamanho: 24),
          _numero('Custo total', brl(o.custoTotal)),
          _numero('Filme', '${nf(o.metrosFilme)} m'),
          _numero('Tempo de trabalho', durTxt(o.minutosTotal)),
        ]),
      ] else
        for (final a in o.avisos) Aviso.texto(a, tipo: 'warn'),
      vao,
      if (widget.respondido == null) ...[
        OutlinedButton.icon(onPressed: widget.onSalvar, icon: const Icon(Icons.save_outlined), label: const Text('Salvar orçamento')),
        vao,
        const Text('Se o WhatsApp não abrir com a imagem, baixe a imagem, abra a conversa com o texto pronto e anexe.', style: TextStyle(fontSize: 14, color: Tema.textoFraco, height: 1.35)),
        const SizedBox(height: 4),
      ],
      Wrap(spacing: 10, runSpacing: 4, children: [
        TextButton.icon(onPressed: widget.onBaixar, icon: const Icon(Icons.download), label: const Text('Baixar imagem')),
        if (widget.respondido == null) TextButton.icon(onPressed: widget.onAbrirWhats, icon: const Icon(Icons.chat_outlined), label: const Text('Abrir WhatsApp com o texto')),
        TextButton.icon(onPressed: widget.onNovo, icon: const Icon(Icons.add), label: const Text('Novo mockup')),
      ]),
    ]);
  }

  Widget _numero(String a, String b, {Color? cor, double tamanho = 17}) => Row(children: [
        Expanded(child: Text(a, style: const TextStyle(color: Tema.textoFraco))),
        Text(b, style: Tema.numero(tamanho, cor: cor)),
      ]);

  /// Mesmo nome em mais de um cadastro, ou num inativo: oferece o que já existe em vez de criar mais um.
  List<Widget> _jaCadastrados() {
    final nome = semAcento(r.cliente.trim()), iguais = widget.s.clientes.where((c) => semAcento(c.nomeExibicao.trim()) == nome).toList();
    if (iguais.isEmpty) return const [];
    return [
      const SizedBox(height: 8),
      const Text('Já existe cadastro com esse nome. É este cliente?', style: TextStyle(color: Tema.textoFraco)),
      for (final c in iguais)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () {
              r
                ..cliente = c.nomeExibicao
                ..clienteId = c.id;
              widget.onMudou();
            },
            icon: const Icon(Icons.person_outline),
            label: Text(['Usar ${c.nomeExibicao}', formatarTel(c.whatsapp.isNotEmpty ? c.whatsapp : c.telefone), if (!c.ativo) 'inativo'].where((x) => x.isNotEmpty).join(' · ')),
          ),
        ),
    ];
  }

  Widget _cliente() {
    final s = widget.s;
    final clientes = s.clientes.where((c) => c.ativo).toList()..sort((a, b) => semAcento(a.nomeExibicao).compareTo(semAcento(b.nomeExibicao)));
    final ligado = s.cliente(r.clienteId);
    return Autocomplete<Cliente>(
      initialValue: TextEditingValue(text: r.cliente),
      displayStringForOption: (c) => c.nomeExibicao,
      optionsBuilder: (v) {
        final q = semAcento(v.text.trim());
        if (ligado != null && ligado.nomeExibicao == v.text) return const [];
        return clientes.where((c) => semAcento('${c.nome} ${c.razaoSocial}').contains(q)).take(8);
      },
      onSelected: (c) {
        r.cliente = c.nomeExibicao;
        r.clienteId = c.id;
        widget.onMudou();
      },
      fieldViewBuilder: (c, ctrl, foco, enviar) => TextField(
        controller: ctrl,
        focusNode: foco,
        decoration: InputDecoration(
          labelText: 'Cliente',
          hintText: 'Escolha da lista ou digite um nome novo',
          helperMaxLines: 2,
          helperText: ligado != null
              ? (numWhats(ligado.whatsapp, ligado.telefone).isEmpty ? 'Sem WhatsApp no cadastro: você escolhe o contato na hora de mandar.' : 'Do cadastro, ${formatarTel(ligado.whatsapp.isNotEmpty ? ligado.whatsapp : ligado.telefone)}')
              : r.cliente.trim().isEmpty
                  ? null
                  : 'Cliente novo: entra no cadastro ao salvar.',
        ),
        onChanged: (v) {
          r.cliente = v;
          // nome igual ao de alguém do cadastro: é a mesma pessoa
          final igual = clientes.where((c) => semAcento(c.nomeExibicao) == semAcento(v.trim())).toList();
          r.clienteId = igual.length == 1 ? igual.first.id : null;
          widget.onMudou();
        },
      ),
    );
  }
}
