-- Phase 6: visit and move-in requests, stays, reviews and favourites. Safe to run again.

create table if not exists bookings (
  id          text primary key,
  student_id  text not null,
  landlord_id text not null,
  property_id text not null,
  status      text not null,
  data        jsonb not null default '{}'
);
create index if not exists bookings_student  on bookings (student_id);
create index if not exists bookings_landlord on bookings (landlord_id);
create index if not exists bookings_slot     on bookings (property_id, (data->>'date'), (data->>'timeSlot')) where status = 'Accepted';

-- One per student and listing (id = propertyId__studentId), made when a move-in is accepted.
create table if not exists stays (
  id   text primary key,
  data jsonb not null default '{}'
);

-- One per student and listing (id = propertyId__userId).
create table if not exists reviews (
  id          text primary key,
  property_id text not null,
  user_id     text not null,
  data        jsonb not null default '{}'
);
create index if not exists reviews_property on reviews (property_id);

create table if not exists favourites (
  user_id     text   not null,
  property_id text   not null,
  at          bigint not null,
  primary key (user_id, property_id)
);
