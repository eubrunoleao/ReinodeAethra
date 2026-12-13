# Reino de Aethra — Reinos e Campos (Humanos)

Pacote de blockout regional para o Dragon-Flight, preparado para Babylon.js.

## Conteúdo
- `assets/human_kingdom_heightmap_16bit.png`: elevação mestre em 16 bits.
- `assets/human_kingdom_heightmap_8bit.png`: heightmap 8 bits para prototipagem Babylon.js.
- `assets/human_kingdom_landcover_mask.png`: máscara visual de campos, bosques, áreas rochosas e água.
- `reinos_e_campos_layout_preview.png`: prévia superior com rios, estradas e pontos de interesse.
- `reinos_e_campos_config.json`: dimensões, POIs, rede viária e metadados.
- `reinos_e_campos_babylon.js`: exemplo de carregamento do terreno e marcadores temporários.

## Premissa de escala
A região foi dimensionada provisoriamente em aproximadamente 10 km² (quadrado de 3.162,278 m por lado), assumindo uma divisão igual dos 60 km² entre os seis territórios. Essa distribuição pode ser alterada conforme o layout final do mundo.

## Limitações desta entrega
É um blockout procedural para iniciar a integração, não um bioma finalizado. A máscara de landcover ainda não é um conjunto de texturas PBR. Os rios estão representados no relevo e no layout, mas ainda precisam de malhas de água posicionadas sobre o terreno. Estradas e POIs são traçados/propostos e ainda não incluem edifícios 3D finais, navegação, colisões detalhadas ou streaming em chunks.
