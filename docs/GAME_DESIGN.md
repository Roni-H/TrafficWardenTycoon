# Traffic Warden Tycoon – pelisuunnitelma

> Luonnos. Tämä on lähtöpiste, ei laki: muokatkaa vapaasti ja pyytäkää Claudea päivittämään.
> Kohdat "Päätettävää" lopussa kannattaa käydä läpi yhdessä ennen isoja rakennuspäätöksiä.

## Idea yhdellä lauseella

Aloitat vasta-alkavana parkkivalvojana, sakotat väärin pysäköityjä autoja ja kasvatat
sakkorahoilla valvontaimperiumin: parempia varusteita, apulaisia, kameroita ja uusia kaupunginosia.

## Pelaajan fantasia

"Olen kaupungin pelätyin (ja rikkain) parkkivalvoja." Hauska, kevyt sävy: ylimielinen
kuljettaja huutaa, viitta heiluu, sakkolappu paukahtaa tuulilasiin.

## Avaus: sedän toimisto ja kersantti Max (ensimmäiset minuutit)

Tarina: "Your uncle left you this place. Make it the best Traffic Warden HQ." Uusi pelaaja
aloittaa sedän rähjäisestä toimistosta (rikkinäinen kyltti roikkuu yhden ketjun varassa,
likaiset ikkunat, laudat ikkunassa, laatikoita ja jätesäkkejä oven vieressä).

**Sgt. Max** (HQ Assistant) on sedän vanha työpari, joka opettaa pelin: vanha valvoja,
valkoiset viikset, kultanauhainen lippalakki, olkalaput, huomioliivi ja clipboard
(`Client/Assistant/AssistantRig`, R6-hahmo, Robloxin omat idle/walk-animaatiot + eleet:
vilkutus, osoitus, nyökkäys, tuuletus). Hän seisoo vain pelaajan omalla tontilla (vain
pelaajan omalla clientillä). Puhe näkyy paneelissa (`Client/Assistant/DialoguePanel`):
Maxin muotokuva nousee paneelin kulmasta, nimikyltti, teksti kirjoittuu kirjain kerrallaan
pehmein napsahduksin, Next / Got it. Klikkaus/napautus paneeliin, Enter (kohtauksessa myös
välilyönti / A) jatkaa: ensimmäinen painallus näyttää koko rivin, toinen siirtyy seuraavaan.

1. **0–8 s** kamera esittelee rähjäisen toimiston, ruudulla yksi lyhyt rivi muutaman sekunnin
   (`IntroController`). Välilyönnin pito ohittaa.
2. **Maxin tervetulokohtaus** (`AssistantController`, UiBus `AssistantWelcome`): kirjelaatikko,
   muu UI piilossa, Skip-nappi. Max seisoo spawnin luona ja kamera vaihtaa kuvaa joka rivillä:
   - "Welcome, {name}! I'm Sergeant Max – your uncle's old partner." (vilkuttaa, olan yli)
   - setä valitsi sinut rakentamaan paikan kuntoon (osoittaa toimistoa, kamera ylhäältä)
   - mitä valvoja tekee: autot pysäköivät väärin, me sakotamme, sakko = rahaa + XP (lähikuva)
   - "See that car?" – kamera kääntyy ensimmäiseen autoon, joka hohtaa keltaisena, Max osoittaa
   Sen jälkeen pelaaja katsoo autoa päin, kamera liukuu pelaajan taakse ja Max kävelee oven viereen.
3. **Ensimmäinen sakko** (oppaan askeleet Inspect + Decide): auton lähellä Max sanoo radiossa
   "Hold E", tarkastusnäkymässä ruudun yläreunassa "etsi punainen vihje – valitse sama kuvake".
   Rahaa, ääni ja rarity-paljastus, sitten Max: "Ka-ching! Your first ticket!"
4. **Ensimmäinen korjaus**: oven vieressä on työkalupakki ja tikkaat, E pohjassa →
   $50 (`Config.Intro.RepairCost`) → uusi yrityskyltti ilmestyy heti, kipinät, ääni ja
   "OPEN FOR BUSINESS!" (oppaan askel Repair, `RepairController`).
