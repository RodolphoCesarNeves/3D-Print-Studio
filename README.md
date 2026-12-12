# 3D Print Studio

Aplicativo Android para preparação de modelos 3D, estimativa de consumo de filamento e custo de impressão FDM/FFF. O projeto tem como objetivo evoluir para um editor 3D móvel e, posteriormente, integrar um motor de fatiamento compatível com perfis de impressoras como a FlashForge AD5X.

> **Estado atual:** repositório inicial. Este README descreve a arquitetura-alvo e o escopo planejado; funcionalidades ainda não implementadas não devem ser interpretadas como disponíveis.

## Objetivos

- Importar e inspecionar modelos 3D.
- Organizar múltiplos objetos em uma mesa virtual.
- Transformar, duplicar e posicionar objetos.
- Gerenciar materiais, cores e perfis de impressão.
- Estimar consumo de filamento e custo em tempo real.
- Integrar um fatiador para gerar camadas, estimativas e G-code.
- Produzir APK Android instalável.

## Arquitetura proposta

A solução é dividida em camadas para manter interface, geometria, cálculo e fatiamento independentes.

```text
Flutter UI (Dart)
  ├── Editor / Mesa virtual / Gestos
  ├── Gerência de projeto e estado
  ├── Materiais, estimativas e custos
  ├── Importação/exportação e persistência
  └── Visualização de camadas
          │
          ├── Platform channels / FFI
          │      └── C++ / Android NDK
          │             ├── Processamento de malha
          │             ├── Operações geométricas
          │             └── Motor de slicing (integração futura)
          │
          ├── Motor de renderização 3D (Filament, avaliação/integração)
          ├── lib3mf (leitura/gravação 3MF, integração planejada)
          └── SQLite (projetos, materiais e perfis)
```

### Interface e aplicação Android

- **Flutter/Dart:** interface adaptável a smartphones, formulários, painéis e gerenciamento de estado.
- **Android Storage Access Framework:** seleção de arquivos e exportação usando armazenamento do usuário.
- **SQLite:** persistência local de projetos, materiais e preferências.
- **C++/NDK + FFI ou canais de plataforma:** processamento de malhas e tarefas computacionalmente intensivas, fora da thread de interface.

### Visualização 3D

O motor de renderização deve exibir a mesa, objetos, seleção e transformações, com câmera orbital, zoom por pinça e pan. Google Filament é a opção preferencial a validar em uma prova de conceito Android. A integração exige uma ponte nativa e gestão explícita de ciclo de vida/superfície; não é considerada concluída apenas pela inclusão de uma dependência Flutter.

### Formatos de arquivo

| Formato | Uso planejado | Observações |
|---|---|---|
| STL | Importar/exportar malha | Não preserva, por si só, cores e estrutura de projeto |
| 3MF | Importar/exportar projetos | Preserva estrutura e metadados suportados pelo pacote |
| OBJ/MTL | Intercâmbio de malha e materiais | Compatibilidade dependerá do parser |
| GLB/glTF | Visualização/intercâmbio visual | Não substitui necessariamente o formato de impressão |
| Projeto nativo | Salvar edição e parâmetros | Esquema versionado do aplicativo |
| G-code | Saída do fatiador | Só após integração e validação do perfil da máquina |

Para 3MF, avaliar a biblioteca **lib3mf** e confirmar compatibilidade de recursos e licenças da versão incorporada. Para slicing, avaliar motores C++ maduros (por exemplo, PrusaSlicer ou OrcaSlicer), respeitando rigorosamente suas licenças e obrigações de distribuição.

## Funcionalidades previstas

### Editor de modelos

- Importar múltiplas peças para uma mesa virtual.
- Selecionar, mover, girar, duplicar e excluir objetos.
- Escalonar uniformemente ou separadamente nos eixos X/Y/Z.
- Assentar objetos no plano da mesa.
- Mostrar dimensões e posição.
- Detectar colisões básicas e objetos fora dos limites da máquina.
- Gerenciar objetos/componentes e cores quando o formato de origem preservar essas informações.
- Salvar e reabrir projetos.

### Materiais e calculadora de filamento

Cada material terá densidade, diâmetro nominal, preço/kg, cor e parâmetros de perda configuráveis. Perfis iniciais sugeridos (valores aproximados, editáveis):

| Material | Densidade inicial |
|---|---:|
| PLA | 1,24 g/cm³ |
| PETG | 1,27 g/cm³ |
| ABS | 1,04 g/cm³ |
| ASA | 1,07 g/cm³ |
| TPU | 1,21 g/cm³ |
| Nylon | 1,14 g/cm³ |

Os valores devem ser ajustáveis conforme a ficha técnica do fabricante. O diâmetro nominal comum de 1,75 mm também será configurável.

#### Fórmulas

Área da seção do filamento, com diâmetro (d) em mm:

`A = π × (d/2)²`

Volume a partir do comprimento extrudado (L), em mm:

`V(cm³) = A(mm²) × L(mm) / 1000`

Massa:

`m(g) = V(cm³) × densidade(g/cm³)`

Para estimativa de perda por troca de cor:

`purga(g) = número_de_trocas × purga_por_troca(g)`

Quando a margem percentual se aplicar ao consumo base e à purga:

`massa_total(g) = (massa_base + purga) × (1 + perda_percentual/100)`

Custo:

`custo = massa_total(g) / 1000 × preço_por_kg`

