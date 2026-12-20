-- Phase 9: one counted view per person and listing. Safe to run again.
create table if not exists listing_views (
  property_id text not null,
  user_id     text not null,
  primary key (property_id, user_id)
);