5. **Ensimmäinen työpäivä** (12/2026, opas v5, askellista `Shared/Onboarding.STEPS`): opas
   vuorottelee kadun ja toimiston välillä, jotta pelaajalla on aina yksi pieni tavoite ja palkinnot
   jakautuvat noin 15 minuutille (ennen taso 8 ja kaikki askeleet 3,5 minuutissa):
   Inspect → Decide → Repair → **Patrol** (kirjoita 3 sakkoa kadulla, kortissa 1/3; 3. sakolla
   kuljettaja juoksee aina takaisin = käsikirjoitettu ensimmäinen juoksija) → Desk → Hire →
   **Fixup** (ensimmäinen toimistokorjaus työkalupakilla, $300: ensimmäinen asia, johon säästetään)
   → Property → Upgrade → Level5 → PatrolCar ($1 500, HUDin säästöpalkki) → Level10.
   Kuljettajat (juoksija/tekosyy) ovat käytössä Patrol-askeleesta alkaen (`Config.Drivers.MinGuideStep`).
   Oikean vastauksen punainen reunus vain 5 ensimmäisessä sakossa (`GameSettings.AnswerHintTickets`),
   sen jälkeen punainen vihje kertoo vian ja pelaaja valitsee itse.
6. **Sedän toimiston korjaukset** (`Config.Intro.Fixups`, `GameSettings.FixupCosts`): työkalupakki
   jää oven viereen kyltin jälkeen ja tarjoaa seuraavan korjauksen: romut ($300, taso 1), laudoitetut
   ikkunat ja lava ($600, taso 3), halkeamat ja tahrat ($1 000, taso 5), seinien ja ikkunoiden pesu
   ($1 600, taso 7, sen jälkeen talo on "maalaamaton"). Jokainen korjaus poistaa palansa rähjäisyydestä
   heti (kipinät + banneri), ja HUDin NextGoal-palkki näyttää seuraavan hinnan. Taso 10 korjaa loput.
   Tallennus `data.HQ.Fixups` (reconcile täyttää vanhoille).
7. **Loput oppaan askeleet** (Desk, Hire, Property, Upgrade, Level5, PatrolCar, Level10): aina
   kun askel vaihtuu, Max kehuu edellisestä ja kertoo seuraavan radiossa (paneeli alhaalla,
   etenee itsestään lukuajan jälkeen, ohut palkki näyttää ajan; odottaa piilossa kun jokin
   ikkuna on auki). Kun askel tehdään ostamalla ikkunassa (Property-tabletti, Upgrades, Cars),
   ikkuna sulkeutuu itsestään heti oston jälkeen (`TutorialController` CLOSE_AFTER), jotta
   pelaaja pääsee suoraan takaisin kaupunkiin.
