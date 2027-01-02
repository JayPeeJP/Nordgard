# Nordgard – TileSets og kartredigering

Terreng er nå et gjenbrukbart, editor-redigerbart system, ikke en tegning
som genereres på nytt når spillet starter. Gård, bygd og utmark deler
samme originale 32 × 32-pikslers atlasoppsett.

## Rediger et kart i Godot

Åpne ønsket **terrengscene** direkte fra FileSystem-panelet (ikke
selve hovedscenen med terrenget som instans):

- `scenes/world/terrain/farm_terrain.tscn`
- `scenes/world/terrain/village_terrain.tscn`
- `scenes/world/terrain/wilderness_terrain.tscn`

Velg et TileMapLayer i scenetreet. Bruk TileMap-panelet i 2D-editoren
til å velge en tile og male/viske på kartet. Terrains-fanen tilbyr
automatiske kanter og hjørner for vei/sti, vann/strandkant og jord/åker.
Velg riktig lag før du maler. Lagre scenen (Ctrl+S).
Våratlaset vises som utgangspunkt i editoren; spillet velger korrekt
sesong automatisk. De malte kartene kan brukes om igjen og lagres i Git.

| Lag | Bruk |
| --- | --- |
| Ground | Grunnterreng, gress og jord |
| Water | Innsjøer og strandkant |
| Paths | Veier, stier og torg |
| Fields | Åkerområder og jord |
| Decorations | Småstein, gress, blomster, busker og dekorative trær |
| Foreground | Dekor som skal ligge foran spilleren |

Hvert atlas har 176 tiles: 16 kolonner × 11 rader. Alle fire har samme
kilde-ID (0), koordinater og terrengmetadata. Rader nummerert fra 0:

- 0: grunnterreng, varianter av gress, jord og grus.
- 1–3: vei og sti.
- 4–6: vann og strandkant.
- 7–9: jord og åker.
- 10: dekor.

Hvert automatisk terreng har 47 kombinasjoner av kanter og hjørner,
pluss en ekstra variant av det fylte terrenget. De fire atlasene ligger
i `assets/tiles/`, og deres TileSet-ressurser i `data/tilesets/`.

## Spillmekanikk og kollisjon

TileMaps er visuelle lag. Trær som gir ved, dyrkbare FarmPlot-noder,
hus, NPC-er og andre interaktive objekter er fortsatt separate scener.
Det opprinnelige kartområdet, overganger, byggesoner og lagringsformat
er uendret. Innsjøens gamle kollisjon beholdes, slik at en snødekt eller
isfarget innsjø ikke automatisk blir gangbar. Den nye pikselbaserte
strandkanten kan avvike noe fra den opprinnelige kollisjonspolygonen.
Ved vesentlige endringer av vannarealet må
`Lake/CollisionPolygon2D` i utmarksscenen oppdateres separat.
Dekorative tiles har ikke kollisjon eller navigasjon.

## Endre grafikken senere

Det første settet er prototypens originale pikselgrafikk. Det kan
erstattes med mer detaljert kunst uten å male kartene på nytt.
Behold 32 × 32 rutenett, 512 × 352 atlasstørrelse og samme motiv på
samme koordinat i alle fire sesongfiler. Hvis man legger til eller
flytter tiles, må en gjøre tilsvarende endringer i alle TileSets.
Ikke mal i kun én sesongressurs i den tro at den endrer celledata.

`scripts/visuals/seasonal_terrain.gd` bytter TileSet for de seks lagene
ved sesongskifte og kalenderlasting. Den endrer ikke celler.

To valgfrie forfatterverktøy dokumenterer hvordan første sett ble laget:

```sh
# Kun ved ønsket regenerering av atlasgrafikken (krever Python og Pillow):
python tools/generate_tile_art.py
godot --headless --editor --path . --import

# Kun ved ønsket regenerering av TileSet-ressursene:
godot --headless --path . --script res://tools/generate_tilemaps.gd

# Eventuelt også initialiser manglende kart (eksisterende kart overskrives ikke):
godot --headless --path . --script res://tools/generate_tilemaps.gd -- --init-maps
```

Verktøyene er ikke nødvendige i den vanlige Godot-arbeidsflyten.
De kan overskrive tilpassede atlas eller TileSet-ressurser, så kjør
dem bare ved bevisst oppdatering av disse. Eksisterende kart beholdes.

## Test

```sh
godot --headless --path . tests/tilemaps_test.tscn
godot --headless --path . tests/visuals_test.tscn
```

Testene sjekker atlasenes kompatibilitet, terrengpensler, lag, celler,
sesongskifte og visuell integrasjon med spillet. Sjekk også manuelt i
Godot på Windows at kartene ser bra ut når de rendres og at spilleren
fortsatt kan navigere mot dører, stier, fiskested og andre interaksjoner.
