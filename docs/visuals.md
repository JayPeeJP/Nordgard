# Pakke 10 – grafikk og animasjoner (første visuelle pass)

Mål: et mer gjenkjennelig, illustrert nordisk gårdslandskap. Det er ikke
endelig produksjonsgrafikk. Alle nye tegninger er originale, og de
eksisterende spritefilene, inkludert spillerfiguren, beholdes.

## Endringer

- Gård, bygd og utmark bruker redigerbare TileMapLayer-scener og
  gjenbrukbare originale 32 × 32-pikslers TileSets med fire sesonger og tre atlas per sesong.
  Stier, vann, åker, brostein og planker har automatiske terrengoverganger;
  tørrmur og tregjerde har sammenkoblede ender, hjørner og kollisjon.
  Utmarka har malte skogsområder, fysisk elveløp og gangbar bro.
  Sesongskiftet bytter bare TileSet, aldri de malte cellekoordinatene.
  Structures, Streams og Forest gir fysiske barrierer; øvrige lag er visuelle. Objektkollisjoner og innsjøens
  eksisterende kollisjon beholdes. Se [TileSets og kartredigering](tilesets.md).
- De eksisterende løvtrærne får høsttoner, vårlys og bare grener med
  snø om vinteren. Vedskog, trær og bygda bruker samme visuelle system.
- Spillerfiguren bruker de eksisterende fire spritesheet-rutene
  (ned, høyre, venstre, opp) og en liten bob/sving ved reell bevegelse.
  Figuren vender seg også når et hinder stanser bevegelse, står
  stille ved hvile og død og beholder siste retning ved stopp.
  En senere bildeserie med individuelle ben- og armposisjoner kan
  erstatte denne enkle bevegelsesanimasjonen uten å endre fysikk.
- Gårdshuset og bygdas tre bygninger deler et originalt modulært
  fasade-TileSet med 88 moduler, seks redigerbare lag, laft, stående panel,
  steinfundament, vinduskarmer, skorsteiner og snøtak.
  Se [Modulære bygninger](building-tiles.md). Husets opprinnelige innside beholdes med gulvborddetaljer
  og en vevd matte. Hønsehus og sauefjøs får også ekstra detaljer.
- `Crop._draw()` tegner potet, gulrot og havre forskjellig. Alle
  åtte stadier representeres; modne planter er større, høsteklare
  planter har en gyllen markør, overmodne planter blir gulbrune og
  råtne/døde planter visner. Mekanikk, veksttid, avlingsmengde og
  helse er uendret.
- `WorldAtmosphere` følger kameraet mellom de tre områdene.
  Værtypene styrer visuelle regn- eller snøpartikler. Stormer
  har flere partikler. Det er ingen nedbørseffekt mens man er inne.
  CanvasModulate gir gradvis daggry, skumring og natt med kortere
  vinterdager; HUD-en er på separat CanvasLayer.

## Avgrensing

Eksisterende objektkollisjoner, byggesoner, plassering av hus, mappegrenser, NPC-rutiner,
fysiske reisetider, ovns- og værberegninger og lagringsformat er
uendret. Nye lyskilder er visuelle, ikke nye varmekilder. Grafikken er
tegnet i de eksisterende faste kartkoordinatene og innfører ikke en
ny kamerazoom eller større kart.

De tolv terrengatlasene og det separate bygningsatlaset er originale og ligger i repoet. Ingen
tredjepartspakker kreves for å spille eller redigere kart i Godot.
Sesonggrafikken oppdateres også etter lastet kalender. Nedbør
animeres bare når den er aktiv.

## Sjekk i Godot

1. Start en ny gård eller last en eksisterende lagring.
2. Gå alle fire retninger og stopp. Test å gå mot et tre eller en vegg.
3. Så poteter, gulrot og havre. Se at de endrer utseende når de vokser,
   modner og eventuelt blir overmodne.
4. Gå inn og ut av huset. Stasjoner og dør skal fungere som før; regn
   og snø skal stoppe visuelt når spilleren går inn.
5. Besøk bygda og utmarka, og sjekk at kartet, partiklene og innbyggernes
   arbeidsrutiner fortsatt følger riktig område.
6. Bruk testtid eller en vinterlagring for å kontrollere sesongpaletter,
   snø på taket, bare løvtrær og nattlys. Ingen endring av tid eller
   vær er nødvendig i vanlig gameplay.

Kjør automatisert kontroll:

```sh
godot --headless --path . tests/visuals_test.tscn
```

Headless-testen bekrefter tilstandsoppdateringer for alle de tre kartene,
alle sesonger og værtyper, retning/bob, alle avlingsstadier, inne/ute,
kameraovergang og at animasjon ikke påvirker lagrede tilstander eller
global RNG. Grafisk skjermkontroll på Windows/Godot 4.7.2 må fortsatt
gjøres manuelt; headless-kontrollen kan ikke vurdere den visuelle
kvaliteten som en faktisk skjermrendering.
