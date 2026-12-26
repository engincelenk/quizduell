-- Aus welchem Duell eine Revanche entstand. Sie zählt für den Herausgeforderten erst, wenn er mitspielt.
alter table duel add column rematch_of text;
create index duel_rematch on duel (rematch_of);

-- Zeitpunkt der Einwilligung in freiwillige Angaben
alter table profile add column consent_at integer;
-- Zugestimmte Fassung der Regeln und Nutzungsbedingungen
alter table settings add column terms_version text;
alter table settings add column terms_at integer;

-- Erstattete Käufe bleiben als erstattet bekannt, damit ein alter Beleg nicht wieder freischaltet.
alter table purchase add column revoked_at integer;

-- Hinweis des Melders in eigenen Worten
alter table report add column note text;
create index report_state on report (state, created_at);

-- Schutz vor Mailfluten. Die Adresse steht hier nur als Prüfwert.
create table mail_log (
  receiver text not null,
  sent_at integer not null
);
create index mail_log_time on mail_log (sent_at);
create index mail_log_receiver on mail_log (receiver, sent_at);

-- Sperre nach dem Löschen des Kontos: nur ein Prüfwert der Anmeldung, befristet.
create table ban_key (
  key text not null primary key,
  scope text not null,
  expires_at integer not null
);

-- Notschalter des Betreibers, siehe src/switches.ts
create table switch (
  name text not null primary key,
  value text not null
);
