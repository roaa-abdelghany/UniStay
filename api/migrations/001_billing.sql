-- The billing tables of the UniStay API (Phase 4). Documents are JSONB so they keep the Firestore shape the apps
-- already read; the columns beside them are the ones that are queried or locked. The users, admins and listings
-- tables here hold only what billing reads; Phase 5 replaces them with the full marketplace schema.

create table if not exists billing_catalog (
  id   text primary key,
  data jsonb not null
);

create table if not exists orders (
  id          text primary key,
  landlord_id text   not null,
  status      text   not null,
  created_at  bigint not null,
  data        jsonb  not null
);
create index if not exists orders_landlord_created on orders (landlord_id, created_at desc);
create index if not exists orders_status_created   on orders (status, created_at desc);
create index if not exists orders_created          on orders (created_at desc);

create table if not exists landlord_billing (
  landlord_id text primary key,
  data        jsonb not null
);

create table if not exists promotions (
  order_id text primary key,
  data     jsonb not null
);

create table if not exists payments (
  id          text primary key,
  order_id    text,
  received_at bigint not null,
  data        jsonb  not null
);
create index if not exists payments_order    on payments (order_id);
create index if not exists payments_received on payments (received_at desc);

create table if not exists counters (
  name text primary key,
  n    bigint not null
);

create table if not exists admin_log (
  id   bigserial primary key,
  at   bigint not null,
  data jsonb  not null
);

create table if not exists admins (
  user_id text primary key
);

create table if not exists users (
  id        text primary key,
  role      text    not null,
  name      text    not null default '',
  email     text    not null default '',
  phone     text    not null default '',
  suspended boolean not null default false
);

create table if not exists listings (
  id          text primary key,
  landlord_id text  not null,
  data        jsonb not null
);
create index if not exists listings_landlord on listings (landlord_id);