8. **Maxin hyvästit tasolla 10** (opas valmis): Max kutsuu radiossa "Level 10! Come and see me
   at the HQ" ja odottaa oven vieressä, pään yllä iso pomppiva keltainen "!" joka näkyy koko
   kaupunkiin. E Maxin luona → viimeinen kohtaus (kirjelaatikko, muu UI piilossa, hahmo
   paikallaan): tuuletus + konfetti + hyppy ("olet nyt ammattilainen"), kamera lähimpään
   autoon ("hienompi auto = isompi XP ja raha"), toimistoon ("rakenna lisää pöytiä ja
   valvojia"), "avaa uusia kaupunginosia", vilkutus "Have fun – now get to work!". Sitten Max
   kävelee pois ja häipyy, eikä ole enää päämajalla (`data.Tutorial.Graduated`,
   `AssistantGraduate`-remote). Oppaan Skip lähettää Maxin pois samalla. Tekstit
   `assistant.grad.*` (`*_locale_graduation`, 8 kieltä). Studio-testikoukku: Player-attribuutti
   `DevGuideStep` = n (13 = opas valmis, Max odottaa hyvästejä).

Max tallentaa vain hyvästit (`Tutorial.Graduated`, reconcile täyttää vanhoille); oppaan
askeleet ja niiden tallennus ovat edelleen `TutorialService`n (v5; v4-tallennukset siirretään samaan askeleeseen, Patrol ja Fixup ohitetaan), joten vanhat tallennukset ja oppaan Skip toimivat kuten ennen. Palaava pelaaja oppaan
kesken: "Welcome back" + nykyinen askel radiossa (ei kohtausta). Maxin luona **E = Talk**:
kertoo nykyisen askeleen uudelleen, oppaan jälkeen vinkkejä (6 kpl). Päivittäinen palkinto
ja Starter Pack odottavat, kun Max puhuu (UiBus `AssistantTalking`, `PopupGate`).
Tekstit: `assistant.*` (`locales/*_locale_assistant`, 8 kieltä).

Rikkinäinen kyltti ei ole oma tallennuskenttä: se roikkuu niin kauan kuin opas on askelissa
1–3 (`Shared/Onboarding`). Muu rähjäisyys (romut, laudat, lika) kuuluu tasoihin 1–9 (ks. Toimisto),
ellei pelaaja ole korjannut sitä jo työkalupakilla (kohta 6).
Kyltti näkyy rikkinäisenä vain pelaajalle itselleen; tasojen mukainen kunto näkyy kaikille.

## Ydinsilmukka (30 sekuntia)

1. Näe laittomasti pysäköity auto (merkki + nimi, esim. "Blocking a hydrant")
2. Juokse sen luo, pidä **E** pohjassa → sakko
3. Saat rahaa, auto katoaa, uusi ilmestyy
4. Osta päivitys → liiku/ansaitse nopeammin → toista

## Kuljettajat palaavat autolle (DriverService / DriverController)

Sakottaminen on välillä pieni kohtaus eikä vain napin painallus. **Ei oppaan ensimmäisissä
autoissa**: käytössä oppaan Patrol-askeleesta alkaen (`Config.Drivers.MinGuideStep` = "Patrol"),
ja Patrol-askeleen 3. sakolla juoksija tulee aina (`Config.Intro.PatrolRunnerAt`). Säädöt `Config.Drivers`.

- **Juoksija** (taso 2+, 12 % tarkastuksista): kuljettaja juoksee takaisin autolle huutaen, ja
  ruudun yläreunassa on pieni punainen laskuri (9 s). Päätös ajoissa → "Caught in the act!",
  sakko +50 % ja +15 XP, kuljettaja mököttää ja lähtee. Liian hidas → kuljettaja hyppää autoon
  ja auto ajaa pois, ei rahaa.
- **Tekosyy** (taso 3+, 15 % oikeista sakoista): sakon jälkeen kuljettaja kävelee pelaajan
  luo, ja puhekupla hänen päänsä yläpuolella kertoo tarinan sekä yhden asian, jonka pelaaja
  huomaa (🔎). Napit **Hylkää** (1, sakko pois) / **Anna sakko** (2). Huomattu asia kertoo,
  onko tarina totta: valhe punaisesta vihjeestä ("Maksoin automaatilla!" – Maksu: ei maksua)
  tai hätätapaus (lääkäri, eläinlääkäri, vauva, tulipalo), jonka fakta joko tukee tarinaa tai
  paljastaa sen. Sakko on jo maksettu; tulos muuttaa sitä:
  valhe + Anna sakko = **Busted** +50 % +20 XP · valhe + Hylkää = **Fooled** −100 % ·
  tosi + Hylkää = **Thanks** +60 % +30 XP · tosi + Anna sakko = **Complaint** −50 %.
  Ei vastausta 14 s:ssa = sakko pysyy. Kuljettaja reagoi kuplassa, "+$"/"−$" nousee hänen
  päänsä yltä ja lyhyt ilmoitus kertoo syyn. Ensimmäisen jälkeen Sgt. Max neuvoo tempun.
- Studio-testaus: pelaajan attribuutti `DevDriver` = `"Runner"` / `"Excuse"` pakottaa tapahtuman
  (vain Studiossa, ei oppaan aikana, tekosyyhyn 45 s vastausaika).

## Elämää kaupungissa (LifeController, Client/Traffic, vain pelaajan omalla koneella)

- **Liikenne** (`TrafficCars`): autot ajavat kaduilla omalla kaistallaan (oikeanpuoleinen liikenne),
  kaartavat risteyksissä ja valitsevat risteyksessä satunnaisen kadun. Ne hidastavat toisen auton
  perässä ja pysähtyvät pelaajan ja partioauton eteen. Pelaajan lähellä on 8 autoa (puhelimella 4),
  kaukaiset poistetaan ja uudet syntyvät näkymättömiin. Tieverkko on leivottu
  (`Shared/RoadGraph`, `tools/bake-roads.luau`; leivo uudelleen, jos kadut muuttuvat). Kartan vanha
  Studio-skripti TrafficClient on pois käytöstä (Enabled = false).
- **Jalankulkijat**: kartan oma Studio-skripti PedestriansClient (30 kevyttä kävelijää, ennen 90).
- **Suorituskyky**: jokainen parkkiauto piirretään jokaisella pelaajalla (kartta näyttää ne kaikki),
  joten niitä on 24 + 10 pelaajaa kohden, enintään 90. 6 pelaajalla autoja on 84, ja jokaisen
  lähellä on aina vähintään 6 autoa. Kilvet, kiekot ja luvat (SurfaceGui) piirretään vain 45 studin
  päähän ja 60 px/studi tarkkuudella. Tapahtumien autokerroin on 1,15–1,25 (ennen 1,4–1,6).
  Liikenteen autoilla ei ole varjoja, ja enintään 4 autoa ajaa parkkiin näkyvästi kerrallaan.
- **Autot ajavat parkkiin** (`Arrivals`): uusi sakotettava auto ajaa ensin kadun kaistaa pitkin
  ruutuunsa noin 5 sekunnissa (`GameSettings.ParkArriveSeconds` = 6). Palvelin pitää napin pois päältä
  siihen asti (`ArriveUntil`), eikä autoa voi skannata tai tarkastaa sitä ennen. Yli 260 studin päässä
  oleva pelaaja näkee auton jo valmiiksi parkissa.
- **Autot riittävät kaikille**: kun katto (90) on täynnä ja jonkun lähellä (150 studia) on alle 8
  autoa, kauimmainen koskematon auto (yli 300 studia kaikista, 30 s ilman kosketusta) väistyy uuden
  tieltä. Muuten ympäri ajavat pelaajat jättäisivät täydet kadut taakseen ja seuraava katu olisi tyhjä.
- **Autot lähtevät** (`Departures`): karkaajan auto ja hinausauto liikkuvat jokaisen pelaajan
  omalla koneella palvelimen kellon mukaan (palvelin vain asettaa ajat ja poistaa lopuksi), joten
  verkossa ei kulje mitään joka frame. Ajat: `Config.Drivers.DriveOff` ja `Config.Extras.Tow`.
- **Tapahtumat** (`EventService`): uusi tapahtuma 6 minuutin välein (ensimmäinen 2 min jälkeen), 3 min
  kerrallaan. Tyypit: Market day (taso 3), Street festival (7), Rush hour (12), Football match (20)
  ja Arena concert (30). Tapahtuma valitsee alueen, jonka joku pelaajista on avannut. Jokaisella
  tapahtumalla on keskipiste (`CityEventCenter`): vilkas katu, ei koskaan HQ-alueella tai 60 studia
  lähempänä sitä. Sen ympärille pysäköi 75 % tapahtuman uusista autoista, liikenne ajaa sinne
  useammin ja paikalle tulee 3 ylimääräistä autoa. Paikalla
  näkyy sykkivä valopylväs, rengas ja ikoni nimen kanssa koko kaupunkiin (`EventController`).

## Pidemmän aikavälin silmukka (tycoon-osuus)

- **Warden HQ** – pelaajan oma tontti, jonne ostetaan rakennuksia napeilla (perinteinen tycoon-tyyli):
  sakkokone, kahvila (buffit), autojen hinausasema, valvomo
- **Passiivinen tulo**: valvontakamerat ja palkatut apulaisvalvojat (NPC) sakottavat automaattisesti.
  Alkuboosti: henkilöstö kirjoittaa tasolla 1 1,8x sakkoja, ja boosti hiipuu tasaisesti x1:een
  tasolle 15 mennessä (`Config.Company.EarlyBoost`/`EarlyBoostUntil`). Tason 1 palkka on 6 $/h
  (ennen 8 $).
- **Offline-tulot**: kun pelaaja on poissa, palkatut valvojat tekevät töitä 30 %:lla tavallisesta
  nettotulosta (−70 %) enintään 4 h ajan. Night Shift Crew -passilla tulot ovat 100 % enintään
  8 h ajan (`Monetization.Offline`). Laskenta: `CompanyService.payOffline` laskee odotetun
  nettotulon oikeista työntekijöistä (alue, taso, ajoneuvo, maine, alkuboosti, 2x Money),
  ja `MonetizationService` laskee poissaoloajan tiedosta `data.LastSeen`. Liittyessä näkyy
  kortti "While you were away" (`OfflineController`), jossa summa laskee ylöspäin ja Collect.
  Ilman passia kortti mainitsee passin. Studio-koukku: Player-attribuutti `DevOfflineHours` = n.
- **Kaupunginosat** avautuvat rahalla/tasolla: Downtown → Satama → Ostoskeskus → Stadion
- **Ylennys (rebirth)**: Rookie → Officer → Sergeant → Chief (`Config.Rebirth`, RebirthService).
  Vaatii tason 50 ja rahaa: Officer $250 000, Sergeant $750 000, Chief $2 000 000 (summa menee
  ylennyksessä). Nollaa rahan, tason/XP:n, gear-päivitykset ja yrityksen (vain City Center auki,
  ei työntekijöitä/ajoneuvoja; nimi, logo ja asetukset jäävät). Toimisto, kosmetiikka ja partioautot,
  Robux-ostot, saavutukset, parkour ja koodit jäävät. Pysyvä rahakerroin x1,5 / x2 / x3 kaikkeen
  sakko- ja työntekijätuloon, passien ja boostien päälle. Chief on viimeinen arvo.

## Sedän salaisuudet (milestonet toimistolla)

Mysteeri, joka näkyy ensimmäisestä minuutista ja tuo pelaajan takaisin toimistolle tasoilla 10, 15 ja 25
(`Shared/Secrets`, `Config.Secrets`, `GameSettings.SecretLevels/SecretMoney/SecretDigs`,
palvelin `SecretService` + remote `OpenSecret`, client `SecretController`). Jokainen vaatii edellisen.

1. **Vanha kassakaappi** etuoven oikealla puolella, alusta asti: ruosteinen, ketju ja munalukko,
   kyltti "🔒 LEVEL 10". E lukee lapun ("vain tason 10 valvojalle, sinä: taso n").
   Tasolla 10: sykkivä kultainen ääriviiva + ilmoitus, ovi aukeaa, kolikoita lentää: $2 500, 2x raha 10 min, sedän kartta.
2. **Sedän rasti** etupihan nurmikon kulmassa kadun vieressä (`HQCatalog.SecretZone`, sinne ei voi
   rakentaa). Ei näy ennen kuin kassakaappi on auki JA taso 15 saavutettu; silloin se ilmestyy kerralla
   (ilmoitus + kultainen ääriviiva): multalaikku, punainen X, multakasa ja lapio. Kaivetaan 4 E-painalluksella. Arkku nousee maasta:
   $7 500, nimikyltti TREASURE HUNTER ja kultainen avain.
3. **Sedän holvi** 2. kerroksen etukulmassa atriumin oikealla puolella, ovi portaille päin
   (`HQCatalog.VaultKeep`: sinne ei voi rakentaa), näkyy kun toimistolla on 2. kerros (taso 20). Ilman avainta "🔑 NEEDS A KEY". Tasolla 25:
   $25 000, 2x raha 20 min ja aura Uncle's Gold. Viimeinen lappu vihjaa jatkosta.

Avattu salaisuus häivytetään show'n jälkeen eikä palaa (`data.Secrets` muistaa sen myös ylennyksen
jälkeen). Näkyy vain omalla tontilla, ja kyltit vain kun pelaaja on omalla tontillaan (`HQLabels`).
HQExterior pitää kassakaapin ja rastin kohdat vapaina koristeista. Esineet ovat Gearissa `Exclusive = "Secret"`.
Tasoilla 5–9 tavoitepalkki laskee kassakaappiin ("Uncle's safe opens at level 10", `SafeCountdownGoal`).

