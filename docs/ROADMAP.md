# Roadmap & tehtävälista

Merkitse tähän kuka tekee mitä (`@nimi`) ja ruksaa valmiit. Päivittäkää tätä aina kun
aloitatte tai lopetatte jotain – näin ette tee samaa työtä kahteen kertaan.

Jakoperiaate: **eri palvelut/kontrollerit/kartan osat = ei konflikteja.** Älkää muokatko
samaa tiedostoa yhtä aikaa.

_Päivitetty 11/2026 vastaamaan koodin todellista tilaa (Claude käytti git-historiaa ja
Services-kansion sisältöä, ei vain vanhoja ruksauksia)._

## Vaihe 0 – Pohja (valmis)

- [x] Rojo-projekti, kansiorakenne, gitignore, CLAUDE.md
- [x] DataService: lataus/tallennus, autosave, turvallinen virhetilanteissa
- [x] EconomyService + leaderstats + HUD
- [x] ViolationService: autot spawnaavat, E-prompt, palkkio, vanheneminen
- [x] UpgradeService (palvelinpuoli): Sneakers, Better Pen
- [x] **Testaa pohja Studiossa** – pelattu ja viety paljon pidemmälle (ks. git-historia); tämä ei
      ole enää "testaa pohja" vaan jatkuvaa playtestiä joka ominaisuuden kohdalla

## Toteutus SUUNNITELMA.md:n mukaan

- [x] Vaihe 0: projekti, varmuuskopiot, turvallinen Rojo
- [x] Vaihe 1: yhteinen runko, kello, tallennus v2
- [x] Vaihe 2: autot, rikkomukset, alueet
- [x] Vaihe 3: tasot, XP, kauppa
- [x] Vaihe 4: toimisto ja rakennustila (3 sisustettavaa kerrosta + piha + uusi rakennusvalikko, 11/2026)
- [x] Vaihe 5: ajettava auto ja vaatteet (GearService: oma partioauto + univormu, ks. alla)
- [ ] Vaihe 6: viimeistely ja tasapaino – jatkuva (ekonomiabalansseja tehty 11/2026), julkaisun
      viimeistely ks. "Vaihe 4 – Viimeistely & julkaisu" alla

## Vaihe 1 – Pelattava vertical slice (valmis)

- [x] Kartta: paljon isompi kuin alkuperäinen Downtown-suunnitelma (HQ Park -tontit, Midtown +
      Sky Runner -torni, Food Truck Plaza) – elää Studiossa, ei synkata
- [x] Autopaikat tagilla `ViolationSpot` kartassa
- [x] Päivityskauppa-UI (client): `StoreController.luau` + `Computer/Sections/Shop.luau`
- [x] Oikeat automallit, rarity-järjestelmä (harvinaiset/legendaariset autot GearServicessä)
- [x] Äänet: `Util/Sfx.luau`, `Controllers/AudioController.luau`
- [x] Tutoriaali: `TutorialService` – 9 askelta (inspect → desk → hire → property → upgrade →
      patrol car → level 5/10)
- [x] Kävelynopeuden ja palkkioiden balansointi – ks. "Tehty 11/2026" (sakot +50 %, daily/tehtävät
      x1,5, työntekijät +25 %)

## Vaihe 2 – Tycoon-osuus (valmis)

- [x] Päätös: oma tontti per pelaaja (`PlotService` – kuusi HQ Park -tonttia)
- [x] Rakennusten osto ja sijoittelu (`HQService.HQAction`: place/move/sell/autoPlace)
- [x] Passiivinen tulo + apulaisvalvojat: toteutettu NPC-työntekijöinä `CompanyService`ssä
      (palkatut työntekijät kirjoittavat sakkoja omalla alueellaan ja maksavat tuloa jokaisen
      yritystunnin välein) – ei kirjaimellisesti "valvontakamerat", mutta sama tarve täytetty
- [ ] Hinausasema / lisäbonukset – ei löytynyt koodista, ei vielä tehty. Samoin GAME_DESIGNin
      muut tycoon-rakennukset: kahvila (buffit) ja valvomo
- [x] Tallennus: `data.HQ` + `data.Company` DataServicessä, schema + reconcile

## Vaihe 3 – Eteneminen (valmis)

