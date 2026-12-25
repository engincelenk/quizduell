-- Sprache der App. Danach richten sich Mitteilungen, E-Mails, Fragen und Zufallsgegner.
alter table settings add column language text not null default 'de';
-- Auch Zufallsgegner, die eine andere Sprache nutzen
alter table settings add column any_language integer not null default 0;
