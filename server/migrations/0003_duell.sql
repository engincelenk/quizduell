create table settings (
  user_id text not null primary key references "user" ("id") on delete cascade,
  chat_enabled integer not null default 1
);

create table duel (
  id text not null primary key,
  kind text not null,
  -- sucht, laeuft, beendet, abgebrochen
  state text not null,
  code text unique,
  player_a text references "user" ("id") on delete set null,
  player_b text references "user" ("id") on delete set null,
  turn text not null default 'a',
  winner text,
  end_reason text,
  chat_a integer not null default 0,
  chat_b integer not null default 0,
  read_a integer not null default 0,
  read_b integer not null default 0,
  deadline integer not null,
  created_at integer not null,
  ended_at integer
);
create index duel_a on duel (player_a, state);
create index duel_b on duel (player_b, state);
create index duel_open on duel (state, deadline);

create table duel_round (
  duel_id text not null references duel (id) on delete cascade,
  no integer not null,
  category text not null,
  home integer not null,
  questions text not null,
  primary key (duel_id, no)
);

-- Eine Zeile entsteht, sobald eine Frage gezeigt wird. Ab dann läuft die Zeit.
create table duel_answer (
  duel_id text not null references duel (id) on delete cascade,
  round integer not null,
  position integer not null,
  side text not null,
  shown_at integer not null,
  answered_at integer,
  answer text,
  correct integer not null default 0,
  primary key (duel_id, round, position, side)
);

create table message (
  id integer primary key autoincrement,
  duel_id text not null references duel (id) on delete cascade,
  sender text not null references "user" ("id") on delete cascade,
  quick integer not null,
  body text not null,
  question_id text,
  created_at integer not null
);
create index message_duel on message (duel_id, id);
create index message_sender on message (sender, created_at);

create table block (
  user_id text not null references "user" ("id") on delete cascade,
  blocked text not null references "user" ("id") on delete cascade,
  created_at integer not null,
  primary key (user_id, blocked)
);

create table report (
  id text not null primary key,
  reporter text references "user" ("id") on delete set null,
  reported text references "user" ("id") on delete set null,
  message_id integer,
  question_id text,
  excerpt text not null,
  reason text not null,
  state text not null default 'offen',
  created_at integer not null
);

-- chat: darf nicht mehr schreiben. alles: darf keine Duelle mehr spielen.
create table ban (
  user_id text not null primary key references "user" ("id") on delete cascade,
  scope text not null,
  created_at integer not null
);

create table purchase (
  transaction_id text not null primary key,
  user_id text not null references "user" ("id") on delete cascade,
  environment text not null,
  created_at integer not null
);
create index purchase_user on purchase (user_id);

create table apple_token (
  user_id text not null primary key references "user" ("id") on delete cascade,
  refresh_token text not null
);
