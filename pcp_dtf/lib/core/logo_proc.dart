// Tratamento do logo, só com o pacote image. Funções puras, prontas para compute().
// SIMULADO na fase 1: todas devolvem a imagem sem mudar. A implementação real entra na fase 2.
import 'package:image/image.dart' as img;

/// Tira o branco ligado à borda ("balde de tinta"); o branco de dentro fica. [tolerancia] de 0 a 40 (%).
img.Image removerFundo(img.Image im, {double tolerancia = 12}) => im; // SIMULADO

/// Apaga pixels claros e pouco saturados junto ao transparente, até [px] pixels para dentro (0 a 3; 0 = desligado).
img.Image limparBorda(img.Image im, int px) => im; // SIMULADO

/// O logo tem contorno claro junto ao transparente? (limpar a borda pode apagá-lo)
bool temBordaClara(img.Image im) => false; // SIMULADO

/// Reduz mantendo a proporção se o lado maior passar de [maxPx].
img.Image reduzirSeMaior(img.Image im, int maxPx) => im; // SIMULADO

/// Cópia pequena para a prévia (lado maior com [maxPx]).
img.Image miniatura(img.Image im, int maxPx) => im; // SIMULADO
