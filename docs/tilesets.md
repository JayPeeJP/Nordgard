# Nordgard – TileSets og kartredigering

Terreng er nå et gjenbrukbart, editor-redigerbart system, ikke en tegning
som genereres på nytt når spillet starter. Gård, bygd og utmark deler
samme originale 32 × 32-pikslers atlasoppsett.

For det separate modulære fasadesettet på 88 bygningstiles, se
[Modulære bygninger](building-tiles.md).

## Rediger et kart i Godot

Åpne ønsket **terrengscene** direkte fra FileSystem-panelet (ikke
selve hovedscenen med terrenget som instans):

- `scenes/world/terrain/farm_terrain.tscn`
- `scenes/world/terrain/village_terrain.tscn`
- `scenes/world/terrain/wilderness_terrain.tscn`

Velg et TileMapLayer i scenetreet. Bruk TileMap-panelet i 2D-editoren
til å velge en tile og male/viske på kartet. Terrains-fanen tilbyr
automatiske kanter og hjørner for vei/sti, vann/strandkant, jord/åker,
brostein, treplanker og bekk/elv, samt sammenkoblede tørrmurer og tregjerder.
Velg riktig lag før du maler. Lagre scenen (Ctrl+S).
Våratlaset vises som utgangspunkt i editoren; spillet velger korrekt
sesong automatisk. De malte kartene kan brukes om igjen og lagres i Git.

| Lag | Bruk |
| --- | --- |
| Ground | Grunnterreng, gress og jord |
| Water | Innsjøer og strandkant (opprinnelig visuell kilde) |
| Streams | Bekk/elv med fysiske blokkeringer og gangbare brotiles |
| Paths | Veier, stier og torg |
| Fields | Åkerområder og jord |
| Surfaces | Brostein, tregulv og plankeganger som ligger over stier |
| Decorations | Småstein, gress, blomster, busker og dekorative trær |
| Structures | Kolliderende tørrmurer og tregjerder, med hjørner og ender |
| Forest | Større gran-, furu- og bjørketrær med stammekollisjon |
| Foreground | Dekor som skal ligge foran spilleren |

Hver årstid har 374 tiles fordelt på tre atlas. Kilde 0 er det opprinnelige
atlaset med 176 tiles (16 × 11), og kilde 1 byggeatlaset med 128 tiles
(16 × 8). Begge er uendret. Kilde 2 har 70 naturtiles (16 × 7, inkludert
trær på to ruter i høyden). Alle sesonger har samme kilde-ID-er,
koordinater, terrengmetadata og kollisjonsdata. Rader nummerert fra 0:

- 0: grunnterreng, varianter av gress, jord og grus.
- 1–3: vei og sti.
- 4–6: vann og strandkant.
- 7–9: jord og åker.
- 10: dekor.

Kilde 1 (`nordgard_<season>_built.png`):
- 0–2: brostein med terrengoverganger.
- 3–5: treplanker med terrengoverganger.
- 6: tørrmurer med ender, hjørner og kryss.
- 7: tregjerder med ender, hjørner og kryss.

Kilde 2 (`nordgard_<season>_nature.png`):
- 0–2: elv og bekk, 48 automatiske terrengtiles. Hele cellen blokkerer.
- 3: seks manuelle brotiles i to retninger (start, midte, slutt).
- 4–5: åtte 32 × 64 sprites for gran, furu og bjørk, med små kolliderende
  stammer. De er fortsatt plassert på 32 × 32 kartceller.
- 6: åtte dekorative busker, stein, siv og kvister, uten kollisjon.

De seks flateterrengene har 47 overganger og én ekstra fullvariant.
Mur og gjerde har hver 16 kombinasjoner av de fire sideforbindelsene.
Alle tolv atlasene ligger i `assets/tiles/`, og TileSet-ressursene
ligger i `data/tilesets/`.

