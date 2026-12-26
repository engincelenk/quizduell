-- Beginn der Testphase laut Apples Beleg. Ein Apple-Account kann sie auf mehreren Konten vorlegen, sie beginnt dadurch nicht neu.
create table trial (
  transaction_id text not null,
  user_id text not null references "user" (id) on delete cascade,
  started_at integer not null,
  primary key (user_id, transaction_id)
);