## Pelituntuma: combo, kolikot ja virstanpylväät

- **Combo**: oikeat ratkaisut putkeen (sakko oikeasta syystä tai laillisen auton päästäminen) maksavat
  +5 % per askel, enintään +30 % (`GameSettings.ComboBonusPerStep/ComboMaxSteps`, palvelin laskee
  ViolationServicessä). Väärä ratkaisu tai karannut kuski nollaa.
- **Kolikot**: tuloskortin palkkio laskee nollasta ylös ja kolikot lentävät rahamittariin (`TicketCoinBurst`).
- **Virstanpylväät**: 25, 75, 150, 300 ja 600 sakkoa yhteensä maksavat yllätysbonuksen ja näyttävät seuraavan
  (`TicketMilestones/MilestoneMoney`, `MilestoneService`). Vanha tallennus, joka on jo ohi jostain, ei saa jälkikäteen.
- **Intro** (`LongIntro`): ensin katutaso toimiston edessä, liikenne ajaa ja auto parkkeeraa ruutuunsa ("This city has a parking problem."), sitten sedän talo kuten ennen. Kuvattu elokuvamaisesti:
  seurantakuva auton perässä, flash-leikkaukset jalkakäytävälle ja rekkarin lähikuvaan, whip pan taloon,
  käsivarakamera, värimäärittely ja syväterävyys (poistuvat intron lopussa).