- [x] Uudet kaupunginosat, lukittu tasolla/rahalla (`AreaGateService`)
- [ ] **Ylennys (rebirth) -järjestelmä** – ei vielä tehty. Pelin isoin pelillinen aukko: kun
      taso 50 (`Config.Progression.MaxLevel`) ja kaikki 5 aluetta (viimeinen tasolla 40) ovat auki,
      pelaajalla ei ole pitkän aikavälin tavoitetta. Suunnitelma: Rookie → Officer → Sergeant →
      Chief, nollaa edistymisen ja antaa pysyvän kertoimen (GAME_DESIGN)
- [x] Uudet sakkotyypit, VIP-autot, rush hour -tapahtumat (`EventService` – kaupunkitapahtumat,
      enemmän autoja/isommat palkkiot, konsertti-VIP-autot)
- [x] Saavutukset, päivittäinen bonus (`TaskService`: daily/weekly/achievements + `DailyService`:
      kirjautumisstriikki)
- [x] Leaderboard (`LeaderboardService`, OrderedDataStore, top 10 + HQ Parkin podium)

## Vaihe 4 – Viimeistely & julkaisu

- [x] Session lock datan turvaksi – **jo tehty** `DataService`ssä: `UpdateAsync`-lock
      timeoutilla, retry/backoff, `pcall` jokaisen DataStore-kutsun ympärillä, autosave,
      `BindToClose` odottaa tallennukset loppuun. ProfileStorea ei tarvita erikseen.
- [ ] 🔴 **KRIITTINEN – Studion "Max Players" on nyt 60, pitää olla 6.** `PlotService.assign`
      antaa *jokaiselle* liittyjälle oman tontin heti liittyessä (myös niille jotka myöhemmin
      liittyvät partyyn), joten palvelimelle mahtuu `PlotLayout.Count` = **6 pelaajaa**, ei 24.
      Aiempi laskelma "6 × (1 + 3) = 24" oli väärä. Nyt 7. pelaaja potkitaan heti
      (`kick.serverFull`), ja Robloxin matchmaking täyttää palvelimet maksimiin → jatkuvia potkuja.
      Korjaus: Max Players = 6 (paikka-asetus, ei `src/`:ssä), tai lisää tontteja / älä anna
      partyn jäsenelle omaa tonttia.
- [ ] Mobiili- ja konsoli-UI-testaus
  - [ ] **Ohjaintuki puuttuu käytännössä kokonaan**: gamepad-viittauksia (`ButtonA/X`, DPad,
        `GuiService` selection) on koko clientissä 4. Valikot aukeavat H/B/G/C/P/T/V-näppäimillä,
        joita konsolilla ei ole
  - [ ] Mobiili oikealla laitteella: HUD:ssa on paljon (raha, taso, tehtäväpaneeli, minikartta,
        4 pyöreää + 6 neliönappia), `CompactTouch`-tila on olemassa mutta testaamatta laitteella
  - [ ] Puhelinkuvakkeen (P) teksti on "SETTINGS": `*_locale_upgrades`/`*_locale_more` ylikirjoittavat
        `side.Phone`-avaimen. Jos nappi avaa asetukset, kuvake harhaanjohtaa; jos puhelimen, teksti
        pitää korjata
- [ ] **Valaistus/renderöinti matalatehoisilla laitteilla** (mobiili, konsoli): testaa
      `Lighting.Technology` (Future vs ShadowMap/Voxel), `GlobalShadows`, sumu/Atmosphere ja
      post-efektit oikealla puhelimella ennen julkaisua. Valaistustila on usein isompi
      FPS-syöppö kuin skriptit. Asetukset elävät Studiossa (Lighting), eivät `src/`:ssä
- [x] StateService lähettää vain muuttuneet arvot: avain jonka arvo on sama kuin clientillä
      jo oleva pudotetaan (rahamuutos ja leaderboard-päivitys lähettivät ennen samoja
      `NextGoal`/`Income`/`HQView`/`Leaderboard`-arvoja turhaan). Muut remotet tarkistettu:
      täysiä snapshotteja ei lähetetä muualla (tietokone hakee omansa vain `Version`in muuttuessa)
