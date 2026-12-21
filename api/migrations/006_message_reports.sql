-- Reports about chat messages (id = messageId__reporterId: one per person and message).
create table if not exists message_reports (
  id         text primary key,
  status     text   not null,
  created_at bigint not null,
  data       jsonb  not null default '{}'
);
create index if not exists message_reports_status on message_reports (status, created_at desc);