Após slicing, a fonte preferencial de consumo será a extrusão efetiva por ferramenta/material, incluindo skirt/brim/raft/suportes/torre de purga conforme o G-code e os dados do slicer. Deve-se evitar contabilizar purga ou desperdício duas vezes. A estimativa geométrica durante edição será explicitamente identificada como estimativa, nunca como consumo final.

### Fatiamento (etapa futura)

Parâmetros planejados: altura de camada, paredes, topo/fundo, infill, padrões, suportes, brim e raft. Saídas planejadas: camadas visualizáveis, trajetórias, estimativa de tempo/material e G-code. Integração deve ocorrer em worker/isolate ou processo nativo, com progresso, cancelamento, limites de memória e proteção contra travamentos.

### FlashForge AD5X

A integração deverá incluir perfil de máquina validado, volume útil, limites, extrusores/canais e regras de impressão multicolorida. Não assumir valores ou comandos específicos sem validação contra documentação e testes reais da impressora. A exportação deve gerar arquivo compatível com o fluxo aceito pela máquina, somente após testes.

## Precisão e regras de cálculo

- O volume de uma caixa delimitadora não representa o volume real de uma malha.
- A massa estimada antes do slicing depende de hipóteses de paredes, infill e geometria interna.
- O consumo após slicing deve ser obtido preferencialmente dos dados de material do próprio slicer ou da interpretação correta do G-code.
- O parser de G-code deve considerar extrusão absoluta/relativa, comandos de seleção de ferramenta, retrações, resets de extrusor e unidades.
- Trocas visuais de cor não implicam necessariamente purga; contar apenas mudanças reais de material/processo.
- Resultados devem exibir unidade, premissas e distinção entre estimativa e valor do fatiador.

## Desempenho e segurança

- Nunca executar slicing pesado na thread principal da interface.
- Renderizar com GPU e carregar geometrias de forma controlada.
- Usar simplificação/LOD para visualização quando apropriado, sem alterar o modelo de fabricação.
- Validar malhas (normais, triângulos degenerados, escala e dimensões).
- Limitar memória e tamanho de arquivos; permitir cancelar tarefas.
- Persistir projetos incrementalmente e manter versões de esquema.
- Tratar arquivos importados como entrada não confiável; validar ZIP/3MF, tamanhos e caminhos internos.
- Testar em diferentes níveis de GPU, RAM e versões Android.

## Plano de desenvolvimento

1. **Fundação/MVP:** estrutura Flutter, tema, projeto local, cadastro de materiais e calculadora reativa com testes unitários.
2. **Arquivos e geometria:** importadores STL/OBJ/3MF, validação de malha, dimensões e exportação.
3. **Editor 3D:** mesa, câmera touch, seleção, mover/girar/escalar, duplicar, assentar e salvar.
4. **Edição avançada:** componentes, cores, colisão, organização automática e estimativas geométricas melhores.
5. **Slicing:** integrar/empacotar motor C++ compatível, perfis, suportes, camadas, G-code e consumo por ferramenta.
6. **AD5X e qualidade:** perfil validado, testes em impressora, compatibilidade multicolorida, otimização e distribuição APK.

## Testes

- Testes unitários das fórmulas de área, volume, massa, purga e custo.
- Testes de arredondamento, entradas inválidas, valores negativos e limites.
- Fixtures de STL/OBJ/3MF (válidas, vazias, grandes e malformadas).
- Testes de transformações, unidades e bounding boxes.
- Testes de persistência e migração de projetos.
- Testes de integração do renderer e ciclo de vida Android.
- Testes de slicing e G-code comparando estimativas com a saída do motor e impressões reais.
- Testes de desempenho, memória, cancelamento e estabilidade em dispositivos físicos.

## Compilação Android

Pré-requisitos: Flutter estável, Android SDK, Android Studio/Android SDK Build-Tools e JDK compatível com a versão do Gradle do projeto.

Comandos (quando a estrutura Flutter estiver presente):

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

APK esperado:

```text
build/app/outputs/flutter-apk/app-release.apk
```

Para instalar em dispositivo conectado:

```bash
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

A compilação deve ser considerada concluída somente após executar os testes e confirmar que o APK foi gerado. Este README, sozinho, não significa que exista um APK ou que as funcionalidades futuras estejam implementadas.

## Licenciamento e dependências de terceiros

Antes de distribuir APK, revisar e documentar as licenças de Flutter, Filament, lib3mf, motor de slicing, parsers e demais dependências. Em especial, projetos sob AGPL podem impor obrigações de disponibilização do código-fonte correspondente quando distribuídos/operados nos termos da licença. Manter avisos de copyright e licenças de terceiros no aplicativo e repositório.

## Estado do projeto

Este repositório foi inicializado com a documentação de arquitetura e planejamento. Atualize esta seção à medida que código, testes, workflows e APKs sejam realmente adicionados. Não declarar suporte a formatos, motor 3D, slicing ou compatibilidade AD5X antes de validação técnica.

## Referências técnicas

- [Flutter](https://flutter.dev/)
- [Filament](https://github.com/google/filament)
- [3MF Consortium / lib3mf](https://github.com/3MFConsortium/lib3mf)
- [PrusaSlicer](https://github.com/prusa3d/PrusaSlicer)
- [OrcaSlicer](https://github.com/OrcaSlicer/OrcaSlicer)
