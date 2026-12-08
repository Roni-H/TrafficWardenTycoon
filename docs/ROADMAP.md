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
- [ ] **Uusi ajettava partioauto** (koodi tehty 28.11.2026; ajo testattu Studiossa ilman Rojoa
      erillisellä testikopiolla – kiihdytys 0→52 studia/s 1,75 s:ssa, jarru, peruutus, ohjaus,
      käsijarrudrift, F sisään/ulos, parkkiankkurointi, pyörät/ratti; GearServicen kutsu ja
      varustetasot vielä testaamatta oikeassa pelissä): `Server/CarBuilder` rakentaa auton osista (Sedan, superautoille matala
      Sport): pyöräaukot, pyörivät ja kääntyvät pyörät vanteineen, ratti joka kääntyy,
      sisustus, 4 istuinta. `VehicleService`: F = aja (vain omistaja), G = kyytiin (kuka
      tahansa), F/hyppy = ulos oven viereen, parkissa ankkuroitu, ajossa kuljettajan client
      omistaa fysiikan. `VehicleController`: raycast-jousitus, pito, kaasu/jarru/peruutus,
      käsijarru (välilyönti, drift), nopeusmittari, kaatuneen auton nosto, jarruvalot,
      moottoriääni; kosketus- ja ohjainnapit. Säädöt `Config.Vehicle`. Vanha
      `ServerStorage.DrivableCarTemplate` ja sen palvelinpuolen Drive-looppi eivät ole enää
      partioauton käytössä (kartan `DrivableCars`-autot käyttävät sitä yhä)
  - [x] Ajotuntuman ensimmäinen säätö: ohjauskulma huippunopeudessa 9° → 16° (kaarre oli liian
        leveä kortteleihin), istuimet alemmas ja katto ylemmäs (kuljettajan lakki tuli katosta
        läpi)
  - [x] Playtest oikeassa pelissä Rojon kanssa (29.11.2026): auton kutsu (`GearCall`) ja
        StarterRacer Kit 4 -varusteet (valopalkki, majakat, kattokyltti, puskuri, raidat), F
        sisään, nopeusmittari, kiihdytys 0→83 km/h (huippu 88), jarru/peruutus, F ulos oven
        viereen, parkkiankkurointi – kaikki toimivat, ei skriptivirheitä Outputissa
  - [ ] Testaamatta: matkustajat (G) toisella pelaajalla, maalit/vanteet/hehkut, Sport-kori
        (superautot), majakoiden vilkkuminen ajossa
  - [ ] Superautojen omat 3D-mallit myöhemmin (kori + 4 pyörää + ratti samaan rigiin)
- [ ] Vaihe 6: viimeistely ja tasapaino – jatkuva (ekonomiabalansseja tehty 11/2026), julkaisun
      viimeistely ks. "Vaihe 4 – Viimeistely & julkaisu" alla

## Vaihe 1 – Pelattava vertical slice (valmis)

- [x] Kartta: paljon isompi kuin alkuperäinen Downtown-suunnitelma (HQ Park -tontit, Midtown +
      Sky Runner -torni, Food Truck Plaza) – elää Studiossa, ei synkata
