# Defence (arbeidstittel) – les meg

All tekst i spillet er på engelsk. Kommentarene i koden er på norsk.

## Starte spillet
1. I Godot: **Import** → `C:\Dev\defence\project.godot` (første gang).
2. Trykk **F5**. Hovedmenyen kommer opp.
3. Velg lengde (Short 6 / Normal 10 / Long 14 netter) og trykk **Start battle**.
   **Stress test** i menyen er den gamle ytelsestesten (Esc tar deg tilbake til menyen).

## Milepæl 1: første spillbare slag (kartet Thornwick Ford)
Borgen står til venstre. Horden (kalde ruter: lilla **Husks** = trege, blå **Runners** = raske) kommer fra øst
gjennom åpningene i to fjellrygger. Flere innganger åpner seg utover nettene.
Dine soldater er varme firkanter: oransje **Levy spears** (nærkamp), gule **Archers** (skyter over murer).

Hver runde har tre faser:
- **Forbered:** bygg, rekrutter og flytt regimenter. Ingen tidspress. Trykk **Start night** (eller Enter).
- **Natt:** horden kommer. Flytt regimentene dit det trengs, åpne/lukk porter. Du kan pause når som helst og gi ordre mens spillet står.
- **Daggry:** sølv og tømmer, og regimentene fylles opp igjen. Et regiment som mistet alle soldatene er borte for godt.
Du taper hvis borgen faller. Du vinner hvis du overlever siste natt.

### Bygge (bare i forberedelsen)
- **Q** Palisade (5 tømmer per rute): hold venstre knapp og dra for å lage en rett mur.
- **E** Port (20): dine soldater går alltid gjennom. Klikk på en port for å åpne den – da slipper horden også gjennom.
- **T** Bueskyttertårn (60): skyter av seg selv. Ringen viser rekkevidden.
- **X** Riv: gir halve prisen tilbake.
- Høyreklikk eller Esc avbryter verktøyet. Rødt felt = kan ikke bygge der (for nær der horden kommer inn).
Horden går rundt murene hvis den finner en åpning, og slår seg gjennom hvis veien rundt er for lang.

### Regimenter
- Klikk på et regiment (eller flagget) for å velge det. Dra en boks for å velge flere. Shift + klikk legger til.
- **Høyreklikk** = gå dit. Flere regimenter stiller seg opp side om side, vendt den veien de går.
- Rekrutter nye med knappene nede (koster sølv). Sølv får du for hver drept fiende og ved daggry.

### Kamera og tid
- **WASD** / piltaster / musa mot skjermkanten / hold midtre museknapp: flytt kameraet. **Hjulet**: zoom.
- Minikartet nede til høyre: klikk eller dra for å hoppe dit.
- **Space**: pause. **1 / 2 / 3**: fart 1x / 2x / 3x. **Esc**: pausemeny (Resume / Main menu).

## Slagmarken med høyde og byggebiter (Field test)
Nytt grunnlag for slaget med **høyde**: bakke, forhøyning og høyt terreng, klipper og kløfter som horden ikke kommer
over, og ramper som kobler nivåene. Nå også **byggebiter**. Det gamle slaget (Thornwick Ford) bruker fortsatt det
flate kartet; det flyttes over til dette senere.

**Starte:** F5 → hovedmenyen → **Field test (dev)**. Kartet er en lang dal fra øst, en kløft med én bru, en haug
med ramper på begge sider, og en rampe opp til platået med borgen i vest. 3000 fiender kommer fra østenden
(lilla = vandrere, rosa = murbrytere). Når de når borgen, kommer de inn igjen i øst.

**Byggebiter** (knappene nede, eller tastene):
- **Z Palisade**: billig tregjerde. Stenger veien, ingen kan stå på den.
- **X Steinmur**: sterk, og hevet ett nivå: en **murgang** på toppen der soldater skal kunne stå (kommer i neste steg).
- **C Trapp**: legges inntil en mur, et tårn eller en klippe ett nivå opp, og peker selv mot den. Pass på: horden kan
  også bruke trappa hvis den kommer til den.
- **V Port**: klikk på en port for å åpne/lukke. Åpen port = horden går rett gjennom. Kan settes inn i en mur.
- **B Bueskyttertårn** (2x2): hevet to nivåer, skyter av seg selv. Ringen viser rekkevidden; høyere = lengre og hardere.
- **Venstre dra** = bygg en rett linje (palisade og mur). **Høyre dra** = riv. Grønt = kan bygges, rødt = nei.

