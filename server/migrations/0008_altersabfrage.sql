-- Minderjährig laut Apples Altersabfrage in Ländern, die sie vorschreiben. Dann gibt es nur Kurznachrichten.
alter table settings add column quick_chat_only integer not null default 0;