- [x] DataStore-kirjoitukset: ~1,5/min per pelaaja, skaalautuu pelaajamäärän mukana. Muistutus
      tarkistaa luvut lisätty `PlotLayout.Count`-kohtaan, jos tonttimäärää nostetaan
- [ ] Suorituskyky (MicroProfiler), instanssimäärät. `FrameBudget` nimeää nyt 17 client-looppia
      (mitattu Studiossa 11/2026: yhteensä ~0,28 ms/frame, eli skriptit eivät ole ongelma).
      Puhelimella profiloimatta. Mitatut kohteet (28.11.2026):
  - [ ] **Kartta (Studio)**: 57 000 partia, joista 27 800 `CastShadow` päällä → varjot pois
        pienistä osista, kylteistä ja koristeista (iso GPU-säästö)
  - [ ] **Kyltit**: 1 711 SurfaceGuita / 3 724 TextLabelia (Signs-kansio yksin 1 004) → kyltit
        kuviksi (Decal) tai yhdistetyiksi, tekstiä vain lähellä
  - [ ] 551 valoa (536 SpotLightia, varjot jo pois) – karsi, NightLightsClient sytyttää vain
        160 studin säteellä mutta valo-objektit ovat silti olemassa
  - [ ] Siivous: 4 Sky-objektia Lightingissa (vain yksi näkyy), 2 Baseplatea (toinen 2048×2048
        korkeudella y=149) ja vanha SpawnLocation origossa
  - [ ] Mobiilin laatuasetus: SunRays, Bloom, ColorCorrection ja Atmosphere ovat kaikki päällä
  - [ ] `StreamingIntegrityMode = PauseOutsideLoadedArea` voi pysäyttää pelaajan hitaalla
        yhteydellä – harkitse `MinimumRadiusPause`
  - [ ] **Palvelin**: `ViolationService` vilkuttaa hätävilkkuja palvelimella 0,45 s välein →
        jokainen `Transparency`-muutos replikoituu kaikille. Vilkutus clientille
  - [ ] **Palvelin**: autojen määrä `BaseCount + PerPlayer × pelaajat` ilman ylärajaa – lisää
        katto (`Config.Violations`), jos pelaajamäärä tai tonttimäärä kasvaa
  - [ ] **Palvelin**: `EconomyService` päivittää `MoneyBoostSeconds`-attribuuttia joka sekunti
        (turhaa replikointia) – client voi laskea alas loppuhetkestä
- [ ] **Studio-only skriptit gittiin**: `Workspace.Map.Systems.ClientSystems` → `TrafficClient`
      (34 autoa), `PedestriansClient` (90 jalankulkijaa), `NightLightsClient` (+ `CityData`,
      `TrafficKit`) elävät vain Studiossa. Kopio `reference/`-kansioon kuten CityGen/MapBaker, ja
      `FrameBudget.wrap` niiden Heartbeat-looppeihin
- [ ] Game passit + developer productit – **koodi-infra valmis** (`MonetizationService`,
      `ProcessReceipt` on idempotentti ostohistorian avulla), **mutta kaikki `PassId`/`ProductId`
      `Monetization.luau`ssa ovat vielä placeholder-arvoa `0`** – oikeat Robux-ID:t puuttuvat,
      eikä yksikään oikea ostos toimi ennen niitä (tarkistettu: livepelissä ID 0 näyttää
      "tulossa pian", ilmaiseksi vain Studiossa – ei vuotoa)
- [ ] Ikoni, thumbnailit, kuvaus, ikäluokitus-kysely; GAME_DESIGNin "Päätettävää" (nimi,
      kohderyhmä-ikä, taidetyyli) vielä auki
- [ ] Suljettu playtest kavereilla → korjaukset → julkaisu
- [ ] Lokalisaatioaukko – **tarkistettu avainvertailulla 28.11.2026, pienempi kuin luultiin**:
      br/de/fr/id/ph/ru-kieliltä puuttuu vain samat 67 `admin.*`-avainta (admin-työkalu, jonka
      näkee vain admin). Pelaajalle näkyvät tekstit ovat kaikissa 8 kielessä (en 1 674 avainta)
