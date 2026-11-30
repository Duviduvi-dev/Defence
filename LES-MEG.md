# Defence (arbeidstittel) – les meg

All tekst i spillet er på engelsk. Kommentarene i koden er på norsk.

## Starte spillet
1. I Godot: **Import** → `C:\Dev\defence\project.godot` (første gang).
2. Trykk **F5**. Hovedmenyen kommer opp.
3. Velg lengde (Short 6 / Normal 10 / Long 14 netter) og trykk **Start battle**.
   **Stress test** i menyen er den gamle ytelsestesten (Esc tar deg tilbake til menyen).

## Slaget: Thornwick Ford (på den nye motoren)
Borgen står på et platå i vest. Opp til platået går det **tre ramper**: hovedveien i øst, én i nord og én i sør.
Midt på kartet går en **elvekløft** fra nord til sør med tre overganger (vadestedet i midten), og lenger øst deler
**Den grå ryggen** (høyt terreng med to topper) markene. Horden kommer fra øst; nye innganger åpner seg natt 3
(nordøst), 5 (sørøst), 7 og 8 (nord- og sørkanten). Murer leder horden rundt: stenger du østrampen, går den til
nord- eller sørrampen. Stenger du alt, samler den seg ved muren nærmest borgen, og murbryterne slår hull.

Hver runde har tre faser:
- **Forbered:** bygg, legg feller, rekrutter og plasser regimenter. Ingen tidspress. Trykk **Start night** (Enter).
- **Natt:** horden kommer. Flytt regimentene, åpne/lukk porter. Pause når som helst, og gi ordre mens spillet står.
- **Daggry:** sølv, tømmer og stein. Feller og murer som står blir reparert, regimentene fylles opp igjen.
  Et regiment som mistet alle soldatene er borte for godt. Er det noen fiender igjen lenge etter at de siste kom,
  flykter de ved daggry.
Du taper hvis borgen faller (streken over borgen). Du vinner hvis du overlever siste natt. Borgen skyter selv også.
Lengde i menyen: Short 6 / Normal 10 / Long 14 netter (siste natt er like stor uansett).

### Bygge (bare i forberedelsen)
- **Z** Palisade, **X** Steinmur (dra en rett linje), **C** Trapp, **V** Port, **B** Bueskyttertårn (2x2).
- **T** Feller (trykk T igjen for neste felle, **E** snur den). Knappene viser prisen: t = tømmer, s = stein.
- **Q** Riv (dra over flere): alt du har bygget i denne forberedelsen får du **fullt** tilbake, eldre ting halvparten.
- Klikk på en port for å åpne/lukke. **Dine soldater går alltid gjennom egne porter**, også stengte.
- Høyreklikk eller Esc avbryter verktøyet.

### Regimenter (Levy spears og Archers)
- Klikk på et regiment (eller flagget) for å velge det. Dra en boks for flere. Shift + klikk legger til.
  **1–9** velger regiment nummer 1–9 (trykk to ganger: kameraet hopper dit).
- **Høyreklikk** = gå dit, side om side og vendt den veien de går. **Høyreklikk på en steinmur eller et tårn** =
  bemann muren: de stiller seg på murgangen, vendt utover. De trenger en trapp opp.
- **H** Hold: stå og hold linja (spydmennene løper ikke etter fiender). Trykk igjen for å løse opp.
- **F** Trekk tilbake til borgen. **M** Bemann nærmeste mur.
- I forberedelsen settes regimentene rett på plass. Om natta marsjerer de (opp trapper, gjennom porter).
- Bueskyttere på murer og tårn skyter lenger og hardere (høydebonus), og tar mindre skade nedenfra.
- Rekrutter nye med knappene (koster sølv). Sølv får du for hver drept fiende og ved daggry.

### Kamera og tid
- **WASD** / piltaster / musa mot skjermkanten / hold midtre museknapp: flytt kameraet. **Hjulet**: zoom.
- Minikartet nede til høyre: klikk eller dra for å hoppe dit.
- **Space**: pause. **F1 / F2 / F3**: fart 1x / 2x / 3x (tallene brukes til regimentene nå). **Esc**: pausemeny.

## Slagmarken med høyde og byggebiter (Field test)
Nytt grunnlag for slaget med **høyde**: bakke, forhøyning og høyt terreng, klipper og kløfter som horden ikke kommer
over, og ramper som kobler nivåene, og **byggebiter**. Slaget bruker nå denne motoren; Field test er et testkart.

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
- Fellene har egne verdier under **Traps**, også **Upgrade branch** (none / A / B) for å prøve en oppgraderingsgren,
  og **Trap rules** (felles regler: hvor fort tunge fiender knuser feller, hvor langt de kastes, ild som sprer seg,
  flerdrap-bonus).
