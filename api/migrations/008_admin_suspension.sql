alter table users add column if not exists suspension_reason text;
alter table users add column if not exists suspension_admin_id text;
alter table users add column if not exists suspended_at bigint;
