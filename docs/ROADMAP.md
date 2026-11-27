# Roadmap & tehtävälista

Merkitse tähän kuka tekee mitä (`@nimi`) ja ruksaa valmiit. Päivittäkää tätä aina kun
aloitatte tai lopetatte jotain – näin ette tee samaa työtä kahteen kertaan.

Jakoperiaate: **eri palvelut/kontrollerit/kartan osat = ei konflikteja.** Älkää muokatko
samaa tiedostoa yhtä aikaa.

## Vaihe 0 – Pohja (valmis)

- [x] Rojo-projekti, kansiorakenne, gitignore, CLAUDE.md
- [x] DataService: lataus/tallennus, autosave, turvallinen virhetilanteissa
- [x] EconomyService + leaderstats + HUD
- [x] ViolationService: autot spawnaavat, E-prompt, palkkio, vanheneminen
- [x] UpgradeService (palvelinpuoli): Sneakers, Better Pen
- [ ] **Testaa pohja Studiossa** (kumpikin koneellaan) – rojo build + Play, korjaa löydetyt bugit

## Toteutus SUUNNITELMA.md:n mukaan

- [x] Vaihe 0: projekti, varmuuskopiot, turvallinen Rojo
- [x] Vaihe 1: yhteinen runko, kello, tallennus v2
- [ ] Vaihe 2: autot, rikkomukset, alueet (odottaa karttaa)
- [x] Vaihe 3: tasot, XP, kauppa
- [x] Vaihe 4: toimisto ja rakennustila (3 sisustettavaa kerrosta + piha + uusi rakennusvalikko, 11/2026)
- [ ] Vaihe 5: ajettava auto ja vaatteet
- [ ] Vaihe 6: viimeistely ja tasapaino

## Vaihe 1 – Pelattava vertical slice

Tavoite: 5 minuuttia hauskaa pelattavaa yhdellä kartalla.

- [ ] Kartta: Downtown-alue (tiet, rakennukset, parkkipaikat) → `map/Downtown.rbxm`  — @?
- [ ] Merkitse autopaikat tagilla `ViolationSpot` kartassa (ks. CLAUDE.md)  — @?
- [ ] Päivityskauppa-UI (client): lista päivityksistä, hinta, osta-nappi → `PurchaseUpgrade`  — @?
- [ ] Oikeat automallit `assets/`-kansioon, ViolationService käyttää niitä (nyt placeholder-palikat)  — @?
- [ ] Äänet: sakkolapun ääni, rahan kilahdus, ostoääni
- [ ] Tutoriaali/ensimmäisen minuutin ohjaus ("Hold E near a car!")
- [ ] Kävelynopeuden ja palkkioiden balansointi (`Config.luau`)

## Vaihe 2 – Tycoon-osuus

- [ ] Päätös: oma tontti per pelaaja vai yhteinen kaupunki (ks. GAME_DESIGN.md)
- [ ] PlotService: tontin jako pelaajalle, napit jotka ostavat rakennuksia
- [ ] Passiivinen tulo: valvontakamerat
- [ ] Apulaisvalvojat (NPC) jotka sakottavat automaattisesti
- [ ] Hinausasema / lisäbonukset
- [ ] Tallennus: ostetut rakennukset DataServiceen (schema + reconcile)

## Vaihe 3 – Eteneminen

- [ ] Uudet kaupunginosat (lukittu rahalla/tasolla)
- [ ] Ylennys (rebirth) -järjestelmä
- [ ] Uudet sakkotyypit, VIP-autot, rush hour -tapahtumat
- [ ] Saavutukset, päivittäinen bonus
- [ ] Leaderboard (OrderedDataStore) – eniten sakkoja / rahaa

## Vaihe 4 – Viimeistely & julkaisu

- [ ] Session lock / ProfileStore datan turvaksi (ennen julkaisua!)
- [ ] Mobiili- ja konsoli-UI-testaus
- [ ] Suorituskyky (MicroProfiler), instanssimäärät
- [ ] Game passit + developer productit
- [ ] Ikoni, thumbnailit, kuvaus, ikäluokitus-kysely
- [ ] Suljettu playtest kavereilla → korjaukset → julkaisu

## Tehty 11/2026

- [x] Garage bay -ruudut parkkipaikan viivojen kohdalle, sivuovi autotallille
- [x] Ekonomia: sakot +50 %, daily/tehtävät x1,5, työntekijät +25 %
- [x] Rarity: harvinaisia autoja paljon useammin, palkkiot maltillisemmat
- [x] Rarity näkyy vain oikean päätöksen jälkeen
- [x] Intro vain ensimmäisellä kerralla
- [x] Ilmoituspalkin aikapalkki ei enää mene reunojen yli
- [x] Vanha HQ-kortteli -> Food Truck Plaza (Studio)
- [ ] Testaa palaavan pelaajan intro-ohitus oikealla DataStorella (Studio käyttää väliaikaista dataa)
- [ ] MapBaker uudelleen, jotta puhelimen kartta näyttää Food Truck Plazan

## Idealoota

(Kirjoittakaa tähän vapaasti mitä tahansa ideoita, Claude voi siivota ne myöhemmin.)

-
