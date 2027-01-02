# Pakke 12 – Modulære bygninger

Gårdshuset, landhandelen, grendehuset og smia bruker ett nytt, originalt
32 × 32-pikslers TileSet med 88 gjenbrukbare moduler. Det er separat fra
terrengatlasene; alle 374 eksisterende terrengtiles per årstid er
uendret. Det nye settet kan brukes til forskjellige husbredder og
fasader uten å tegne hele bygningen på nytt.

## Rediger i Godot

Åpne en av disse scenene direkte i 2D-editoren:

- `scenes/world/buildings/cabin_exterior.tscn` – laftet gårdshus/landhandel.
- `scenes/world/buildings/assembly_exterior.tscn` – grendehus med stående panel.
- `scenes/world/buildings/smithy_exterior.tscn` – smie med to skorsteiner
  og færre vinduer.

Velg et TileMapLayer. I TileMap-panelet kan du male eller viske moduler
fra `data/tilesets/nordgard_buildings.tres`. Alle scenene deler den samme
ressursen; endringer i et scenekart endrer ikke de andre. Gårdshuset og
landhandelen deler standardfasaden. For en ny selvstendig variant,
dupliser en av fasadescenene og bruk den som en PackedScene-instans.

| Lag | Funksjon |
| --- | --- |
| Walls | Laft eller stående trepanel, med hjørner |
| Roof | Takstein, skrå takhjørner, møne og takfot |
| Snow | Takkledningen som vises ved vinter |
| Trim | Grunnmur av stein, taklist |
| Fixtures | Vinduer, dør, skorstein, dekor |
| WindowGlow | Lys fra vindusrutene når huset er opplyst |

Alle lagene er plassert med samme offset (-128, -104), og den malte
standardfasaden er 8 × 6 ruter. De visuelle modulene bruker det
opprinnelige husets omtrentlige omriss, inkludert døren ved x=0.
Rader og søyler kan males manuelt. Bruk matchende snøtiles over
takmodulene og matchende glødceller over vinduene. Redigeringspreview:
velg Snow eller WindowGlow og slå synligheten midlertidig på i editoren.
Runtime styrer synligheten etter kalender og ovn.

## Atlasoppsett

Originalbildet ligger i `assets/tiles/nordgard_buildings.png`, med
8 kolonner og 11 rader. Rader nummerert fra 0:

- 0–2: takets øvre hofter, repeterbare midtfelt og takfot (venstre/høyre,
  møne og avslutninger). Rad 1 kan gjentas for et lengre tak.
- 3–5: snøoverlegg til rad 0–2.
- 6: laftede vegger. Kolonne 0/7 er avslutninger; 1–6 er midtfelt.
- 7: stående panel, samme avslutninger.
- 8: grunnmur (0–2), taklist (3–5), skorsteinsdeler (6–7).
- 9: vinduets fire moduler (0–3), og samme vindusglød (4–7).
  Plasser de fire delene som 2 × 2 celler, i radrekkefølge.
- 10: dørens fire moduler (0–3), to vinduslemmer (4–5), ventil (6)
  og blomsterkasse (7).

Roof og Walls bruker gråtoner som fargelegges med CabinArt sine
`roof_tint` og `wall_tint`. Det gjør at et nytt fargevalg ikke trenger
en kopi av hele atlaset. Bygdehusenes eksisterende `roof_color` beholdes.
Snø og vindusglød ligger over de fargede lagene og bruker egne farger.

## Spillmekanikk

TileSet-et er kun visuell grafikk. Den eksisterende FarmHouse styrer
inngang/utgang og skjuler utvendig fasade når man er inne. Det er fortsatt
tradisjonelle StaticBody2D-kollisjoner for vegger og dør. De tre
bygdehusene arver sin felles kollisjon og skilt fra
`scenes/objects/village_building_base.tscn`. Deres posisjoner,
arbeidspunkter og handel er uendret. Hvis du utvider husets mål senere,
må du også justere de fysiske kollisjonsformene og adkomstpunktene.
Spilleren kan ikke oppføre nye hus med disse tiles ennå; denne pakken
gjør fasadene modulære for kartredigering.

Snøen vises om vinteren. Vinduslys vises mellom kl. 17 og 07, og
gårdshuset må ha ved i ovnen for å lyse. Endring av ved i ovnen
oppdaterer lyset straks. Ingen celler blir overskrevet ved sesong,
time eller ovnsendring. Lagringer og interiøret er uendret.

## Valgfrie forfatterverktøy

```sh
python tools/generate_building_art.py
godot --headless --editor --path . --import
godot --headless --path . --script res://tools/generate_building_tiles.gd
# Opprett manglende fasader, men aldri overskriv eksisterende kart:
godot --headless --path . --script res://tools/generate_building_tiles.gd -- --init-cabin
```

Kun nødvendig hvis man bevisst vil regenerere atlas eller TileSet;
Python-verktøyet krever Pillow. Spill og Godot-redigering bruker
allerede innlagte ressurser.

## Test

```sh
godot --headless --path . tests/building_tiles_test.tscn
godot --headless --path . tests/visuals_test.tscn
```

Kontroller også grafikken manuelt i Godot 4.7.2 på Windows, spesielt
gårdshusets inngang/utgang, bygdehusenes skilt og vintertak.
