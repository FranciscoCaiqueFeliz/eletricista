// Clientes (só sócios): cadastro PF/PJ com CPF/CNPJ, razão social, contato, endereço e aniversário.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/documentos.dart';
import '../../core/models.dart';
import '../../core/util.dart';
import '../../data/repo.dart';
import '../../main.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'pedidos_page.dart' show abrirPedido;

/// Máscara de CPF, CNPJ, telefone ou CEP enquanto digita.
class Mascara extends TextInputFormatter {
  final String tipo;
  Mascara(this.tipo);
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue novo) {
    final t = formatarCampo(tipo, novo.text);
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

String _normNome(String s) => semAcento(s).replaceAll(RegExp(r'\s*\([^)]*\)\s*$'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

/// Pedidos com o nome de um cliente cadastrado mas sem o vínculo com a ficha.
List<(Pedido, Cliente)> pedidosSemVinculo(AppState s) {
  final out = <(Pedido, Cliente)>[];
  for (final p in s.pedidos) {
    if (p.clienteId != null && s.cliente(p.clienteId) != null) continue;
    final n = _normNome(p.cliente);
    if (n.isEmpty) continue;
    final c = s.clientes.where((c) => _normNome(c.nome) == n || (c.razaoSocial.isNotEmpty && _normNome(c.razaoSocial) == n)).firstOrNull;
    if (c != null) out.add((p, c));
  }
  return out;
}

List<Cliente> clientesExemplo() {
  Cliente c(String id, String tipo, String nome, String razao, String doc, String contato, String whats, String cidade, String aniv, [String ie = '']) => Cliente(
        id: id,
        tipo: tipo,
        nome: nome,
        razaoSocial: razao,
        cnpj: tipo == 'PJ' ? doc : '',
        cpf: tipo == 'PF' ? doc : '',
        ie: ie,
        contatoNome: contato,
        whatsapp: whats,
        cidade: cidade,
        aniversario: aniv,
        criadoEm: agoraMs(),
      );
  return [
    c('cli_ex1', 'PJ', 'Auto Center Castelinho', 'Castelinho Auto Center Ltda', gerarCNPJ('112233440001'), 'Valdir', '15991230101', 'Boituva', '2009-03-12'),
    c('cli_ex2', 'PJ', 'Padaria Pão de Ouro', 'Pão de Ouro Panificadora Ltda', gerarCNPJ('223344550001'), 'Dona Cida', '15991230202', 'Boituva', '1998-07-20'),
    c('cli_ex3', 'PF', 'Pet Shop Patinhas', '', gerarCPF('123456789'), 'Juliana', '15991230303', 'Boituva', '1990-12-22'),
    c('cli_ex4', 'PJ', 'Academia Corpo em Forma', 'Corpo em Forma Academia Ltda', gerarCNPJ('445566770001'), 'Rafael', '15991230404', 'Iperó', '2015-01-10'),
    c('cli_ex5', 'PJ', 'Construtora Horizonte', 'Horizonte Construções e Engenharia Ltda', gerarCNPJ('556677880001'), 'Eng. Paulo', '15991230505', 'Sorocaba', '2003-05-05', 'ISENTO'),
    c('cli_ex6', 'PJ', 'Escola Pequenos Passos', 'Pequenos Passos Educação Infantil Ltda', gerarCNPJ('667788990001'), 'Diretora Márcia', '15991230606', 'Tatuí', '2011-02-14'),
  ];
}

class ClientesPage extends StatefulWidget {
  const ClientesPage({super.key});
  @override
  State<ClientesPage> createState() => _ClientesPageState();
}

class _ClientesPageState extends State<ClientesPage> {
  String filtro = 'ativos', busca = '';

  bool _casa(Cliente c, String q, String qd) {
    if (q.isEmpty) return true;
    if (semAcento([c.nome, c.razaoSocial, c.cidade, c.contatoNome, c.email, c.bairro].join(' | ')).contains(q)) return true;
    if (qd.length >= 3) {
      if ([c.telefone, c.whatsapp, c.cpf, c.cep].any((x) => digitos(x).contains(qd))) return true;
      if (cnpjLimpo(c.cnpj).contains(cnpjLimpo(busca))) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final q = semAcento(busca.trim()), qd = digitos(busca);
    final todos = s.clientes;
    final ls = todos.where((c) => filtro == 'inativos' ? !c.ativo : c.ativo && (filtro == 'ativos' || c.tipo == filtro)).where((c) => _casa(c, q, qd)).toList()
      ..sort((a, b) => semAcento(a.nomeExibicao).compareTo(semAcento(b.nomeExibicao)));
    final nPed = <String, int>{};
    final ult = <String, Pedido>{};
    for (final p in s.pedidos) {
      if (p.clienteId == null) continue;
      nPed[p.clienteId!] = (nPed[p.clienteId!] ?? 0) + 1;
      if ((ult[p.clienteId!]?.criadoEm ?? -1) < p.criadoEm) ult[p.clienteId!] = p;
    }
    final ativos = todos.where((c) => c.ativo).toList();
    final soltos = pedidosSemVinculo(s);
    return Pagina(children: [
      if (s.carregado.contains(Col.clientes) && todos.isEmpty)
        Aviso(
          child: Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text('Ainda não há clientes. Quer ver como fica com clientes de exemplo (os mesmos dos pedidos de exemplo)?'),
            OutlinedButton(
                onPressed: () {
                  for (final c in clientesExemplo()) {
                    s.put(Col.clientes, c);
                  }
                },
                child: const Text('Carregar clientes de exemplo')),
          ]),
        ),
      if (soltos.isNotEmpty)
        Aviso(
          tipo: 'warn',
          child: Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('${soltos.length} pedido(s) têm o nome de um cliente cadastrado mas não estão ligados à ficha.'),
            OutlinedButton(
                onPressed: () {
                  for (final (p, c) in soltos) {
                    s.put(Col.pedidos, p.copy()..clienteId = c.id);
                  }
                  s.toast('${soltos.length} pedido(s) ligados aos clientes.');
                },
                child: const Text('Ligar pedidos aos clientes')),
          ]),
        ),
      Cabecalho('Clientes',
          sub: todos.isEmpty
              ? null
              : Text('${ativos.length} ativos · ${ativos.where((c) => c.tipo == 'PF').length} pessoa física · ${ativos.where((c) => c.tipo == 'PJ').length} pessoa jurídica'
                  '${todos.length > ativos.length ? ' · ${todos.length - ativos.length} inativo(s)' : ''}'),
          acoes: [FilledButton.icon(onPressed: () => abrirCliente(context, s, null), icon: const Icon(Icons.person_add), label: const Text('Novo cliente'))]),
      TextField(
        decoration: const InputDecoration(labelText: 'Buscar', hintText: 'Nome, razão social, CPF/CNPJ, cidade ou telefone', prefixIcon: Icon(Icons.search)),
        onChanged: (v) => setState(() => busca = v),
      ),
      const SizedBox(height: 10),
      Segmentos<String>(
        valor: filtro,
        opcoes: const [('ativos', 'Todos ativos'), ('PF', 'Pessoa física'), ('PJ', 'Pessoa jurídica'), ('inativos', 'Inativos')],
        onChanged: (v) => setState(() => filtro = v),
      ),
      const SizedBox(height: 12),
      if (ls.isEmpty) Text(todos.isEmpty ? 'Nenhum cliente cadastrado ainda.' : 'Nenhum cliente com esse filtro.'),
      for (final c in ls)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            onTap: () => abrirCliente(context, s, c.id),
            title: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(c.nomeExibicao, style: const TextStyle(fontWeight: FontWeight.w700)),
              Tag(c.tipo),
              if (!c.ativo) const Tag('inativo', tipo: 'warn'),
            ]),
            subtitle: Text([
              if (c.tipo == 'PJ' && c.razaoSocial.isNotEmpty && c.razaoSocial != c.nome) c.razaoSocial,
              if (c.documento.isNotEmpty) formatarDoc(c.documento),
              [if (c.contatoNome.isNotEmpty) c.contatoNome, if (formatarTel(c.whatsapp.isNotEmpty ? c.whatsapp : c.telefone).isNotEmpty) formatarTel(c.whatsapp.isNotEmpty ? c.whatsapp : c.telefone)].join(' · '),
              '${c.cidade}${c.uf.isNotEmpty ? '/${c.uf}' : ''} · ${nPed[c.id] ?? 0} pedido(s)${ult[c.id] != null ? ' · último ${ult[c.id]!.codigo}' : ''}',
            ].where((x) => x.isNotEmpty).join('\n')),
            trailing: numWhats(c.whatsapp, c.telefone).isNotEmpty
                ? IconButton(
                    tooltip: 'Abrir WhatsApp',
                    icon: const Icon(Icons.chat, color: Color(0xFF25D366)),
                    onPressed: () => abrirLink('https://wa.me/${numWhats(c.whatsapp, c.telefone)}'),
                  )
                : null,
          ),
        ),
    ]);
  }
}

