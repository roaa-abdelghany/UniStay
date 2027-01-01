create table if not exists verifications (
  user_id text primary key references users(id) on delete cascade,
  status text not null,
  submitted_at bigint not null,
  expires_at bigint not null default 0,
  data jsonb not null
);
create index if not exists verifications_status_submitted_idx on verifications (status, submitted_at);
create index if not exists verifications_expiry_idx on verifications (expires_at) where status = 'approved' and expires_at > 0;

create table if not exists verification_config (
  id text primary key check (id = 'config'),
  enforced boolean not null default false
);

create table if not exists verification_log (
  id bigserial primary key,
  admin_id text not null,
  action text not null,
  target_id text not null,
  summary text not null default '',
  created_at bigint not null
);

create table if not exists private_files (
  path text primary key,
  owner_id text not null references users(id) on delete cascade,
  purpose text not null check (purpose in ('verification', 'receipt')),
  content_type text not null,
  size_bytes integer not null check (size_bytes > 0),
  sha256 text not null,
  uploaded_at bigint not null,
  submitted boolean not null default false
);
create index if not exists private_files_owner_idx on private_files (owner_id, purpose);
create index if not exists private_files_hash_idx on private_files (sha256) where submitted = true;
create index if not exists private_files_unsent_idx on private_files (uploaded_at) where submitted = false;
create index if not exists private_files_retention_idx on private_files (owner_id, uploaded_at) where submitted = true;
create index if not exists orders_receipt_path_idx on orders ((data->>'receiptPath'))
  where data->>'receiptPath' is not null and data->>'receiptPath' <> '';
