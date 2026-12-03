--!strict
-- Indonesian texts of uncle's secrets (see en_locale_secrets).

return {
    ["secret.Safe.name"] = "Brankas tua Paman",
    ["secret.Dig.name"] = "Tanda X Paman",
    ["secret.Vault.name"] = "Ruang besi Paman",

    ["secret.label.locked"] = "\u{1F512} LEVEL {level}",
    ["secret.label.needs_key"] = "\u{1F511} BUTUH KUNCI",
    ["secret.label.ready"] = "\u{1F513} BUKA AKU!",
    ["secret.label.dig"] = "\u{26CF}\u{FE0F} GALI DI SINI!",
    ["secret.Dig.progress"] = "Menggali... {n}/{max}",

    ["secret.prompt.inspect"] = "Lihat lebih dekat",
    ["secret.prompt.open"] = "Buka",
    ["secret.prompt.dig"] = "Gali",

    ["secret.Safe.locked"] = "Terkunci rapat. Ada catatan: \"Hanya untuk petugas level {level}.\" (Kamu: level {now})",
    ["secret.Dig.locked"] = "Ada sesuatu yang terkubur di sini... Tanahnya terlalu keras sampai level {level}. (Kamu: level {now})",
    ["secret.Vault.locked"] = "Kuncinya pas! Tapi gemboknya baru bisa diputar di level {level}. (Kamu: level {now})",
    ["secret.Vault.needs_key"] = "Lubang kunci emas. Paman menyembunyikan kuncinya di suatu tempat di luar...",

    ["secret.Safe.ready"] = "Level {level}! Brankas tua Paman bisa dibuka sekarang. Pergi ke pintu kantormu!",
    ["secret.Dig.ready"] = "Tanda X merah baru saja muncul di halaman depanmu! Paman mengubur sesuatu di sana. Ayo gali!",
    ["secret.Vault.ready"] = "Ruang besi Paman di lantai atas terbuka untukmu sekarang!",

    ["secret.Safe.open_title"] = "Brankasnya terbuka!",
    ["secret.Safe.found"] = "Isinya: {money}, boost uang 2x (10 menit) dan peta tua...",
    ["secret.Safe.next"] = "Peta Paman punya tanda X di halaman depanmu, dekat jalan. Tanda itu muncul di level {level}!",
    ["secret.Dig.open_title"] = "Harta karun terkubur!",
    ["secret.Dig.found"] = "Isinya: {money}, papan nama TREASURE HUNTER dan kunci emas!",
    ["secret.Dig.next"] = "Label di kunci bertuliskan: \"Ruang besi di lantai atas.\" Tambahkan lantai 2 ke kantormu!",
    ["secret.Vault.open_title"] = "Ruang besi Paman!",
    ["secret.Vault.found"] = "Isinya: {money}, boost uang 2x (20 menit) dan aura Emas Paman!",
    ["secret.Vault.next"] = "Catatan terakhir Paman: \"Kota ini menyimpan lebih dari sekadar tilang parkir...\"",

    ["secret.locked"] = "Belum: ini terbuka di level {level}.",
    ["secret.needs_key"] = "Kamu butuh kunci emas Paman dulu.",
    ["hq.reason.secret"] = "Ada sesuatu terkubur di sini (tanda X Paman)",
    ["secret.too_far"] = "Mendekatlah.",

    ["gear.exclusive_secret"] = "Tersembunyi dalam rahasia Paman di kantormu",
    ["gear.TagTreasure"] = "Pemburu Harta",
    ["gear.AuraGold"] = "Emas Paman",
    ["shop.get_secret"] = "\u{1F5DD}\u{FE0F} Rahasia Paman",
    -- extras (GameSettings Secret*)
    ["secret.label.progress"] = "{name} · Kamu: {now}/{level}",
    ["assistant.secret.1"] = "Lihat brankas berkarat di dekat pintu itu? Pamanmu tidak pernah bilang ke siapa pun apa isinya.",
    ["assistant.secret.2"] = "Dia selalu bilang hanya profesional sejati yang bisa membukanya. Lihat gemboknya – dan terus tulis tilang!",
    ["goal.secret.Safe"] = "Buka brankas Paman di dekat pintu!",
    ["goal.secret.Dig"] = "Gali tanda X Paman di halaman depan!",
    ["goal.secret.Vault"] = "Buka ruang besi Paman di lantai atas!",
    ["secret.announce.Safe"] = "🔓 {name} membuka brankas tua Paman!",
    ["secret.announce.Dig"] = "💰 {name} menggali harta karun Paman!",
    ["secret.announce.Vault"] = "🏦 {name} membuka ruang besi rahasia Paman!",
}