For nye murer/gjerder: velg *Structures* og den tilhørende
terrengpenselen. Den velger rette segmenter, ender og hjørner
automatisk. La minst to ruter stå åpne der spilleren skal passere.
Ikke mal dem over dører, portaler, NPC-ruter eller inne i gårdens
byggefelt: det dynamiske byggesystemet reserverer ikke malte statiske
terrenghindringer. De eksisterende gårdsgjerdene og grindene som
spilleren selv bygger er fortsatt separate objekter.

## Male skog, elv og broer

Åpne utmarkas terrengscene. Velg Streams og terrengpenselen
«Bekk og elv (sperrer ferdsel)». Mal et sammenhengende elveløp.
Velg deretter manuelt brotiles fra kilde 2 på **samme Streams-lag**,
slik at brotiles faktisk erstatter de kolliderende vanncellene
(ikke bare dekker dem på Surfaces). Bruk horisontal eller vertikal
variant etter elvas retning. Lag to parallelle ruter (64 px) i
gangretningens tverrsnitt, så spilleren har plass. Mal ferdig elven
før broa; terrengpenselen kan ellers erstatte de manuelle brocellene.

Velg Forest og mal de høye trærne. Kronene er synlige foran spilleren,
men bare stammene sperrer. Hold stier og interaksjonspunkter fri.
Bruk Decorations til små busker og siv. Forest og Streams er tomme
på gården og i bygda; unngå statiske hindringer i byggefelt/NPC-ruter.

## Spillmekanikk og kollisjon

Alle lag unntatt Structures, Streams og Forest er visuelle.
Fysikkpolygoner finnes på murer, gjerder, elve-/bekkeceller og trestammer.
Broer erstatter elvefysikken og er gangbare i alle fire årstider.
Det nye elveløpet ligger i utmarka, med en to celler bred bro og 45
statiske skogstrær. Skogstrærne høstes ikke; de interaktive vedobjektene
og jakt-, fiske-, bær- og høyplassene er uendret. Structures er tomt på gården og i utmarka; de
nye permanente barrierene finnes i bygda utenfor NPC-rutene. Trær
som gir ved, dyrkbare FarmPlot-noder,
hus, NPC-er og andre interaktive objekter er fortsatt separate scener.
Det opprinnelige kartområdet, overganger, byggesoner og lagringsformat
er uendret. Hvis en eldre lagring plasserer spilleren i den nye elven
eller en ny trestamme, flytter spillet ved lasting kun den blokkerte
posisjonen tilbake til utmarkas sikre ankomstpunkt. Gyldige posisjoner
beholdes. Innsjøens gamle kollisjon beholdes, slik at en snødekt eller
isfarget innsjø ikke automatisk blir gangbar. Den nye pikselbaserte
strandkanten kan avvike noe fra den opprinnelige kollisjonspolygonen.
Ved vesentlige endringer av vannarealet må
`Lake/CollisionPolygon2D` i utmarksscenen oppdateres separat.
Dekorative tiles har ikke kollisjon eller navigasjon.

## Endre grafikken senere

Det første settet er prototypens originale pikselgrafikk. Det kan
erstattes med mer detaljert kunst uten å male kartene på nytt.
Behold 32 × 32 rutenett, 512 × 352 grunnatlas og 512 × 256 byggeatlas og 512 × 224 naturatlas,
og samme motiv på samme koordinat i alle fire sesonger. Hvis man legger til eller
flytter tiles, må en gjøre tilsvarende endringer i alle TileSets.
Ikke mal i kun én sesongressurs i den tro at den endrer celledata.

`scripts/visuals/seasonal_terrain.gd` bytter TileSet for de ti lagene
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

Testene sjekker atlasenes kompatibilitet, alle åtte terrengpensler,
lag, celler, fysiske murer/gjerder, elv og trær, broas gangbarhet med
spillerens fulle kollisjonsflate, trygg gjenoppretting av eldre
lagringsposisjoner og sesongskifte og visuell integrasjon med spillet. Sjekk også manuelt i
Godot på Windows at kartene ser bra ut når de rendres og at spilleren
fortsatt kan navigere mot dører, stier, fiskested og andre interaksjoner.