/// Abre a ficha do cliente. Devolve o cliente salvo (ou null).
Future<Cliente?> abrirCliente(BuildContext context, AppState s, String? id, {String nomeInicial = ''}) {
  final c = id != null ? s.cliente(id)!.copy() : Cliente(id: uid('cli'), nome: nomeInicial, criadoEm: agoraMs());
  return abrirPainel<Cliente>(context, (ctx) => _FichaCliente(s: s, c: c, novo: id == null));
}

class _FichaCliente extends StatefulWidget {
  final AppState s;
  final Cliente c;
  final bool novo;
  const _FichaCliente({required this.s, required this.c, required this.novo});
  @override
  State<_FichaCliente> createState() => _FichaClienteState();
}

class _FichaClienteState extends State<_FichaCliente> {
  late Cliente c = widget.c;
  String? erro, campoErro;
  bool forcarDup = false;

  AppState get s => widget.s;
  bool get pf => c.tipo == 'PF';

  Cliente? _duplicado() {
    final doc = pf ? c.cpf : c.cnpj;
    if (doc.isEmpty) return null;
    return s.clientes.where((x) => x.id != c.id && (pf ? x.cpf == doc : cnpjLimpo(x.cnpj) == doc)).firstOrNull;
  }

  (bool, String)? _msgDoc() {
    final doc = pf ? c.cpf : c.cnpj;
    final n = pf ? 11 : 14;
    if (doc.length < n) return null;
    if (!(pf ? validarCPF(doc) : validarCNPJ(doc))) return (true, '${pf ? 'CPF' : 'CNPJ'} inválido: os dígitos verificadores não batem. Confira o número.');
    final d = _duplicado();
    if (d != null) return (true, 'Atenção: esse ${pf ? 'CPF' : 'CNPJ'} já está no cadastro de ${d.nomeExibicao}.');
    return (false, '${pf ? 'CPF' : 'CNPJ'} válido.');
  }