## Sakkotyypit (nyt Config.luau:ssa)

| Tyyppi | Palkkio | Yleisyys |
| --- | --- | --- |
| Expired meter | $40 | yleinen |
| No parking zone | $60 | melko yleinen |
| Double parked | $90 | harvinaisempi |
| Blocking a hydrant | $135 | harvinainen |
| Disabled bay | $225 | erittäin harvinainen |

(Kaikki pohjapalkkiot nostettiin 1,5-kertaisiksi marraskuussa 2026; täysi lista Config.luau:ssa.)

## Autojen harvinaisuus (Shared/Rarity.luau)

Isot "1 in N" -luvut tuntuvat paremmilta (dopamiini), joten jo Rare on 1/100 (2.12.2026). "1 in
N" = tämä tai harvinaisempi: Common 1/4, Rare 1/100, Ultra Rare 1/500, Legendary 1/2 500, Exotic
1/10 000, Impossible 1/50 000, Mythic 1/250 000 … Infinity 1/1 000 000 000. Luvut näytetään
täysinä ("1 in 10,000"; yli 10M lyhyesti "1 in 25M"). Palkkiokertoimet: Common x1,8, Rare x4,
Legendary x12, Impossible x50, Mythic x100; keskimäärin auto maksaa ~1,25x Basicin (aiemmin ~1,4x).
Koko serverille ilmoitetaan Exotic ja harvinaisemmat. Rarity paljastetaan vain oikean päätöksen
jälkeen.

