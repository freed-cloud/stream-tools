-- Kliplab-accounts (Cloudflare D1). Aanmaken: wrangler d1 execute kliplab --remote --file=schema.sql
CREATE TABLE IF NOT EXISTS users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  email TEXT NOT NULL UNIQUE,
  pw_hash TEXT NOT NULL,
  pw_zout TEXT NOT NULL,
  pw_rondes INTEGER NOT NULL,
  totp_enc TEXT NOT NULL,
  totp_actief INTEGER NOT NULL DEFAULT 0,
  laatste_stap INTEGER NOT NULL DEFAULT 0,
  fouten INTEGER NOT NULL DEFAULT 0,
  slot_tot INTEGER NOT NULL DEFAULT 0,
  gemaakt INTEGER NOT NULL,
  email_bevestigd INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS tokens (
  hash TEXT PRIMARY KEY,
  user_id INTEGER NOT NULL,
  soort TEXT NOT NULL,
  verloopt INTEGER NOT NULL,
  pogingen INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS tokens_user ON tokens(user_id);
CREATE TABLE IF NOT EXISTS herstelcodes (
  user_id INTEGER NOT NULL,
  hash TEXT NOT NULL,
  gebruikt INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS herstel_user ON herstelcodes(user_id);
-- Tellers tegen te veel verzoeken (inloggen, registreren, mails). sleutel = HMAC van het internet- of e-mailadres.
CREATE TABLE IF NOT EXISTS limieten (
  sleutel TEXT PRIMARY KEY,
  aantal INTEGER NOT NULL,
  tot INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS abonnementen (
  user_id INTEGER PRIMARY KEY,
  paddle_id TEXT NOT NULL,
  klant_id TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL,
  tot TEXT,
  bijgewerkt INTEGER NOT NULL
);
-- Clips keuren op de telefoon (/telefoon/...). De video's zelf staan in R2 (binding CLIPS) of Workers KV (binding CLIPS_KV).
CREATE TABLE IF NOT EXISTS telefoon_clips (
  user_id INTEGER NOT NULL,
  naam TEXT NOT NULL,
  titel TEXT NOT NULL DEFAULT '',
  info TEXT NOT NULL DEFAULT '{}',
  versie INTEGER NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'keuren',
  opdracht TEXT,
  nr INTEGER NOT NULL DEFAULT 0,
  duim TEXT NOT NULL DEFAULT '',
  grootte INTEGER NOT NULL DEFAULT 0,
  gemaakt INTEGER NOT NULL,
  bijgewerkt INTEGER NOT NULL,
  opmerking TEXT NOT NULL DEFAULT '',
  uitleg TEXT NOT NULL DEFAULT '',
  PRIMARY KEY (user_id, naam)
);
-- Kijklink voor in je bio (/live/<kanaal>/<bron>): alleen een totaal per kanaal en platform, niet wie of wanneer.
CREATE TABLE IF NOT EXISTS kijklinks (
  kanaal TEXT PRIMARY KEY,
  gemaakt INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS kijkkliks (
  kanaal TEXT NOT NULL,
  bron TEXT NOT NULL,
  aantal INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (kanaal, bron)
);
