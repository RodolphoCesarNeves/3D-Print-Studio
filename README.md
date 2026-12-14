# 3D Print Studio

Aplicativo Flutter/Android para organizar projetos de impressão FDM/FFF, cadastrar objetos e estimar preliminarmente consumo de filamento e custo. O objetivo de produto é evoluir para um editor 3D móvel com importação de malhas, fatiamento e integração validada com impressoras como a FlashForge AD5X.

> **Estado desta versão:** MVP de interface, gerenciamento simples de objetos e calculadora preliminar. Ainda não há renderizador 3D, importadores STL/3MF/OBJ nem motor de slicing integrado. Não use a estimativa atual como valor final de produção.

## O que está implementado

- Interface Flutter Material 3 com tema escuro, identidade visual e ícone vetorial baseado em ícone de modelo 3D.
- Cadastro, duplicação, exclusão e reordenação de objetos no projeto.
- Edição das dimensões X/Y/Z e da cor individual de cada objeto.
- Contagem de transições de cor recalculada conforme a ordem das peças; a reordenação atualiza a estimativa de purga.
- Verificação dimensional individual das peças contra o volume nominal de 220 × 220 × 220 mm da FlashForge AD5X, com alerta para objetos que excedem X, Y ou Z.
- Materiais iniciais: PLA, PETG, ABS, ASA, TPU e Nylon.
- Cálculo de massa a partir de comprimento extrudado, diâmetro e densidade.
- Estimativa preliminar de consumo por volume aproximado, preenchimento, purga e perda.
- Estimativa de custo por preço/kg.
- Validações para valores numéricos e dimensões positivas.
- Testes unitários e teste de interface.
- Pipeline GitHub Actions para análise, testes e geração do APK release.

## Calibração empírica PETG — Medbox

Foi cadastrada uma referência real informada pelo usuário para a Medbox: **420 g de PETG e 10 horas**. A soma do volume sólido das 11 malhas de componentes nos arquivos 3MF fornecidos é **619,8476 cm³**. A referência corresponde ao perfil de 1,27 g/cm³, filamento 1,75 mm, bico 0,4 mm, camada 0,20 mm, duas paredes, preenchimento 15% e uma única cor/material.

Para esse perfil, a estimativa escala a massa pela razão entre o volume da malha importada e o volume total da referência; o tempo é escalado proporcionalmente à massa. Isso reproduz a Medbox como 420 g / 10 h e fornece uma aproximação para modelos com perfil equivalente. **Não é um fatiador**: tempos e consumo de outras geometrias podem divergir devido a perímetros, deslocamentos, aceleração, suportes e estratégias de preenchimento. Para outros perfis, o app mantém o cálculo aproximado anterior. O resultado do fatiador continuará sendo a fonte preferencial quando integrado.

## Arquitetura atual

```text
lib/
  main.dart                 UI Flutter, tema, formulários e workspace
  print_project.dart        Modelo de objeto e estado do projeto
  filament_calculator.dart  Domínio: materiais, massa e custo
test/
  filament_calculator_test.dart
  print_project_test.dart
  widget_test.dart
.github/workflows/
  android.yml               CI: Flutter analyze, flutter test, APK release
```

### Camadas

1. **Apresentação:** `StudioHomePage`, componentes de formulário, cartões, resumo e marca visual.
2. **Domínio de projeto:** `PrintObject` e `PrintProject`, com dimensões, cópia, remoção e notificações de alteração.
3. **Domínio de cálculo:** `FilamentMaterial`, `FilamentCalculator` e `FilamentEstimate`, sem dependência de widgets.
4. **Qualidade/entrega:** testes Flutter e workflow Android.

## Cálculos

Seção do filamento: `A = π × (d/2)²`.

Volume extrudado em cm³: `V = A(mm²) × comprimento(mm) / 1000`.

Massa: `massa(g) = volume(cm³) × densidade(g/cm³)`.

Purga: `purga(g) = trocas × purgaPorTroca(g)`.

Total: `(massaBase + purga) × (1 + perdaPercentual/100)`.

Custo: `massaTotal(g) / 1000 × preçoPorKg`.

A verificação AD5X compara as dimensões X/Y/Z cadastradas com o volume nominal da máquina; ainda não calcula rotação, posicionamento conjunto, brim, suportes ou folgas. A tela usa uma aproximação a partir do volume da caixa delimitadora e de um fator simplificado de preenchimento. Isso não representa a geometria interna real, paredes, suportes ou trajetórias. Quando houver slicing, o dado preferencial será a extrusão real por ferramenta/material informada pelo motor de fatiamento, evitando contabilizar purga/perda duas vezes.

## Arquitetura-alvo / roadmap

```text
Flutter UI + estado de projeto
  ├─ Importação/Exportação (STL, 3MF, OBJ, projeto nativo)
  ├─ Persistência local (SQLite)
  ├─ Renderizador 3D (prova de conceito com Google Filament)
  └─ Platform Channels / FFI
       └─ C++ / Android NDK
            ├─ Processamento e validação de malhas
            ├─ Operações geométricas
            └─ Motor de slicing (biblioteca a selecionar)
                   └─ Prévia de camadas, estimativas e G-code
```

### Etapas planejadas

1. **Arquivos e geometria:** importação STL/OBJ/3MF, validação de malha e exportação.
2. **Editor 3D:** mesa, câmera orbital, zoom/pan, seleção, mover, girar, escalar e assentar objetos.
3. **Projeto persistente:** salvar/reabrir, perfis de material e máquina.
4. **Slicing:** motor C++ compatível, parâmetros, suportes, camadas, G-code e consumo real.
5. **FlashForge AD5X:** perfil e fluxo de exportação validados em impressora física.

A integração de slicing deve respeitar licenças (incluindo eventuais obrigações AGPL), executar fora da thread principal, permitir cancelamento e impor limites de memória/arquivo. O perfil AD5X e qualquer G-code só serão declarados compatíveis após validação documental e testes reais.

## Desenvolvimento

Requisitos: Flutter stable, Android SDK e JDK 17 (conforme configuração do workflow).

```bash
flutter pub get
flutter analyze
flutter test --reporter expanded
flutter build apk --release
```

APK: `build/app/outputs/flutter-apk/app-release.apk`.

## CI

O workflow `.github/workflows/android.yml` roda análise estática, testes unitários/widget, compila APK release e publica o APK como artefato do GitHub Actions (retenção configurada no workflow).

## Testes

- Conversão de comprimento extrudado em massa.
- Entradas inválidas e limites.
- Cálculo de purga, perda e custo.
- Inclusão, duplicação, atualização e remoção de objetos.
- Renderização inicial e interação básica da interface.

