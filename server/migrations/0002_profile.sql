create table profile (
  user_id text not null primary key references "user" ("id") on delete cascade,
  nickname text not null,
  age_group text not null,
  gender text not null,
  job text not null,
  interests text not null,
  opponent_gender text not null,
  share_gender integer not null,
  share_job integer not null,
  updated_at integer not null
);
