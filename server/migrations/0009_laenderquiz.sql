-- Kürzel des Landes, wenn alle Fragen davon handeln
alter table duel add column land text;

-- Aus „Film und Musik“ wurden zwei Kategorien.
update duel_round set category = 'filmTv' where category = 'filmMusik';
update settings set favorites = replace(favorites, 'filmMusik', 'filmTv');