- Det gamle slaget (Start battle, Thornwick) bruker fortsatt sine egne tall til det flyttes over på den nye motoren.

## Feller (første runde: 9 feller)
Feller kan bygges i **Field test (dev)** og i **Laben**. Gratis å bygge og rive der (kostnad kommer når slaget
flyttes over). Det gamle slaget (Thornwick) har ikke feller ennå.

**Bygge:**
- Knappene i raden **TRAPS** (over byggeknappene i Field test, under dem i Laben), eller **T** = felleverktøyet /
  neste felle (**Shift+T** = forrige).
- Forhåndsvisningen viser hvor fella kan stå (grønt / rødt) og området den treffer (gul strek).
- **E** = snu fella (vippebrettet kaster den veien; murfeller velger selv siden som vender mot bakken).
- **Høyre dra** river feller (og byggebiter). **Y** = reparer alle feller (som ved daggry).

**Fellene:**
- **Spike Field** (gulv): spyd skyter opp når noen tråkker på den.
- **Pitfall** (gulv): lem som åpnes. Lette fiender faller og dør, middels blir holdt fast, tunge går over (og knuser den).
- **Swinging Mace** (på steinmur): svinger en halvsirkel foran muren, skader og kaster fiendene bort fra muren.
- **Tar Pool** (gulv, 2x2): sakker ned og tjærer (Soaked). Ild tenner den: da brenner alle i den.
- **Fire Grate** (gulv): flammestøt når fiender er nær. Tenner tjære den treffer.
- **Snare Net** (gulv, 2x2): kaster et nett, alle under blir holdt fast. Tunge river seg løs.
- **Arrow Slits** (på steinmur): skyter bolter rett ut fra muren.
- **Tipping Board** (gulv, med retning): kaster fiendene den veien pila peker. Kast dem i en grav, kløft eller tjære.
- **Bear Trap** (gulv): biter den største fienden og holder den lenge. Den eneste gulvfella tunge fiender ikke knuser.

**Fiender og vekt:** lilla **Walker** = lett, blå **Brawler** = middels (ny), rosa **Breaker** = tung.
Tunge fiender knuser de fleste gulvfeller de går over. **Statuser** synes på fargen: brennende = oransje som blafrer,
holdt fast = hvit, svimmel = gul, tjæret = svart, blør = rød, sakket ned = mørkere, kastet = større (i lufta).
Utslitt felle = grå med kryss (knust av tung = mørkt kryss). Streken under fella viser slitasjen.

**Prøv kombinasjonene:** tjære + ildrist, nett + mace, vippebrett inn i en grav, vippebrett mot kløfta ved brua i
Field test, bjørnefelle + mace mot tunge. I Laben finnes kartet **Trap corridor (test)** (en lang korridor) som er
fint å prøve feller i: bygg steinmur langs sidene først hvis du vil ha murfeller.

## Det jeg vil vite fra deg
- Føles det riktig å bygge og flytte regimenter? Noe som er tungvint?
- Er nettene for lange, for lette eller for vanskelige? (Min automatiske test med et enkelt forsvar klarer 9 av 10 på Normal.)
- Er det greit at regimentene settes rett på plass i forberedelsen, og marsjerer om natta?
- Fungerer "bemann muren" (høyreklikk på muren eller M) slik du venter?
- Ser horden og hæren lesbare ut når du zoomer ut?

## For Claude (tester)
- Feilsjekk: `Godot --headless --path . --editor --quit --log-file <fil>`
- 10 netter uten vindu: `powershell -File tools\run.ps1 battle -Headless --autotest --nights=10`
- Skjermbilder (vinduet utenfor skjermen): `powershell -File tools\run.ps1 battle --autotest --shot=<mappe>`
- Feltest uten vindu: `powershell -File tools\run.ps1 field_test -Headless --autotest`
- Skjermbilder av testkartet (langt unna og nært): `powershell -File tools\run.ps1 field_test --shot=<mappe>`
- Laben, skjermbilde av hver fane + sjekk av verdisystemet (lagrer aldri noe):
  `powershell -File tools\run.ps1 lab --shot=<mappe> --size=1920x1080` (og `--size=3840x2160`)
- Felletest (hver felle + kombinasjonene, sjekker, fart med 300 feller og 5000 fiender):
  `powershell -File tools\run.ps1 trap_test -Headless --autotest`, skjermbilder: `tools\run.ps1 trap_test --shot=<mappe>`