- [x] Autopaikat tagilla `ViolationSpot` kartassa
- [x] Päivityskauppa-UI (client): `StoreController.luau` + `Computer/Sections/Shop.luau`
- [x] Oikeat automallit, rarity-järjestelmä (harvinaiset/legendaariset autot GearServicessä)
- [x] Äänet: `Util/Sfx.luau`, `Controllers/AudioController.luau`
- [x] Tutoriaali: `TutorialService` – 10 askelta (inspect → decide → repair → desk → hire → property → upgrade →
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
- [x] **Ylennys (rebirth) -järjestelmä** – koodi tehty 28.11.2026 (`RebirthService`,
      `Shared/Rebirth`, `RebirthController`, `Config.Rebirth`, tekstit 8 kielellä
      `*_locale_rebirth`). Rookie → Officer ($250k, x1,5) → Sergeant ($750k, x2) → Chief ($2M, x3);
      vaatii tason 50 + rahan. Nollaa rahan, tason/XP:n, gear-päivitykset ja yrityksen (alueet,
      työntekijät, ajoneuvot); toimisto, kosmetiikka, Robux-ostot, saavutukset jäävät. Kerroin
      `EconomyService.moneyMultiplier`issa. Nappi 🎖️ TopBarissa tasolta 40. **Playtestattu
      29.11.2026**: `/maxlevel` + `/money` → 🎖️-nappi "!"-merkillä → ikkuna → kaksoispainallus →
      Officer, taso 1, $0, boosti säilyi, hahmo syntyi tontille, ikkuna näyttää seuraavan arvon
      vaatimukset. Rahakertoimen vaikutusta sakkoon ei mitattu. Huom: Richest-leaderboard laskee
      nykyistä rahaa, joten ylentynyt pelaaja putoaa sieltä (päätetty 28.11.2026: järjestys
      pysyy rahan mukaan)
- [x] **Leaderboardit näyttävät prestigen, tason ja rahan** (28.11.2026; playtestattu 29.11.:
      pelaajalista Rank/Level/Money/Tickets oikeassa järjestyksessä, 🏆-ikkuna "👮 Officer ·
      Level 1"; HQ Parkin taulua ja globaalia DataStorea ei Studiossa nähty):
      Roblox-pelaajalista = Rank, Level, Money (lajittelu), Tickets (`Priority`/`IsPrimary`);
      🏆-ikkuna, HQ Parkin Top 10 -taulu ja podium näyttävät arvon kuvakkeen/nimen ja tason.
      Globaali OrderedDataStore on nyt `RichestPlayers_v2`: pisteet = raha × 1000 + prestige ×
      100 + taso (raha max $9T), joten järjestys on yhä rahan mukaan. Vanhaa v1-taulua ei lueta:
      pelaaja palaa globaaliin listaan, kun hän pelaa seuraavan kerran (2 min välein kirjoitus)
- [x] Uudet sakkotyypit, VIP-autot, rush hour -tapahtumat (`EventService` – kaupunkitapahtumat,
      enemmän autoja/isommat palkkiot, konsertti-VIP-autot)
- [x] Saavutukset, päivittäinen bonus (`TaskService`: daily/weekly/achievements + `DailyService`:
      kirjautumisstriikki)
- [x] Leaderboard (`LeaderboardService`, OrderedDataStore, top 10 + HQ Parkin podium)

## Vaihe 4 – Viimeistely & julkaisu

- [x] Session lock datan turvaksi – **jo tehty** `DataService`ssä: `UpdateAsync`-lock
      timeoutilla, retry/backoff, `pcall` jokaisen DataStore-kutsun ympärillä, autosave,
      `BindToClose` odottaa tallennukset loppuun. ProfileStorea ei tarvita erikseen.
- [x] ✅ **Tarkistettu 2.12.2026: Creator Hub → Places → Access → Maximum Visitor Count = 6.**
      (Social Slots = Roblox optimized; ne varataan maksimin sisältä, eivät ylitä sitä.)
      ~~KRIITTINEN – Studion "Max Players" on nyt 60, pitää olla 6.~~ `PlotService.assign`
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
  - [x] Puhelinkuvakkeen (P) teksti on "SETTINGS" – **päätetty 28.11.2026: pidetään näin**
        (teksti SETTINGS + 📱-kuvake). Nappi avaa puhelimen, jossa Map/History/Shift/Settings;
        `*_locale_upgrades`/`*_locale_more` ylikirjoittavat `side.Phone`-avaimen tarkoituksella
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
      (mitattu Studiossa 11/2026: yhteensä ~0,28 ms/frame, eli skriptit eivät ole ongelma) + 2
      kaupungin looppia (liikenne, jalankulkijat; 28.11.2026 kaikki yhteensä ~0,39 ms/frame).
      Puhelimella profiloimatta. Mitatut kohteet (28.11.2026):
  - [ ] **Kartta (Studio)**: 57 000 partia, joista 27 800 `CastShadow` päällä → varjot pois
        pienistä osista, kylteistä ja koristeista (iso GPU-säästö). Laskettu 28.11.2026: 7 811
        alle 6 studin osaa heittää varjon – **päätetty jättää toistaiseksi ennalleen**
  - [ ] **Kyltit**: 1 711 SurfaceGuita / 3 724 TextLabelia (Signs-kansio yksin 1 004) → kyltit
        kuviksi (Decal) tai yhdistetyiksi, tekstiä vain lähellä
  - [ ] 551 valoa (536 SpotLightia, varjot jo pois) – karsi, NightLightsClient sytyttää vain
        160 studin säteellä mutta valo-objektit ovat silti olemassa
  - [x] Sky-siivous (28.11.2026, Studio): näkyvä taivas on "Honey Sun Sky" (testattu kuvilla),
        3 muuta poistettu (oletustaivas + 2 identtistä kaksoiskappaletta)
  - [ ] 2 Baseplatea (origossa y=−8 ja kaupungin alla y=149) ja vanha SpawnLocation origossa –
        **päätetty jättää toistaiseksi** (y=149-levy ottaa kiinni kartalta pudonneita)
  - [x] Mobiilin laatuasetus (28.11.2026): `QualityController` sammuttaa puhelimella ja Robloxin
        grafiikkatasolla 1–4 SunRaysin, Bloomin ja DepthOfFieldin paikallisesti;
        ColorCorrection ja Atmosphere jäävät (halpoja, tekevät ilmeen). Logiikka testattu
        playtestissä; oikealla puhelimella testaamatta
  - [x] `StreamingIntegrityMode` → `MinimumRadiusPause` (28.11.2026, Studio): pelaaja pysähtyy
        vain, jos aivan lähiympäristö puuttuu, ei koko ladattavaa aluetta
  - [x] **Palvelin**: hätävilkut vilkkuvat nyt clientillä (28.11.2026). `ViolationService`
        tagaa valot ja hinausauton majakan (`HazardLight`) eikä koske niihin enää;
        `HazardLightController` vilkuttaa ne paikallisesti palvelimen kellon tahdissa, joten
        kaikki pelaajat näkevät saman rytmin eikä mitään replikoidu. Logiikka testattu
        playtestissä, `rojo build` ok; **koko peli testaamatta Rojo-synkan kanssa** (Rojo ei ollut
        yhteydessä)
  - [x] **Palvelin**: partioauton majakat vilkkuvat nyt clientillä (28.11.2026). `GearService`
        vilkutti niitä 0,35 s välein aina kun joku ajoi; nyt lamput tagataan `PatrolBeacon` ja
        `HazardLightController` vilkuttaa ne. Joutokäynti testattu, **ajossa vilkkuminen
        testaamatta**
  - [x] **Palvelin**: autojen määrälle katto `Config.Violations.MaxCount = 130` (28.11.2026),
        voimassa myös Rush/Concert-tapahtumissa. Nykyinen maksimi on (20 + 10 × 6) × 1,6 = 128,
        joten peli ei muutu 6 pelaajalla; muistutus myös `PlotLayout.Count`-kohdassa.
        `rojo build` ok, playtestaamatta (Rojo ei yhteydessä)
  - [x] **Palvelin**: rahaboosti lähetetään loppuhetkenä (28.11.2026). `EconomyService` asettaa
        `MoneyBoostEnds` (palvelimen kello) vain kun boosti alkaa, kasvaa, loppuu tai heittää
        yli 2 s; `TopBarController` ja `StoreController` laskevat alas itse. Palvelin laskee
        nyt todellisen kuluneen ajan (`task.wait(1)` ei ole tasan sekunti). Vanha
        `MoneyBoostSeconds`-attribuutti poistui. Playtestattu 29.11.2026: Starter Packin 4x-boosti
        laskee TopBarissa sekunti kerrallaan (59:43 → 51:29) ja säilyi rebirthin yli
- [x] **Studio-only skriptit gittiin** (28.11.2026): `Workspace.Map.Systems.ClientSystems` →
      `TrafficClient`, `PedestriansClient`, `NightLightsClient`, `CityData` ovat
      `reference/Workspace/Map/Systems/ClientSystems/`-kansiossa ja tarkistettu tavulleen samoiksi
      kuin Studiossa (`TrafficKit` on pelkkiä automalleja, ei skriptiä). Traffic- ja
      Pedestrians-loopit on kääritty `FrameBudget.wrap`iin (`AmbientTraffic`, `Pedestrians`);
      NightLights ei ole per-frame-looppi (1,5 s välein). Mitattu Studiossa: `AmbientTraffic`
      ~0,18 ms/frame = clientin raskain yksittäinen looppi, `Pedestrians` ~0,07 ms, kaikki
      yhteensä ~0,39 ms. **Huom:** muutos on tehty Studiossa → muista tallentaa/publishata paikka
- [x] **2.12.2026: luotu Creator Hubiin** 7 game passia + 28 developer productia (myynnissä,
      hinnat koodista, managed pricing pois, oletuskuvake) ja ID:t `Monetization.luau`ssa
      (`FreeCash` jää 0:ksi: ilmainen claim, ei tuote). Oikea osto livepelissä testaamatta
- [x] Kuvakkeet kaikille 35:lle ladattu Creator Hubiin (odottavat Robloxin moderointia).
      Lähde `assets-src/store-icons/*.png`, generaattori `node tools/store-icons.mjs [Id ...]`
      (emoji, teksti ja värit tiedoston ICONS-taulussa; vaatii Chromen)
- [x] ~~Game passit + developer productit~~ – **koodi-infra valmis** (`MonetizationService`,
      `ProcessReceipt` on idempotentti ostohistorian avulla), **mutta kaikki `PassId`/`ProductId`
      `Monetization.luau`ssa ovat vielä placeholder-arvoa `0`** – oikeat Robux-ID:t puuttuvat,
      eikä yksikään oikea ostos toimi ennen niitä (tarkistettu: livepelissä ID 0 näyttää
      "tulossa pian", ilmaiseksi vain Studiossa – ei vuotoa)
- [ ] Ikoni, thumbnailit, kuvaus, ikäluokitus-kysely; GAME_DESIGNin "Päätettävää" (nimi,
      kohderyhmä-ikä, taidetyyli) vielä auki
- [ ] Suljettu playtest kavereilla → korjaukset → julkaisu
- [x] Lokalisaatioaukko – **tarkistettu avainvertailulla 28.11.2026, ei aukkoa**:
      br/de/fr/id/ph/ru-kieliltä puuttuu vain samat 67 `admin.codes.*`-avainta, ja se on
      tarkoituksellista: `*_locale_extras`-tiedostojen otsake sanoo admin-koodityökalun olevan
      vain kehittäjille ja englanniksi (fi on mukana, koska kehittäjät ovat suomalaisia).
      Pelaajalle näkyvät tekstit ovat kaikissa 8 kielessä (en 1 674 avainta)
- [x] Puolustussyvyys: `HQAction`/`CompanyAction`/`PartyAction`/`GearCall` – **oli jo tehty**
      (tarkistettu 28.11.2026): jokaisella on oma per-pelaaja-rajoitin (HQ 0,08 s, Company
      0,15 s, Party 0,3 s, GearCall 3 s), joka palauttaa `reason.wait` ja siivotaan
      `PlayerRemoving`issa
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
- [x] MapBaker uudelleen (28.11.2026, Studio): `Shared.MapData` leivottu nykyisestä kartasta
      (897×811 solua, 62 kt); mini- ja iso kartta tarkistettu playtestissä.
      `reference/`-kopiota MapDatasta ei päivitetty

## Tehty 29.11.2026 (playtest-palaute) – koodi tehty, playtest Rojon kanssa vielä tekemättä

- [x] **Kartta (Studio)**: HQ Parkin kulmatontti oli aukealla. Uudet korttelit GridCityllä samalla
      tyylillä: `Districts.Block_10_1`, `Block_11_1` (puiston eteläpuolelle), `Block_12_2`,
      `Block_12_3` (itäpuolelle moottoritien väliin) ja kulmapuisto `Districts.HQGreen`
      (suihkulähde, penkit, puut). `Roads.HQParkEdge`: puiston itäkaista levennetty 14 → 31
      studiin, kadut x 1530 ja z -1850. 16 tieltä jäänyttä OutskirtTreetä siirretty
      `ServerStorage.RemovedOutskirtTrees`iin. OverlapTool: ei uusia päällekkäisyyksiä (1 postilaatikko
      x puu jäi, x 1507 z -2119). MapBaker leivottu uudelleen (65 kt), `reference/`-kopio päivitetty
- [x] **Guide pienemmäksi**: kortti 430 → 360 px, kutistuu yhdelle riville 9 s jälkeen (taso-odotukset
      Level5/Level10 jo 3 s jälkeen), klikkaus avaa/sulkee, piiloutuu ajon ajaksi (`TutorialController`)
- [x] **Tietokonepöytä siirrettäväksi**: rakennustilassa pöytää voi raahata ja kääntää (R) kuin
      esinettä, ei myydä. Tallentuu `data.HQ.Computer = { X, Z, R }` (vanhat tallennukset: oletuspaikka),
      `HQAction "moveComputer"`, `PlotService` siirtää Studion `CompanyOffice`-mallin. `HQLayout`:
      varattu alue seuraa pöytää. Pöytä palaa kotiin, jos se ei enää mahdu (ylennys pienentää toimiston)
- [x] **Aloitustoimisto isommaksi**: stage 1 30×36 → 38×40, stage 2 38×40 → 42×42 (koot vain kasvavat,
      vanhat esineet mahtuvat)
- [x] **Bugi: autosta pystyi inspectaamaan**: `ViolationService` hylkää inspectin/päätöksen istuessa
      autossa (`reason.in_vehicle`), `InspectController` piilottaa autojen promptit autossa istuessa
  - [x] Korjattu 29.11.: `VehicleController.onSeated` antoi `view = false` noustessa, joten
        `view ~= nil` oli tosi -> `InVehicle` jäi päälle ja kaikki inspect-promptit piiloon jalan.
        Sama virhe sitoi aiemmin myös F:n (CarExit) jalan kulkiessa. Testattu: promptit päällä, E avaa
        inspectin. Autossa piilotusta ei testattu uudelleen
- [x] **Minimappi suurenee ajaessa**: `VehicleController` → UiBus `Driving`/`InVehicle`;
      `MapController` kasvattaa kartan (2,1 × 1,6, rajattuna HUDiin ja nopeusmittariin) ja zoomaa ulos,
      palaa minimapiksi autosta noustessa
- [x] **Skeittilauta ja sähköpotkulauta**: `RideService` + `Server/RideBuilder` (osista tehdyt mallit,
      hitsattu jalkojen alle, HipHeight + Lift), `RideController` (liikemäärä, rullaus, jarrutus
      vetämällä taaksepäin, nopeudesta riippuva kääntö, seinään törmäys, R15-asennot kaikille
      clienteille), palkki ruudun alalaidassa, Z = päälle/pois. Skeitti tasolta 1 (34 st/s),
      potkulauta tasolta 4 (46 st/s); säädöt `Config.Ride`. Pois laudalta autoon istuessa, kuollessa
      ja Sky Runner -radalla. Tekstit 8 kielellä `*_locale_ride`
  - [x] Ohjaus kuin autossa (palaute 29.11.): W kaasu, S jarru/peruutus (`ReverseSpeed`), A/D
        kääntää lautaa, kamera kääntyy laudan mukana ja asettuu taakse (`Config.Ride.CameraFollow`).
        Syy alkuperäiseen huonoon ajoon: Studiossa ei ole enää `PlayerModule`a, joten
        `GetControls()` ei toiminut eikä lauta saanut syötettä. Nyt näppäimet luetaan suoraan ja
        kosketus/ohjain `Humanoid.MoveDirection`ista. Testattu Studiossa: 0 → 30 st/s, kääntö,
        rullaus, jarru, peruutus −6 st/s, kamera laudan takana, ei virheitä Outputissa
  - [x] Rakennustila ja intro pysäyttävät hahmon taas: uusi `Util/CharacterLock` (WalkSpeed/hyppy 0
        ja AutoRotate pois lukituksen ajan, palvelimen välissä lähettämä WalkSpeed ei pääse
        liikuttamaan) korvaa toimimattoman `PlayerModule:GetControls():Disable()`n
        `BuildController`issa ja `IntroController`issa (intro odotti puuttuvaa moduulia 5 s turhaan).
        Laudat seisovat lukituksen ajan. Testattu Studiossa: lukittuna W + välilyönti 0,00 studia,
        avauksen jälkeen kävely/hyppy palaavat. Itse rakennustilaa en avannut testissä
  - [x] Animaatiot (`Client/Ride/RideAnimator`, säädöt `Config.Ride.Anim`): skeitissä potku
        takajalalla + käsien heilunta, rullatessa tasapainoasento, kallistus kaarteisiin;
        potkulaudalla kädet tangolla, vartalo/pää/lauta kallistuvat ja kääntyvät kaarteeseen,
        hitaasta lähtiessä potku. Toimii myös muiden pelaajien hahmoille (luetaan liikkeestä).
        Hahmot käyttävät nyt `AnimationConstraint`-niveliä (Avatar Joint Upgrade), ei Motor6D:tä –
        siksi aiemmat staattiset asennot eivät näkyneet. Testattu Studiossa (skeitti)
  - [x] Skeittitemput: joka 3. hyppy laudalla on automaattisesti kickflip, heelflip tai 360
        shove-it (`Config.Ride.Tricks`). Oma client laskee hypyt ja näyttää tempun heti,
        `RideTrick`-remote -> `RideService` asettaa hahmolle attribuutin `RideTrick`, jolla muut
        clientit näyttävät saman. Testattu Studiossa: 3. ja 6. hyppy -> temppu (`ShoveIt:1`,
        `ShoveIt:2`), lauta pyörähti ilmassa, ei virheitä. Kickflipiä/heelflipiä ei osunut arvontaan
- [ ] Testaa playtestissä: laudat (asento R6-hahmolla ei ole tehty), tietokoneen siirto rakennustilassa,
      pienentyvä guide, iso minimappi ajossa, inspect autosta

## Tehty 30.11.2026 – koodi tehty, playtest Rojon kanssa vielä tekemättä

- [x] **Väärä vihje aina punaisena**: tarkastusnäkymän punainen vihje + punainen reunus oikeaan
      vastaukseen kaikilla tasoilla ja rarityillä (ennen vain alle tason 10)
- [x] **Latausruutu** (`src/first/LoadingScreen.client.luau`, ReplicatedFirst): pelin key art
      himmennettynä, nimi, ohut latausviiva, tila englanniksi; odottaa `ClientReady`-attribuuttia
- [x] **Uusi avaus: sedän toimisto** (ks. GAME_DESIGN "Avaus"): uusi `IntroController`,
      `RepairController`, `Shared/Onboarding`, rähjäinen toimisto `HQRendererCore`ssa, oppaaseen
      askel 3 Repair (`TutorialService` v4, vanhat v2/v3-tallennukset siirretään), `RepairSign`-remote,
      tekstit `*_locale_onboarding` (8 kieltä). Vanhan intron tekstit poistettu.
- [ ] **Playtest**: uusi pelaaja (Studio = tyhjä data): intro → eka auto → kyltin korjaus alle 30 s;
      palaava pelaaja ei näe introa eikä rähjäistä toimistoa; skip-nappi; puhelimen näyttö
- [ ] Tarkista ettei key art -kuvan Lamborghini-logo kaada moderointia (`rbxassetid://85461314420473`)

## Tehty 1.12.2026 – HQ kasvaa tasojen mukaan – koodi tehty, playtest Rojon kanssa vielä tekemättä

- [x] **Päämaja oli liian hieno tasolla 8**: kerrokset 20 / 30, kattoterassi 40 (ennen 5, 10, 18,
      27, 38 ja terassi tasolla 3). Kunto `HQCatalog.conditionFor`: 1–9 rähjäinen talo, 10–14
      maalaamaton, 15+ valmis. Uudet Tower-vaiheet Cleanup (10), NewLights (13), Renovation (15),
      Atrium (20); vanhat siirretty myöhemmäksi. Tekstit 8 kielellä (`hq.ext.*`, `hq.reason.atrium`)
- [x] **Ahdas porraskuilu pois**: avoin atrium oven takana + avoimet lasikaiteiset portaat,
      kattoikkuna, riippuvalot; terassilla lasikoppi portaille (`HQRendererCore.buildAtrium`)
- [x] `HQService` LAYOUT_VERSION 6 + `hq.LayoutFloors`: esineet tarkistetaan aina kun kerrosmäärä
      muuttuu (myös LevelUp-tapahtumassa), tielle jääneet siirretään tai hyvitetään
- [x] Admin-komento **`/level n`** (`AdminService`, `ProgressionService.setLevel`) tasojen testaukseen
- [x] **Playtest Studiossa 1.12.2026**: taso 8 rähjäinen (ulkoa + sisältä), 13 maalaamaton, 20 kaksi
      kerrosta + atrium, 40 kolme kerrosta + terassi; kaikki kolme porraslentoa käveltiin ylös
      katolle asti (Humanoid:MoveTo), ei virheitä Outputissa
- [x] **Bugi: autosta noustessa jäi auton sisään ja kaatui** (client omistaa hahmon fysiikan, ja
      pihalla oven puoli oli seinää vasten). `Shared/CarExit` hakee vapaan paikan (ovi, kauempana,
      toinen puoli, taka, etu; ei seinän läpi), palvelin ja client käyttävät samaa, client nostaa
      hahmon pystyyn. Testattu Studiossa ovi seinää vasten ja vapaana: hahmo heti pystyssä ulkona
- [ ] Vielä testaamatta: rakennustilan kerrosvalitsin tasoilla 20/30, vanhan tallennuksen
      yläkerran esineiden siirto, puhelimen näyttö atriumissa

## Tehty 1.12.2026 – Sgt. Max, HQ-apuri joka opettaa pelin

- [x] **Opas-hahmo Sgt. Max** (ks. GAME_DESIGN "Avaus"): `Client/Assistant/AssistantRig` (R6-hahmo,
      idle/walk + eleet), `Client/Assistant/DialoguePanel` (muotokuva, kirjoituskone-teksti,
      Next/Skip, kohtaus- ja radiotila), `AssistantController` (tervetulokohtaus kameralla
      intron jälkeen, auto korostetaan ja Max osoittaa sitä, jokaiselle oppaan askeleelle
      repliikit, punaisen vihjeen vinkki tarkastuksessa, E = Talk: askel uudelleen / vinkit)
- [x] `IntroController` antaa kameran Maxille (`AssistantWelcome`), `TutorialController`
      kertoo oppaan auton (`TutorialCar`), `PopupGate` odottaa kun Max puhuu
      (`AssistantTalking`), `Sfx.playPitched` sai äänenvoimakkuuden. Tallennusmuoto ennallaan
      (`TutorialService` v4). Tekstit `*_locale_assistant` (8 kieltä, 34 avainta)
- [x] **Playtest Studiossa 1.12.2026** uutena pelaajana: tervetulokohtaus (4 kuvaa), auto →
      tarkastus → punainen vihje ylhäällä → Repair → kyltti → Desk → Hire → Property, Skip →
      "Done"-repliikit, Talk → vinkki; iPhone 17 Pro -simulaattori; ei virheitä Outputissa
- [ ] Vielä testaamatta: oikea kosketusnäyttö, palaava pelaaja oppaan kesken oikealla
      DataStorella ("Welcome back" + askel), Upgrade/PatrolCar/Level-askeleiden repliikit pelaten
- [ ] Huom. Rojo 7.7.1 kaatui (`change_processor.rs:172`) kun tiedostoja tallennettiin
      väliaikaistiedoston kautta (Claude Coden Edit/sed) – Rojo piti käynnistää uudelleen ja
      Studion Rojo-liitännäinen yhdistää uudelleen

## Tehty 1.12.2026 – kuljettajat palaavat autolle + vähemmän UI:ta tiellä

- [x] **Kuljettajareaktiot** (ks. GAME_DESIGN "Kuljettajat palaavat autolle"): uusi
      `DriverService` (palvelin päättää ja maksaa, `DriverResponse`-remote), `DriverController` +
      `Client/Drivers/DriverRig` (siviilihahmo, puhekupla). Juoksija ja tekosyy; `ViolationService`
      sai vain kytkennät (`onInspect`, `escaped`, `rewardFactor`, `afterTicket`, `clueText`).
      Säädöt `Config.Drivers`, tekstit `*_locale_drivers` (8 kieltä). Ei oppaan aikana
- [x] Tekosyy pienenä puhekuplana kuljettajan pään yllä, napit Hylkää / Anna sakko (ei isoa
      paneelia); ponnahdusikkunat ja Maxin radio odottavat sen ajan (`ExcuseOpen`)
- [x] **Skeittivalikko** pieneksi pyöreiden nappien pystyriviksi oikealle sivunappien viereen
      (`RideController`; puhelimella hyppynapin yläpuolelle), lukittu näyttää 🔒 + tason (`ride.lv`)
- [x] **Level up** pieneksi "dopamiini"-toastiksi minimapin yläpuolelle (kultatähti ponnahtaa,
      kipinät, kiilto, LevelUp-ääni, yksi rivi avauksista; `HudController`). Alareunan
      "Level X reached!" -ilmoitus poistettu (`NotificationController`)
- [x] **Playtest Studiossa 1.12.2026**: juoksija (karkaa / kiinni +50 %), tekosyy Busted ja Fooled
      (raha muuttui oikein), oppaan aikana ei kuljettajaa (testikoukullakin), level up -toast ja
      skeittivalikko näkyvät; ei virheitä Outputissa
- [ ] Vielä testaamatta: tekosyyn Thanks/Complaint pelaten, juoksija puhelimella, kupla
      kosketusnäytöllä; Studion MCP-kuvakaappaus ei näytä `AlwaysOnTop`-billboardeja (tarkista
      silmällä)

## Tehty 1.12.2026 – Maxin hyvästit, enemmän autoja, UI pois tieltä

- [x] **Ilmoituspalkki** ruudun alareunaan (12 px), Maxin radiopaneeli sen yläpuolelle: eivät
      enää peitä toisiaan (`NotificationController`, `DialoguePanel:place`)
- [x] **Menopelinapit Propertyn alle** samaan sarakkeeseen (`HudController` julkaisee
      `HudSideBottom`/`HudSideColumnX` ja jättää tilaa `RIDE_RESERVE`, `RideController`)
- [x] **Opas sulkee ikkunan oston jälkeen**: Property → tabletti, Upgrade → Upgrades, PatrolCar →
      Cars (`TutorialController` CLOSE_AFTER, UiBus `CloseTablet`/`CloseUpgrades`/`CloseCars`)
- [x] **Enemmän autoja ja aina lähellä**: BaseCount 20 → 36, PerPlayer 10 → 12; jos pelaajan
      lähellä (150 studia) on alle 8 hänen autoaan, seuraavat pysäköivät sinne (3/s) – täyttää
      myös uuden pelaajan HQ:n kadut heti (`Config.Violations.Near*`, `ViolationService.spawnTick`).
      Lukitut kaupunginosat pysyvät tyhjinä kunnes yritys avaa ne (AreaGate estää pääsyn)
- [x] **Maxin hyvästit tasolla 10** (ks. GAME_DESIGN "Avaus" kohta 6): radio kutsuu HQ:lle, "!"
      Maxin yllä, viimeinen kohtaus, Max kävelee pois ja on poissa (`Tutorial.Graduated`,
      `AssistantGraduate`), tekstit `*_locale_graduation` (8 kieltä). Studio-koukku `DevGuideStep`
- [x] **Playtest Studiossa 1.12.2026**: 36 autoa 25 s:ssa, 10 alle 150 studin päässä HQ:lta;
      Upgrades sulkeutui askeleen vaihtuessa; menopelinapit Propertyn alla; hyvästikohtaus
      alusta loppuun (UI piilossa, kamera autoon), Max käveli pois ja katosi; ei virheitä Outputissa
- [ ] Vielä testaamatta: tabletin ja Cars-ikkunan sulkeutuminen oikealla ostolla, sivusarake
      pienellä/puhelimen näytöllä menopelinappien kanssa, palvelimen kuorma 6 pelaajalla
      (130 auton katto ennallaan)

## Tehty 1.12.2026 – toimiston valvojat tienaavat enemmän + offline-tulot

- [x] **Alkuboosti henkilöstölle**: 1,8x sakkoja tasolla 1, hiipuu x1:een tasolle 15 mennessä
      (`Config.Company.EarlyBoost`). Tason 1 palkka 8 → 6. Mitattu: Field-valvoja tasolla 4 tienaa
      noin 330 $/min (ennen noin 150 $/min)
- [x] **Offline-tulot −70 %**: ilman passia 30 % (ennen 25 %) enintään 4 h (ennen 2 h), Night Shift Crew
      -passilla 100 % 8 h. Lasketaan nyt oikeista työntekijöistä (`CompanyService.payOffline`).
      Ennen laskentaan käytettiin kaikkien sakkotyyppien keskiarvoa (`GoalService.income`).
      Uusi kortti "While you were away" (`OfflineController`, `OfflineEarnings`-remote,
      tekstit `*_locale_offline` 8 kielellä) korvaa pelkän ilmoituksen
- [x] **Playtest Studiossa 1.12.2026**: 1 h → noin 4,8K $, 5 h → katto 2 h, noin 9,5K $, ja
      kortissa "(max 2 h)" sekä passivinkki; Collect sulkee kortin; ei virheitä Outputissa
- [ ] Vielä testaamatta: oikea poissaolo oikealla DataStorella (`LastSeen`), passin kanssa,
      puhelimen näytöllä

## Tehty 1.12.2026 – "Älä mene vielä!" -tarjous

- [x] Esc (Roblox-valikko) avaa kerran päivässä tarjouksen: ilmainen 2x rahaboosti 15 min, ja
      arvo lasketaan pelaajan tuloista (ks. GAME_DESIGN "Monetisointi"). Palvelin tarkistaa
      päivän ja peliajan ja antaa boostin (`EconomyService.addBoost`)
- [x] **Playtest Studiossa 1.12.2026**: kortti näkyi valikon sulkemisen jälkeen ("Worth $1.8K",
      laskuri), Claim antoi 2x 15:00 -boostin ja ilmoituksen, ja tarjous ei tullut uudestaan
      (myöskään suoralla remote-kutsulla); ei virheitä Outputissa
- [ ] Vielä testaamatta: puhelimen Roblox-nappi, "No thanks" ja laskurin loppuminen

## Tehty 1.12.2026 – elämää kaupunkiin

- [x] Liikenne pelaajan ympärillä (`Client/Traffic/TrafficCars`, tieverkko `Shared/Roads` +
      `Shared/RoadGraph`, leivottu `tools/bake-roads.luau`), automallit
      `ReplicatedStorage.TrafficKit` (`TrafficService`). Kartan Studio-skripti TrafficClient on pois
      käytöstä; PedestriansClient jää
- [x] Uudet sakotettavat autot ajavat ruutuunsa ennen kuin niitä voi tarkastaa (`Arrivals`,
      `ArriveUntil` + `Ground`-attribuutit, `ViolationService.getCase`)
- [x] Tapahtumia enemmän: 5 tyyppiä (taso 3:sta alkaen), 6 minuutin välein, keskipiste, jonne autot
      ajavat ja pysäköivät, sekä valopylväs (`EventService`, `EventController`). Tekstit
      `*_locale_events` (myös Rush- ja Concert-nimet, jotka puuttuivat 6 kielestä)
- [x] **Playtest Studiossa 1.12.2026**: 16 autoa liikkuu ajosuuntaan (11–32 st/s); parkkiin ajava auto
      etenee 56 → 0 studia noin 5 sekunnissa, ja nappi aktivoituu vasta sen jälkeen; Market-tapahtuman
      valopylväs näkyy; Traffic 0,09 ms, Arrivals 0,02 ms ja kävelijät 0,06 ms ruutua kohden;
      ei virheitä Outputissa
- [ ] Vielä testaamatta: puhelin (8 autoa), useampi pelaaja, autojen ajo liikenneympyrän läpi
      (risteyksenä), auton poisajo sakon jälkeen (ei vielä tehty)

## Tehty 1.12.2026 – lagi pois, tapahtumat pois HQ-alueelta

- [x] Parkkiautoja vähemmän mutta riittävästi kuudelle pelaajalle: 24 + 10 pelaajaa kohden, enintään 90
      (ennen 36 + 12, enintään 130), ja lähellä aina vähintään 6. Tapahtumien autokerroin on 1,15–1,25
- [x] Autojen kilvet ja muut SurfaceGuit piirretään vain lähelle (MaxDistance 45, ennen rajaton) ja
      60 px/studi (ennen 100–120)
- [x] Liikennettä 8 autoa (puhelimella 4) ilman varjoja, tapahtumaan 3 lisäautoa; kartan kävelijöitä
      30 (ennen 90, Studio-skripti + reference-kopio); enintään 4 autoa ajaa parkkiin kerrallaan
- [x] Tapahtuman keskipiste ei koskaan HQ-alueella (`EventService.inHQPark`); testattu 6 kertaa
- [ ] Mittaamatta: todellinen FPS-ero (Studio rajoittaa taustalla 15 fps:ään), puhelin

## Tehty 1.12.2026 – nopeat optimoinnit

- [x] Streaming-kohdesäde 450 → 300 (Workspace.StreamingTargetRadius, karttamuutos Studiossa)
- [x] Puhelimilla ja matalilla grafiikka-asetuksilla myös GlobalShadows pois (`QualityController`)
- [x] 60 SurfaceGuille ilman piirtoetäisyyttä MaxDistance 150 (ruokarekat, parkourin checkpointit,
      rakennusten kyltit; karttamuutos)
- [x] Varjo pois 189 lasi-/läpinäkyvältä ja ohuelta koristeosalta (karttamuutos). Kartassa
      ~29 000 varjon heittävää osaa ovat rakennusten isoja kappaleita, joten tästä ei saa enempää
- [ ] Mittaamatta oikealla palvelimella (MicroProfiler Ctrl+F6); isommat optimoinnit: parkkiautojen
      Persistent-streaming kartan omalla listalla, rakennusten näkymättömät sisäosat

## Tehty 1.12.2026 – puhelintestit (Device Simulator: iPhone 17 Pro, Galaxy A06)

- [x] **Bugi: sivupainikkeet levisivät vaakariviksi ruudun keskelle** matalalla ruudulla (menopelinappien
      tilavaraus vei korkeuden). Nyt menopelinapit menevät sarakkeen viereen, jos ne eivät mahdu alle
      (`HudController` `HudRideBelow`, `RideController`)
- [x] Oppaan kortti väistää myös yläpalkin painikkeet (`TopBarWidth`, `TutorialController`)
- [x] Level up -toast ilman minimappia (puhelimet): Tasks-paneelin alle, ei rahan päälle
- [x] Valittajan kuplan napit 32 → 40 px ja pitkät käännökset kutistuvat; "No thanks" 24 → 40 px
- [x] Puhelimella tapahtumaan 1 lisäauto liikenteeseen (ei 3) ja valopylväs ilman rengasta
- [x] Studion StarterGui.ScreenOrientation = LandscapeSensor (peli lukitsi jo vaaka-asennon koodissa,
      nyt myös latausnäytön aikana; karttamuutos)
- [x] Tarkastettu puhelimen ruudulla: tarkastusnäkymä, Maxin paneeli + ilmoitukset, "Älä mene" -kortti,
      ei virheitä Outputissa
- [ ] Simulaattori ei ole oikea puhelin: siinä on myös näppäimistö, joten puhelimen oma asettelu
      (hyppynapin väistö, minimapin piilotus) ja kosketus testataan oikealla puhelimella. Juoksija ja
      valittajan kupla katsottu vain koodista
- [x] **Kompakti HUD puhelimille** (palaute: "puhelimen näyttö ei jätä tilaa pelata"): matala ruutu
      (< 500 px) tai pelkkä kosketus puhelinkokoisella ruudulla → raha, taso ja tehtävät pieninä
      pillereinä vasemmassa yläkulmassa (sama tieto: raha, +$/min, lappujen määrä, taso, XP-palkki),
      tehtäväkortti aukeaa 📋-pilleristä pudotusvalikkona, level up -toast pienempi (0,75) vasempaan
      reunaan, sivu- ja yläpalkin napit 48 → 40 px (vähemmän sarakkeita). Oppaan kortti väistää myös
      sivunappien viereen siirtyneet menopelinapit (`HudRightWidth`). Työpöytä ennallaan.
      Tarkastettu: iPhone 17 Pro, Galaxy A06, työpöytä; ei virheitä Outputissa
- [ ] 📋-pillerin napautus testaamatta (simulaattori ei välittänyt klikkauksia); avattu kortti
      katsottu asettamalla se näkyviin
- [x] **Mobiilivalikko kuvan mallin mukaan** ("simppeli ja clean"): kaikki puhelimen HUD-palat
      samalla tummansinisellä pinnalla ja sinisellä reunalla (`Kit.PhoneTint`, `navButton.setPhone`):
      raha-pilleri + vihreä "+" (Robux-kauppa), XP-pilleri (taso-badge + palkki), 📋-nappi,
      sivunapit kuvake + pieni teksti (52×46); hyvin matalalla ruudulla vain kuvakkeet (40 px)
- [x] Intron mustat palkit ja aloitusmusta reunasta reunaan myös loven kohdalla (`IntroBars`,
      ScreenInsets None); oppaan tummennus koko näytölle (`TutorialSpotlight` mittaa kohteen
      omasta kulmastaan); ikkunoiden ja popupien tummennus koko näytölle (`Window`, Daily,
      Leaderboard, Offline, Party, Starter Pack, Stay Offer)
- [x] Daily reward mobiilissa pienempi ja Robloxin yläpalkin alla (ei menu-/chat-nappien alla)
- [ ] Computer- ja Tablet-näkymien tummennus jätetty ennalleen (eivät ole keskitettyjä ikkunoita)
- [x] **Puhelimen asettelu kuvan mukaan** (2. kierros: "UI on vieläkin väärillä paikoilla"):
      yläoikean napit Robloxin omalla yläpalkkirivillä (`TopBarController`, TopbarInset) + 🗺️ Map
      siellä kun minimappi on piilossa; oikeaan reunaan YKSI sarake (Shop, Upgrades, Cars,
      Company, Settings, Property lähellä), napit madaltuvat ruutuun (alle 38 px vain kuvake);
      menopelinapit + 🚓 Car vaakarivinä oikeaan alakulmaan hyppynapin vasemmalle
      (`RideController`); oppaan kortti keskellä täysikokoisena (yläpalkin leveys 0)
- [x] Puhelimen napit isommiksi: sivusarake 54×46 → 62×54 (vähintään 34, teksti 11 px), yläpalkin
      napit 40 → 46, 📋-nappi 46 → 50. 🗺️ Map-nappi poistettu puhelinnäkymästä kokonaan (myös
      sivupalkin CompactTouch-Map, jota ei enää tarvita)
- [x] **Puhelimen UI siivottu (3. kierros)**: yläpalkissa enää 🏆 (+ 🎖️) ja **⋯-valikko**
      (Starter Pack, Daily, Team, Map, Company; "!" kun Dailyssa tai Teamissa on jotain);
      📋 tehtävänappi rahan eteen, lista aukeaa suoraan alle (ei taittoa); oikea sarake
      (Shop, Upgrades, Cars, Settings, Property) 76×60 tekstien kanssa ja näytön oikeaan
      reunaan asti (`Util/SafeArea`, `ClipToDeviceSafeArea = false`); opaskortti pienempi
      (0.78) Robloxin yläpalkkirivillä; Market day pelkkä kuvake + aika, napautus avaa;
      Maxin radiopaneeli ja ilmoituspalkki pienempiä
- [x] Lovi (Dynamic Island) huomioitu: kun puhelin käännetään niin, että lovi on oikealla
      (LandscapeLeft), sarake ja ⋯-valikko pysyvät loven vasemmalla puolella; toisin päin
      reunassa. Reunassa sarake on hyppynapin oikealla puolella, joten sille ei varata tilaa
- [x] Sivusarake puhelimella: matalat leveät napit 116×40, teksti kuvakkeen vieressä, 10 px väli;
      sarake loppuu aina hyppynapin yläpuolelle (108 px alhaalta). Minimap pois puhelimelta
      (`MapController`, HudPhone). Settings-kuvake 📱 → ⚙️; puhelimella ratas yläriviin
      🏆:n viereen (`TopBarController` PhoneOnly), ei sivusarakkeessa
- [x] **Uusi Settings-ikkuna** (`SettingsController`, ⚙️-nappi ja P): välilehdet Yleiset (kieli
      vahvistuksella, asetusten palautus, pikanäppäimet), Grafiikka (Auto / Suorituskyky / Laatu
      → `Util/Graphics`: varjot, hehku ja liikenneautojen määrä; FPS-laskuri), Äänet (päälle/pois
      + musiikki, efektit, kaupunki) ja Käyttöliittymä (animaatiot; minimap + zoom vain PC:llä).
      Uudet asetukset `Graphics` ja `ShowFps` (Config.PlayerSettings), tekstit
      `locales/*_locale_settings`. Vanha työpuhelin ei enää aukea mistään (koodi jäi:
      `PhoneController` + `Phone/Apps`) – päättäkää, poistetaanko se kokonaan
- [x] Puhelin, 4. kierros: tarkastuspaneeli levenee puhelimella koko vapaalle leveydelle
      (isommat vastausnapit, `InspectController`); 🛹/🛴-napit vasemmalle rahan alle Market day
      -napin viereen puhelimella ja tabletilla (`RideController` "RideBarRight"); 📋 avaa
      puhelimella suoraan Tasks-ikkunan (ei pudotusvalikkoa); yläoikean rivi 40 px ja sivusarake
      12 px näytön reunasta, etteivät pyöristetyt kulmat leikkaa nappeja
- [x] Kiinteistötabletti: pieni "Move" → iso **MUOKKAA JA SIIRRÄ** -nappi välilehtien alla
      selitysrivin kanssa (siirrä, käännä, myy), rakennusvaihe-chip sen vieressä; välilehdet
      omalla rivillään tasaleveinä (ei päällekkäisyyttä); puhelimella tabletti Robloxin
      yläpalkin alapuolella. Tarkastuspaneeli puhelimella kapeammaksi vasemmalta, jotta oppaan
      osoitinsormi mahtuu sen viereen (ja sormi ei koskaan mene ruudun ulkopuolelle)
- [ ] Oikealla puhelimella katsomatta: loven puoli asennon mukaan (päätelty simulaattorista:
      LandscapeLeft = lovi oikealla) ja kaikki napautukset

## Tehty 2.12.2026 – liikenne, palkkaus, harvinaisuudet

- [x] Bugi: liikenneautot kasautuivat risteykseen ja ajoivat toistensa läpi (sivulta tulevia ei
      nähty, ja 6 s odotuksen jälkeen autot "luovuttivat"). Nyt risteys varataan: siellä on
      kerrallaan vain yhdeltä kadulta tulevia autoja, muut odottavat reunalla; autot eivät koskaan
      aja toistensa läpi; pitkään (20 s) jumissa oleva auto poistetaan, kun se ei näy ruudulla;
      uusi auto ei synny toisen päälle (`Client/Traffic/TrafficCars`). Testattu 45 s myös
      tapahtuman aikana: 0 päällekkäisyyttä
- [x] Wardenien palkkaus kalliimmaksi: ensimmäinen (oppaassa) ilmainen, seuraava $1 000 ja jokainen
      sen jälkeen x1,5 (1 000, 1 500, 2 250, 3 400 …). Nupit `GameSettings.HireCost` /
      `HireCostGrowth`, laskenta `Progression.hireFee` (palvelin, palkkaustyynyt, Employees, tavoite)
- [x] Tapahtuman majakan päältä poistettu leijuva nimiteksti (HUDin chip kertoo nimen)
- [x] Bugi: paikalleen ajavaan autoon törmäsi (liikkuva ankkuroitu auto tönäisi pelaajaa).
      `Client/Traffic/Arrivals` ottaa törmäyksen pois ajon ajaksi ja palauttaa sen, kun auto
      on paikallaan eikä pelaaja seiso sen sisällä. Testattu Studiossa: ajossa 0 törmäävää osaa
- [x] Uusi auto ei synny minkään pelaajan päälle (ennen vain sen pelaajan, jolle se syntyi):
      `ViolationService.candidateSpots` ohittaa ruudut alle 7 studin päässä kenestä tahansa
      (7 = oppaan oma etäisyys). Kahden pelaajan tapausta ei voitu testata Studion soolo-Playssa
- [x] Yrityksen autot näkyvät nyt HQ:n Garage Bay -paikoissa (ennen ostettu paikka jäi tyhjäksi):
      `Client/Controllers/GarageController` piirtää yhden auton per paikka (kaupungin automallit,
      Compact/Sedan/Van), vain omalla koneella, ei törmäystä. Testattu: osto -> auto ilmestyy,
      myynti -> katoaa. Ulkonäkö tarkistamatta silmällä (Studion kuvakaappaus jäi mustaksi)
- [x] Ostettu yritysauto annetaan heti valvojalle ilman autoa (kenttä ensin, sitten paras taso)
      ja pelaaja saa ilmoituksen (`done.bought_assigned`). Ennen auto seisoi tallissa tuottamatta
- [x] Pelaajan oma partioauto seisoo HQ:n tallin paikalla 1 (`HQCatalog.PlayerCarSlot`):
      liittyessä ja ensimmäisen auton ostossa sinne; CAR-nappi tuo sen, "dismiss" palauttaa talliin
      (`GearService.parkHome`). Garage Bayt paikoissa 2-8 -> yritysautojen maksimi 7 (ennen 8)
- [x] Tyhjän Garage Bayn päällä teksti "Osta auto toimiston tietokoneelta" (8 kieltä)
- [ ] Jos auto ostetaan ennen valvojia, seuraava palkattu ei saa sitä automaattisesti
      (`ACTIONS.hire`, toisen session muokkaama kohta)
- [x] Poistettu käyttämätön `LeaderboardGet`-remote (ei käsittelijää; kutsu olisi jäänyt odottamaan)
- [x] Testattu: 310 roskakutsua kaikkiin remoteihin, 0 palvelinvirhettä; LiveConfig päivittyy
      livenä (`SetTestingValue("CarsBase", 50)` -> 60 autoa, palautus -> 24)
- [x] Autot harvinaisemmiksi, isommat luvut: Common 1/4, Rare 1/100 … Infinity 1/1 000 000 000,
      näytetään täysinä ("1 in 10,000"); palkkiot nostettu, keskiarvo ~1,24x Basic (ennen ~1,4x,
      eli lipputulot ~12 % pienemmät). Koko serverille ilmoitetaan nyt Exoticista ylöspäin

## Tehty 2.12.2026 – Creator Hub Configs (live-säädöt) – koodi tehty, playtest Rojon kanssa tekemättä

- [x] `LiveConfigService` lukee Creator Hubin Configs-arvot (ConfigService) ja kirjoittaa ne
      Config-tauluihin; lista, rajat ja oletukset `Shared/LiveConfig.luau`. Avain = GameSettings-nimi
      (esim. `TicketMoney`). Puuttuva / väärän tyyppinen / rajojen ulkopuolinen arvo -> GameSettings.
      Julkaisu Creator Hubissa päivittyy käynnissä oleviin servereihin (~5 min sisällä).
      `HireCost`/`HireCostGrowth` kopioidaan clientille (`ReplicatedStorage.LiveConfig`-attribuutit,
      vain näyttö). Offline-osuus/-tunnit koskevat seuraavaa liittymistä, eventtien ajat seuraavaa eventtiä
- [x] Configit luotu Creator Hubiin: 19 avainta (Number) oletusarvoilla, julkaistu configVersion 1
- [ ] Testattu Studiossa (Rojo) ja live-serverillä (vaatii paikan julkaisun uudella koodilla)
- [x] Creator Hub > Localization: pelin nimi ja kuvaus käännetty käsin (fi, de, fr, id, pt, ru;
      termit pelin locale-tiedostoista). Filipino: nimi tallennettu, kuvauksen hylkää Robloxin
      suodatin (kieli ei virallisesti tuettu) -> näkyy englanniksi. Strings/Products-käännökset ja
      automaattikäännös jätetty pois: pelin tekstit tulevat omasta Locale-järjestelmästä
- [x] Creator Hub -leaderboard "Richest Wardens" (aktiivinen, näkyy pelissä Robloxin omana
      listana): store `RichestMoney_v1`, avain `{UserId}`, scope global, yksikkö Money.
      `LeaderboardService` kirjoittaa nyt pelkän rahan myös siihen (Studiossa `_Studio`), koska
      `RichestPlayers_v2`:n arvo on pakattu (raha x 1000 + rebirth x 100 + taso).
      Lista on tyhjä, kunnes paikka on julkaistu tällä koodilla ja pelaajat pelaavat

## Tehty 3.12.2026 – ensimmäinen työpäivä (retentio) – koodi tehty, playtest Studiossa tekemättä

Syy: playtestissä uusi pelaaja oli tasolla 8 ja kaikki oppaan askeleet tehtynä 3,5 minuutissa
yhdellä sakolla, ja sen jälkeen oli 5–8 minuuttia samaa minipeliä ilman uutta. Ks. GAME_DESIGN "Avaus" 5–6.

- [x] Opas v5 (`Shared/Onboarding.STEPS`, yksi lista palvelimelle ja clientille): uudet askeleet
      **Patrol** (3 sakkoa kadulla, laskuri kortissa) ja **Fixup** (ensimmäinen toimistokorjaus $300).
      `TutorialService` MIGRATE v4 → v5, DataService-oletus V = 5, `DevGuideStep` 13 = valmis
- [x] **Sedän toimiston korjaukset** työkalupakilla: Junk / Wreck / Wear / Grime ($300 / 600 / 1 000 /
      1 600, tasot 1 / 3 / 5 / 7), `data.HQ.Fixups`, `RepairSign`-remote ottaa korjauksen id:n,
      `HQRendererCore` jättää ostetut palat piirtämättä, `GoalService` NextGoal näyttää seuraavan hinnan
- [x] Käsikirjoitettu ensimmäinen juoksija Patrol-askeleen 3. sakolla (`DriverService`,
      `TutorialService.runnerDue`); kuljettajat käytössä Patrolista alkaen (ennen vasta tasolla 10)
- [x] Oikean vastauksen punainen reunus vain 5 ensimmäisessä sakossa (`GameSettings.AnswerHintTickets`)
- [x] Tahti: `EarlyXp` 40…220 (taso 10 = 1 230 XP, ennen 735), oppaan askelpalkkiot noin puoleen,
      Patrol1 $700 → $1 500, Sneakers $50 → $100, Better Pen $100 → $150, Daily 45 s → 180 s,
      Starter Pack 240 s → 600 s, ensimmäinen eventti 120 s → 300 s; PopupGate hiljaa Propertyyn asti
- [x] Tekstit 8 kielellä `*_locale_firstday`; `rojo build` ok
- [ ] **Playtest uutena pelaajana** ajastimella: tavoite taso 2 ~1 min, taso 5 ~6 min, taso 10 ~15–20 min;
      juoksija 3. Patrol-sakolla; työkalupakki + romujen poisto; NextGoal-palkki; v4-tallennuksen siirto
- [ ] Muiden pelaajien näkemä toimisto ei tiedä korjauksista (piirto lukee omaa HQ-tilaa); tarkista
      näkyykö toisen pelaajan tontilla romut, jotka hän on jo korjannut

## Tehty 3.12.2026 – sedän salaisuudet (milestonet) – koodi tehty, playtest Studiossa tekemättä

Ks. GAME_DESIGN "Sedän salaisuudet".

- [x] `Shared/Secrets` + `Config.Secrets` + GameSettings-nupit, `data.Secrets` (oletus {}),
      StateService-avain Secrets, GameEvents `SecretsChanged`
- [x] `SecretService` + remote `OpenSecret` (tila, oma tontti, etäisyys, kaivujen laskuri, cooldown)
- [x] `SecretController`: kassakaappi, rasti + arkku, holvi; lukittu kyltti, kultainen ääriviiva (ei valopylvästä), ovi/kansi-animaatio,
      kolikot, banneri + vihje seuraavasta; `Util/Banner` (RepairController käyttää samaa)
- [x] Gear: TagTreasure + AuraGold (`Exclusive = "Secret"`), tekstit 8 kielellä `*_locale_secrets`; `rojo build` ok
- [ ] **Playtest**: `/level 10` → kassakaappi aukeaa; `/level 15` → kaiva; `/level 25` → holvi yläkerrassa.
      Tarkista sijainnit (kaappi ei oven/kasvien päällä, rasti maassa eikä puun sisällä, holvi gallerialla
      eikä kaiteen sisällä), arkun kannen suunta ja ettei kauppa näytä outoa hintaa Secret-esineille

Lisäosat 3.12.2026 (kukin pois päältä GameSettingsissä, kaikki kerralla takaisin:
`powershell -ExecutionPolicy Bypass -File backups\secrets-before-improvements\restore.ps1`):

- [x] `SecretSafeScale` 1,4: isompi kaappi, siirretty irti kuistin pylväästä (x 12)
- [x] `SecretShowProgress`: lukitun kyltin alla "You: 7/10"
- [x] `SecretMaxTeaser`: Max ihmettelee kaappia, kun pelaaja kävelee ohi (Patrolin jälkeen, kerran/sessio)
- [x] `SecretGoal`: NextGoal "Open uncle's safe!" kun salaisuus on avattavissa
- [x] `SecretOpenSounds`: lukon naksutus ennen ovea, kolikkosade-äänet
- [x] `SecretAnnounce`: muut palvelimella saavat ilmoituksen "X found uncle's buried treasure!"
- [x] Valopylväs poistettu (vei FPS:ää ja oli tiellä), tilalla kultainen ääriviiva
- [ ] Playtest kaikki yllä (Max-repliikki, NextGoal-palkki, ilmoitus toisella pelaajalla)

## Tehty 4.12.2026 – pelituntuma (retentio 2) – koodi tehty, playtest Studiossa tekemättä

Kukin pois päältä GameSettingsissä, kaikki kerralla takaisin:
`powershell -ExecutionPolicy Bypass -File backups\retention-before-improvements\restore.ps1`
(poistaa myös uudet tiedostot; Studiosta MilestoneService/-Controller pitää poistaa käsin).

- [x] `LongIntro`: intro ~13,5 s (oli 8 s): ensin katutaso toimiston edessä, liikenne ajaa ja lähin
      parkkiauto ajaa kaistaa pitkin ruutuunsa (`Arrivals.replay`, vain kuva) + "This city has a parking
      problem." / "Somebody has to fix it.", sitten alkuperäinen intro. Ilman sopivaa autoa: vanha intro.
      Odottaa latausruudun poistumista. Testattu Studiossa 4.12.
- [x] Intro elokuvamaisemmaksi: katuosio kolmena kuvana (auton perässä ajava seurantakuva → flash-leikkaus
      jalkakäytävälle → flash → lähikuva rekkarista), sitten "whip pan" sedän taloon. Käsivarakamera
      (`Shake`), FOV-zoomit, värimäärittely (`IntroGrade`) ja syväterävyys (`IntroFocus`), jotka häivytetään
      pois lopussa; tekstirivit "iskevät" ruutuun. Koko ajo testattu Studiossa 4.12: ei virheitä, kamera
      ja HUD palaavat Maxin tervehdyksen jälkeen.
- [x] "Hire field warden" -paikka pois kassakaapin päältä: avoimelle pihalle polun toiselle puolelle
      (x -16, 13 studia julkisivusta; `OfficePadController`)
- [x] Avattu salaisuus (kaappi, arkku, holvi) häivytetään show'n jälkeen ja jää pois (`SecretController`)
- [x] Oman HQ:n kelluvat tekstit (padit, autotallipaikat, salaisuudet, tyhjä autotalli) näkyvät vain
      omalla tontilla (`Util/HQLabels`, `PlotLayout.plotAt`). Testattu Studiossa: tontilta pois → piiloon
- [x] Kamera: intro ja Maxin hyvästit jättivät oman kuvakulmansa (15° / Maxin viimeinen kuva).
      `Util/CameraHandback` palauttaa Robloxin oman aloituskameran (12,5 studia, 5°); testattu Studiossa
- [x] Sedän holvi pois kapealta etuparvelta: 2. kerroksen etukulmaan atriumin oikealle puolelle (x 24),
      paikka varattu rakentamiselta (`HQCatalog.VaultKeep`, `HQLayout`). Ei testattu tasolla 20
- [x] Liikenneautojen ja parkkiin ajavien autojen renkaat pyörivät (`Traffic/Wheels`: renkaat korin
      leivottujen renkaiden päälle, pyörivät ajetun matkan mukaan). Testattu Studiossa molemmille.
      **Poistettu 6.12.2026**: päälle lisätyt renkaat näyttivät irrallisilta (korin ulkoreunassa, isommat,
      X-pinnat). Autot liukuvat leivotuilla renkailla
- [ ] Playtest: salaisuuden avaus tasolla 10 oikealla datalla (häviääkö kaappi siististi)
- [x] `ComboBonusPerStep` 0,05 / `ComboMaxSteps` 6: oikeat ratkaisut putkeen maksavat +5 % per askel
      (max +30 %), virhe tai karannut kuski nollaa (ViolationService, palvelin laskee). Tuloskortti näyttää "🔥+15%"
- [x] `TicketCoinBurst`: palkkio laskee nollasta ylös ja kolikot lentävät tuloskortista rahamittariin
- [x] `TicketMilestones` 25/75/150/300/600 sakkoa (`MilestoneMoney`): yllätysbonus + banneri + seuraava tavoite
      (`MilestoneService` + remote `Milestone`, `MilestoneController`). Ei uutta tallennuskenttää
- [x] `SafeCountdownGoal`: tasoilla 5–9 tavoitepalkki "Uncle's safe opens at level 10" (7/10) tavallisen
      "Reach level N" tilalla. Tekstit 8 kielellä `*_locale_retention`; `rojo build` ok
- [ ] Playtest: intro uudella pelaajalla (kamera ei leikkaa talojen läpi, tekstit ajallaan), kolikoiden
      lentosuunta tietokoneella ja puhelimella, combo-%, milestone 25:n kohdalla, tavoitepalkki tasolla 5

## Tehty 6.12.2026 – työntekijöiden talous + HQ-suorituskyky – koodi tehty, playtest Studiossa tekemättä

Analyysi: palvelimella Field tienasi ~1,35x Officea, mutta Officen rahapompuissa näkyi koko firman
tulo jaettuna vain toimistolaisille (~3x liikaa). `GoalService.income` käytti painottamatonta
keskiarvoa kaikista rikkeistä eikä huomioinut roolia, tasoa, piiriä tai joutilaita.

- [x] Yksi tulokaava: `CompanyService.expectedHourly` → tikki, offline-tulot, `incomePerMinute`
      (HUD + rahapaketit) ja per-työntekijä `Rate` summaryssa. Pomput (Office ja Field) näyttävät oman Raten
- [x] Joutilaat: piirit 4/4/4/5/5 (=22), `assignIdle` piirin avauksessa ja latauksessa
- [x] Officen etu: `OfficeOutput`-stat, 5 toimistokonetta nostaa vain sitä (tekstit 8 kielellä)
- [x] Bugi: `HQExterior`in animaatiolista oli yhteinen kaikille 6 toimistolle (viimeisin pyöri 6x liian
      nopeasti, muut jäässä). Nyt oma lista per toimisto, attribuutit luetaan kerran
- [x] HQ-LOD (`HQRenderer`): kalusteet, partikkelit, animaatio ja valot vain ~260 nastan säteellä;
      Performance/puhelin: valot vain lähimmässä toimistossa. Oma toimisto ei piirry uudelleen joka sakosta
- [x] Minikartta: ei `GetChildren`/merkkijonoja joka frame; puhelimella max 30 Hz. Field-NPC:t max 6 puhelimella
- [ ] Playtest: Office- ja Field-pomput samaa luokkaa, HUD $/min järkevä, piirin avaus siirtää joutilaat,
      toimistot vaihtavat LOD:ia kävellessä (ei välkettä), build mode näyttää kalusteet, intro ok
- [x] Stressitesti Studiossa (PC, 6.12.): 6 max-tason HQ:ta (451 kalustetta/HQ), 22 työntekijää, 7 vania,
      84 autoa. HQ-puisto Quality → Performance: HQ-valot päällä 496 → 124, valaistuksen CPU 3,95 → 2,07 ms,
      GPU LightMap 1,29 → 0,68 ms, varjot pois, Traffic 0,27 → 0,16 ms. Kaupungissa: kalusteet, valot ja
      efektit 0 (HQ-osia 16 746 → 5 580), skriptit 0,37 ms/frame. Ennen: 744 valoa päällä aina, kaikkialla.
      Ei virheitä konsolissa
- [ ] Stressitesti oikealla puhelimella (Studion PC-mittaus ei kerro puhelimen GPU:sta)
- [x] Mitattu: 90 parkkiautoa = 1 314 instanssia / 298 osaa, palvelin 0,01–0,09 ms/frame → `Persistent` saa jäädä
- [x] Autojen kierrätys: katon (90) ollessa täynnä pelaaja, jolla on alle 8 autoa 150 nastan sisällä, saa silti
      autoja: kauimmainen koskematon auto (>300 nastaa kaikista, 30 s idle) väistyy, vasta kun uudelle löytyi
      paikka (`RecycleDistance`/`RecycleIdleSeconds`). Testattu: katto 30, teleport kauas → 4 → 8 autoa 3 s:ssa
- [x] Karkaajan poisajo ja hinaus clientille (`Client/Traffic/Departures`): palvelin asettaa attribuutit
      (palvelimen aika) ja tuhoaa lopuksi, client liikuttaa. 10 yhtäaikaista poisajoa: 87,5 → 2,6 KB/s/pelaaja
- [ ] Playtest: oikea hinaus (taso 31+, F-prompt) näyttää samalta kuin ennen; 6 clientin testi
      (Test → Clients and Servers)

### Huijauksenesto (6.12.2026)

- [x] Auditoitu kaikki palvelimen sisääntulot (remotet, promptit, Touched, sijainti, pelipassit)
- [x] Pelipassit myönnetään vain `Guard.ownsPass`-tarkistuksen jälkeen (huijari voi laukaista
      `PromptGamePassPurchaseFinished`in itse): Monetization, VIP (Gear), Starter Pack
- [x] `EconomyService` hylkää NaN/inf-summat (NaN olisi myrkyttänyt tallennetun saldon)
- [x] `MovementGuard`: liian nopea liike (teleport, speedhack) → hahmo takaisin ja 6 s "liian kaukana"
      sakoille, kuville, lisätoimille, salaisuuksille, korjaukselle ja rakentamiselle
      (`Config.AntiCheat`). Palvelimen omat siirrot kutsuvat `MovementGuard.allow`
- [x] Lisätoimien (lukko, hinaus) promptit ja vihjenäkymä tarkistavat etäisyyden palvelimella
- [ ] Playtest: kävely, laudat ja kaikki autot ajaen eivät laukaise MovementGuardia (Output: `[MovementGuard]`);
      teleport kauas → takaisin, sakko "liian kaukana"
- [ ] QuestSkip-cooldown tallennettuun dataan (nyt vain palvelimen muistissa)

## Suositeltu järjestys julkaisuun (katsaus 28.11.2026)

1. ~~Max Players = 6 (kriittinen, ks. Vaihe 4)~~ ✅ tarkistettu 2.12.2026 (jo 6)
2. ~~Studio-only skriptit (`Map.Systems.ClientSystems`) `reference/`-kansioon~~ ✅ tehty 28.11.2026
3. Oikeat Robux-ID:t `Monetization.luau`hun
4. Kartta kevyemmäksi mobiilille (varjot, kyltit, Sky/Baseplate-siivous) + puhelinprofilointi
5. ~~Rebirth-järjestelmä (pitkän aikavälin tavoite)~~ ✅ koodi tehty 28.11.2026, playtest puuttuu
6. Ohjaintuki
7. Keskeneräiset (pets, parkour, koodit) testiin ja pieninä committeina sisään
8. Suljettu playtest → julkaisu

## Idealoota

(Kirjoittakaa tähän vapaasti mitä tahansa ideoita, Claude voi siivota ne myöhemmin.)

-