  (String, String)? _validar() {
    if (c.nome.isEmpty && c.razaoSocial.isEmpty) return ('nome', pf ? 'Informe o nome do cliente.' : 'Informe o nome fantasia ou a razão social.');
    if (pf && c.cpf.isNotEmpty && (c.cpf.length != 11 || !validarCPF(c.cpf))) {
      return ('cpf', c.cpf.length != 11 ? 'CPF incompleto: são 11 números.' : 'CPF inválido: os dígitos verificadores não batem.');
    }
    if (!pf && c.cnpj.isNotEmpty && (c.cnpj.length != 14 || !validarCNPJ(c.cnpj))) {
      return ('cnpj', c.cnpj.length != 14 ? 'CNPJ incompleto: são 14 caracteres.' : 'CNPJ inválido: os dígitos verificadores não batem.');
    }
    for (final (k, rot, v) in [('telefone', 'Telefone', c.telefone), ('whatsapp', 'WhatsApp', c.whatsapp)]) {
      if (v.isNotEmpty && v.length < 10) return (k, '$rot incompleto: coloque o DDD e o número, ex.: (15) 99999-9999.');
    }
    if (c.email.isNotEmpty && !emailOk(c.email)) return ('email', 'E-mail parece errado. Exemplo: nome@empresa.com.br');
    if (c.cep.isNotEmpty && c.cep.length != 8) return ('cep', 'CEP incompleto: são 8 números.');
    if (c.aniversario != null && c.aniversario!.compareTo(ymd(agoraMs())) > 0) return ('aniversario', pf ? 'Data de nascimento inválida.' : 'Data de fundação inválida.');
    return null;
  }

