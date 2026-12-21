-- Each listing's numbers per day (yyyymmdd).
create table if not exists listing_daily_stats (
  listing_id text    not null,
  day        integer not null,
  views      integer not null default 0,
  saves      integer not null default 0,
  requests   integer not null default 0,
  accepted   integer not null default 0,
  primary key (listing_id, day)
);

-- Reports on reviews and requests share the message reports' table.
alter table message_reports add column if not exists kind text not null default 'message';
