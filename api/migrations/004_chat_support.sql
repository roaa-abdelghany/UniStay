-- Phase 7: chat, support tickets and blocking. Safe to run again.

create table if not exists threads (
  id          text primary key,           -- propertyId__studentId
  student_id  text not null,
  landlord_id text not null,
  property_id text not null,
  last_at     bigint not null default 0,
  data        jsonb not null default '{}'
);
create index if not exists threads_student  on threads (student_id, last_at desc);
create index if not exists threads_landlord on threads (landlord_id, last_at desc);

create table if not exists messages (
  id          text primary key,
  thread_id   text   not null,
  sender_id   text   not null,
  receiver_id text   not null,
  created_at  bigint not null,
  read        boolean not null default false,
  data        jsonb not null default '{}'
);
create index if not exists messages_thread on messages (thread_id, created_at);
create index if not exists messages_sender on messages (sender_id, created_at);

create table if not exists tickets (
  id         text primary key,
  user_id    text   not null,
  status     text   not null,
  updated_at bigint not null,
  data       jsonb  not null default '{}'
);
create index if not exists tickets_user   on tickets (user_id, updated_at desc);
create index if not exists tickets_status on tickets (status, updated_at desc);

create table if not exists ticket_messages (
  id         text primary key,
  ticket_id  text   not null,
  created_at bigint not null,
  data       jsonb  not null default '{}'
);
create index if not exists ticket_messages_ticket on ticket_messages (ticket_id, created_at);

create table if not exists blocks (
  user_id  text   not null,
  other_id text   not null,
  name     text   not null default '',
  at       bigint not null,
  primary key (user_id, other_id)
);
create index if not exists blocks_other on blocks (other_id);