## Toimisto (HQ Park, 6 tonttia)

- Rakennus täyttää suurimman osan tontista (56 x 64 → 80 x 72) ja kasvaa ylöspäin hitaasti
  (12/2026, ennen tasolla 8 oli jo lasitorni): **1 kerros tasoon 20 asti, 2. kerros tasolla 20,
  3. kerros tasolla 30, kattoterassi tasolla 40**. Jokainen kerros sisustettava.
- **Kunto** (`HQCatalog.conditionFor`): tasot 1–9 sedän **rähjäinen talo** (likaiset seinät,
  ruskeat ikkunat, vanhat pienet ikkunat julkisivutyylistä riippumatta, laudoitetut ikkunat,
  rikkinäinen ikkuna, graffitit, köynnös kulmassa, ylitäysi roskalava, katosta roikkuva levy,
  ruosteraidat, halkeamat, roikkuva räystäskouru, vesiläikät katossa ja lätäkkö, hämähäkinseitit,
  romut ovella, paljaat hehkulamput). Tasot 10–14 **korjattu mutta maalaamaton** (pohjamaali,
  raidalliset ikkunat, maalarin tikkaat/purkit/suojapeite oven vieressä, valitun värin
  koeläiskät, teippiristit ikkunoissa, loisteputket tasoon 13). Tasosta 15 maalattu ja puhdas:
  valitut seinät ja julkisivu näkyvät (siksi Brick/Blue-seinät ja Midnight/Neon-julkisivu
  aukeavat vasta 15/16).
- **Atrium** (tasosta 20): oven takana iso avoin aula (36 x 32 nastaa) läpi kaikkien kerrosten,
  yläkerrokset ovat gallerioita sen ympärillä, kattoikkuna ylhäällä ja
  isot riippuvalot. Avoimet portaat (leijuvat askelmat, lasikaiteet) atriumin vasemmalla
  laidalla, päällekkäin: jokainen lento nousee kerroksen etugallerialta seuraavaan kerrokseen.
  Ylemmissä kerroksissa aukon ja käytävän (`HQCatalog.AtriumKeep`) päälle ei rakenneta,
  pohjakerroksessa portaiden kohdalle (`StairZone`) vasta kun portaat ovat olemassa. Vanha
  suljettu U-porraskuilu poistettiin (ahdas). Kun kerrosmäärä muuttuu (taso 20/30, ylennys),
  `HQService` siirtää tielle jääneet esineet vapaaseen paikkaan tai hyvittää ne.