- [ ] Pieni puolustussyvyys-lisäys: `HQAction`/`CompanyAction`/`PartyAction`/`GearCall`
      (RemoteFunction) -remoteihin ei ole erillistä debouncea – ei kriittinen koska
      RemoteFunction hidastaa spämmäystä itsessään, mutta kannattaa lisätä
- [x] Pikatesti: `PhoneTicket`/`PhoneClear`-tuplaklikkauksen kilpailutilanne – tarkistettu
      11/2026: ei aukkoa (serveri merkitsee `Ticketed`/`Cleared`/`Failed` ilman yieldiä
      tarkistuksen jälkeen, client vaatii kaksi napautusta). Samalla korjattu `QuickDecide`:
      sai oman rajoittimen eikä enää nollaa muiden puhelin-remotejen rajoittimia

## Kesken, ei vielä committoitu (paikallisia muutoksia työkansiossa)

Näitä ei ole viety gittiin, koska ne ovat kesken tai vaativat testiä – muistakaa pienet,
erilliset commitit (CLAUDE.md) kun viette näitä sisään, älkää yhtenä isona kokonaisuutena:

- [ ] Pet-järjestelmä (`Controllers/PetController.luau`, `Util/PetPreview.luau`,
      `Shared/PetModels.luau`) – clientin puoli, serveripuoli (`CosmeticService`) jo olemassa
- [ ] Parkour / Sky Runner -kiipeilyrata (`ParkourService`, `Controllers/ParkourController.luau`,
      `reference/.../SkyRunnerBuilder.luau`)
- [ ] Koodien lunastus + admin-työkalu (`CodeService`, `Controllers/AdminCodesController.luau`)
- [ ] Uudet lokalisaatiopaketit: `*_locale_extras.luau` (8 kieltä)
- [ ] Muokkauksia myös: `Shop.luau`, `HudController`, `StoreController`, `Main.client.luau`,
      `GameEvents.luau`, `AdminService`, `DataService`, `MonetizationService`, `TaskService`,
      `Config.luau`, `Gear.luau`, `Monetization.luau`, `Remotes.luau`

## Tehty 11/2026

- [x] Garage bay -ruudut parkkipaikan viivojen kohdalle, sivuovi autotallille
- [x] Ekonomia: sakot +50 %, daily/tehtävät x1,5, työntekijät +25 %
- [x] Rarity: harvinaisia autoja paljon useammin, palkkiot maltillisemmat
- [x] Rarity näkyy vain oikean päätöksen jälkeen
- [x] Intro vain ensimmäisellä kerralla
- [x] Ilmoituspalkin aikapalkki ei enää mene reunojen yli
- [x] Vanha HQ-kortteli -> Food Truck Plaza (Studio)
- [x] `Main.server.luau`: palveluiden käynnistys ja pelaajan setup suojattu `pcall`:illa – yksi
      rikkinäinen palvelu ei enää kaada koko käynnistysketjua eikä estä `PlayerAdded`-kytkentää
- [x] `PlotService`: jos vapaata tonttia ei löydy (Max Players asetettu väärin tai muu reunatapaus),
      pelaaja potkitaan siistillä, lokalisoidulla viestillä (`kick.serverFull`, lisätty kaikkiin
      8 kieleen) sen jäämisen sijaan ilman tonttia
- [ ] Testaa palaavan pelaajan intro-ohitus oikealla DataStorella (Studio käyttää väliaikaista dataa)
- [ ] MapBaker uudelleen, jotta puhelimen kartta näyttää Food Truck Plazan

## Suositeltu järjestys julkaisuun (katsaus 28.11.2026)

1. Max Players = 6 (kriittinen, ks. Vaihe 4)
2. Studio-only skriptit (`Map.Systems.ClientSystems`) `reference/`-kansioon
3. Oikeat Robux-ID:t `Monetization.luau`hun
4. Kartta kevyemmäksi mobiilille (varjot, kyltit, Sky/Baseplate-siivous) + puhelinprofilointi
5. Rebirth-järjestelmä (pitkän aikavälin tavoite)
6. Ohjaintuki
7. Keskeneräiset (pets, parkour, koodit) testiin ja pieninä committeina sisään
8. Suljettu playtest → julkaisu

## Idealoota

(Kirjoittakaa tähän vapaasti mitä tahansa ideoita, Claude voi siivota ne myöhemmin.)

-
