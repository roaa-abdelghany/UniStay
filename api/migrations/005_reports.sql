-- Phase 8: listing reports. Safe to run again.
create table if not exists reports (
  id          text primary key,   -- propertyId__reporterId: one report per person and listing
  property_id text   not null,
  status      text   not null,
  created_at  bigint not null,
  data        jsonb  not null default '{}'
);
create index if not exists reports_status on reports (status, created_at desc);