- **Rakennus kehittyy tasoittain** (HQCatalog.Tower, piirto HQRendererCore): siivous (10), uudet
  valot (13), remontti (15), teräsrunko (17), atrium (20), valkoiset kerroslaatat (22),
  lasiparvekkeet (25), LED-pylväät (28), kattoterassi + lasikoppi portaille (40), valaistu pergola
  (42), neonviiva (44), kattopuutarha (46), lounge + baari (48), kattoallas (50). Näkyy
  Upgrades-valikossa ja tasonnousun listassa. Pergolan jälkeen katon koristeet (HQExterior) ovat
  pergolan päällä.
- Rakennuksen edessä on kivetty etupiha (tason koristeet), kadun vieressä pieni **piha**
  (HQCatalog.Yard, 18 nastaa syvä), johon pelaaja rakentaa pihaesineitä (suihkulähde, puut,
  penkit, nimikyltti …). Keskipolku ovelle pysyy vapaana.
- **Sivuovi** +X-seinässä vie suoraan parkkipaikan 8 garage bay -ruutuun.
- **Office vs. Field -työntekijät** (6.12.2026): Field kirjoittaa 1,3x sakkoja (`FieldOutput`) ja saa
  autot ensin (+20…45 %). Office saa toimiston koneet: kahvikone, Control Room, Dispatch Console,
  Vending Machine ja Kitchenette nostavat vain Office-työntekijöiden tehoa (stat `OfficeOutput`,
  täysin kalustettuna noin x1,59). EV Charger ja rakennuspäivitykset (`EmployeeOutput`) koskevat
  kaikkia. Piirien kapasiteetti 4/4/4/5/5 = 22 = suurin henkilöstö (12 + 10); piirittömät
  työntekijät sijoitetaan automaattisesti, kun piiri avataan tai peli latautuu.
- **"+$"-pomput** työntekijöiden päällä näyttävät juuri sen työntekijän oman nettotulon
  (`CompanyService.summary` → `Staff[].Rate`, $/s palkan jälkeen, boostit mukana). HUD:n
  "$/min" ja rahapakettien hinta tulevat `CompanyService.incomePerMinute`ista (sama kaava kuin
  palkkatikki, ilman väliaikaisia boosteja).
- Tyylit: seinät, lattia, katto, julkisivu, pihan pohja ja brändiväri.
- Rakennustila: välilehdet (Työ, Koneet, Huonekalut, Koristeet, Piha, Tyyli), 3D-esikatselut,
  kerrosvalitsin, zoom ja WASD. Matot ja nurmet ovat "Flat": huonekalut voivat olla päällä.
- Vanha HQ-kortteli (1260, -1450) on nyt **Food Truck Plaza**.

Ideoita lisää: ylinopeus (tutkapistooli), rikkinäinen valo, VIP-auto (iso palkkio, kuljettaja
kiihtyy pois jos et ehdi), "rush hour" -tapahtuma (kaksinkertaisesti autoja).

## Partioauto (ajettava)

- Oma auto kutsutaan puhelimesta/napista (GearService). Kori rakennetaan osista
  (`Server/CarBuilder`): tavallinen partioauto (valkoinen, sininen raita, "PARKING WARDEN"),
  superautot matalalla Sport-korilla. Varustetaso (Kit 1–5) tuo kattokyltin, majakat,
  puskurin, raidat ja alavalot; maalit, vanteet ja hehkut ovat kosmetiikkaa.
- 4 paikkaa: omistaja ajaa (F), muut nousevat kyytiin (G). Ulos F:llä tai hypyllä, oven viereen.
- GTA-tyylinen arcade-ajo: hyvä pito, nopeuden mukaan kapeneva ohjaus, käsijarrulla
  (välilyönti) saa perän luistamaan. Huippunopeus ja kiihtyvyys tulevat auton tasosta
  (Gear.Cars MaxSpeed / Torque), muut säädöt `Config.Vehicle`issa.
- Myöhemmin: superautoille omat 3D-mallit samaan rigiin (kori + 4 pyörää + ratti), omilla
  nimillä (ei oikeita merkkejä eikä toisen pelin autolistaa).

## Päivitykset (nyt koodissa)

| Päivitys | Vaikutus | Max-taso |
| --- | --- | --- |
| Comfy Sneakers | +2 kävelynopeus / taso | 10 |
| Better Pen | +10 % raha / sakko / taso | 20 |

Lisää: sakkoblokki (nopeampi sakotus), laajempi kantama, polkupyörä/skootteri, sarvi, apulaiset.

## Monetisointi (Kauppa-ikkuna, `Shared/Monetization.luau`)

