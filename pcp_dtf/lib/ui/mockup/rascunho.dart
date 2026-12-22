// O mockup em andamento. Fica fora da tela para sobreviver à troca de aba, mas não ao fim da sessão.
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/mockup.dart';
import '../../core/models.dart';
import '../../core/util.dart';
import '../../state/app_state.dart';
import '../app_shell.dart' show Navegacao;
import '../widgets/common.dart';

class RascunhoMockup {
  Mockup m;
  int etapa = 0;
  String cliente = '', whatsapp = '';
  String? clienteId, prazo;

  /// Faces com ajuste de fundo ainda só na prévia: o arquivo definitivo é refeito ao sair da etapa LOGO.
  final porTratar = <Face>{};
  RascunhoMockup(this.m, {Pedido? pedido}) : prazo = ymd(addDays(agoraMs(), 7)) {
    if (pedido == null) return;
    cliente = pedido.cliente;
    clienteId = pedido.clienteId;
    prazo = pedido.prazo;
  }

  static RascunhoMockup? _atual;
  static String? _dono;

  /// Logos já abertos, pelo caminho do arquivo.
  static final imagens = <String, ui.Image>{};

  static RascunhoMockup atual(AppState s) {
    final dono = s.usuario?.id;
    if (_atual == null || _dono != dono) {
      _atual = null;
      _dono = dono;
      imagens.clear();
      _atual = RascunhoMockup(Mockup(id: uid('ped')));
    }
    return _atual!;
  }

  static RascunhoMockup trocar(AppState s, RascunhoMockup novo) {
    final velho = atual(s);
    if (velho.m.id != novo.m.id) s.descartarMockup(velho.m.id);
    imagens.clear();
    return _atual = novo;
  }

  /// Tem algo aqui que ainda não foi salvo.
  bool naoSalvo(AppState s) {
    final salvo = s.mockup(m.id), p = s.ped(m.id);
    if (salvo == null || p == null) return m.logos.isNotEmpty || m.pecas > 0 || cliente.trim().isNotEmpty;
    return porTratar.isNotEmpty || _ficha(salvo) != _ficha(m) || p.cliente != cliente.trim() || p.clienteId != clienteId || p.prazo != prazo;
  }

  static String _ficha(Mockup m) => jsonEncode({...m.copy().toJson(), 'previewPath': null});
}

Future<bool> confirmarTroca(BuildContext context, AppState s) async =>
    !RascunhoMockup.atual(s).naoSalvo(s) || await confirmar(context, 'O mockup que está aberto tem mudanças que não foram salvas. Continuar e perder essas mudanças?', sim: 'Perder e continuar', nao: 'Voltar');

/// Abre um orçamento salvo na aba Mockup, para editar.
Future<void> abrirNoMockup(BuildContext context, AppState s, String id) async {
  final m = s.mockup(id), p = s.ped(id);
  if (m == null || p == null) return s.toast('O mockup deste orçamento ainda não carregou. Tente de novo.');
  if (RascunhoMockup.atual(s).m.id != id) {
    if (!await confirmarTroca(context, s)) return;
    RascunhoMockup.trocar(s, RascunhoMockup(m.copy(), pedido: p)..etapa = 3);
  } else if (!RascunhoMockup.atual(s).naoSalvo(s)) {
    RascunhoMockup.atual(s).etapa = 3;
  }
  Navegacao.global?.call('mockup');
}