**Andre taster:**
- **WASD** / piltaster / musa mot kanten / hold midtre museknapp: flytt kameraet. **Hjulet**: zoom.
- **Space**: pause. **1 / 2 / 3**: fart. Dalen er lang, så bruk 3x for å se dem komme fram.
- **G**: steinmur over toppen av rampen av/på. **R**: riv alt.
- **F**: vis veikartet: av / vandrere (blå piler) / murbrytere (oransje piler).
- **Pg Up / Pg Down**: flere / færre fiender (500 om gangen). **Esc**: tilbake til menyen.

**Se etter:**
- Leses høyden og bitene? Mur og tårn har lys topp og mørk vegg mot sør.
- Stenger du dalen helt med palisade, samler vandrerne seg der, og murbryterne slår hull. Åpner du en port,
  strømmer de gjennom.
- Bygg en liten borg øverst på rampen: mur, tårn inntil muren, trapp innenfra. Tårnene skyter når horden kommer nær.
- Legg en trapp på **utsiden** av en mur: vandrerne går opp trappa, bortover murgangen og inn. Det er meningen.
- Det skal ikke hakke når du bygger eller når noe knuses (veikartene regnes ut litt per bilde i bakgrunnen).

## Laben (Lab) – juster alle spillverdier mens det går
Start: F5 → **Lab (dev)** (knappen finnes bare når du kjører fra Godot, ikke i et ferdig spill).

**Til venstre (sandkassen):**
- **MAP**: velg kart. **Pause** (Space), **Step** (punktum = ett steg), **Speed** 0.25x–4x.
- **Spawn [Q]**: velg type (fiende eller soldat) og antall, klikk eller dra på kartet. Soldater kan stå på
  murganger og tårn. De står i ro og slåss med fiender som kommer nær (bueskyttere skyter, med høydebonus).
- **Spawn wave**: bølge nummer N fra kartets bølgedata. **Clear enemies / soldiers / stats**, **Remove pieces**.
- Bygg fritt: Z palisade, X steinmur, C trapp, V port, B tårn. Høyre dra = riv, klikk på port = åpne/lukk.
- Nederst: tall per type (i live, drept, snittid før de dør), skade per kilde (tårn, soldater, feller, fiender),
  borgens hp, fps og logikk-tid.

**Til høyre (alle verdiene):**
- Fanene: Enemies, Soldiers, Towers, Walls & Pieces, Height, Traps, Waves. Dra glidebryteren eller skriv et tall.
  Endringen virker med en gang i slaget som går. Hold musa over et navn for forklaring og standardverdi.
- **Søk** finner en verdi etter navn (f.eks. "hp"). **Changed only** viser bare det du har endret (oransje).
  **R** bak en verdi = tilbake til standard.
- **Save preset / Load / Delete**: lagre og hente oppsett med navn. **Reset to defaults**: alt tilbake.
- **Store as A**, endre ting, trykk så **Showing B / Showing A** for å bytte mellom de to og sammenligne.
- **Write to game data**: lagrer verdiene i spillets datafiler (du får spørsmål først). Da blir de nye standarder.
- Fellene (Traps) har verdier allerede, men er ikke bygget inn i spillet ennå.
- Det gamle slaget (Start battle, Thornwick) bruker fortsatt sine egne tall til det flyttes over på den nye motoren.

## Det jeg vil vite fra deg
- Føles det riktig å bygge og flytte regimenter? Noe som er tungvint?
- Er nettene for lange, for lette eller for vanskelige? (Min automatiske test med et enkelt forsvar klarer 8 av 10.)
- Ser horden og hæren lesbare ut når du zoomer ut?

## For Claude (tester)
- Feilsjekk: `Godot --headless --path . --editor --quit --log-file <fil>`
- 10 netter uten vindu: `powershell -File tools\run.ps1 battle -Headless --autotest --nights=10`
- Skjermbilder (vinduet utenfor skjermen): `powershell -File tools\run.ps1 battle --autotest --shot=<mappe>`
- Feltest uten vindu: `powershell -File tools\run.ps1 field_test -Headless --autotest`
- Skjermbilder av testkartet (langt unna og nært): `powershell -File tools\run.ps1 field_test --shot=<mappe>`
- Laben, skjermbilde av hver fane + sjekk av verdisystemet (lagrer aldri noe):
  `powershell -File tools\run.ps1 lab --shot=<mappe> --size=1920x1080` (og `--size=3840x2160`)
