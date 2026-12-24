-- Frage, auf die ein Spieler seine eine Tintenattacke gerichtet hat
alter table duel add column ink_a text;
alter table duel add column ink_b text;
-- Frist, an die schon erinnert wurde
alter table duel add column reminded integer;

create table question_stat (
  question_id text not null primary key,
  answered integer not null,
  correct integer not null
);

create table device (
  token text not null primary key,
  user_id text not null references "user" ("id") on delete cascade,
  created_at integer not null
);
create index device_user on device (user_id);
