-- Phase 5: sign-in and listings. Adds to what 001 made; every statement is safe to run again.

alter table users add column if not exists password_hash text;
alter table users add column if not exists created_at    bigint;
create unique index if not exists users_email_unique on users (email) where email <> '';

create table if not exists refresh_tokens (
  id         text primary key,
  user_id    text    not null,
  family     text    not null,
  hash       text    not null unique,
  expires_at bigint  not null,
  revoked    boolean not null default false
);
create index if not exists refresh_family on refresh_tokens (family);
create index if not exists refresh_user   on refresh_tokens (user_id);

create index if not exists listings_featured_until on listings (((data->>'featuredUntil')::bigint)) where data ? 'featuredUntil';