  void _salvar() {
    c.nome = c.nome.trim().isEmpty ? c.razaoSocial.trim() : c.nome.trim();
    c.email = c.email.trim().toLowerCase();
    final e = _validar();
    if (e != null) {
      return setState(() {
        campoErro = e.$1;
        erro = e.$2;
      });
    }
    if (_duplicado() != null && !forcarDup) {
      return setState(() {
        campoErro = pf ? 'cpf' : 'cnpj';
        erro = 'Esse documento já está no cadastro de ${_duplicado()!.nomeExibicao}. Toque em Salvar de novo para salvar mesmo assim.';
        forcarDup = true;
      });
    }
    s.put(Col.clientes, c);
    s.toast('Cliente salvo: ${c.nomeExibicao}');
    Navigator.pop(context, c);
  }

  @override
  Widget build(BuildContext context) {
    final peds = widget.novo ? <Pedido>[] : (s.pedidos.where((p) => p.clienteId == c.id).toList()..sort((a, b) => b.criadoEm.compareTo(a.criadoEm)));
    final msg = _msgDoc();
    final wa = numWhats(c.whatsapp, c.telefone);
    String? err(String k) => campoErro == k ? erro : null;
    return Painel(
      titulo: widget.novo ? 'Novo cliente' : c.nomeExibicao,
      rodape: [
        FilledButton(onPressed: _salvar, child: const Text('Salvar')),
        if (!widget.novo)
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: Cores.bad),
            onPressed: () async {
              if (peds.isNotEmpty) {
                if (await confirmar(context, '${c.nomeExibicao} tem ${peds.length} pedido(s). Não dá para excluir sem perder o histórico. Marcar como inativo?',
                    sim: 'Marcar como inativo', perigo: false)) {
                  s.put(Col.clientes, c..ativo = false);
                  if (context.mounted) Navigator.pop(context);
                }
              } else if (await confirmar(context, 'Excluir ${c.nomeExibicao}? Isso não pode ser desfeito.', sim: 'Sim, excluir')) {
                s.del(Col.clientes, c.id);
                if (context.mounted) Navigator.pop(context);
              }
            },
            child: const Text('Excluir'),
          ),
      ],
      children: [
        Segmentos<String>(
            valor: c.tipo, opcoes: const [('PF', 'Pessoa física'), ('PJ', 'Pessoa jurídica (empresa)')], onChanged: (v) => setState(() => c.tipo = v)),
        if (pf) ...[
          CampoTexto(key: const ValueKey('nomePF'), rotulo: 'Nome completo', valor: c.nome, erro: err('nome'), onChanged: (v) => c.nome = v),
          Linha(children: [
            CampoTexto(
                key: const ValueKey('cpf'),
                rotulo: 'CPF',
                valor: formatarCampo('cpf', c.cpf),
                dica: '000.000.000-00',
                erro: err('cpf'),
                teclado: TextInputType.number,
                formatadores: [Mascara('cpf')],
                onChanged: (v) => setState(() => c.cpf = limparCampo('cpf', v))),
            CampoData(rotulo: 'Data de nascimento', valor: c.aniversario, onChanged: (v) => setState(() => c.aniversario = v)),
          ]),
        ] else ...[
          CampoTexto(key: const ValueKey('nomePJ'), rotulo: 'Nome fantasia', valor: c.nome, dica: 'Como o cliente é conhecido', erro: err('nome'), onChanged: (v) => c.nome = v),
          CampoTexto(rotulo: 'Razão social', valor: c.razaoSocial, onChanged: (v) => c.razaoSocial = v),
          Linha(children: [
            CampoTexto(
                key: const ValueKey('cnpj'),
                rotulo: 'CNPJ',
                valor: formatarCampo('cnpj', c.cnpj),
                dica: '00.000.000/0000-00',
                erro: err('cnpj'),
                formatadores: [Mascara('cnpj')],
                onChanged: (v) => setState(() => c.cnpj = limparCampo('cnpj', v))),
            CampoTexto(rotulo: 'Inscrição estadual', valor: c.ie, dica: 'Ou ISENTO', onChanged: (v) => c.ie = v),
          ]),
          CampoData(rotulo: 'Data de fundação', valor: c.aniversario, onChanged: (v) => setState(() => c.aniversario = v)),
        ],
        if (msg != null) Text(msg.$2, style: TextStyle(color: msg.$1 ? Cores.bad : Cores.ok, fontWeight: FontWeight.w600)),
        if (err('aniversario') != null) Text(erro!, style: const TextStyle(color: Cores.bad)),
        Grupo('Contato', children: [
          CampoTexto(rotulo: pf ? 'Falar com (se não for a própria pessoa)' : 'Nome do contato', valor: c.contatoNome, onChanged: (v) => c.contatoNome = v),
          Linha(children: [
            CampoTexto(
                rotulo: 'Telefone',
                valor: formatarTel(c.telefone),
                dica: '(15) 99999-9999',
                erro: err('telefone'),
                teclado: TextInputType.phone,
                formatadores: [Mascara('tel')],
                onChanged: (v) => setState(() => c.telefone = limparCampo('tel', v))),
            CampoTexto(
                rotulo: 'WhatsApp',
                valor: formatarTel(c.whatsapp),
                dica: '(15) 99999-9999',
                erro: err('whatsapp'),
                teclado: TextInputType.phone,
                formatadores: [Mascara('tel')],
                onChanged: (v) => setState(() => c.whatsapp = limparCampo('tel', v))),
          ]),
          CampoTexto(rotulo: 'E-mail', valor: c.email, erro: err('email'), teclado: TextInputType.emailAddress, onChanged: (v) => setState(() => c.email = v)),
          Wrap(spacing: 8, runSpacing: 6, children: [
            if (wa.isNotEmpty) OutlinedButton.icon(onPressed: () => abrirLink('https://wa.me/$wa'), icon: const Icon(Icons.chat), label: const Text('WhatsApp')),
            if (emailOk(c.email)) OutlinedButton.icon(onPressed: () => abrirLink('mailto:${c.email}'), icon: const Icon(Icons.email), label: const Text('E-mail')),
            if (wa.isEmpty && !emailOk(c.email)) const Text('Preencha WhatsApp ou e-mail para aparecerem os atalhos.', style: TextStyle(fontSize: 13)),
          ]),
        ]),
        Grupo('Endereço', children: [
          Linha(children: [
            CampoTexto(
                rotulo: 'CEP',
                valor: formatarCampo('cep', c.cep),
                dica: '00000-000',
                erro: err('cep'),
                teclado: TextInputType.number,
                formatadores: [Mascara('cep')],
                onChanged: (v) => c.cep = limparCampo('cep', v)),
            CampoTexto(rotulo: 'Rua', valor: c.endereco, onChanged: (v) => c.endereco = v),
          ]),
          Linha(children: [
            CampoTexto(rotulo: 'Número', valor: c.numero, onChanged: (v) => c.numero = v),
            CampoTexto(rotulo: 'Complemento', valor: c.complemento, onChanged: (v) => c.complemento = v),
            CampoTexto(rotulo: 'Bairro', valor: c.bairro, onChanged: (v) => c.bairro = v),
          ]),
          Linha(children: [
            CampoTexto(rotulo: 'Cidade', valor: c.cidade, onChanged: (v) => c.cidade = v),
            CampoEscolha<String>(rotulo: 'UF', valor: c.uf.isEmpty ? 'SP' : c.uf, opcoes: {for (final u in kUFs) u: u}, onChanged: (v) => c.uf = v ?? 'SP'),
          ]),
        ]),
        CampoTexto(rotulo: 'Observação', valor: c.obs, dica: 'Ex.: prefere retirar na loja; paga no PIX', maxLinhas: 3, onChanged: (v) => c.obs = v),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: c.ativo,
          title: const Text('Cliente ativo (aparece na hora de criar pedido)'),
          onChanged: (v) => setState(() => c.ativo = v),
        ),
        if (!widget.novo)
          Grupo('Pedidos deste cliente (${peds.length})', children: [
            if (peds.isEmpty) const Text('Nenhum pedido ligado a este cliente ainda.'),
            for (final p in peds)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Wrap(spacing: 8, children: [Text(p.codigo, style: const TextStyle(fontWeight: FontWeight.w700)), tagStatusPedido(p.status, kStatusPedido[p.status] ?? p.status)]),
                subtitle: Text('Prazo ${dmYmd(p.prazo)} · ${p.pecas} peças${p.descricao.isNotEmpty ? ' · ${p.descricao}' : ''}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(context);
                  abrirPedido(context, s, p.id);
                },
              ),
          ]),
        if (erro != null && campoErro != 'aniversario') Text(erro!, style: const TextStyle(color: Cores.bad, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