Yksi pitkä vieritys, välilehdet hyppäävät osioon. Kaikki hinnat ja id:t ovat `Monetization.luau`:ssa;
kun id on 0, Studio antaa tuotteen ilmaiseksi testiin.

- **Suositut paketit**: Pro Pack (2 h tuloja + 1 h 2x raha), Ultra Pack (6 h tuloja + 3 h 2x raha +
  eksklusiivinen Ultra GT), Promotion Pack (1 h tuloja + 2 h 2x raha + 2 tasoa)
- **Game passit**: 2x Money Forever (myös henkilöstön sakot ja offline-tulot), VIP (VIP Viper GT,
  +20 % tulot, +25 % onni, kultainen VIP-chattitagi), 2x Walk Speed, Lucky Warden (harvinaiset autot
  ~2x useammin), Chief's Office (4 pikatehtävää, ohitus 30 s välein), Night Shift Crew (offline 100 %
  8 h), Style Studio Pro (kosmetiikka)
- **Boostit** (peliajassa): 2x raha 5 min – 1 päivä, 2x juoksu, 2x henkilöstö, 2x XP, Patrol- ja
  Tycoon-boostipaketit
- **Koko serverille**: Payday (2x raha kaikille), Money Rain (tuloja kaikille)
- **"Älä mene vielä!" -tarjous** (`StayOfferController`, `MonetizationService`, `StayOffer`-remote):
  kun pelaaja avaa Roblox-valikon (Esc, josta myös poistutaan), aukeaa iso tarjouskortti:
  ILMAINEN 2x rahaboosti 15 min, ja sen arvo näytetään pelaajan omista tuloista ("Worth $1.8K"
  = tulot/min x 15). Kortissa on 30 s laskuri, sykkivä Claim-nappi ja pieni "No thanks".
  Tarjous tulee kerran UTC-päivässä (`data.StayOfferDay`) ja vasta 3 min pelin jälkeen (Studiossa
  10 s), eikä intron aikana. "No thanks" piilottaa sen 5 minuutiksi. Peli ei voi estää
  Leave-nappia: kortti avautuu valikon taakse ja on heti näkyvissä, kun valikko suljetaan.
  Säädöt `GameSettings.StayOffer*`, tekstit `*_locale_stay` (8 kieltä)
- **Oikotiet**: legendaarinen auto, +1 / +4 tasoa
- **Rahapaketit**: 30 min – 12 h tuloja (summa kasvaa tason ja henkilöstön mukana) + ilmainen 30 s
  tuloja 15 min välein
- Ei pay-to-win -fiilistä: ostettava asia nopeuttaa, ei estä pelaamasta ilmaiseksi

## Tekninen suunta

- Palvelin päättää kaiken (raha, sakot, päivitykset); client vain näyttää ja pyytää
- Huijaamiseen varaudutaan jokaisessa ominaisuudessa alusta asti: clientin arvoihin ei luoteta
  (`Guard`), etäisyydet katsotaan palvelimella (`MovementGuard` palauttaa liian nopeasti liikkuvan
  hahmon ja estää sen toiminnot hetkeksi), pelipassit tarkistetaan Robloxilta. Säännöt: CLAUDE.md
- Kartta tehdään Studiossa paloina (`map/*.rbxm`); autopaikat merkitään tagilla `ViolationSpot`
- Kaikki balansointiluvut `src/shared/Config.luau`:ssa
- HQ:n talli: paikka 1 on pelaajan oman partioauton koti, paikat 2-8 Garage Bayt yritysautoille
  (max 7). Ostettu yritysauto menee heti valvojalle ja näkyy pysäköitynä omassa paikassaan
- Osa `GameSettings`-nupeista säädettävissä livenä Creator Hub > Configs (`Shared/LiveConfig.luau`,
  `LiveConfigService`); GameSettings on aina oletus

## Päätettävää (täyttäkää yhdessä)

- [ ] Tycoon-tontti per pelaaja vai yhteinen kaupunki kaikille?
- [ ] Taidetyyli: lowpoly, cartoon, realistinen?
- [ ] Moninpeli-fiilis: yhteistyö (yhteinen tavoite) vai kilpailu (leaderboard)?
- [ ] Miten rankaisemme? (esim. jos sakotat väärin / auton omistaja huutaa)
- [ ] Pelin lopullinen nimi, ikoni ja kuvaus Robloxia varten
- [ ] Kohderyhmä-ikä (vaikuttaa sävyyn ja monetisointiin)
